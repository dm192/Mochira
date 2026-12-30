![Mochira](assets/branding/banner.svg)

[English](docs/en/README.md) · [简体中文](docs/zh-CN/README.md) · [繁體中文](docs/zh-TW/README.md) · [日本語](docs/ja/README.md) · [한국어](docs/ko/README.md)

**Independent community project. No affiliation with, authorization, sponsorship or endorsement by osu!, ppy Pty Ltd or their teams.** Names and marks belong to their owners.

Mochira brings an outlined pointer and 48 companion states to Linux and Windows. The waiting cursors animate at about 60 frames per second. Click feedback is optional and separate from the theme.

## [Community store](community/README.md) and [Motion Studio](motion/README.md)

The experimental 0.3 desktop build imports versioned .mochira cursor packs, animations and bundles. Mix components from your library or edit a timeline in Studio. The self-hosted store supports GitHub login, submissions and independent review. Layer support varies by platform. See the guides for runtime dependencies and platform limits.

## [Mochira desktop preview](apps/mochira/README.md)

The Flutter app previews, installs and restores the bundled theme. Manage silent Windows and Linux services in the app. Motion v2 adds layered Windows overlays and compiles scale and tint for matching Linux patches. macOS retains its existing user service. Build on the target system with Flutter 3.32.8 and `python3 scripts/build.py desktop`. The community `/download` page lists published `Mochira-Client-` packages. Use **Install in Mochira** on a published version to preview it before importing. Applying a work is a separate action.

## Experimental features

- **macOS menu bar app** · The original port was tested on Apple silicon with macOS 27.2. Automatic mode currently highlights clicks. Try experimental press, drag and release scaling by enabling the private-API theme and selecting Theme image. System caching can hide the effect. See the [build and recovery guide](docs/en/README.md#macos-13).
- **Native X11 feedback** · The [Xorg installer](platforms/linux/compositors/xorg/README.md) changes login manager settings for all users. Test on a machine with text console access. The standalone Xcursor theme needs no server changes. XWayland uses Mutter or KWin.

## Choose a [release download](https://github.com/dm192/Mochira/releases)

| Platform | Files | What to expect |
| --- | --- | --- |
| Windows x64 | Setup.exe or Portable.zip | Legacy releases only. Use the desktop client for silent feedback |
| Linux | Linux-Xcursor.tar.gz | 12 sizes from 16 to 96 px, usable independently |
| Ubuntu 24.04 / 26.04 amd64 GNOME Wayland | Matching .deb and Tools.tar.gz | Native cursor scaling on the exact tested Mutter and Shell versions only |
| Kubuntu 24.04 / 26.04 amd64 Plasma Wayland | Matching KWin .deb and Tools.tar.gz | Native press, hold and release on the listed KWin versions |
| Developers | Matching Source.tar.xz | Patched compositor source and build instructions |

Read the localized guide above before installing. Experimental targets are excluded from release builds.

## Rights and contributions

By Malsa (dm192) and contributors, with OpenAI ChatGPT (Codex) assistance. See [credits](CREDITS.md), [changes](CHANGELOG.md) and [contribution guidelines](CONTRIBUTING.md).

[License map](LICENSE) · [Upstream notices](NOTICE) · [Malsora License 1.0](licenses/Malsora-1.0/en.md)

Independent code is source-available under Malsora. Free sharing and internal business use are allowed. Selling the code or charging for core functionality requires separate permission. Original art uses CC BY-NC-SA 4.0, the adapted ppy menu sprite CC BY-NC 4.0, original documentation CC BY-SA 4.0 and Mutter / KWin patches GPL-2.0-or-later. Check each component before redistributing.
