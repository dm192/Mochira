#!/bin/bash
set -eu
. "$(dirname "$0")/target.env"
pid=$(systemctl --user show -p MainPID --value "$UNIT")
test "$pid" -gt 0
test -f "${XDG_CONFIG_HOME:-$HOME/.config}/osu-outline/native-click"
grep -m1 -F "/usr/lib/mochira/libmutter-$ABI.so.0" "/proc/$pid/maps" ||
    { echo 'Native library is not active in the current session.'; exit 1; }
enabled=$(gnome-extensions list --enabled)
if grep -qx osu-click@local <<<"$enabled"; then echo 'Old overlay is still enabled'; exit 1; fi
echo 'Native library loaded, legacy overlay disabled.'
