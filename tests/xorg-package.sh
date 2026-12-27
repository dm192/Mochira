#!/bin/bash
# Destructive package lifecycle test, only inside the disposable CI container.
set -euo pipefail
[[ $EUID == 0 && -f /.dockerenv && ! -d /run/systemd/system && $PWD == /work ]]
dir=/usr/lib/mochira-xorg
sddm=/etc/sddm.conf.d/80-mochira.conf
gdm=/etc/systemd/system/gdm.service.d/80-mochira.conf
[[ ! -e $dir && ! -e $sddm && ! -e $gdm && ! -e /var/lib/mochira-xorg/manager ]]
cmp tests/xorg-dummy.conf /etc/X11/mochira-dummy.conf
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
sha256sum /usr/bin/Xorg /usr/lib/xorg/Xorg > "$tmp/stock"
dpkg -i dist/releases/*-Xorg-*.deb
cmp "$dir/Xorg" dist/native/Xorg
[[ ! -u $dir/Xorg ]]
"$dir/manage" sddm
cmp "$dir/sddm.conf" "$sddm"
echo '# local change' >> "$sddm"
if "$dir/manage" disable; then exit 1; fi
grep -q 'local change' "$sddm"
cp "$dir/sddm.conf" "$sddm"
"$dir/manage" disable
[[ ! -e $sddm ]]
cp "$dir/sddm.conf" "$sddm"
if "$dir/manage" sddm; then exit 1; fi
"$dir/manage" disable
cmp "$dir/sddm.conf" "$sddm"
unlink "$sddm"
if [[ -x /usr/libexec/gdm-x-session ]]; then
    "$dir/manage" gdm
    cmp "$dir/gdm.conf" "$gdm"
    "$dir/manage" disable
    [[ ! -e $gdm ]]
else
    if "$dir/manage" gdm; then exit 1; fi
fi
"$dir/manage" sddm
ln -s "$dir/launch" "$tmp/Xvfb"
chown builder "$tmp"
probe() {
    runuser -u builder -- env -i HOME="$tmp" PATH="$tmp:/usr/bin:/bin" XDG_SESSION_TYPE=x11 \
        timeout 30 xvfb-run -a -e "$tmp/server.log" \
        -s "-config mochira-dummy.conf -logfile $tmp/test.log -noreset -novtswitch -sharevts -nolisten tcp" \
        bash -eu -c '
            xlsatoms > "$HOME/atoms"
            if [[ $1 == native ]]; then
                grep -w _MOCHIRA_XORG_V1 "$HOME/atoms"
            else
                ! grep -w _MOCHIRA_XORG_V1 "$HOME/atoms" || exit 1
            fi' probe "$1"
}
probe native
for file in version Xorg.sha256; do
    mv "$dir/$file" "$dir/$file.saved"
    echo mismatch > "$dir/$file"
    probe stock
    mv "$dir/$file.saved" "$dir/$file"
done
dpkg --remove mochira-xorg
[[ ! -e $sddm && ! -e $dir && ! -e /var/lib/mochira-xorg/manager ]]
sha256sum -c "$tmp/stock"
echo 'PASS: Xorg activation, conflict handling, fallback and removal'
