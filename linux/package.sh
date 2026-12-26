#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
lib=dist/native/libmutter-18.so.0
test "$(dpkg-query -W -f='${Version}' libmutter-18-0)" = 50.1-0ubuntu2.6
test "$(dpkg --print-architecture)" = amd64
ldd -r "$lib" >dist/link-check.txt
if grep -E 'not found|undefined symbol' dist/link-check.txt; then exit 1; fi
test -f theme/cursors/default || python3 theme/source/build.py
bash tests/wayland.sh dist/native
BASELINE=1 bash tests/wayland.sh
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
install -Dm644 "$lib" "$tmp/usr/lib/osu-outline/libmutter-18.so.0"
install -Dm644 /usr/share/doc/libmutter-18-0/copyright "$tmp/usr/share/doc/osu-outline-mutter/copyright"
mkdir "$tmp/DEBIAN"
cat > "$tmp/DEBIAN/control" <<'CONTROL'
Package: osu-outline-mutter
Version: 50.1-0ubuntu2.6+osu1
Architecture: amd64
Depends: libmutter-18-0
Maintainer: Osu Outline local build <local@localhost>
Description: Optional native cursor feedback for Ubuntu Mutter 50.1
 Private library for the opt-in Ubuntu Wayland session. Does not replace system libraries.
CONTROL
dpkg-deb --root-owner-group --build "$tmp" dist/osu-outline-mutter.deb
(cd dist && sha256sum osu-outline-mutter.deb native/libmutter-18.so.0 > tested.sha256)
