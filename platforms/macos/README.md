# Mochira for macOS 13+

[English](../../docs/en/README.md#macos-13) · [简体中文](../../docs/zh-CN/README.md#macos-13) · [繁體中文](../../docs/zh-TW/README.md#macos-13) · [日本語](../../docs/ja/README.md#macos-13) · [한국어](../../docs/ko/README.md#macos-13)

This experimental menu bar app uses private CoreGraphics APIs for the optional cursor theme. Available roles depend on the macOS version. WindowServer may cache the theme image and delay or hide scaling. Click feedback uses a separate passive panel.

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

## Click animation modes

Automatic and Highlight only draw a passive highlight. With the theme enabled, choose Inverse scaling or Theme image for press animation. The helper compares static artwork and hotspots at each available resolution. A mismatch during a drag restores the previously pressed roles and leaves the highlight active. A successful registration cannot prove that WindowServer redrew the pointer.

Inverse scaling is opt-in on Apple silicon build 26B123 with the original system multiplier at 1.0. It registers static artwork at 90% about the hotspot and temporarily sets the system multiplier to the animation percentage divided by 90. The helper checks for pointer changes even while idle. Other cursors may briefly appear enlarged until the next check. Automatic mode does not select this path. Test in an isolated login before relying on visible scaling.

At normal speed the first left or right press starts an 800 ms ease toward 90%. The last release starts a 500 ms elastic return. The timer samples both buttons at 60 Hz. Feedback stops on sleep or session deactivation. A previous explicit opt-out of shrinking migrates to Highlight only.

## Isolated hardware checks

Use a disposable login on each target Mac, starting with macOS 15 and 26. Record the OS build, process architecture, display scale and initial pointer size. Keep SIP enabled. Do not run global checks on an active desktop.

From the repository root, build the widget counter separately from the app.

    xcrun swiftc -parse-as-library -framework AppKit platforms/macos/Tools/ClickProbe.swift -o /tmp/MochiraClicks
    /tmp/MochiraClicks --isolated

Compare fresh runs with feedback off, Highlight only, Theme image and each candidate scaling path. Click the button 20 times, including rapid pairs. Expect 20 left downs and 20 button actions. Drag from the button and release outside it five times. Expect five more left downs and zero additional actions. Compare right clicks and overlapping button holds against the disabled baseline. Check actual control activation in another app and in settings too. Neither tool synthesizes input.

### Native scale probe

The private declarations in [Mousecape](https://github.com/alexzielenski/Mousecape/blob/master/Mousecape/mousecloak/CGSInternal/CGSAccessibility.h) and [CGSInternal](https://github.com/NUIKit/CGSInternal/blob/master/CGSCursor.h) disagree about scalar width. Confirm the getter and setter signatures independently for the exact build and architecture before running this tool. Never try both widths to discover which works. Leave native scaling disabled if the ABI is unknown.

Quit Mochira first. In the isolated session, set the shell variable CONFIRMED_ABI to the verified float32 or float64 value. Run the following from the repository root.

    xcrun swiftc -framework AppKit platforms/macos/Sources/Mochira/{Restoration,Animation,NativeScale}.swift platforms/macos/Tools/ScaleProbe.swift -o /tmp/MochiraScale
    /tmp/MochiraScale --isolated --confirmed-abi "$CONFIRMED_ABI"

Let the sequence finish. Check the actual visible pointer at 100%, 95%, 90% and 100% of its original size using external video. Verify a stationary hotspot, no flicker and unchanged accessibility preferences at both default and enlarged sizes. A clamped value, invisible change or failed readback disqualifies the build. Keep the lock and scale-recovery.plist intact after any interruption. The next compatible helper or probe retries restoration when the live value matches a recorded write. An unrelated user change cancels scaling.

Test the app separately before enabling support on another build. Repeat the widget checks, switch between Retina and standard displays during a drag, move over text and custom cursors, switch users, sleep, wake and quit the parent mid-hold. Check that the original size returns and a later user change survives.
