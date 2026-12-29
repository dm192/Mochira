#!/bin/bash
# Run only isolated servers, never use the caller's DISPLAY or authority file.
set -euo pipefail
cd "$(dirname "$0")/.."
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
test -x dist/native/Xorg
test -x dist/native/Xvfb
test -f dist/Mochira/cursors/default
for server in Xvfb Xorg; do
    if [[ $server == Xorg ]]; then
        cmp tests/xorg-dummy.conf /etc/X11/mochira-dummy.conf
    fi
    for mode in stock native; do
        home="$tmp/$server-$mode"
        mkdir -p "$home/.icons" "$home/bin"
        chmod 700 "$home"
        ln -s "$PWD/dist/Mochira" "$home/.icons/Mochira"
        binary=/usr/bin/Xvfb
        if [[ $server == Xorg ]]; then binary=/usr/lib/xorg/Xorg; fi
        if [[ $mode == native ]]; then binary=$PWD/dist/native/$server; fi
        ln -s "$binary" "$home/bin/Xvfb"
        args="-screen 0 1024x768x24 -screen 1 800x600x24 -fbdir $home"
        if [[ $server == Xorg ]]; then
            args="-config mochira-dummy.conf -logfile $home/server.log -noreset -novtswitch -sharevts"
        fi
        echo "$server $mode"
        env -i HOME="$home" PATH="$home/bin:/usr/bin:/bin" USER="$(id -un)" LANG=C.UTF-8 \
            ABI="$ABI" XDG_RUNTIME_DIR="$home" XDG_SESSION_TYPE=x11 XCURSOR_THEME=Mochira \
            XCURSOR_SIZE=24 TEST_SCALE=1 GDK_BACKEND=x11 QT_QPA_PLATFORM=xcb GSETTINGS_BACKEND=keyfile \
            MODE="$mode" X_TEST_SERVER="$server" LIBGL_ALWAYS_SOFTWARE=1 \
            timeout 150 xvfb-run -a -e /dev/stderr -s "$args -nolisten tcp" dbus-run-session -- bash -eu <<'INNER'
xdpyinfo | grep -w SECURITY >/dev/null
python3 tests/xcursor.py
openbox >"$HOME/wm.log" 2>&1 &
wm=$!
trap 'kill "$wm" 2>/dev/null || true' EXIT
if [[ $MODE == native ]]; then
    dist/native/session &
    for i in {1..50}; do
        dist/native/session --check && break
        sleep .05
    done
    dist/native/session --check
    dist/native/session --probe
    python3 tests/profile.py xorg 0
fi
python3 -u tests/kwin_widgets.py
if [[ $MODE == native ]]; then
    if [[ $X_TEST_SERVER == Xvfb ]]; then
        xdotool mousemove --screen 0 200 200 mousedown 1
        for screen in 1 0 1 0; do
            xdotool mousemove --screen "$screen" 300 300
            sleep .25
            xdotool getmouselocation | grep -w "screen:$screen"
        done
        xdotool mouseup 1
        sleep .8
        dist/native/session --check
    fi
    dist/native/session --stop
    if dist/native/session --check; then exit 1; fi
    result=0
    dist/native/session --probe || result=$?
    test "$result" = 3
fi
INNER
    done
    cmp "$tmp/$server-stock/events" "$tmp/$server-native/events"
    echo "PASS: $server stock and patched widget events match"
done
