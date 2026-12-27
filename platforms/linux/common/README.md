# Compositor backend contract

Keep the Xcursor theme independent. Under `platforms/linux/compositors/<backend>/` add a globally unique `targets/<id>.json` per tested distribution, release, architecture and exact package set. See the [Mutter target](../compositors/mutter/targets/ubuntu-26.04-amd64-50.1-0ubuntu2.6.json). Reserve backend-specific fields for the recipe. KWin, wlroots-based compositors and Hyprland need independent implementations and tests.

The dispatcher calls `scripts/build.py <target-path>` inside the backend by absolute script path from the repository root. Read MOCHIRA_VERSION. Verify pinned source archives, unpack in build/, apply patches listed in patches/<version>/<distribution>/<package-version>/series without fuzz and refuse unsupported configurations. Keep upstream trees out of Git. Emit uniquely named packages, notices, corresponding source, verification and rollback tools in dist/releases/. Add a matching runner recipe to CI before publishing a target. The current matcher and CI runner handle Ubuntu deb packages only.

Never intercept input or hide the native pointer. Compare application widget delivery with the stock compositor in a disposable session and verify the visual result separately. Do not overwrite a distribution library.
