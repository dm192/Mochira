# [Mochira](../../README.md)

**Unofficial community work. No affiliation with, authorization, sponsorship or endorsement by osu!, ppy Pty Ltd or their teams.**

## Downloads

Compare the file digest with SHA256SUMS on the same Release. The 49 states include 48-frame wait and progress animations. A theme alone does not react to clicks.

[GitHub Releases](https://github.com/dm192/Mochira/releases) · `sha256sum <file>` · `Get-FileHash <file>`

## [Mochira desktop preview](../../apps/mochira/README.md)

Preview, install and apply the bundled theme. Restore your previous theme before removal. Start the service separately for click feedback. Closing the window leaves it running. On macOS start the service before theme installation. Stopping it restores the pointer. Linux needs a matching patched compositor for live feedback controls. Installation and rollback still use the scripts below.

Get the desktop preview at `/download` on the community site. Pick a published version and select **Install in Mochira**. Verify the store origin on first use. The app downloads a temporary copy anonymously for preview. Confirm the import and apply separately from the library. Revoke trust in Settings. Register portable Windows and Linux copies in Settings and unregister before moving. If your browser blocks the app, download and import the `.mochira` file manually. Legacy tools do not handle these links.

Flutter 3.32.8 · `python3 scripts/build.py desktop` · `dist/preview`

## macOS 13+

> **Experimental macOS app.** The system theme is optional. Leave it off to use only the click highlight.

macOS 13 is the deployment target. The original port was tested on Apple silicon with macOS 27.2. Older systems and Intel hardware remain unverified. The universal DMG contains an ad hoc signed app without Apple notarization.

Only one copy per user can apply a theme. Close the other copy before retrying. The helper attempts restoration if the menu app crashes. Avoid force-quitting the helper. Theme image scaling may be delayed or invisible because of system caching.

Under **Click animation**, Automatic and Native scaling currently use Highlight only. No system build has passed the scaling checks yet. To try shrinking, enable Mochira cursors and choose Theme image. Matching static cursors shrink toward 90% while either button is held, stay small during a drag and rebound after the last release. Check Current mode for fallback reasons.

Use Xcode 15+ and Python 3.10+ in a virtual environment. In the menu bar, toggle Mochira cursors and click feedback independently. The experimental theme uses private macOS APIs and only changes registered roles it can restore. Custom cursors and the 30-frame beach ball retain their own appearance. Busy animations use 24 frames per 792 ms. Disable the theme or quit normally to restore the previous cursors. After a forced quit, sign out and back in if necessary.

If restoration keeps failing, the helper saves pending backups in `recovery-v1.plist`. Keep this file. Enabling the theme again retries recovery before applying new cursors. If recovery cannot be verified, the theme stays off.

```sh
python3 -m pip install Pillow resvg-py
python3 platforms/macos/build.py --dmg
open dist/Mochira.app
```

`swift test --package-path platforms/macos`

Use Services in the desktop app to start or stop animation and configure login startup. Windows and Linux services run silently after the app window closes. Stopping the Linux service pauses feedback until restart and preserves the previous preference. Experimental Motion v2 adds layers. Windows draws ripples, particles, trails and sprites. Linux patches apply scale and tint only. Preview the remaining layers in Studio.

## Windows x64 · Legacy tray releases

Run Setup for your account. Applying the scheme and starting at sign-in are optional. For portable use, extract the ZIP to a permanent folder, assign cursor files in Mouse → Pointers and run Mochira.exe. Right-click the tray icon for version, language, startup, About and Exit. The app adds visual feedback without replacing the system pointer. If the tray icon is missing, check hidden icons. Before moving or deleting a portable copy, turn off startup, exit and select another scheme. Exit before uninstalling Setup through Settings. An unchanged active scheme is restored from backup.

## Linux · Xcursor

Extract the Xcursor archive under `~/.local/share/icons/` and choose Mochira in desktop settings. To remove it, select another theme first. Restart applications that cache cursors. The retired GNOME extension is unnecessary.

On Ubuntu 24.04, select Mochira in GNOME Tweaks under Appearance → Cursor. On Kubuntu 24.04 (Plasma 5.27) and 26.04 (Plasma 6), open System Settings, search for Cursors, select Mochira and apply.

### X11 · Xorg (Experimental)

> **Before installing** make sure you can reach a text console (Ctrl+Alt+F3). The installer changes the login manager for all users. Physical GPU cursors and real logins still need testing. If graphical login fails, run `bash rollback.sh` from the Tools directory and reboot.

The Xorg patch shrinks the cursor on left or right press, holds during a drag and restores it after the last release. Use only on a test machine with an existing X11 session. XWayland uses Mutter or KWin.

| amd64 | xserver-xorg-core | |
| --- | --- | --- |
| Ubuntu / Kubuntu 24.04 | `2:21.1.12-1ubuntu1.9` | GDM / SDDM |
| Kubuntu 26.04 | `2:21.1.22-1ubuntu1.3` | SDDM |

Build the matching Xorg target locally. It is excluded from releases. Extract Tools beside the .deb. The installer changes the system login manager with sudo and enables feedback for your account. Choose one command for your manager.

- SDDM — `bash install.sh sddm`
- GDM — `bash install.sh gdm`

Reboot, select X11 and run `bash verify.sh`. To undo, run `bash rollback.sh` as the same user from this directory, even from a TTY, then reboot. Never downgrade Xorg.

### KDE Plasma Wayland · KWin

Use only the exact package versions below. The commands in the Mutter section also apply to matching KWin tools. Keep each target in a separate directory. KWin uses software cursor rendering and a private unprivileged executable. Client-drawn cursors and unmappable buffers may lack feedback. After a system upgrade, log in again. If verification fails, roll back from a TTY and check your session and package versions. Never downgrade.

| Wayland | amd64 | deb |
| --- | --- | --- |
| Kubuntu 24.04 | Plasma 5.27 | kwin-wayland · kwin-common `4:5.27.11-0ubuntu3` |
| Kubuntu 26.04 | Plasma 6 | kwin-wayland · libkwin6 `4:6.6.7-0ubuntu0.1` |

### GNOME Wayland · Mutter

Native press, hold, drag and release scaling requires the exact versions below. Extract Tools in a new folder and put its matching deb beside install.sh. Run as the desktop user. Only package management prompts for sudo. Sign out manually and back in before verification. Roll back from the same directory, even from a TTY, then sign in again. A version mismatch falls back to stock on the next login. Do not downgrade to force compatibility.

Ubuntu 24.04 amd64 · libmutter-14-0 `46.2-1ubuntu0.24.04.18` · gnome-shell `46.0-0ubuntu6~24.04.18`

Ubuntu 26.04 amd64 · libmutter-18-0 `50.1-0ubuntu2.6` · gnome-shell `50.1-0ubuntu1.5`

| Install | Verify | Rollback |
| --- | --- | --- |
| `bash install.sh` | `bash verify.sh` | `bash rollback.sh` |

## Build and contribute

Use Python 3, Pillow and Inkscape. Linux also needs DejaVu fonts. Windows needs x64 MinGW-w64 with windres and Inno Setup 7.1.1 on PATH or set ISCC to the compiler. Install the matching Ubuntu build dependencies using the CI recipe. Run the relevant command at the repository root. Output goes to dist/releases. Omit the version for a development build.

```sh
python3 scripts/check.py
python3 scripts/build.py theme --version 1.2.3
python3 scripts/build.py windows --version 1.2.3
python3 scripts/build.py linux --list-targets
python3 scripts/build.py linux --target auto --version 1.2.3
```

Add versioned targets, patches, tests and rollback under `platforms/linux/compositors/`. See `platforms/linux/common/README.md`. Test clicks delivered to real widgets in isolation. Keep all five languages synchronized. Publishing a stable Release named x.y.z with matching tag x.y.z or vx.y.z triggers CI.

## Rights and examples

Independent code permits internal business use and free modified binaries without source disclosure. Selling source, binaries or access to core functions needs written permission. Optional paid support is allowed. Artwork restrictions remain separate. The English license controls. Obtain legal review for specific transactions.

[LICENSE](../../LICENSE) · [NOTICE](../../NOTICE) · [CREDITS](../../CREDITS.md) · [Malsora License 1.0](../../licenses/Malsora-1.0/en.md) · [English](../../licenses/Malsora-1.0/en.md)

- Code — LicenseRef-Malsora-1.0
- Art — CC BY-NC-SA 4.0
- ppy/osu-resources — CC BY-NC 4.0
- Docs — CC BY-SA 4.0
- Mutter / KWin — GPL-2.0-or-later

### Copyright template

```
Copyright © <year, rights holder>
SPDX-License-Identifier: LicenseRef-Malsora-1.0
```

### Separate exception template

Identify parties and authority, versions, functions, channels, fees, term, affected clauses, conditions, signatures and date. A blank template grants nothing.

### Version history

1.0 is the initial release.

Malsa (dm192) & contributors · AI assistance — OpenAI ChatGPT (Codex)

## Community and Studio · experimental

Search the free store or import a local .mochira file without signing in. Library keeps multiple versions. Apply cursors and motion separately, select an earlier version to revert or reset each part. Applying affects desktop settings. Studio saves drafts locally and previews keyframes, easing, sprites, particles, trails and ripples. Windows animates the overlay, macOS scaling depends on system support and Linux requires an exact patch with Feedback2. Older backends retain classic feedback. GitHub login and distribution permission are required to submit. Each version needs independent human approval.

[Creator guide](../../motion/README.md) · [Self-host the store](../../community/README.md)
