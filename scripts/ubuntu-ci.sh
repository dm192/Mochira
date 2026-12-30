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
read -r snapshot backend source abi library session < <(python3 - "$TARGET" <<'END'
import json, pathlib, sys
path = next(pathlib.Path('platforms/linux/compositors').glob('*/targets/'+sys.argv[1]+'.json'))
t = json.loads(path.read_text())
kind = path.parents[1].name
if kind == 'xorg':
    lib = session = 'xserver-xorg-core'
elif kind == 'kwin':
    lib = 'kwin-common' if t['abi'] == 5 else 'libkwin6'
    session = 'kwin-wayland'
else:
    lib = f"libmutter-{t['abi']}-0"
    session = 'gnome-shell'
print(t['snapshot'],kind,t['build_dep'],t.get('abi',0),t['requires'][lib],t['requires'][session])
END
)
test "$snapshot" = "$SNAPSHOT"
apt-get build-dep -y --allow-downgrades --no-install-recommends "$source=$library"
apt-get install -y --allow-downgrades --no-install-recommends build-essential ninja-build curl dpkg-dev patch patchelf \
    dbus-daemon python3-gi-cairo gir1.2-gtk-4.0 gir1.2-rsvg-2.0 python3-pil fonts-dejavu-core libxcursor1 libgl1-mesa-dri x11-utils xwayland
if [[ "$backend" == xorg ]]; then
    case "$VERSION_CODENAME" in
        noble) qt=python3-pyqt5 ;;
        resolute) qt=python3-pyqt6 ;;
        *) exit 2 ;;
    esac
    apt-get install -y --allow-downgrades --no-install-recommends "xserver-xorg-core=$library" \
        meson libunwind-dev libx11-dev xserver-xorg-video-dummy xvfb xauth xdotool openbox "$qt"
    if [[ "${MOCHIRA_BUILD_ONLY:-0}" != 1 ]]; then
        install -m644 tests/xorg-dummy.conf /etc/X11/mochira-dummy.conf
    fi
elif [[ "$backend" == kwin ]]; then
    case "$abi" in
        5) packages=("kwin-common=$library" python3-pyqt5 qtwayland5) ;;
        6) packages=("libkwin6=$library" python3-pyqt6 qt6-wayland) ;;
        *) exit 1 ;;
    esac
    apt-get install -y --allow-downgrades --no-install-recommends "kwin-wayland=$session" "${packages[@]}" \
        cmake xvfb xauth xdotool
else
    apt-get install -y --allow-downgrades --no-install-recommends meson "libmutter-$abi-0=$library" \
        "gnome-shell=$session" python3-dbus adwaita-icon-theme gsettings-desktop-schemas xkb-data \
        gnome-session-bin evolution-data-server python3-dbusmock nautilus gnome-calculator
    test -f /usr/share/applications/org.gnome.Nautilus.desktop
fi
useradd -m builder
if [[ "${MOCHIRA_BUILD_ONLY:-0}" != 1 ]]; then
    install -d /run/dbus
    dbus-uuidgen --ensure
    dbus-daemon --system --fork --nopidfile
    if [[ "$backend" == mutter ]]; then
        # Xwayland needs the root-owned shared socket directory normally created
        # by systemd-tmpfiles. Never bind the host's X11 socket into this test.
        install -d -o root -g root -m 1777 /tmp/.X11-unix
        # There is no systemd PID 1 in Docker. Give Shell a login session without
        # mounting host sockets. Mutter, Wayland, GTK and the click tests stay real.
        python3 -m dbusmock --system -t logind -l /tmp/logind.log &
        gdbus wait --system --timeout 10 org.freedesktop.login1
        gdbus call --system -d org.freedesktop.login1 -o /org/freedesktop/login1 \
            -m org.freedesktop.DBus.Mock.AddSession c1 seat0 "$(id -u builder)" builder true
    fi
fi
chown -R builder /work
runuser -u builder -- env MOCHIRA_BUILD_ONLY="${MOCHIRA_BUILD_ONLY:-0}" python3 scripts/build.py linux --target "$TARGET" --version "$VERSION"
runuser -u builder -- python3 scripts/check_packages.py "$VERSION" "$TARGET"
if [[ "$backend" == xorg && "${MOCHIRA_BUILD_ONLY:-0}" != 1 ]]; then bash tests/xorg-package.sh; fi
cp dist/releases/* /output/
