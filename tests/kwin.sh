#!/bin/bash
# No connection to the operator's X server, Wayland socket or session bus.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
test -f dist/Mochira/cursors/default
lib=$(realpath "$1")
test -f "$lib"
case ${TEST_SCALE:-1} in
    1) screen=1024x768 ;;
    1.25) screen=1280x960 ;;
    *) exit 2 ;;
esac
for mode in stock native; do
    home="$tmp/$mode"
    mkdir -m700 "$home"
    mkdir "$home/.icons" "$home/.config"
    ln -s "$PWD/dist/Mochira" "$home/.icons/Mochira"
    printf '[Mouse]\ncursorTheme=Mochira\ncursorSize=24\n' >"$home/.config/kcminputrc"
    env -i HOME="$home" USER="$(id -un)" PATH=/usr/bin:/bin LANG=C.UTF-8 ABI="$ABI" TEST_SCALE="${TEST_SCALE:-1}" \
        XDG_RUNTIME_DIR="$home" LIBGL_ALWAYS_SOFTWARE=1 XCURSOR_THEME=Mochira XCURSOR_SIZE=24 \
        MODE="$mode" LIB="$lib" XCLIENT="${XCLIENT:-wayland}" GSETTINGS_BACKEND=keyfile \
        timeout 180 xvfb-run -a -s "-screen 0 ${screen}x24 -nolisten tcp" dbus-run-session -- bash -eu <<'INNER'
python3 tests/xcursor.py
extra=()
if [[ $MODE == native ]]; then
    mkdir -p "$HOME/.config/mochira-kwin"
    extra=("LD_LIBRARY_PATH=$(dirname "$LIB")" MOCHIRA_KWIN=1 KWIN_FORCE_SW_CURSOR=1)
fi
install -m755 /usr/bin/kwin_wayland "$HOME/kwin_wayland"
xargs=()
if [[ $XCLIENT == x11 ]]; then
    cat >"$HOME/report" <<'REPORT'
#!/bin/bash
printf '%s\n' "$DISPLAY" "${XAUTHORITY:-}" >"$HOME/x11.tmp"
mv "$HOME/x11.tmp" "$HOME/x11"
REPORT
    chmod +x "$HOME/report"
    xargs=(--xwayland "$HOME/report")
fi
env "${extra[@]}" "$HOME/kwin_wayland" "${xargs[@]}" --x11-display "$DISPLAY" --scale "$TEST_SCALE" --width 1024 --height 768 --socket wayland-test >"$HOME/log" 2>&1 &
pid=$!
trap 'kill "$pid" 2>/dev/null || true; wait "$pid" || true; tail -20 "$HOME/log"' EXIT
export WAYLAND_DISPLAY=wayland-test GDK_BACKEND=wayland QT_QPA_PLATFORM=wayland
for i in {1..200}; do
    [[ ! -S "$HOME/wayland-test" ]] || break
    kill -0 "$pid"
    sleep 0.1
done
test -S "$HOME/wayland-test"
if [[ $MODE == native ]]; then
    grep -Fq "$LIB" "/proc/$pid/maps"
    bash tests/feedback-control.sh kwin "$pid"
else
    if grep -Fq "$LIB" "/proc/$pid/maps"; then exit 1; fi
fi
if [[ $XCLIENT == x11 ]]; then
    for i in {1..200}; do
        [[ ! -f "$HOME/x11" ]] || break
        sleep .1
    done
    mapfile -t inner <"$HOME/x11"
    [[ ${inner[0]} == :* && ${inner[0]} != "$DISPLAY" ]]
    export OUTER_DISPLAY=$DISPLAY OUTER_AUTH=$XAUTHORITY
    export DISPLAY=${inner[0]} XAUTHORITY=${inner[1]} GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb
    xdpyinfo | grep -w XWAYLAND >/dev/null
fi
python3 -u tests/kwin_widgets.py
INNER
done
cmp "$tmp/stock/events" "$tmp/native/events"
echo 'PASS: stock and native KWin widget events match'
