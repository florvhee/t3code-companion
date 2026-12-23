import Clutter from 'gi://Clutter';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import * as PanelMenu from 'resource:///org/gnome/shell/ui/panelMenu.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import {Monitor} from './monitor.js';
import {Playback} from './playback.js';
import {activity, options, portrait} from './panel.js';

const clamp = (v, min, max) => Math.round(Math.max(min, Math.min(v, max)));

class Companion {
    constructor(extension) {
        this.path = extension.path;
        this.uuid = extension.uuid;
        this.helper = this.path + '/pico';
        this.prefs = extension.getSettings();
        this.desktop = new Gio.Settings({schema_id: 'org.gnome.desktop.interface'});
        this.mascot = this.prefs.get_string('mascot');
        this.hidden = this.prefs.get_boolean('hidden');
        this.seen = this.prefs.get_double('last-visit') || Date.now() / 1000;
        this.titles = this.demo = false;
        this.revision = 0;
        this.reader = new Monitor(this.helper, snapshot => this.apply(snapshot));
        this.pet = new St.Widget({width: 120, height: 108, reactive: true, visible: !this.hidden});
        this.player = new Playback(this.pet, this.helper);
        this.pet.connect('destroy', () => this.player.stop());
        this.pet.connect('button-press-event', (_, event) => this.down(event));
        this.pet.connect('motion-event', (_, event) => this.move(event));
        this.pet.connect('button-release-event', (_, event) => this.up(event));
        Main.layoutManager.addChrome(this.pet, {affectsStruts: false, trackFullscreen: true});

        this.indicator = new PanelMenu.Button(0.5, 'Pico', true);
        this.bar = new St.BoxLayout({style_class: 'pico-indicator'});
        this.indicator.add_child(this.bar);
        this.indicator.connect('button-press-event', () => {
            this.toggle('options', true);
            return Clutter.EVENT_STOP;
        });
        Main.panel.addToStatusArea(this.uuid, this.indicator);
        this.updatePortrait();
        this.place();
        this.monitors = Main.layoutManager.connect('monitors-changed', () => {
            this.close();
            this.place();
            this.display();
        });
        this.motion = this.desktop.connect('changed::enable-animations', () => this.display());
        this.restartPolling();
    }

