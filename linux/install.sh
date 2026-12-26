#!/bin/bash
# Invoke as the desktop user; only dpkg needs elevated privileges.
set -euo pipefail
cd "$(dirname "$0")/.."
[[ $EUID != 0 ]] || { echo 'Run without sudo. The script prompts when needed.'; exit 1; }
config=${XDG_CONFIG_HOME:-$HOME/.config}
state="$config/osu-outline"
unit=org.gnome.Shell@ubuntu.service
drop="$config/systemd/user/$unit.d/80-osu-outline.conf"
if [[ ${1:-} == --rollback ]]; then
    [[ -f "$state/installed" ]] || { echo 'No saved installation'; exit 1; }
    # Remove the override first, even from a recovery TTY.
    if [[ -f "$drop" ]]; then mv "$drop" "$state/disabled.conf"; fi
    if [[ -f "$state/native-click" ]]; then mv "$state/native-click" "$state/disabled-flag"; fi
    systemctl --user daemon-reload || true
    if grep -qx enabled "$state/extension"; then
        gnome-extensions enable osu-click@local || echo 'Re-enable osu-click@local after login.'
    fi
    sudo dpkg --remove osu-outline-mutter
    mv "$state" "$state.rollback-$(date +%s)"
    echo 'Stock library selected for next login.'
    exit
fi
[[ $# == 0 ]] || exit 2
[[ $(dpkg-query -W -f='${Version}' libmutter-18-0) == 50.1-0ubuntu2.6 &&
   $(dpkg-query -W -f='${Version}' gnome-shell) == 50.1-0ubuntu1.5 ]] ||
    { echo 'Unsupported Mutter or Shell version. Rebuild and retest.'; exit 1; }
systemctl --user is-active --quiet "$unit"
[[ ! -e "$drop" && ! -e "$state" && ! -e /usr/lib/osu-outline ]] ||
    { echo 'Existing configuration found. Inspect or roll back first.'; exit 1; }
(cd dist && sha256sum -c tested.sha256)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dpkg-deb -x dist/osu-outline-mutter.deb "$tmp"
cmp "$tmp/usr/lib/osu-outline/libmutter-18.so.0" dist/native/libmutter-18.so.0
# Keep the exact Ubuntu recovery package without changing the installed stock library.
stock=libmutter-18-0_50.1-0ubuntu2.6_amd64.deb
if [[ ! -f dist/$stock ]]; then
    curl -fsSL --retry 2 "https://archive.ubuntu.com/ubuntu/pool/main/m/mutter/$stock" -o "dist/$stock"
fi
echo "3e5dbdb84fc160c357f43768532574fcad7bf603b78909f9a1eb93ce9502e125  dist/$stock" | sha256sum -c -
extensions=$(gnome-extensions list --enabled)
sudo dpkg -i dist/osu-outline-mutter.deb
mkdir -p "$state" "$(dirname "$drop")"
cp "dist/$stock" "$state/"
install -m755 linux/session.sh "$state/session"
echo disabled >"$state/extension"
if grep -qx 'osu-click@local' <<<"$extensions"; then echo enabled >"$state/extension"; fi
touch "$state/installed" "$state/native-click"
cat > "$drop" <<'UNIT'
[Service]
ExecStart=
ExecStart="%E/osu-outline/session"
UNIT
systemctl --user daemon-reload
if grep -qx enabled "$state/extension"; then gnome-extensions disable osu-click@local; fi
echo 'Installed. Log out and back in when ready. Run bash linux/verify.sh after login.'
