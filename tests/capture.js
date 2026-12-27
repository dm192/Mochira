// Test-only probe in a private, synthetic session. Never installed on the desktop.
import GLib from 'gi://GLib';
import Gio from 'gi://Gio';
import Shell from 'gi://Shell';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';

export default class Capture extends Extension {
    enable() {
        if (GLib.getenv('WAYLAND_DISPLAY') !== 'wayland-test' ||
            GLib.get_home_dir() !== GLib.getenv('XDG_RUNTIME_DIR'))
            return;
        const home = Gio.File.new_for_path(GLib.get_home_dir());
        if (GLib.getenv('XCLIENT') === 'x11') {
            const display = GLib.getenv('DISPLAY');
            const authority = GLib.getenv('XAUTHORITY') ?? '';
            GLib.file_set_contents(home.get_child('x11').get_path(), `${display}\n${authority}\n`);
        }
        const request = home.get_child('capture');
        this.timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 40, () => {
            if (request.query_exists(null)) {
                request.delete(null);
                const file = home.get_child('frame.png');
                const stream = file.replace(null, false, Gio.FileCreateFlags.NONE, null);
                new Shell.Screenshot().screenshot(true, stream).then(() => {
                    stream.close(null);
                    home.get_child('ready').create(Gio.FileCreateFlags.NONE, null).close(null);
                }).catch(console.error);
            }
            return GLib.SOURCE_CONTINUE;
        });
    }

    disable() {
        if (this.timer)
            GLib.source_remove(this.timer);
    }
}
