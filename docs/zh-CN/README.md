# [Mochira](../../README.md)

**独立社区作品。与 osu!、ppy Pty Ltd 及其团队没有任何隶属关系，未获其授权、赞助或背书。**

## 下载

对照同一 Release 的 SHA256SUMS 校验文件。49 种状态中，等待与后台忙碌采用 48 帧动画。只安装主题不会产生点击反馈。

[GitHub Releases](https://github.com/dm192/Mochira/releases) · `sha256sum <file>` · `Get-FileHash <file>`

## [Mochira 桌面预览版](../../apps/mochira/README.md)

可预览、安装和应用内置指针主题，卸载前先恢复原方案。点击反馈由独立服务管理，关闭主窗口后服务继续运行。macOS 安装主题前须启动服务，停止服务会恢复原光标。Linux 仅在已加载匹配的新补丁时支持即时开关反馈，补丁安装和回滚仍使用下方脚本。

在社区网站的 `/download` 获取桌面预览版。打开已发布作品，选择版本并点击「在 Mochira 中安装」。首次连接时请核对商店域名。客户端会匿名下载临时文件并显示预览，确认导入后再从作品库单独应用。设置中可以撤销信任。Windows 和 Linux 便携版需在设置中注册网页唤起，移动目录前先取消注册。若浏览器阻止唤起，可直接下载 `.mochira` 并导入。旧版独立工具不支持网页唤起。

Flutter 3.32.8 · `python3 scripts/build.py desktop` · `dist/preview`

## macOS 13+

> **macOS 版处于实验阶段。** 如果只需要点击高亮，可以保持系统光标主题关闭。

macOS 13 是最低部署目标。原始移植版仅在 Apple 芯片的 macOS 27.2 上实测，早期系统和 Intel 设备尚未验证。通用 DMG 中的应用使用临时签名，未经 Apple 公证。

同一用户只能有一个实例应用主题。遇到冲突请先退出另一实例。菜单栏应用崩溃时，辅助进程会尝试恢复原光标，请勿强制结束辅助进程。系统缓存可能导致按下缩小延迟或不可见。

在「点击动画」中，「自动」和「原生缩放」目前均仅显示高亮，尚无系统版本通过缩放验证。要试用缩小效果，请开启 Mochira 光标主题并选择「主题图像」。按住左键或右键时，匹配的静态光标会逐渐缩至 90%，拖动时保持，最后一个按键松开后回弹。「当前模式」会显示回退原因。

使用 Xcode 15 或更高版本和 Python 3.10 或更高版本，在虚拟环境中构建。菜单栏中的「Mochira 光标主题」和「点击反馈」可以独立开关。实验性主题通过 macOS 私有接口替换已登记且能恢复的系统光标。应用自绘光标和 30 帧系统彩球保留原样。忙碌动画每圈 24 帧，耗时 792 毫秒。关闭主题或正常退出即可恢复之前的光标。强制退出后如有残留，请注销并重新登录。

多次恢复失败后，辅助进程会将未恢复的备份保存到 `recovery-v1.plist`。请保留该文件。重新启用主题时会先重试恢复，无法确认恢复结果时主题将保持关闭。

```sh
python3 -m pip install Pillow resvg-py
python3 platforms/macos/build.py --dmg
open dist/Mochira.app
```

`swift test --package-path platforms/macos`

在 Mochira 桌面版的服务页启停动画并设置登录自启。Windows 和 Linux 服务均静默运行，关闭应用窗口后仍可用。Linux 停止服务时暂停反馈，下次启动恢复原偏好。实验性 Motion v2 支持分层创作。Windows 服务可绘制波纹、粒子、拖尾和贴图。Linux 补丁仅应用指针缩放与着色，其他图层仅供预览。

## Windows x64 · 旧版托盘程序

运行安装器即可为当前用户安装。应用方案和开机自启均可选。便携版请解压到固定目录，在“鼠标 → 指针”中指定文件，再运行 Mochira.exe。右键托盘图标可查看版本、切换语言和自启、打开关于或退出。程序叠加视觉反馈，系统指针保持可见。找不到图标时检查隐藏区域。移动或删除便携版前先关闭自启、退出并切换方案。安装版先退出再从设置卸载，仍完整使用本方案时会恢复备份。

## Linux · Xcursor

把 Xcursor 包解压到 `~/.local/share/icons/`，在桌面设置中选择 Mochira。移除前先换回其他主题。对缓存指针的应用请重启。旧 GNOME 扩展已停用，无需安装。

Ubuntu 24.04 可在 GNOME 优化工具的“外观 → 光标”中选择 Mochira。Kubuntu 24.04（Plasma 5.27）和 26.04（Plasma 6）请在系统设置中搜索“光标”，选择 Mochira 并应用。

### X11 · Xorg (实验性)

> **安装前请确认能通过 Ctrl+Alt+F3 进入文本控制台。** 安装会改动所有用户共用的登录管理器配置，真实显卡硬件光标和图形登录流程仍待验证。若无法图形登录，请在 Tools 目录运行 `bash rollback.sh` 后重启。

Xorg 补丁让光标在按下左键或右键时缩小，拖动时保持，最后一个键松开后恢复。仅在已有 X11 会话的测试机上使用。XWayland 应用沿用 Mutter 或 KWin。

| amd64 | xserver-xorg-core | |
| --- | --- | --- |
| Ubuntu / Kubuntu 24.04 | `2:21.1.12-1ubuntu1.9` | GDM / SDDM |
| Kubuntu 26.04 | `2:21.1.22-1ubuntu1.3` | SDDM |

此目标暂不发布。请在本地构建匹配的 Xorg 目标，将 Tools 解压到 .deb 所在目录。安装脚本通过 sudo 修改系统登录管理器配置，仅为当前用户启用反馈。按登录管理器二选一。

- SDDM — `bash install.sh sddm`
- GDM — `bash install.sh gdm`

重启后选择 X11，运行 `bash verify.sh`。回滚时用同一用户在此目录运行 `bash rollback.sh`，然后重启。无法图形登录时可从 TTY 操作。请勿降级 Xorg。

### KDE Plasma Wayland · KWin

仅使用下表中的精确版本。KWin 工具与下方 Mutter 的安装、验证和回滚命令相同，各目标请分目录存放。KWin 采用软件光标和独立的普通权限可执行文件。应用自绘或无法读取缓冲区的指针可能没有反馈。系统更新后请重新登录，验证失败可在 TTY 回滚并检查会话和软件包版本。请勿降级。

| Wayland | amd64 | deb |
| --- | --- | --- |
| Kubuntu 24.04 | Plasma 5.27 | kwin-wayland · kwin-common `4:5.27.11-0ubuntu3` |
| Kubuntu 26.04 | Plasma 6 | kwin-wayland · libkwin6 `4:6.6.7-0ubuntu0.1` |

### GNOME Wayland · Mutter

按下缩小、长按拖动保持、松开恢复仅支持下列精确版本。将 Tools 解压到新目录，把配套 deb 放在 install.sh 旁。以桌面用户运行，仅包管理步骤请求 sudo。手动注销再登录后验证。回滚也在此目录执行，可从 TTY 操作，之后重新登录。版本不匹配时下次登录回到系统库。请勿为兼容而降级。

Ubuntu 24.04 amd64 · libmutter-14-0 `46.2-1ubuntu0.24.04.18` · gnome-shell `46.0-0ubuntu6~24.04.18`

Ubuntu 26.04 amd64 · libmutter-18-0 `50.1-0ubuntu2.6` · gnome-shell `50.1-0ubuntu1.5`

| Install | Verify | Rollback |
| --- | --- | --- |
| `bash install.sh` | `bash verify.sh` | `bash rollback.sh` |

## 构建与贡献

需要 Python 3、Pillow、Inkscape。Linux 另需 DejaVu 字体。Windows 需要带 windres 的 x64 MinGW-w64 和 Inno Setup 7.1.1，将编译器加入 PATH 或设置 ISCC。Ubuntu 按 CI 配方安装对应构建依赖。在仓库根目录按需运行以下命令，产物位于 dist/releases。省略版本号可构建开发版。

```sh
python3 scripts/check.py
python3 scripts/build.py theme --version 1.2.3
python3 scripts/build.py windows --version 1.2.3
python3 scripts/build.py linux --list-targets
python3 scripts/build.py linux --target auto --version 1.2.3
```

在 `platforms/linux/compositors/` 下按版本添加目标、补丁、测试和回滚方案。参阅 `platforms/linux/common/README.md`。在隔离环境统计真实控件收到的点击。同步维护五种语言。手动发布名称为 x.y.z、标签为 x.y.z 或 vx.y.z 的正式 Release 会触发 CI。

## 许可与示例

独立代码允许企业内部使用、免费分享修改版二进制且无须公开源码。出售源码、程序或对核心功能收费须另获书面许可。可选的独立支持服务可收费。美术限制另行适用。许可英文原文为准，具体交易建议请法律专业人士审核。

[LICENSE](../../LICENSE) · [NOTICE](../../NOTICE) · [CREDITS](../../CREDITS.md) · [Malsora License 1.0](../../licenses/Malsora-1.0/zh-CN.md) · [English](../../licenses/Malsora-1.0/en.md)

- Code — LicenseRef-Malsora-1.0
- Art — CC BY-NC-SA 4.0
- ppy/osu-resources — CC BY-NC 4.0
- Docs — CC BY-SA 4.0
- Mutter / KWin — GPL-2.0-or-later

### 版权模板

```
Copyright © <年份、权利人>
SPDX-License-Identifier: LicenseRef-Malsora-1.0
```

### 独立例外模板

列明双方及授权资格、版本、功能、渠道、费用、期限、涉及条款、条件、签名和日期。空白模板不产生授权。

### 版本历史

1.0 为首版。

Malsa (dm192) & contributors · AI assistance — OpenAI ChatGPT (Codex)

## 社区商店与创作室（实验性）

无需登录即可搜索免费作品或离线导入 .mochira 文件。作品库保留多个版本，可分开应用指针和动画、切回旧版或分别重置。应用会修改桌面设置。创作室在本地保存草稿，可预览关键帧、缓动、贴图、粒子、拖尾和波纹。Windows 仅改变叠加层，macOS 缩放受系统支持限制，Linux 需要版本精确匹配且支持 Feedback2 的补丁。旧后端保留经典效果。投稿需使用 GitHub 登录并确认分发授权，每个版本均须其他审核员人工批准。

[创作者指南](../../motion/README.md) · [自托管商店](../../community/README.md)
