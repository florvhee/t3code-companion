import St from 'gi://St';
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import Cogl from 'gi://Cogl';

const seconds = () => GLib.get_monotonic_time() / 1e6;

// Render outside the compositor. Keep just the current cycle and the active gesture.
// Only the first pass uploads textures. Subsequent cycles reuse the same content.
class Frames {
    constructor(bytes, scale, rate, hold) {
        this.bytes = bytes;
        this.width = 120 * scale;
        this.height = 108 * scale;
        this.stride = this.width * this.height * 4;
        this.length = bytes.get_size() / this.stride;
        if (!this.length || !Number.isInteger(this.length))
            throw Error('Incomplete mascot frames');
        this.textures = [];
        this.rate = rate;
        this.hold = hold;
        this.start = seconds();
    }

    at(index) {
        if (!this.textures[index]) {
            const pixels = this.bytes.new_from_bytes(index * this.stride, this.stride);
            const content = St.ImageContent.new_with_preferred_size(120, 108);
            content.set_bytes(global.stage.context.get_backend().get_cogl_context(),
                pixels, Cogl.PixelFormat.BGRA_8888_PRE, this.width, this.height, this.width * 4);
            this.textures[index] = content;
        }
        return this.textures[index];
    }
}

export class Playback {
    constructor(actor, helper) {
        this.actor = actor;
        this.helper = helper;
        this.jobs = {};
    }

    get available() {
        return this.loop && !this.settings.reduced && !this.overlay && !this.jobs.overlay &&
            seconds() - this.loop.start > this.loop.length / this.loop.rate - 4;
    }

    display(snapshot, mascot, reduced, scale) {
        const {mood, count, nightcap} = snapshot;
        const settings = {mascot, mood, count, nightcap, reduced, scale};
        if (JSON.stringify(this.settings) === JSON.stringify(settings))
            return;
        const prev = this.settings?.mood;
        this.stop(false);
        this.settings = settings;
        this.render('loop', {previous: prev !== mood ? prev : undefined});
    }

    play(gesture, point = {}) {
        if (!this.settings || this.settings.reduced)
            return;
        this.render('overlay', {gesture, ...point, phase: this.loop ? seconds() - this.loop.start : 0});
    }

    render(slot, options) {
        this.jobs[slot]?.force_exit();
        const clip = {...this.settings, ...options};
        const rate = clip.mood === 'resting' && !clip.gesture ? 12 : 24;
        const proc = Gio.Subprocess.new([this.helper, '--frames', JSON.stringify(clip)],
            Gio.SubprocessFlags.STDOUT_PIPE);
        this.jobs[slot] = proc;
        proc.communicate_async(null, null, (child, result) => {
            if (this.jobs[slot] !== child)
                return;
            delete this.jobs[slot];
            try {
                const [, bytes] = child.communicate_finish(result);
                if (!child.get_successful())
                    throw Error('Could not render mascot');
                this[slot] = new Frames(bytes, clip.scale, rate, clip.gesture === 'lift');
                this.tick();
            } catch (error) {
                console.error(error);
                if (slot === 'overlay') {
                    // A missed gesture must not invalidate the loop used by the next poll.
                    this.overlay = null;
                    this.tick();
                } else {
                    this.stop();
                }
            }
        });
    }

    tick() {
        if (this.timer) {
            GLib.Source.remove(this.timer);
            this.timer = 0;
        }
        const now = seconds();
        const clip = this.overlay ?? this.loop;
        if (!clip)
            return;
        const index = Math.floor((now - clip.start) * clip.rate);
        if (this.overlay && index >= clip.length) {
            if (clip.hold) {
                this.actor.content = clip.at(clip.length - 1);
                return;
            }
            this.overlay = null;
            this.tick();
            return;
        }
        const cycle = 4 * clip.rate;
        const frame = clip.length === 1 ? 0 : index < clip.length ? index :
            clip.length - cycle + (index - clip.length) % cycle;
        this.actor.content = clip.at(frame);
        if (clip.length > 1) {
            const delay = Math.ceil(1000 * ((index + 1) / clip.rate - (now - clip.start)));
            this.timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, Math.max(1, delay), () => {
                this.timer = 0;
                this.tick();
                return GLib.SOURCE_REMOVE;
            });
        }
    }

    stop(clear = true) {
        if (this.timer)
            GLib.Source.remove(this.timer);
        this.timer = 0;
        for (const child of Object.values(this.jobs))
            child.force_exit();
        this.jobs = {};
        this.settings = this.loop = this.overlay = null;
        if (clear)
            this.actor.content = null;
    }
}