    restartPolling() {
        if (this.timer)
            GLib.Source.remove(this.timer);
        this.timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 3000, () => {
            this.refresh();
            return GLib.SOURCE_CONTINUE;
        });
        this.refresh();
    }

    updatePortrait() {
        this.bar.destroy_all_children();
        this.bar.add_child(portrait(this.path, this.mascot, 22));
        this.badge = new St.Label({y_align: Clutter.ActorAlign.CENTER});
        this.bar.add_child(this.badge);
    }

    place(point = this.prefs.get_value('position').deep_unpack()) {
        const layout = Main.layoutManager;
        if (!layout.primaryMonitor)
            return;
        const [x, y] = point;
        const monitor = layout.monitors.find(m => x + 60 >= m.x && x + 60 < m.x + m.width &&
            y + 54 >= m.y && y + 54 < m.y + m.height);
        const area = layout.getWorkAreaForMonitor((monitor ?? layout.primaryMonitor).index);
        const right = area.x + area.width - 120;
        const bottom = area.y + area.height - 108;
        this.pet.set_position(monitor ? clamp(x, area.x, right) : right - 18,
            monitor ? clamp(y, area.y, bottom) : bottom - 16);
    }

    down(event) {
        const mods = event.get_state();
        if (event.get_button() === 3 || mods & Clutter.ModifierType.CONTROL_MASK) {
            this.toggle('options');
        } else if (event.get_button() === 1) {
            const [x, y] = event.get_coords();
            this.press = {x, y, dx: x - this.pet.x, dy: y - this.pet.y, alt: mods & Clutter.ModifierType.MOD1_MASK};
        }
        return Clutter.EVENT_STOP;
    }

    move(event) {
        const p = this.press;
        if (!p)
            return Clutter.EVENT_PROPAGATE;
        const [x, y] = event.get_coords();
        if (!p.dragging && Math.hypot(x - p.x, y - p.y) >= 3) {
            this.close();
            p.dragging = true;
            this.player.play('lift');
        }
        if (p.dragging)
            this.pet.set_position(Math.round(x - p.dx), Math.round(y - p.dy));
        return Clutter.EVENT_STOP;
    }

    up(event) {
        const p = this.press;
        if (!p || event.get_button() !== 1)
            return Clutter.EVENT_PROPAGATE;
        this.press = null;
        if (p.dragging) {
            this.place([this.pet.x, this.pet.y]);
            this.prefs.set_value('position', new GLib.Variant('ai', [this.pet.x, this.pet.y]));
            this.player.play('land');
            this.display();
        } else if (p.alt) {
            this.shortcut();
        } else {
            this.player.play('touch', {x: p.dx / 120, y: p.dy / 108});
            this.toggle('activity');
        }
        return Clutter.EVENT_STOP;
    }

    shortcut() {
        if (this.demo) {
            this.open('activity');
            return;
        }
        if (this.opening)
            return;
        const revision = this.revision;
        const proc = Gio.Subprocess.new([this.helper, '--shortcut'], Gio.SubprocessFlags.STDOUT_PIPE);
        this.opening = proc;
        proc.communicate_utf8_async(null, null, (child, result) => {
            this.opening = null;
            if (revision !== this.revision)
                return;
            try {
                const [, target] = child.communicate_utf8_finish(result);
                if (child.get_successful() && target.trim() !== 'panel') {
                    this.navigate(target.trim());
                    return;
                }
            } catch {}
            this.open('activity');
        });
    }

    navigate(target) {
        if (this.demo)
            return;
        try {
            const desktop = Gio.DesktopAppInfo.new('t3code.desktop') ??
                Gio.DesktopAppInfo.new('com.t3tools.T3Code.desktop');
            const ctx = global.create_app_launch_context(0, -1);
            if (desktop && (target === 'app' ? desktop.launch([], ctx) :
                /^t3code:\/\/threads\/[\da-f-]{36}\/[^/?#]+$/i.test(target) &&
                    desktop.supports_uris() && desktop.launch_uris([target], ctx))) {
                this.close();
                return;
            }
        } catch {}
        if (this.page !== 'activity')
            this.open('activity');
        this.openError = true;
        this.rebuild();
    }

    refresh() {
        const poll = {titles: this.titles, seen: this.seen,
            available: Boolean(!this.page && !this.press && this.player.available)};
        if (this.demo)
            poll.demo = this.page === 'activity' ? 2 : this.step++;
        this.reader.request(poll);
    }

    apply(snapshot) {
        this.snapshot = snapshot ?? {mood: 'offline', label: 'Lecture indisponible', count: 0, nightcap: false};
        if (this.page === 'activity') {
            if (snapshot?.readAt)
                this.visited = snapshot.readAt;
            this.rebuild();
        }
        this.display();
        if (snapshot?.gesture && !this.page && !this.press)
            this.player.play(snapshot.gesture);
    }

    display() {
        if (this.hidden)
            this.player.stop();
        if (!this.snapshot)
            return;
        const {mood, label, count} = this.snapshot;
        this.badge.text = count ? String(count) : mood === 'failed' ? '!' : '';
        this.pet.accessible_name = this.indicator.accessible_name =
            (this.demo ? 'Démo' : this.mascot) + ' · ' + label;
        if (!this.hidden && !this.press?.dragging)
            this.player.display(this.snapshot, this.mascot, !this.desktop.get_boolean('enable-animations'),
                Math.min(2, St.ThemeContext.get_for_stage(global.stage).scale_factor));
    }

    toggle(page, tray = false) {
        if (this.page === page)
            this.close();
        else
            this.open(page, tray);
    }

    open(page, tray = false) {
        this.close();
        this.page = page;
        this.tray = tray || this.hidden;
        this.rebuild();
        if (page === 'activity')
            this.refresh();
        this.capture = global.stage.connect('captured-event', (_, event) => {
            if (event.type() === Clutter.EventType.KEY_PRESS && event.get_key_symbol() === Clutter.KEY_Escape) {
                this.close();
                return Clutter.EVENT_STOP;
            }
            if (event.type() === Clutter.EventType.BUTTON_PRESS) {
                const actor = global.stage.get_event_actor(event);
                if (actor && !this.panel.contains(actor) && !this.pet.contains(actor) && !this.indicator.contains(actor))
                    this.close();
            }
            return Clutter.EVENT_PROPAGATE;
        });
    }

    rebuild() {
        const key = JSON.stringify([this.page, this.titles, this.snapshot?.groups, this.snapshot?.mood, this.openError]);
        if (this.panel && key === this.panelKey)
            return;
        this.panelKey = key;
        // Keep one chrome actor in the stage while an asynchronous read replaces the rows.
        if (!this.panel) {
            this.panel = new St.Bin({reactive: true});
            Main.layoutManager.addTopChrome(this.panel);
        }
        const previous = this.panel.child;
        this.panel.child = this.page === 'options' ? options(this) : activity(this, this.snapshot);
        previous?.destroy();
        const anchor = this.tray ? this.indicator : this.pet;
        const [x, y] = anchor.get_transformed_position();
        const layout = Main.layoutManager;
        const area = layout.getWorkAreaForMonitor(layout.findIndexForActor(anchor));
        const [, width] = this.panel.get_preferred_width(-1);
        const [, height] = this.panel.get_preferred_height(width);
        let left = x + (anchor.width - width) / 2;
        let top = y - height - 8;
        if (this.tray || top < area.y)
            top = y + anchor.height + 8;
        if (!this.tray && top + height > area.y + area.height)
            left = x - width > area.x ? x - width - 8 : x + anchor.width + 8;
        this.panel.set_position(clamp(left, area.x + 10, area.x + area.width - width - 10),
            clamp(top, area.y + 8, area.y + area.height - height - 8));
    }

    close() {
        this.revision++;
        if (this.capture)
            global.stage.disconnect(this.capture);
        this.capture = 0;
        if (this.panel) {
            Main.layoutManager.removeChrome(this.panel);
            this.panel.destroy();
        }
        this.panel = this.panelKey = null;
        if (this.visited > this.seen && !this.demo) {
            this.seen = this.visited;
            this.prefs.set_double('last-visit', this.seen);
        }
        this.visited = this.page = null;
        this.openError = false;
        this.reader.invalidate();
        if (this.titles) {
            this.snapshot = null;
            this.titles = false;
        }
    }

    toggleTitles() {
        this.reader.invalidate();
        this.revision++;
        this.snapshot = null;
        this.titles = !this.titles;
        this.rebuild();
        this.refresh();
    }

    choose(name) {
        this.close();
        this.prefs.set_string('mascot', name);
        this.mascot = name;
        this.updatePortrait();
        this.display();
        this.player.play('tail');
    }

    toggleVisibility() {
        this.close();
        this.hidden = !this.hidden;
        this.prefs.set_boolean('hidden', this.hidden);
        this.pet.visible = !this.hidden;
        this.display();
    }

    home() {
        this.close();
        this.prefs.reset('position');
        this.place();
    }

    toggleDemo() {
        this.close();
        if (this.hidden)
            this.toggleVisibility();
        this.demo = !this.demo;
        this.step = 0;
        this.snapshot = null;
        this.restartPolling();
    }

    quit() {
        Main.extensionManager.disableExtension(this.uuid);
    }

    destroy() {
        this.close();
        GLib.Source.remove(this.timer);
        Main.layoutManager.disconnect(this.monitors);
        this.desktop.disconnect(this.motion);
        this.opening?.force_exit();
        this.reader.destroy();
        this.player.stop();
        Main.layoutManager.removeChrome(this.pet);
        this.pet.destroy();
        this.indicator.destroy();
    }
}

export default class PicoExtension extends Extension {
    enable() { this.companion = new Companion(this); }
    disable() {
        this.companion?.destroy();
        this.companion = null;
    }
}
