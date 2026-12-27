#!/bin/bash
set -eu
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
# D-Bus activated services can finish writing after the private bus exits.
cleanup() {
    local delay
    for delay in 0.1 0.3 1; do
        if rm -rf -- "$tmp" 2>/dev/null; then return 0; fi
        sleep "$delay"
    done
    rm -rf -- "$tmp"
}
trap cleanup EXIT
mkdir -p "$tmp/.local/share/gnome-shell/extensions" "$tmp/.icons"
ln -s "$PWD/dist/Mochira" "$tmp/.icons/Mochira"
test -f dist/Mochira/cursors/default
native=${1:-}
if [[ -n "$native" ]]; then
    native=$(realpath "$native")
    mkdir -p dist
    test -f "$native/libmutter-${ABI:-18}.so.0"
    probe="$tmp/.local/share/gnome-shell/extensions/capture@local"
    mkdir -p "$probe" "$tmp/.config/osu-outline"
    touch "$tmp/.config/osu-outline/native-click"
    cp tests/capture.js "$probe/extension.js"
    echo '{"uuid":"capture@local","name":"Capture","description":"test","shell-version":["50"]}' > "$probe/metadata.json"
fi
env -i BASELINE="${BASELINE:-}" NATIVE="$native" HOME="$tmp" USER="$(id -un)" PATH=/usr/bin:/bin LANG=C.UTF-8 \
    XDG_RUNTIME_DIR="$tmp" GSETTINGS_BACKEND=keyfile XDG_SESSION_TYPE=wayland \
    XDG_CURRENT_DESKTOP=GNOME LIBGL_ALWAYS_SOFTWARE=1 dbus-run-session -- bash -eu <<'INNER'
gsettings set org.gnome.desktop.interface cursor-theme Mochira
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
if grep -E "meta_wayland_pointer_set_focus|JS ERROR|already disposed" "$HOME/log"; then exit 1; fi
INNER
