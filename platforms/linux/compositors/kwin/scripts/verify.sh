#!/bin/bash
set -eu
source "$(dirname "$0")/target.env"
systemctl --user is-active --quiet "$UNIT"
# The service's main PID is the wrapper. Inspect the compositor on this bus.
pid=$(busctl --user call org.freedesktop.DBus /org/freedesktop/DBus org.freedesktop.DBus GetConnectionUnixProcessID s org.kde.KWin)
[[ $pid =~ ^u\ ([0-9]+)$ ]]
grep -m1 -F "/usr/lib/mochira-kwin/libkwin.so.$ABI" "/proc/${BASH_REMATCH[1]}/maps"
echo 'Mochira KWin library active.'
