#!/bin/sh
# The stock Shell must remain bootable after a distro upgrade or package removal.
dir=/usr/lib/mochira
. "$(dirname "$0")/target.env"
if [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/osu-outline/native-click" ] &&
   [ -r "$dir/libmutter-$ABI.so.0" ] &&
   [ "$(dpkg-query -W -f='${Version}' libmutter-$ABI-0 2>/dev/null)" = "$MUTTER" ] &&
   [ "$(dpkg-query -W -f='${Version}' gnome-shell 2>/dev/null)" = "$SHELL_VERSION" ]; then
    export LD_LIBRARY_PATH="$dir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
if [ "$UNIT" = org.gnome.Shell@wayland.service ]; then
    exec /usr/bin/gnome-shell
fi
exec /usr/bin/gnome-shell --mode=ubuntu
