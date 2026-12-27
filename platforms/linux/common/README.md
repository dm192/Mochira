# Compositor backend contract

Keep the Xcursor theme independent. Under `platforms/linux/compositors/<backend>/` add a globally unique `targets/<id>.json` per tested distribution, release, architecture and exact package set. See the [Mutter target](../compositors/mutter/targets/ubuntu-26.04-amd64-50.1-0ubuntu2.6.json). Reserve backend-specific fields for the recipe. KWin, wlroots-based compositors and Hyprland need independent implementations and tests.

The dispatcher calls `scripts/build.py <target-path>` inside the backend by absolute script path from the repository root. Read MOCHIRA_VERSION. Verify pinned source archives, unpack in build/, apply patches listed in patches/<version>/<distribution>/<package-version>/series without fuzz and refuse unsupported configurations. Keep upstream trees out of Git. Emit uniquely named packages, notices, corresponding source, verification and rollback tools in dist/releases/. Add a matching runner recipe to CI before publishing a target. The current matcher and CI runner handle Ubuntu deb packages only.

Never intercept input or hide the native pointer. Compare application widget delivery with the stock compositor in a disposable session and verify the visual result separately. Do not overwrite a distribution library.

## Ubuntu builds

Run `python3 scripts/build.py linux --list-targets` to see all recipe IDs. In a matching isolated Ubuntu environment, pass an ID with `--target` to select a recipe explicitly. Auto selection uses installed package versions and the active GNOME or KDE desktop. Native X11 selects [Xorg](../compositors/xorg/README.md). XWayland uses the host Wayland compositor. Ambiguous builds require an explicit target.

Use the manual **Linux compositor checks** workflow to build and test every target without publishing. A target marked `"experimental": true` stays out of the release matrix until native rendering and input delivery are verified. The Ubuntu runner installs dependencies from the target snapshot. The shared build script validates the pinned source hashes before applying patches. Mutter and Xorg use Meson and KWin uses CMake.

KWin tests run stock and patched libraries in separate nested Wayland sessions on private Xvfb displays. The system KWin executable has file capabilities that prevent ordinary dynamic loader overrides. Package a private copy without those privileges and keep the system wrapper. Only a matching user service selects the private library. Software cursor composition is enabled for that session. CPU-readable cursor frames are tinted and resampled about the hotspot. Unsupported client buffers retain stock rendering.
