# Mochira for macOS 13+

[English](../../docs/en/README.md#macos-13) · [简体中文](../../docs/zh-CN/README.md#macos-13) · [繁體中文](../../docs/zh-TW/README.md#macos-13) · [日本語](../../docs/ja/README.md#macos-13) · [한국어](../../docs/ko/README.md#macos-13)

This experimental menu bar app uses private CoreGraphics APIs for the optional cursor theme. Available roles depend on the macOS version. Native press scaling may be delayed by cursor caching. Click feedback uses a separate passive panel.

From the repository root, with Xcode and a Python virtual environment active, quit any running development build and run

    python3 -m pip install Pillow resvg-py
    python3 platforms/macos/build.py --dmg
    swift test --package-path platforms/macos
    open dist/Mochira.app

The default version is 0.0.1. The universal DMG in `dist/releases/` contains an ad hoc signed app for Apple silicon and Intel. Omit `--dmg` for a host-only build.

## Compatibility and distribution

macOS 13 is the deployment target. The contributor tested the original port on Apple silicon with macOS 27.2. Neither earlier systems nor Intel hardware have been confirmed. A universal binary includes both architectures but cannot establish runtime compatibility with private APIs. The development DMG uses an ad hoc signature and has no Apple notarization. For public distribution, use a Developer ID signature and notarize the app.

## Safe theme changes

Only one helper per user can change system cursors at a time. The helper holds an advisory lock in `~/Library/Application Support/io.github.dm192.Mochira/` until restoration finishes or the remaining backups are saved. The empty lock file remains after exit. Never remove it to force a second session. Close the other instance first.

During normal use the helper keeps original images in memory. Closing the menu app or losing its control pipe starts restoration. Even if a write reports an error, the helper reads back the result before retrying. If the live image later differs from that snapshot, the helper respects the newer theme.

After repeated failures the helper saves only unresolved roles to `recovery-v1.plist` beside the lock file. It includes all image resolutions, frame timing and hotspots. If saving fails, the helper retains the lock and retries with increasing delays. Force-quitting the helper before the file is saved can still lose the in-memory originals.

To retry, enable the theme again. The next helper checks the saved journal before taking a fresh snapshot. It stops activation if it cannot verify ownership, read the journal or complete recovery. A detected change by another theme manager also cancels that activation. Keep the journal intact. If the display remains incorrect, disable the theme and sign out and back in. The separate highlight works with the theme off.

The menu app waits up to ten seconds for startup and five seconds for shutdown without blocking event delivery. On timeout it reports the failure and leaves the helper free to finish restoring. A stalled helper may still hold the lock. The optional press scaling can lag or be invisible when WindowServer caches the active image. The passive highlight can run with the theme disabled.

## Verification on a test Mac

Run the Swift tests after building the app so the registry test can load the bundled catalog. The restoration tests use a fake registry and short-lived processes. The native registration test uses local test names. Use an isolated login for global checks.

1. Record baseline cursor images at each resolution and click counts from real controls. Repeat with feedback enabled in another app and in Mochira settings. Check rapid clicks, right clicks, two-button holds and drags.
2. Enable a theme in one copy, then try another size in a second copy. Confirm the second helper cannot overwrite the first. Quit the first app and compare the restored images with the baseline.
3. Check a size change, wake, normal exit and forced termination of the parent separately. Verify another theme manager's later changes survive exit. Check the highlight and the actual cursor size independently.
