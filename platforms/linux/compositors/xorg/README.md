# Experimental native X11 feedback

The manual **Linux compositor checks** workflow builds two Ubuntu amd64 Xorg targets. They stay out of releases pending physical GPU, multi-monitor and real login tests. GNOME requires an existing Xorg session and a compatible GDM launcher. Plasma requires an existing X11 session and SDDM. No session is added. Use the Mutter or KWin backend for XWayland.

Run `python3 scripts/build.py linux --list-targets` to see exact versions. For local testing, run the workflow's Docker command with the matching Ubuntu image, target and snapshot. The container installs a dummy Xorg configuration exclusively for isolated tests. Never run the container provisioning script on the host.

The patch samples the logical left and right button state after Xorg processes events. Per-pointer timers tint and scale ARGB sprites around the hotspot without changing input delivery or client cursor data. Either button keeps the sprite pressed. The final release restores it. Frames larger than 256 pixels per side, monochrome shapes, forced hardware cursors and client-drawn pointers may lack feedback. Software rendering during animation can cost additional CPU.

## Activation on a test machine

Keep the matching .deb beside the extracted Tools and retain access to a text console. Run either `bash install.sh sddm` or `bash install.sh gdm` as the desktop user. Review the apt transaction before proceeding. The administrator step installs a private server and configures a system-wide login manager override. SDDM uses ServerPath. GDM uses a systemd bind mount within its service namespace. Neither replaces the distribution's Xorg files. Legacy Xorg.wrap installations are unsupported. The launcher checks the package version and binary digest at startup and falls back to Ubuntu's server if they differ.

Reboot and select X11. Only the installing account receives an autostart entry. Its unmapped selection owner enables feedback for that X server. This is a session preference, not a security boundary between X clients. Run `bash verify.sh` to check the server marker and selection. After an Xorg update reboot and recheck. Never downgrade.

Run `bash rollback.sh` as the same user in the Tools directory, then reboot. If login fails, use a TTY (Ctrl+Alt+F3). Rollback refuses to delete edited overrides. Inspect and preserve local edits before removing the Mochira configuration. An administrator can disable the override independently with `sudo /usr/lib/mochira-xorg/manage disable`.

The patched source archive includes upstream license headers and Debian packaging. The binary package carries Ubuntu's X server copyright file. Preserve these notices with redistributions.
