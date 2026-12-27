#!/bin/bash
# Only for a disposable Ubuntu build container. The checkout is read-only.
set -euo pipefail
export DEBIAN_FRONTEND=noninteractive
cd /work
cp -a /checkout/. .
# Bootstrap only trust roots. Python and its runtime libraries must come from the snapshot.
apt-get update --error-on=any
apt-get install -y --no-install-recommends ca-certificates
VERSION_CODENAME=$(. /etc/os-release && printf "%s" "$VERSION_CODENAME")
cat > /etc/apt/sources.list.d/ubuntu.sources <<SOURCES
Types: deb deb-src
URIs: https://snapshot.ubuntu.com/ubuntu/$SNAPSHOT/
Suites: $VERSION_CODENAME $VERSION_CODENAME-updates $VERSION_CODENAME-security
Components: main universe restricted multiverse
Signed-By: /usr/share/keyrings/ubuntu-archive-keyring.gpg
Check-Valid-Until: no
SOURCES
# The floating base image may already have newer runtime libraries.
cat > /etc/apt/preferences.d/snapshot <<'PINS'
Package: *
Pin: origin "snapshot.ubuntu.com"
Pin-Priority: 1001
PINS
apt-get update --error-on=any
apt-get install -y --allow-downgrades --no-install-recommends python3
read -r snapshot abi mutter shell < <(python3 - "$TARGET" <<'PY'
import json, pathlib, sys
t = json.loads(next(pathlib.Path('platforms/linux/compositors').glob('*/targets/'+sys.argv[1]+'.json')).read_text())
print(t['snapshot'],t['abi'],t['requires'][f"libmutter-{t['abi']}-0"],t['requires']['gnome-shell'])
PY
)
test "$snapshot" = "$SNAPSHOT"
apt-get build-dep -y --allow-downgrades --no-install-recommends "mutter=$mutter"
apt-get install -y --allow-downgrades --no-install-recommends build-essential meson ninja-build curl dpkg-dev patch patchelf \
    "libmutter-$abi-0=$mutter" "gnome-shell=$shell" dbus-daemon python3-dbus python3-gi-cairo \
    gir1.2-gtk-4.0 gir1.2-rsvg-2.0 python3-pil fonts-dejavu-core libxcursor1 libgl1-mesa-dri \
    adwaita-icon-theme gsettings-desktop-schemas xkb-data gnome-session-bin evolution-data-server python3-dbusmock \
    nautilus gnome-calculator
# A minimal image otherwise has no installed Dash favorites to measure.
test -f /usr/share/applications/org.gnome.Nautilus.desktop
# Headless Shell uses the system bus in addition to the private test session bus.
# This daemon lives entirely inside the disposable container.
install -d /run/dbus
dbus-uuidgen --ensure
dbus-daemon --system --fork --nopidfile
useradd -m builder
# There is no systemd PID 1 in Docker. Give Shell a login session without
# mounting host sockets. Mutter, Wayland, GTK and the click tests stay real.
python3 -m dbusmock --system -t logind -l /tmp/logind.log &
gdbus wait --system --timeout 10 org.freedesktop.login1
gdbus call --system -d org.freedesktop.login1 -o /org/freedesktop/login1 \
    -m org.freedesktop.DBus.Mock.AddSession c1 seat0 "$(id -u builder)" builder true
chown -R builder /work
runuser -u builder -- python3 scripts/build.py linux --target "$TARGET" --version "$VERSION"
runuser -u builder -- python3 scripts/check_packages.py "$VERSION" "$TARGET"
cp dist/releases/* /output/
