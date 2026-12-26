# Osu Outline Complete

osu!lazer 风格的 Linux 指针主题，以及单独的 GNOME 50 点击动画扩展。

- `theme/`：49 种状态、117 个兼容别名、12 档尺寸。原版菜单指针素材与归属见 [ATTRIBUTION](theme/ATTRIBUTION.txt)，图形源、热点和构建代码见 [主题 README](theme/README.md)。
- `extension/osu-click@local/`：GNOME 50 独立扩展。按住左键或右键时，粉色叠层向热点收缩，松开最后一个键后回弹。系统指针始终保留原有轮廓和焦点。
- [交接笔记](docs/handoff.md)：现场复现、证据、验收要求。

## 构建主题

准备 Python 3、Pillow、Inkscape（也可用 PyGObject、librsvg 和 Pycairo）、libXcursor 和 DejaVu Sans，然后运行：

```sh
python3 theme/source/build.py
```

生成物在 `theme/cursors/`，预览在仓库根目录。构建不安装主题，也不修改 GNOME 设置。仓库未包含个人配置、桌面日志或生成的指针二进制。

忙碌与等待动画每圈 48 帧，周期 792 ms。实际显示速度取决于应用和合成器。透明状态保持不可见。

## 隔离回归

构建后在具备 GNOME Shell 50、GTK4、Python GI、dbus-python 和 dbus-run-session 的环境中运行：

```sh
bash tests/wayland.sh
```

脚本创建临时 HOME、独立 D-Bus、keyfile 设置和无头 Wayland 显示器。只对临时扩展副本添加计数。测试比较 GTK 控件收到的事件，分别报告动画触发次数和长按时的纹理变化频率。该频率不代表实体显示器刷新率。请勿直接运行内部的 widgets.py。

## 原生点击缩放和 Windows 版本

- [Ubuntu 主会话原生缩放与回退](linux/README.md) 通过 Mutter 绘制原生指针，解决 GNOME 扩展叠层被遮挡的问题。和旧扩展择一使用。
- [Windows 完整主题与独立点击程序](windows/README.md) 复用同一份造型和热点，生成 CUR、ANI、INF 与可单独退出的 OsuPulse.exe。
