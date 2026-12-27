# Mochira for macOS 13+

[English](../../docs/en/README.md#macos-13) · [简体中文](../../docs/zh-CN/README.md#macos-13) · [繁體中文](../../docs/zh-TW/README.md#macos-13) · [日本語](../../docs/ja/README.md#macos-13) · [한국어](../../docs/ko/README.md#macos-13)

This experimental menu bar app uses private CoreGraphics APIs for the optional cursor theme. Available roles depend on the macOS version. Native press scaling may be delayed by cursor caching. Click feedback uses a separate passive panel.

From the repository root, with Xcode and a Python virtual environment active, quit any running development build and run

    python3 -m pip install Pillow resvg-py
    python3 platforms/macos/build.py --dmg
    swift test --package-path platforms/macos
    open dist/Mochira.app

The default version is 0.0.1. The universal DMG in `dist/releases/` contains an ad hoc signed app for Apple silicon and Intel. Omit `--dmg` for a host-only build.
