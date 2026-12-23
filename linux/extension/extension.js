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
        this.theme = St.ThemeContext.get_for_stage(global.stage);
        this.pet = new St.Widget({reactive: true, visible: false});
        this.player = new Playback(this.pet, this.helper);
        this.pet.connect('destroy', () => this.player.stop());
        this.pet.connect('button-press-event', (_, event) => this.down(event));
        this.pet.connect('motion-event', (_, event) => this.move(event));
        this.pet.connect('button-release-event', (_, event) => this.up(event));
        this.place();
        this.syncVisibility();

        this.indicator = new PanelMenu.Button(0.5, 'Pico', true);
        this.bar = new St.BoxLayout({style_class: 'pico-indicator'});
        this.indicator.add_child(this.bar);
        this.indicator.connect('button-press-event', () => {
            this.toggle('options', true);
            return Clutter.EVENT_STOP;
        });
        Main.panel.addToStatusArea(this.uuid, this.indicator);
        this.updatePortrait();
        const layoutChanged = () => {
            if (this.press?.dragging)
                this.player.stop();
            this.press = null;
            this.close();
            this.place();
            this.display();
        };
        this.monitors = Main.layoutManager.connect('monitors-changed', layoutChanged);
        this.scaleChanged = this.theme.connect('notify::scale-factor', layoutChanged);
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
        const scale = this.theme.scale_factor;
        const width = 120 * scale, height = 108 * scale;
        this.pet.set_size(width, height);
        const layout = Main.layoutManager;
        if (!layout.primaryMonitor)
            return;
        const [x, y] = point;
        const monitor = layout.monitors.find(m => x + width / 2 >= m.x && x + width / 2 < m.x + m.width &&
            y + height / 2 >= m.y && y + height / 2 < m.y + m.height);
        const area = layout.getWorkAreaForMonitor((monitor ?? layout.primaryMonitor).index);
        const right = area.x + area.width - width;
        const bottom = area.y + area.height - height;
        this.pet.set_position(clamp(monitor ? x : right - 18 * scale, area.x, right),
            clamp(monitor ? y : bottom - 16 * scale, area.y, bottom));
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
        if (!p.dragging && Math.hypot(x - p.x, y - p.y) >= 3 * this.theme.scale_factor) {
            // Mutter keeps the press on the modal actor until release.
            if (this.panel)
                this.panel.opacity = 0;
            else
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
            if (this.panel)
                this.close();
            this.place([this.pet.x, this.pet.y]);
            this.prefs.set_value('position', new GLib.Variant('ai', [this.pet.x, this.pet.y]));
            this.player.play('land');
            this.display();
        } else if (p.alt) {
            if (this.panel)
                this.close();
            this.shortcut();
        } else {
            this.player.play('touch', {x: p.dx / this.pet.width, y: p.dy / this.pet.height});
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
                Math.min(2, this.theme.scale_factor));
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
        // A stage listener alone misses events delivered directly to a Wayland client.
        this.grab = Main.pushModal(this.panel);
        this.panel.connect('captured-event', (_, event) => this.panelEvent(event));
    }

    panelEvent(event) {
        const type = event.type();
        if (type === Clutter.EventType.KEY_PRESS && event.get_key_symbol() === Clutter.KEY_Escape) {
            if (this.press?.dragging) {
                this.place();
                this.player.play('land');
            }
            this.press = null;
            this.close();
            return Clutter.EVENT_STOP;
        }
        if (this.press && type === Clutter.EventType.MOTION)
            return this.move(event);
        if (this.press && type === Clutter.EventType.BUTTON_RELEASE)
            return this.up(event);
        if (type !== Clutter.EventType.BUTTON_PRESS && type !== Clutter.EventType.TOUCH_BEGIN)
            return Clutter.EVENT_PROPAGATE;
        const actor = global.stage.get_event_actor(event);
        if (actor && this.panel.contains(actor))
            return Clutter.EVENT_PROPAGATE;
        if (actor === this.pet && type === Clutter.EventType.BUTTON_PRESS)
            return this.down(event);
        if (actor && this.indicator.contains(actor))
            this.toggle('options', true);
        else
            this.close();
        return Clutter.EVENT_STOP;
    }

    rebuild() {
        // Keep one chrome actor in the stage while an asynchronous read replaces the rows.
        if (!this.panel) {
            this.panel = new St.Bin({reactive: true});
            Main.layoutManager.addTopChrome(this.panel);
        }
        const previous = this.panel.child;
        if (this.page === 'options')
            this.panel.child = options(this);
        else {
            this.activity = activity(this, this.snapshot, this.activity);
            if (previous === this.activity.widget)
                return;
            this.panel.child = this.activity.widget;
        }
        previous?.destroy();
        const anchor = this.tray ? this.indicator : this.pet;
        const [x, y] = anchor.get_transformed_position();
        const layout = Main.layoutManager;
        const area = layout.getWorkAreaForMonitor(layout.findIndexForActor(anchor));
        const [, width] = this.panel.get_preferred_width(-1);
        const [, height] = this.panel.get_preferred_height(width);
        let left = x + (anchor.width - width) / 2;
        const gap = 8 * this.theme.scale_factor;
        let top = y - height - gap;
        if (this.tray || top < area.y)
            top = y + anchor.height + gap;
        if (!this.tray && top + height > area.y + area.height)
            left = x - width > area.x ? x - width - gap : x + anchor.width + gap;
        this.panel.set_position(clamp(left, area.x + gap, area.x + area.width - width - gap),
            clamp(top, area.y + gap, area.y + area.height - height - gap));
    }

    close() {
        this.revision++;
        if (this.grab)
            Main.popModal(this.grab);
        this.grab = null;
        if (this.panel) {
            Main.layoutManager.removeChrome(this.panel);
            this.panel.destroy();
        }
        this.panel = this.activity = null;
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
        this.syncVisibility();
        this.display();
    }

    syncVisibility() {
        // GNOME manages visible on every tracked actor, including after overview changes.
        if (this.hidden) {
            if (this.pet.get_parent())
                Main.layoutManager.removeChrome(this.pet);
            this.pet.hide();
        } else {
            this.pet.show();
            Main.layoutManager.addChrome(this.pet, {affectsStruts: false, trackFullscreen: true});
        }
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
        this.theme.disconnect(this.scaleChanged);
        this.desktop.disconnect(this.motion);
        this.opening?.force_exit();
        this.reader.destroy();
        this.player.stop();
        if (this.pet.get_parent())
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
