#!/bin/sh
# Keep the distribution wrapper (including its restart and Xwayland handling).
state=$(dirname "$0")
dir=/usr/lib/mochira-kwin
if [ -r "$state/target.env" ] && [ -f "$state/enabled" ]; then
    . "$state/target.env"
    if [ ! -x "$dir/kwin_wayland" ]; then exec /usr/bin/kwin_wayland_wrapper --xwayland; fi
    if [ -r "$dir/libkwin.so.$ABI" ] &&
       [ "$(dpkg-query -W -f='${Version}' kwin-wayland 2>/dev/null)" = "$KWIN" ] &&
       [ "$(dpkg-query -W -f='${Version}' "$LIB_PACKAGE" 2>/dev/null)" = "$KWIN" ]; then
        export PATH="$dir:$PATH"
        export LD_LIBRARY_PATH="$dir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
        export MOCHIRA_KWIN=1 KWIN_FORCE_SW_CURSOR=1
    fi
fi
exec /usr/bin/kwin_wayland_wrapper --xwayland
