# Ubuntu 原生点击反馈

此补丁以 Ubuntu 26.04 amd64 的 Mutter 50.1-0ubuntu2.6 和 GNOME Shell 50.1-0ubuntu1.5 为目标。保留系统主题和所有指针热点。补丁沿用 Mutter 对应源文件的 GPL 许可，发行版源包、校验值及构建步骤见 build.sh。

## 安装已测试的本机构建

在项目根目录用当前桌面用户的普通终端运行：

```bash
bash linux/install.sh
```

脚本检查已安装的版本和测试产物摘要，保存对应 Ubuntu 原版包与旧扩展启用状态，仅安装独立的 osu-outline-mutter 包。按提示为 dpkg 授权。不要直接用 sudo 运行整个脚本。原版 libmutter-18-0 与 gir1.2-mutter-18 存在等版本依赖，所以保留官方包，让定制库位于 /usr/lib/osu-outline。

当前用户的 org.gnome.Shell@ubuntu.service 会通过 systemd 用户覆盖配置启动同一 Ubuntu 桌面。启动器仅在版本匹配且存在 native-click 标志时设置库搜索路径。其他用户、登录界面和原始系统库不变。安装时停用旧粉色叠层，避免双影。自行保存工作并注销再登录，然后验证实际加载位置：

```bash
bash linux/verify.sh
```

如果桌面异常，切到文本终端（如 Ctrl+Alt+F3），以同一用户登录，在项目目录执行：

```bash
bash linux/install.sh --rollback
```

回退先移开启动覆盖和启用标志，再卸载独立包。若文本终端无法恢复原先启用的扩展，可在重新登录后运行 `gnome-extensions enable osu-click@local`。紧急时也可直接移走 ~/.config/systemd/user/org.gnome.Shell@ubuntu.service.d/80-osu-outline.conf，再重新登录。发行版升级后需按新版本重新适配、构建并测试。

## 制作与验证

- 先安装 Ubuntu 对应的 Mutter 构建依赖、Meson、Ninja、patchelf、curl、dpkg-dev、主题和隔离测试依赖。已启用 deb-src 时可用 `sudo apt build-dep mutter` 准备发行版构建依赖。
- 普通用户运行 `bash linux/build.sh`。脚本校验版本固定的归档、应用补丁、构建原生库并调用 package.sh。若发行版更新移除了该源包，应取得校验一致的归档或重新适配。不要跳过验证。
- `bash linux/package.sh` 使用 dist/native 中已构建的库。先运行隔离 Wayland 测试，检查合成画面、按住和松开、点击与拖动，再与系统库的控件事件序列对照。输出 dist/osu-outline-mutter.deb 和本地校验文件。测试截图、二进制和用户配置不进入 Git。
- 仅按压和回弹期间使用 Mutter 自带的软件光标路径。以热点为中心，按下 800 ms OutQuint 缩至 90%，着色器保留透明度并将内部和边缘染粉。最后一键松开后 500 ms 弹回并恢复常规硬件选择。没有隐藏指针或修改事件投递。
- 无头测试只覆盖软件渲染。实体 KMS 硬件光标切换、高刷新率、多显卡和跨屏缩放尚待验证。常驻桌面异常时先回退。
