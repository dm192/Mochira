# Osu Outline Complete

osu!lazer 风格的 Linux 指针主题，以及单独的 GNOME 50 点击动画扩展。

- `theme/`：49 种状态、117 个兼容别名、12 档尺寸。原版菜单指针素材与归属见 [ATTRIBUTION](theme/ATTRIBUTION.txt)，图形源、热点和构建代码见 [主题 README](theme/README.md)。
- `extension/osu-click@local/`：当前磁盘上的修版，只叠加粉色动画，不隐藏系统指针、不更改输入焦点。**仍是待验证版本，不要直接在主桌面启用。**
- [交接笔记](docs/handoff.md)：现场复现、证据、验收要求。

## 构建主题

准备 Python 3、Pillow、Inkscape、libXcursor 和 DejaVu Sans，然后运行：

```sh
python3 theme/source/build.py
```

生成物在 `theme/cursors/`，预览在仓库根目录。构建不安装主题，也不修改 GNOME 设置。仓库未包含个人配置、桌面日志或生成的指针二进制。
