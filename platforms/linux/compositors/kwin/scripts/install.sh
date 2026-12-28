#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"
source ./target.env
[[ $EUID != 0 ]] || { echo 'Run as your desktop user.'; exit 1; }
config=${XDG_CONFIG_HOME:-$HOME/.config}
state="$config/mochira-kwin"
drop="$config/systemd/user/$UNIT.d/80-mochira.conf"
if [[ ${1:-} == --rollback ]]; then
    [[ -f "$state/installed" ]] || { echo 'No saved installation'; exit 1; }
    # The saved copy identifies our override. Leave later user edits intact.
    if [[ -e "$drop" ]]; then
        cmp "$drop" "$state/override.conf"
        mv "$drop" "$state/disabled.conf"
    fi
    if [[ -f "$state/enabled" ]]; then mv "$state/enabled" "$state/disabled"; fi
    systemctl --user daemon-reload || true
    if dpkg-query -W mochira-kwin >/dev/null 2>&1; then sudo dpkg --remove mochira-kwin; fi
    mv "$state" "$state.rollback-$(date +%s)"
    echo 'Log out and back in to use stock KWin.'
    exit
fi
[[ $# == 0 && ${XDG_SESSION_TYPE:-} == wayland ]] || { echo 'Requires Plasma Wayland'; exit 1; }
systemctl --user is-active --quiet "$UNIT"
[[ $(dpkg-query -W -f='${Version}' kwin-wayland) == "$KWIN" &&
   $(dpkg-query -W -f='${Version}' "$LIB_PACKAGE") == "$KWIN" ]] ||
    { echo 'Unsupported KWin version. Do not downgrade.'; exit 1; }
[[ ! -e "$state" && ! -e "$drop" && ! -e /usr/lib/mochira-kwin ]] ||
    { echo 'Existing installation or override. Inspect or roll back first.'; exit 1; }
sha256sum -c tested.sha256
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dpkg-deb -x "$DEB" "$tmp"
cmp "$tmp/usr/lib/mochira-kwin/libkwin.so.$ABI" "native/libkwin.so.$ABI"
sudo dpkg -i "$DEB"
mkdir -p "$state" "$(dirname "$drop")"
cp target.env "$state/"
install -m755 session.sh "$state/session"
printf '%s\n' '[Service]' 'ExecStart=' 'ExecStart="%E/mochira-kwin/session"' > "$state/override.conf"
touch "$state/installed" "$state/enabled"
cp "$state/override.conf" "$drop"
systemctl --user daemon-reload
echo 'Log out and back in when ready. Run bash verify.sh after login.'
