# Working on this repository

- Theme assets and GNOME animation are independent. Keep the currently installed theme and desktop settings untouched unless separately requested.
- Review [docs/handoff.md](docs/handoff.md) before changing the extension.
- Do not hide the native pointer, inhibit cursor visibility, grab input, or write user input. Effects must be a non-reactive visual layer only.
- Regressions must count clicks delivered to application widgets, not just animation callbacks. Run them in an isolated GNOME Wayland session with synthetic inputs. Avoid testing on the active desktop or force-logging out the user.
- Do not package generated outputs or user-specific GNOME settings in commits. Preserve upstream artwork attribution and its CC BY-NC 4.0 terms.
