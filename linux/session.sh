#!/bin/sh
# The stock Shell must remain bootable after a distro upgrade or package removal.
dir=/usr/lib/osu-outline
if [ -f "${XDG_CONFIG_HOME:-$HOME/.config}/osu-outline/native-click" ] &&
   [ -r "$dir/libmutter-18.so.0" ] &&
   [ "$(dpkg-query -W -f='${Version}' libmutter-18-0 2>/dev/null)" = 50.1-0ubuntu2.6 ] &&
   [ "$(dpkg-query -W -f='${Version}' gnome-shell 2>/dev/null)" = 50.1-0ubuntu1.5 ]; then
    export LD_LIBRARY_PATH="$dir${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi
exec /usr/bin/gnome-shell --mode=ubuntu
