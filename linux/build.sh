#!/bin/bash
# Run as the regular user on Ubuntu 26.04 amd64 with Mutter build dependencies.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
base=https://archive.ubuntu.com/ubuntu/pool/main/m/mutter
for file in mutter_50.1.orig.tar.xz mutter_50.1-0ubuntu2.6.{debian.tar.xz,dsc}; do
    curl -fsSL --retry 2 "$base/$file" -o "$file"
done
sha256sum -c <<'SUM'
f8fb3759c5f1739b5df6e90013f7873dc22639060868cb3a6517e78870cb574c  mutter_50.1-0ubuntu2.6.dsc
9344502ce473f788795f26b45f8b8ff53c0a36b867470d705a11a3ee0911021e  mutter_50.1.orig.tar.xz
12e9a0e691777d84ed13d6c228afb293bf70eef3c658add12f2c4e18a5493d4b  mutter_50.1-0ubuntu2.6.debian.tar.xz
SUM
dpkg-source --no-check -x mutter_50.1-0ubuntu2.6.dsc src
patch -d src -p1 --fuzz=0 < "$root/linux/mutter.patch"
meson setup b src --prefix=/usr -Dbash_completion=false -Dtests=disabled \
    -Dintrospection=false -Ddocs=false -Dauto_features=enabled -Degl_device=true \
    -Dremote_desktop=true -Dwayland_eglstream=true -Ddevkit=disabled -Dbuildtype=release
ninja -C b -j"${JOBS:-6}" src/libmutter-18.so.0.0.0
lib=$root/dist/native/libmutter-18.so.0
install -D -m755 b/src/libmutter-18.so.0.0.0 "$lib"
patchelf --force-rpath --set-rpath /usr/lib/x86_64-linux-gnu/mutter-18 "$lib"
strip --strip-unneeded "$lib"
cd "$root"
bash linux/package.sh
