import Gio from 'gi://Gio';
import GLib from 'gi://GLib';

// A single reader keeps reaction history and the coffee/lunch clock between polls.
// Collapse queued requests, including a change of privacy mode during a slow read.
export class Monitor {
    constructor(helper, deliver) {
        this.helper = helper;
        this.deliver = deliver;
        this.revision = 0;
    }

    invalidate() {
        this.revision++;
        this.pending = null;
    }

    request(poll) {
        if (this.busy) {
            this.pending = poll;
            return;
        }
        const revision = this.revision;
        this.busy = true;
        this.query(poll).then(snapshot => {
            if (this.revision === revision)
                this.deliver(snapshot);
        }, () => {
            this.stopReader();
            if (this.revision === revision)
                this.deliver(null);
        }).catch(error => console.error(error)).finally(() => {
            this.busy = false;
            const pending = this.pending;
            this.pending = null;
            if (pending)
                this.request(pending);
        });
    }

    async query(poll) {
        if (!this.child) {
            this.child = Gio.Subprocess.new([this.helper],
                Gio.SubprocessFlags.STDIN_PIPE | Gio.SubprocessFlags.STDOUT_PIPE);
            this.output = this.child.get_stdin_pipe();
            this.input = new Gio.DataInputStream({base_stream: this.child.get_stdout_pipe()});
        }
        const {input, output} = this;
        const data = new TextEncoder().encode(JSON.stringify(poll) + '\n');
        await new Promise((resolve, reject) => {
            output.write_all_async(data, GLib.PRIORITY_DEFAULT, null, (stream, result) => {
                try { stream.write_all_finish(result); resolve(); } catch (e) { reject(e); }
            });
        });
        return await new Promise((resolve, reject) => {
            input.read_line_async(GLib.PRIORITY_DEFAULT, null, (stream, result) => {
                try {
                    const [line] = stream.read_line_finish_utf8(result);
                    if (!line)
                        throw Error('Reader stopped');
                    resolve(JSON.parse(line));
                } catch (e) { reject(e); }
            });
        });
    }

    stopReader() {
        this.child?.force_exit();
        this.child = this.output = this.input = null;
    }

    destroy() {
        this.invalidate();
        this.stopReader();
    }
}
