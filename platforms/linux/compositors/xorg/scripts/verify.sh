#!/bin/bash
set -eu
source "$(dirname "$0")/target.env"
[[ ${XDG_SESSION_TYPE:-} == x11 && $(dpkg-query -W -f='${Version}' xserver-xorg-core) == "$XORG" ]]
/usr/lib/mochira-xorg/session --check
echo 'Mochira Xorg marker and current session owner detected.'
