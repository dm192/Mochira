# Osu Outline for Windows

## 使用

1. 解压完整目录。在 Install.inf 上右键选择“安装”（Windows 11 可能需要先选“显示更多选项”）。安装会把资源复制到 Windows 的 Cursors/OsuOutline 目录，并为执行安装的用户添加 Osu Outline 方案。保留整个目录及署名文件。
2. 运行 `main.cpl`，在“指针”页选择 Osu Outline 并应用。17 个系统槽位使用映射，位置和人员选择分别复用箭头和手形。其余样式可手动浏览选择。更换前可另存原方案。
3. 运行 OsuPulse.exe。已装旧版时，先右键单击旧版托盘图标退出，再启动新版。原有主题无需重装。按住左右键中的任意一个，粉色会沿实际指针形状显示，松开最后一个键后回弹。右键单击托盘图标退出。程序不设置开机启动。
4. 恢复时退出程序，切回原指针方案。可在同一页删除 Osu Outline 方案后移除对应的资源目录。

目标平台为 Windows 10 1703 及更新的 x64 系统。Linux 上完成了交叉编译和文件结构校验，尚未实测 Windows Shell 的 INF 安装、DPI 选择、动画节奏和点击穿透。请在 Windows 上验证浅色及深色窗口、双击、拖动、右键菜单和多显示器缩放。

## 动画与限制

参考 [osu!lazer 菜单指针](https://github.com/ppy/osu/blob/master/osu.Game/Graphics/Cursor/MenuCursorContainer.cs#L175-L208) 和 [Pink 配色](https://github.com/ppy/osu/blob/master/osu.Game/Graphics/OsuColour.cs)。按下时从原尺寸开始，800 ms 内以 OutQuint 将内部着色缩至 90%，逐渐显色。最后一键释放后从实际缩放比例开始，以 OutElastic 回弹并在 500 ms 内淡出。快速连按会重启动画。

Windows 程序读取 GetCursorInfo 和 GetIconInfo，使用当前位图的透明度与热点生成粉色遮罩。原生外轮廓始终保留。半透明区域能透出颜色，完全不透明的指针主要显示贴边的粉色细线。程序不替换系统指针，不隐藏光标，不抢焦点。极短按压可能被轮询漏掉。超过 256 px 或读取失败的指针不绘制反馈。ANI 动画继续由 Windows 播放，遮罩与旋转帧可能不同步。

## 从源码制作

- Windows：将 Python 3（含 py 启动器）、Pillow、Inkscape 及 MinGW-w64 GCC 加入 PATH，运行 `windows/build.cmd`。
- Linux：安装主题渲染依赖、宿主 C 编译器及 x86_64-w64-mingw32-gcc 后运行 `bash windows/build.sh`。可用 MINGW_CC 指定编译器。
- 输出在 dist/Windows。每个 CUR 内含 24、32、48、64、96 px 的 32 位位图、透明掩码和对应热点。两个 ANI 各含 48 帧，每帧 1/60 秒，每圈 800 ms。运行 `python3 tests/windows.py` 验证文件。
- 主题沿用 ATTRIBUTION.txt 标注的上游素材及 CC BY-NC 4.0 条款。Windows 资源只用于非商业用途。

构建会运行共享绘制代码的离线测试，输出 dist/windows-comparison.png。每对图左边是常态，右边是长按。该图模拟系统指针覆盖反馈层的效果，不是 Windows 实机截图。
