#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ./target.env
[[ $EUID != 0 && $# == 1 && ( $1 == sddm || $1 == gdm ) ]] ||
    { echo 'Run as the desktop user: bash install.sh sddm OR bash install.sh gdm'; exit 2; }
manager=$1
[[ $(systemctl show -p Id --value display-manager.service) == "$manager.service" ]] ||
    { echo 'This is not the configured display manager.'; exit 1; }
[[ $(dpkg-query -W -f='${db:Status-Status} ${Version}' xserver-xorg-core) == "installed $XORG" ]] ||
    { echo 'Unsupported Xorg. Do not downgrade.'; exit 1; }
dir=/usr/lib/mochira-xorg
entry=${XDG_CONFIG_HOME:-$HOME/.config}/autostart/mochira-xorg.desktop
[[ ! -e $entry && ! -L $entry && ! -e $dir ]] ||
    { echo 'Existing configuration. Inspect or roll back first.'; exit 1; }
sha256sum -c tested.sha256
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
dpkg-deb -x "$DEB" "$tmp"
cmp "$tmp$dir/Xorg" native/Xorg
cat >&2 <<NOTICE
Experimental Xorg feedback for test machines. This changes $manager for all users.
Only your account gets the feedback autostart entry. Real GPU and login tests are pending.
Keep these Tools available. If login fails, use Ctrl+Alt+F3, sign in as this user,
run bash rollback.sh from this directory and reboot.
NOTICE
sudo apt-get install "./$DEB"
if ! sudo "$dir/manage" "$manager"; then
    echo 'Activation failed. Inspect the configuration and run bash rollback.sh.'
    exit 1
fi
mkdir -p "$(dirname "$entry")"
install -m644 "$dir/mochira-xorg.desktop" "$entry"
echo 'Reboot when ready and select an X11 session. Then run bash verify.sh.'
