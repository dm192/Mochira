#!/bin/bash
# Invoke as the desktop user; only dpkg needs elevated privileges.
set -euo pipefail
cd "$(dirname "$0")"
source ./target.env
[[ $EUID != 0 ]] || { echo 'Run without sudo. The script prompts when needed.'; exit 1; }
config=${XDG_CONFIG_HOME:-$HOME/.config}
state="$config/osu-outline"
unit=$UNIT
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
    if dpkg-query -W mochira-mutter >/dev/null 2>&1; then sudo dpkg --remove mochira-mutter; fi
    mv "$state" "$state.rollback-$(date +%s)"
    echo 'Stock library selected for next login.'
    exit
fi
[[ $# == 0 ]] || exit 2
[[ $(dpkg-query -W -f='${Version}' libmutter-${ABI}-0) == "$MUTTER" &&
   $(dpkg-query -W -f='${Version}' gnome-shell) == "$SHELL_VERSION" ]] ||
    { echo 'Unsupported Mutter or Shell version. Rebuild and retest.'; exit 1; }
systemctl --user is-active --quiet "$unit"
[[ ! -e "$drop" && ! -e "$state" && ! -e /usr/lib/mochira ]] ||
    { echo 'Existing configuration found. Inspect or roll back first.'; exit 1; }
sha256sum -c tested.sha256
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
dpkg-deb -x "$DEB" "$tmp"
cmp "$tmp/usr/lib/mochira/libmutter-$ABI.so.0" native/libmutter-$ABI.so.0
# Keep the exact Ubuntu recovery package without changing the installed stock library.
stock=libmutter-${ABI}-0_"$MUTTER"_amd64.deb
if [[ ! -f $stock ]]; then
    curl -fsSL --retry 2 "${SOURCE}/$stock" -o "$stock" ||
        curl -fsSL --retry 2 "https://snapshot.ubuntu.com/ubuntu/$SNAPSHOT/pool/main/m/mutter/$stock" -o "$stock"
fi
echo "$STOCK_HASH  $stock" | sha256sum -c -
extensions=$(gnome-extensions list --enabled)
sudo dpkg -i "$DEB"
mkdir -p "$state" "$(dirname "$drop")"
cp "$stock" "$state/"
cp target.env "$state/"
install -m755 session.sh "$state/session"
# Remember whether the old extension was enabled before disabling it.
# Rollback should never opt a user into the retired feedback path.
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
echo 'Installed. Log out and back in when ready. Run bash verify.sh after login.'
