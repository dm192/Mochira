![Mochira](assets/branding/banner.svg)

[English](docs/en/README.md) · [简体中文](docs/zh-CN/README.md) · [繁體中文](docs/zh-TW/README.md) · [日本語](docs/ja/README.md) · [한국어](docs/ko/README.md)

**Independent community project. No affiliation with, authorization, sponsorship or endorsement by osu!, ppy Pty Ltd or their teams.** Names and marks belong to their owners.

Mochira brings an outlined pointer and 48 companion states to Linux and Windows. The waiting cursors animate at about 60 frames per second. Click feedback is optional and separate from the theme.

For the **experimental macOS port** (deployment target 13+, initially tested on Apple silicon with macOS 27.2), install Pillow and resvg-py, build the experimental menu bar app with `python3 platforms/macos/build.py` and open `dist/Mochira.app`. Toggle the session cursor theme and click feedback independently. See the [macOS guide](docs/en/README.md#macos-13) for requirements and limitations.

## Choose a [release download](https://github.com/dm192/Osu-Outline-Complete/releases)

| Platform | Files | What to expect |
| --- | --- | --- |
| Windows x64 | Setup.exe or Portable.zip | 17 scheme roles and an optional tray app for visual feedback |
| Linux | Linux-Xcursor.tar.gz | 12 sizes from 16 to 96 px, usable independently |
| Ubuntu 24.04 / 26.04 amd64 GNOME Wayland | Matching .deb and Tools.tar.gz | Native cursor scaling on the exact tested Mutter and Shell versions only |
| Kubuntu 24.04 / 26.04 amd64 Plasma Wayland | Matching KWin .deb and Tools.tar.gz | Native press, hold and release on the listed KWin versions |
| Developers | Matching Source.tar.xz | Patched compositor source and build instructions |

Read the localized guide above before installing. Native X11 feedback is [experimental](platforms/linux/compositors/xorg/README.md) and excluded from releases. XWayland applications use the Wayland backend.

## Rights and contributions

By Malsa (dm192) and contributors, with OpenAI ChatGPT (Codex) assistance. See [credits](CREDITS.md), [changes](CHANGELOG.md) and [contribution guidelines](CONTRIBUTING.md).

[License map](LICENSE) · [Upstream notices](NOTICE) · [Malsora License 1.0](licenses/Malsora-1.0/en.md)

Independent code is source-available under Malsora. Free sharing and internal business use are allowed. Selling the code or charging for core functionality requires separate permission. Original art uses CC BY-NC-SA 4.0, the adapted ppy menu sprite CC BY-NC 4.0, original documentation CC BY-SA 4.0 and Mutter / KWin patches GPL-2.0-or-later. Check each component before redistributing.
