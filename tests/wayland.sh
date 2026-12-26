#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
mkdir -p "$tmp/.local/share/gnome-shell/extensions" "$tmp/.icons"
cp -r extension/osu-click@local "$tmp/.local/share/gnome-shell/extensions/"
sed -i '/_press(x, y) {$/a\        console.log("probe-press");
/this._texture = texture;/a\            console.log("probe-frame " + GLib.get_monotonic_time());
/_release() {$/a\        console.log("probe-release");' "$tmp/.local/share/gnome-shell/extensions/osu-click@local/extension.js"
ln -s "$PWD/theme" "$tmp/.icons/OsuOutline"
test -f theme/cursors/default
native=${1:-}
if [[ -n "$native" ]]; then
    native=$(realpath "$native")
    mkdir -p dist
    test -f "$native/libmutter-18.so.0"
    probe="$tmp/.local/share/gnome-shell/extensions/capture@local"
    mkdir -p "$probe" "$tmp/.config/osu-outline"
    touch "$tmp/.config/osu-outline/native-click"
    cp tests/capture.js "$probe/extension.js"
    echo '{"uuid":"capture@local","name":"Capture","description":"test","shell-version":["50"]}' > "$probe/metadata.json"
fi
env -i BASELINE="${BASELINE:-}" NATIVE="$native" HOME="$tmp" USER="$(id -un)" PATH=/usr/bin:/bin LANG=C.UTF-8 \
    XDG_RUNTIME_DIR="$tmp" GSETTINGS_BACKEND=keyfile XDG_SESSION_TYPE=wayland \
    XDG_CURRENT_DESKTOP=GNOME LIBGL_ALWAYS_SOFTWARE=1 dbus-run-session -- bash -eu <<'INNER'
gsettings set org.gnome.desktop.interface cursor-theme OsuOutline
gsettings set org.gnome.shell disable-user-extensions false
WAYLAND_DISPLAY=wayland-test LD_LIBRARY_PATH="$NATIVE" gnome-shell --headless --wayland --no-x11 --wayland-display=wayland-test --virtual-monitor=1024x768@60 >"$HOME/log" 2>&1 &
shell=$!
trap 'kill "$shell" 2>/dev/null || true; wait "$shell" || true; tail -25 "$HOME/log"' EXIT
export WAYLAND_DISPLAY=wayland-test GDK_BACKEND=wayland TEST_SHELL_PID="$shell"
gdbus wait --session --timeout 20 org.gnome.Shell
timeout 90 python3 -u tests/widgets.py
kill "$shell"
wait "$shell" || true
trap - EXIT
if grep -E "meta_wayland_pointer_set_focus|Osu Click disabled|JS ERROR|already disposed" "$HOME/log"; then exit 1; fi
INNER
