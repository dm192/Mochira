# Working on this repository

- Theme assets and compositor animation are independent. Keep the currently installed theme and desktop settings untouched unless separately requested.
- Review docs/zh-CN/history.md before changing cursor rendering. The legacy extension is retired.
- Do not hide the native pointer, inhibit cursor visibility, grab input, or write user input. Effects must be a non-reactive visual layer only.
- Regressions must count clicks delivered to application widgets, not just animation callbacks. Run them in an isolated GNOME Wayland session with synthetic inputs. Avoid testing on the active desktop or force-logging out the user.
- Do not package generated outputs or user-specific GNOME settings in commits. Preserve upstream artwork attribution and its CC BY-NC 4.0 terms.
- Keep Linux backends in platforms/linux/compositors. Store patches, targets and build recipes only. Never vendor a complete compositor in Git.
- Keep all five documentation and Windows locale files in sync. Run python3 scripts/check.py.
- The original art, upstream sprite, software, docs and Mutter patch have separate terms. See LICENSE.

## Mandatory pre-push testing

- Before **every push** (including branches, pull requests and release tags), test the exact revision to be pushed. Always run `python3 scripts/check.py` and `git diff --check`; run the relevant component tests, builds and regressions for all affected platforms. Repeat the applicable checks after changing the code. Documentation-only changes require the repository checks, not unrelated platform runtime tests.
- For macOS code, run `swift test --package-path platforms/macos` on a compatible macOS test environment and perform the relevant isolated runtime verification described in the macOS guide. Cross-compilation alone is not a runtime test. Apply the same principle to Windows/Linux cursor behavior, desktop Flutter tests, and community server/browser tests using their documented commands.
- Do not push if a required test fails, was skipped, or cannot run. Report the actual commands, outcomes and any blocker; only an explicit maintainer exception may permit an unverified push, and the unverified scope must be recorded. Never use `[skip ci]`, bypass a hook, or claim a passed test to evade this rule.
- Release automation is a build and distribution pipeline, not a substitute for pre-push testing. Keep compilation, packaging, artifact integrity, signature and release metadata checks; avoid adding runtime/unit test jobs to release workflows. Keep standalone test workflows separate. Do not treat a successful cross-platform package build as proof of native runtime compatibility.
