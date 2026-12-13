import Clutter from 'gi://Clutter';
import Cogl from 'gi://Cogl';
import GLib from 'gi://GLib';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

// Non-reactive tint overlay. The real pointer and focus stay untouched.
const BUTTONS = Clutter.ModifierType.BUTTON1_MASK | Clutter.ModifierType.BUTTON3_MASK;
const HOLD_US = 900_000; // Return the native cursor during long drags.
export default class OsuClick extends Extension {
    enable() {
        this._tracker = global.backend.get_cursor_tracker();
        const required = ['get_sprite', 'get_hot', 'get_scale', 'get_pointer_visible'];
        if (!required.every(k => typeof this._tracker[k] === 'function'))
            return;

        this._actor = new Clutter.Actor({visible: false, reactive: false});
        this._glow = new Clutter.Actor({reactive: false, opacity: 0});
        const [ok, tint] = Cogl.Color.from_string('#ff7aba');
        if (ok)
            this._glow.add_effect(new Clutter.ColorizeEffect({tint}));
        this._actor.add_child(this._glow);
        Main.uiGroup.add_child(this._actor);
        this._id = 0;
        this._prev = Boolean(global.get_pointer()[2] & BUTTONS);
        this._timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 12, () => {
            try {
                this._tick();
                return GLib.SOURCE_CONTINUE;
            } catch (e) {
                this._reset();
                this._timer = 0;
                console.error('Osu Click disabled its effect: ' + e.message);
                return GLib.SOURCE_REMOVE;
            }
        });
    }

    _tick() {
        const [x, y, mods] = global.get_pointer();
        const down = Boolean(mods & BUTTONS);
        const locked = Main.sessionMode.isLocked || Main.sessionMode.isGreeter;
        if (locked || Main.overview.visible || (this._held &&
                GLib.get_monotonic_time() - this._started > HOLD_US)) {
            if (this._held)
                this._reset();
            this._prev = down;
            return;
        }
        if (down && !this._prev)
            this._press(x, y);
        else if (!down && this._prev && this._held)
            this._release();
        if (this._held)
            this._actor.set_position(x - this._hotX, y - this._hotY);
        this._prev = down;
    }

    _press(x, y) {
        if (this._held)
            this._reset();
        if (!this._tracker.get_pointer_visible())
            return;
        const texture = this._tracker.get_sprite();
        if (!texture)
            return;
        const scale = this._tracker.get_scale();
        const width = texture.get_width() * scale;
        const height = texture.get_height() * scale;
        if (!(width > 0 && height > 0 && width <= 192 && height <= 192))
            return;
        const [hx, hy] = this._tracker.get_hot();
        this._hotX = hx * scale;
        this._hotY = hy * scale;
        const content = Clutter.TextureContent.new_from_texture(texture, null);
        this._glow.set_content(content);
        for (const a of [this._actor, this._glow])
            a.set_size(width, height);
        this._actor.set_pivot_point(this._hotX / width, this._hotY / height);
        this._actor.set_position(x - this._hotX, y - this._hotY);
        this._actor.set_scale(1, 1);
        this._glow.opacity = 0;
        this._actor.show();
        this._held = true;
        this._started = GLib.get_monotonic_time();
        this._actor.ease({scale_x: 1.16, scale_y: 1.16,
            duration: 150, mode: Clutter.AnimationMode.EASE_OUT_QUINT});
        this._glow.ease({opacity: 175, duration: 150,
            mode: Clutter.AnimationMode.EASE_OUT_QUINT});
    }

    _release() {
        this._started = GLib.get_monotonic_time();
        const id = ++this._id;
        this._glow.ease({opacity: 0, duration: 500,
            mode: Clutter.AnimationMode.EASE_OUT_QUINT});
        this._actor.ease({scale_x: 1, scale_y: 1, duration: 500,
            mode: Clutter.AnimationMode.EASE_OUT_ELASTIC,
            onComplete: () => { if (id === this._id) this._reset(); }});
    }

    _reset() {
        ++this._id;
        this._held = false;
        this._actor?.remove_all_transitions();
        this._glow?.remove_all_transitions();
        this._actor?.hide();
        this._glow?.set_content(null);
    }

    disable() {
        if (this._timer)
            GLib.source_remove(this._timer);
        this._timer = 0;
        this._reset();
        this._actor?.destroy();
        this._actor = this._glow = this._tracker = null;
    }
}
