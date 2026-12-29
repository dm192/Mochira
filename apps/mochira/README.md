# Mochira desktop preview

Mochira manages the bundled cursor theme and native click feedback. The UI renders a local preview of all 49 roles. Closing the window leaves the selected service running. Opening the app does not enable login items or apply a theme. Exit a legacy tray or menu app before starting its replacement. Preview packages are independent of the current release workflow.

## Build on each host

Use Flutter stable 3.32.8, Python 3.10+, Pillow and the [platform prerequisites](../../docs/en/README.md). Run these commands from the repository root.

    python3 scripts/build.py desktop --version 0.2.0
    cd apps/mochira
    flutter analyze
    flutter test

The desktop build generates local assets and native runner icons before invoking Flutter. The separate app and service build targets compile the components independently. Run the combined package from dist/preview to exercise the native connections. Do not commit generated artwork or build products.

- **Linux amd64** requires Inkscape, libXcursor, Clang, CMake, Ninja, pkg-config, GTK 3, libsecret and JSONCPP development files and dpkg-deb. Run the portable Mochira/mochira executable from a fixed location or install the preview DEB. Runtime dependencies include Python 3 with PyGObject, GSettings on GNOME or kreadconfig5/6 and plasma-apply-cursortheme on Plasma. Run python3 tests/desktop.py after building to test a private session bus, disposable keyfile settings and a simulated backend. A real compositor is not involved in this test.
- **Windows x64** requires Visual Studio with Desktop development with C++ for Flutter, MinGW-w64, Inkscape and Inno Setup for the service and installer. Keep Mochira.exe, MochiraService.exe, MochiraCtl.exe, the data directory, libraries and cursor files together. The preview registers pointers from its installation directory. Restore the scheme and disable login startup before moving it. The original installer keeps its own backups. If a previous installation owns the Mochira scheme, use that installation to restore and remove it first.
- **macOS 13+** requires Xcode and resvg-py. Run the ad hoc signed, unnotarized application from a stable location. The service is nested in Contents/Helpers. Start it before installing the per-user catalog. Applying the theme uses experimental private APIs. Stop restores the previous cursors. The [native verification guide](../../platforms/macos/README.md) still applies. Native scaling has no verified builds. Login registration may need approval in System Settings.

## Control and recovery

The native controllers report protocol version 1. Windows uses a local named pipe restricted to the login SID and session. macOS uses a user-only Unix socket with peer checks. Requests contain v, id, op and optional args. Errors and operation results are correlated by id. The UI reads back effective state after changes and refreshes while open. Windows supports enabling the original feedback renderer. macOS also exposes its modes, speed, color and intensity.

On Linux, install the exact matching [compositor package and tools](../../docs/en/README.md) independently. Rebuild older patches to get the new control interface. Log in again after installation, or reboot for Xorg. Never downgrade system packages. The app never runs sudo or changes a display manager. Start the controller in the Services page or run the **mochirad** executable in the graphical login. Use the packaged CLI in that same session.

    mochiractl capabilities
    mochiractl status
    mochiractl disable
    mochiractl enable

The session bus name is io.github.dm192.Mochira, object /io/github/dm192/Mochira/Feedback, interface io.github.dm192.Mochira.Feedback1. GetStatus and GetCapabilities return a{sv}. SetEnabled(b) returns a success boolean or a D-Bus error. StatusChanged carries the confirmed state. Quit stops the controller. Stopping the controller leaves compositor feedback unchanged. Disable feedback explicitly before stopping if desired.

The controller distinguishes package compatibility, installation, runtime acknowledgement and enabled state. Mutter and KWin observe per-user disable markers separately from the existing login activation flags. Xorg uses a session selection owner. XWayland follows its Wayland host. The existing scripts remain responsible for rollback. Disabling feedback alone does not unload the patched library or switch KWin back to hardware cursors.

Before removing a preview, restore and uninstall its theme, turn off startup, stop the service and close the UI. Keep user changes and unresolved recovery records intact. Verify real widget click counts, drag cancellation and stationary hotspots in disposable sessions before treating any backend as tested.

## Community preview

The combined package includes [mochira-pack](../../motion/README.md) and needs a Python runtime. On Windows use python on PATH and on macOS use python3. Install the requirements from motion/requirements.txt in that interpreter. Linux uses /usr/bin/python3 with python3-jsonschema, python3-pil, python3-gi-cairo and gir1.2-rsvg-2.0. To select a [self-hosted store](../../community/README.md), set MOCHIRA_STORE to its HTTPS origin before building. The local default is http://localhost:8080.

On the same Linux session object, io.github.dm192.Mochira.Feedback2 provides GetProfile() → ay, SetProfile(ay) and ResetProfile(). Use `mochiractl profile`, `mochiractl set-profile < profile.bin` and `mochiractl reset-profile`. Set and reset check compatibility and the running backend. Wayland patches reload on directory changes and acknowledge the profile via a PID-specific file. The Xorg session owner stores the profile on its unmapped window. The server reads the property at press time. Old backends retain their built-in animation.
