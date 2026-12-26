#!/bin/bash
set -eu
pid=$(systemctl --user show -p MainPID --value org.gnome.Shell@ubuntu.service)
test "$pid" -gt 0
test -f "${XDG_CONFIG_HOME:-$HOME/.config}/osu-outline/native-click"
grep -m1 -F '/usr/lib/osu-outline/libmutter-18.so.0' "/proc/$pid/maps" ||
    { echo 'Native library is not active in the current session.'; exit 1; }
enabled=$(gnome-extensions list --enabled)
if grep -qx osu-click@local <<<"$enabled"; then echo 'Old overlay is still enabled'; exit 1; fi
echo 'Native library loaded, legacy overlay disabled.'
