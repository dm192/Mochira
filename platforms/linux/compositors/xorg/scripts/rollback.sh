#!/bin/bash
set -euo pipefail
[[ $EUID != 0 ]] || exit 1
dir=/usr/lib/mochira-xorg
entry=${XDG_CONFIG_HOME:-$HOME/.config}/autostart/mochira-xorg.desktop
if [[ -f $entry ]]; then
    cmp "$dir/mochira-xorg.desktop" "$entry"
    unlink "$entry"
fi
if [[ ${XDG_SESSION_TYPE:-} == x11 ]]; then "$dir/session" --stop || true; fi
sudo "$dir/manage" disable
sudo dpkg --remove mochira-xorg
echo 'Stock Xorg will be used on the next boot.'
