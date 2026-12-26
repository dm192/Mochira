import Clutter from 'gi://Clutter';
import Cogl from 'gi://Cogl';
import GLib from 'gi://GLib';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';

// Non-reactive tint overlay. The real pointer and focus stay untouched.
// Do not call Meta.CursorTracker.inhibit_cursor_visibility() here: hiding the
// pointer makes Mutter reject Wayland focus updates and drops clicks.
const BUTTONS = Clutter.ModifierType.BUTTON1_MASK | Clutter.ModifierType.BUTTON3_MASK;
const POLL_MS = 8; // Shorter than a 10 ms tap, subject to Shell scheduling.
const PRESS_MS = 800;
const RELEASE_MS = 500;
export default class OsuClick extends Extension {
    enable() {
        this._tracker = global.backend.get_cursor_tracker();
        const required = ['get_sprite', 'get_hot', 'get_scale', 'get_pointer_visible'];
        if (!required.every(k => typeof this._tracker[k] === 'function'))
            return;

        this._disposed = false;
        this._actor = new Clutter.Actor({visible: false, reactive: false});
        this._glow = new Clutter.Actor({reactive: false, opacity: 0});
        const [ok, tint] = Cogl.Color.from_string('#ff7aba');
        if (ok)
            this._glow.add_effect(new Clutter.ColorizeEffect({tint}));
        this._actor.add_child(this._glow);
        Main.uiGroup.add_child(this._actor);
        this._actor.connect('destroy', () => {
            if (this._disposed)
                return;
            this._disposed = true;
            this._stopTimer();
            this._held = false;
            this._actor = this._glow = null;
        });
        this._width = this._height = 0;
        this._id = 0;
        this._prev = Boolean(global.get_pointer()[2] & BUTTONS);
        this._timer = GLib.timeout_add(GLib.PRIORITY_DEFAULT, POLL_MS, () => {
            try {
                this._tick();
                return GLib.SOURCE_CONTINUE;
            } catch (e) {
                this._timer = 0;
                this._disposed = true;
                this._held = false;
                const actor = this._actor;
                this._actor = this._glow = null;
                try {
                    actor?.remove_all_transitions();
                    actor?.destroy();
                } catch (_) {
                    // The compositor already disposed the actor during teardown.
                }
                console.error('Osu Click disabled its effect: ' + e.message);
                return GLib.SOURCE_REMOVE;
            }
        });
    }

    _stopTimer() {
        if (this._timer) {
            GLib.source_remove(this._timer);
            this._timer = 0;
        }
    }

    _tick() {
        if (this._disposed || !this._actor)
            return;
        const [x, y, mods] = global.get_pointer();
        const down = Boolean(mods & BUTTONS);
        const locked = Main.sessionMode.isLocked || Main.sessionMode.isGreeter;
        if (locked || Main.overview.visible) {
            if (this._held)
                this._reset();
            this._prev = down;
            return;
        }
        if (down && !this._prev) {
            this._press(x, y);
        } else if (this._held) {
            this._syncSprite(x, y);
            if (!down && this._prev)
                this._release();
        }
        this._prev = down;
    }

    // Keep the native cursor visible. Track changes even during a long drag
    // or the release animation, without restarting either transition.
    _syncSprite(x, y) {
        const texture = this._tracker.get_pointer_visible()
            ? this._tracker.get_sprite() : null;
        const scale = this._tracker.get_scale();
        const width = texture ? texture.get_width() * scale : 0;
        const height = texture ? texture.get_height() * scale : 0;
        if (!(width > 0 && height > 0 && width <= 192 && height <= 192)) {
            this._actor.hide();
            this._texture = null;
            this._glow.set_content(null);
            return;
        }
        const [hx, hy] = this._tracker.get_hot();
        if (texture !== this._texture) {
            this._glow.set_content(Clutter.TextureContent.new_from_texture(texture, null));
            this._texture = texture;
        }
        if (width !== this._width || height !== this._height ||
            hx * scale !== this._hotX || hy * scale !== this._hotY) {
            this._width = width;
            this._height = height;
            this._hotX = hx * scale;
            this._hotY = hy * scale;
            this._actor.set_size(width, height);
            this._glow.set_size(width, height);
            this._actor.set_pivot_point(this._hotX / width, this._hotY / height);
        }
        this._actor.set_position(x - this._hotX, y - this._hotY);
        this._actor.show();
    }

    _press(x, y) {
        if (this._held)
            this._reset();
        this._held = true;
        this._syncSprite(x, y);
        this._actor.set_scale(1, 1);
        this._glow.opacity = 0;
        this._actor.ease({scale_x: 0.90, scale_y: 0.90,
            duration: PRESS_MS, mode: Clutter.AnimationMode.EASE_OUT_QUINT});
        this._glow.ease({opacity: 255, duration: PRESS_MS,
            mode: Clutter.AnimationMode.EASE_OUT_QUINT});
    }

    _release() {
        this._glow.opacity = 255;
        const id = ++this._id;
        this._glow.ease({opacity: 0, duration: RELEASE_MS,
            mode: Clutter.AnimationMode.EASE_OUT_QUINT});
        this._actor.ease({scale_x: 1, scale_y: 1, duration: RELEASE_MS,
            mode: Clutter.AnimationMode.EASE_OUT_ELASTIC,
            onComplete: () => { if (id === this._id) this._reset(); }});
    }

    _reset() {
        this._texture = null;
        ++this._id;
        this._held = false;
        if (this._disposed)
            return;
        this._actor?.remove_all_transitions();
        this._glow?.remove_all_transitions();
        this._actor?.hide();
        this._glow?.set_content(null);
    }

    disable() {
        this._stopTimer();
        if (!this._disposed)
            this._reset();
        this._disposed = true;
        this._held = false;
        this._actor?.destroy();
        this._texture = this._actor = this._glow = this._tracker = null;
    }
}
