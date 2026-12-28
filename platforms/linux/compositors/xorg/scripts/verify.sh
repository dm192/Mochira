#!/bin/bash
set -eu
source "$(dirname "$0")/target.env"
[[ ${XDG_SESSION_TYPE:-} == x11 && $(dpkg-query -W -f='${Version}' xserver-xorg-core) == "$XORG" ]]
result=0
/usr/lib/mochira-xorg/session --probe || result=$?
if [[ $result == 3 ]]; then
    echo 'Experimental Xorg control available. Feedback is currently off.'
    exit 0
fi
test "$result" = 0
echo 'Experimental Xorg feedback detected. Check press, drag and release visually.'
