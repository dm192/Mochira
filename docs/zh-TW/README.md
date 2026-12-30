# [Mochira](../../README.md)

**獨立社群作品。與 osu!、ppy Pty Ltd 及其團隊沒有任何隸屬關係，未獲其授權、贊助或背書。**

## 下載

對照同一 Release 的 SHA256SUMS 校驗檔案。49 種狀態中，等待與後臺忙碌採用 48 幀動畫。只安裝主題不會產生點選反饋。

[GitHub Releases](https://github.com/dm192/Mochira/releases) · `sha256sum <file>` · `Get-FileHash <file>`

## [Mochira 桌面預覽版](../../apps/mochira/README.md)

可預覽、安裝及套用內建游標主題，移除前請先還原原有配置。點擊回饋由獨立服務管理，關閉主視窗後繼續執行。macOS 安裝主題前須啟動服務，停止時會還原游標。Linux 須載入相符的新修補程式才能即時切換回饋，安裝及回復仍使用下方指令碼。

在社群網站的 `/download` 取得桌面預覽版。開啟已發佈的作品，選取版本並按「在 Mochira 中安裝」。首次連線時請核對商店網域。程式會匿名下載暫存檔並顯示預覽，確認匯入後再從收藏庫另行套用。可在設定中撤銷信任。Windows 和 Linux 可攜版需在設定中註冊網頁連結，移動前請取消註冊。瀏覽器若封鎖開啟程式，請下載 `.mochira` 後手動匯入。舊版獨立工具不支援網頁連結。

Flutter 3.32.8 · `python3 scripts/build.py desktop` · `dist/preview`

## macOS 13+

> **macOS 版仍在實驗階段。** 若只需點擊醒目提示，可保持系統游標主題關閉。

macOS 13 是最低部署目標。原始移植版僅在 Apple 晶片的 macOS 27.2 上實測，較早的系統與 Intel 裝置尚未驗證。通用 DMG 內的應用程式使用臨時簽章，未經 Apple 公證。

同一使用者只能由一個執行個體套用主題。遇到衝突請先結束另一個執行個體。選單列程式當機時，輔助程序會嘗試還原游標，請勿強制結束輔助程序。系統快取可能導致按下縮小延遲或無法顯示。

在「點擊動畫」中，「自動」和「原生縮放」目前均僅顯示醒目提示，尚無系統版本通過縮放驗證。要試用縮小效果，請啟用 Mochira 游標主題並選擇「主題圖像」。按住左鍵或右鍵時，符合的靜態游標會逐漸縮至 90%，拖曳時維持，放開最後一個按鍵後回彈。「目前模式」會顯示退回醒目提示的原因。

使用 Xcode 15 以上及 Python 3.10 以上，在虛擬環境中建置。選單列中的「Mochira 游標主題」與「點擊回饋」可分別開關。實驗性主題使用 macOS 私有介面，只替換已註冊且可還原的系統游標。應用程式自繪游標與 30 幀系統彩球維持原樣。忙碌動畫每圈 24 幀，耗時 792 毫秒。關閉主題或正常結束即可還原先前的游標。強制結束後如有殘留，請登出再登入。

多次還原失敗後，輔助程序會將尚未還原的備份存入 `recovery-v1.plist`。請保留此檔案。重新啟用主題時會先重試還原，無法確認還原結果時主題將保持關閉。

```sh
python3 -m pip install Pillow resvg-py
python3 platforms/macos/build.py --dmg
open dist/Mochira.app
```

`swift test --package-path platforms/macos`

在 Mochira 桌面版的服務頁啟停動畫並設定登入時啟動。Windows 和 Linux 服務均在背景執行，關閉應用程式視窗後仍可用。Linux 停止服務時暫停回饋，下次啟動恢復原偏好。實驗性 Motion v2 支援分層創作。Windows 服務可繪製波紋、粒子、拖尾和貼圖。Linux 修補程式僅套用游標縮放與著色，其他圖層僅供預覽。

## Windows x64 · 舊版系統匣程式

執行安裝器即可為當前使用者安裝。應用方案和開機自啟均可選。便攜版請解壓到固定目錄，在“滑鼠 → 指標”中指定檔案，再執行 Mochira.exe。右鍵托盤圖示可檢視版本、切換語言和自啟、開啟關於或退出。程式疊加視覺反饋，系統指標保持可見。找不到圖示時檢查隱藏區域。移動或刪除便攜版前先關閉自啟、退出並切換方案。安裝版先退出再從設定解除安裝，仍完整使用本方案時會恢復備份。

## Linux · Xcursor

把 Xcursor 包解壓到 `~/.local/share/icons/`，在桌面設定中選擇 Mochira。移除前先換回其他主題。對快取指標的應用請重啟。舊 GNOME 擴充套件已停用，無需安裝。

Ubuntu 24.04 可在 GNOME 微調工具的「外觀 → 游標」選擇 Mochira。Kubuntu 24.04（Plasma 5.27）及 26.04（Plasma 6）請在系統設定搜尋「游標」，選擇 Mochira 並套用。

### X11 · Xorg (實驗性)

> **安裝前請確認能用 Ctrl+Alt+F3 進入文字主控台。** 安裝會更改所有使用者共用的登入管理員設定，實體顯示卡的硬體游標與圖形登入流程仍待驗證。若無法圖形登入，請在 Tools 目錄執行 `bash rollback.sh` 後重新啟動。

Xorg 修補程式讓游標在按下左鍵或右鍵時縮小，拖曳時維持，最後一鍵放開後恢復。僅在已有 X11 工作階段的測試機使用。XWayland 應用程式沿用 Mutter 或 KWin。

| amd64 | xserver-xorg-core | |
| --- | --- | --- |
| Ubuntu / Kubuntu 24.04 | `2:21.1.12-1ubuntu1.9` | GDM / SDDM |
| Kubuntu 26.04 | `2:21.1.22-1ubuntu1.3` | SDDM |

此目標暫不發布。請在本機建置相符的 Xorg 目標，將 Tools 解壓至 .deb 所在目錄。安裝程式透過 sudo 修改系統登入管理員設定，只為目前使用者啟用回饋。依登入管理員擇一執行。

- SDDM — `bash install.sh sddm`
- GDM — `bash install.sh gdm`

重新開機後選擇 X11，執行 `bash verify.sh`。復原時以相同使用者在此目錄執行 `bash rollback.sh`，再重新開機。亦可從 TTY 操作。請勿降級 Xorg。

### KDE Plasma Wayland · KWin

僅使用下表的確切版本。KWin 工具與下方 Mutter 的安裝、驗證和回復指令相同，各目標請分目錄存放。KWin 使用軟體游標及獨立的一般權限執行檔。應用程式自行繪製或無法讀取緩衝區的游標可能沒有回饋。系統更新後請重新登入，驗證失敗可從 TTY 回復並檢查工作階段與套件版本。請勿降級。

| Wayland | amd64 | deb |
| --- | --- | --- |
| Kubuntu 24.04 | Plasma 5.27 | kwin-wayland · kwin-common `4:5.27.11-0ubuntu3` |
| Kubuntu 26.04 | Plasma 6 | kwin-wayland · libkwin6 `4:6.6.7-0ubuntu0.1` |

### GNOME Wayland · Mutter

按下縮小、長按拖動保持、鬆開恢復僅支援下列精確版本。將 Tools 解壓到新目錄，把配套 deb 放在 install.sh 旁。以桌面使用者執行，僅包管理步驟請求 sudo。手動登出再登入後驗證。回滾也在此目錄執行，可從 TTY 操作，之後重新登入。版本不匹配時下次登入回到系統庫。請勿為相容而降級。

Ubuntu 24.04 amd64 · libmutter-14-0 `46.2-1ubuntu0.24.04.18` · gnome-shell `46.0-0ubuntu6~24.04.18`

Ubuntu 26.04 amd64 · libmutter-18-0 `50.1-0ubuntu2.6` · gnome-shell `50.1-0ubuntu1.5`

| Install | Verify | Rollback |
| --- | --- | --- |
| `bash install.sh` | `bash verify.sh` | `bash rollback.sh` |

## 構建與貢獻

需要 Python 3、Pillow、Inkscape。Linux 另需 DejaVu 字型。Windows 需要帶 windres 的 x64 MinGW-w64 和 Inno Setup 7.1.1，將編譯器加入 PATH 或設定 ISCC。Ubuntu 按 CI 配方安裝對應構建依賴。在倉庫根目錄按需執行以下命令，產物位於 dist/releases。省略版本號可構建開發版。

```sh
python3 scripts/check.py
python3 scripts/build.py theme --version 1.2.3
python3 scripts/build.py windows --version 1.2.3
python3 scripts/build.py linux --list-targets
python3 scripts/build.py linux --target auto --version 1.2.3
```

在 `platforms/linux/compositors/` 下按版本新增目標、補丁、測試和回滾方案。參閱 `platforms/linux/common/README.md`。在隔離環境統計真實控制元件收到的點選。同步維護五種語言。手動釋出名稱為 x.y.z、標籤為 x.y.z 或 vx.y.z 的正式 Release 會觸發 CI。

## 許可與示例

獨立程式碼允許企業內部使用、免費分享修改版二進位制且無須公開原始碼。出售原始碼、程式或對核心功能收費須另獲書面許可。可選的獨立支援服務可收費。美術限制另行適用。許可英文原文為準，具體交易建議請法律專業人士稽核。

[LICENSE](../../LICENSE) · [NOTICE](../../NOTICE) · [CREDITS](../../CREDITS.md) · [Malsora License 1.0](../../licenses/Malsora-1.0/zh-TW.md) · [English](../../licenses/Malsora-1.0/en.md)

- Code — LicenseRef-Malsora-1.0
- Art — CC BY-NC-SA 4.0
- ppy/osu-resources — CC BY-NC 4.0
- Docs — CC BY-SA 4.0
- Mutter / KWin — GPL-2.0-or-later

### 版權模板

```
Copyright © <年份、權利人>
SPDX-License-Identifier: LicenseRef-Malsora-1.0
```

### 獨立例外模板

列明雙方及授權資格、版本、功能、渠道、費用、期限、涉及條款、條件、簽名和日期。空白模板不產生授權。

### 版本歷史

1.0 為首版。

Malsa (dm192) & contributors · AI assistance — OpenAI ChatGPT (Codex)

## 社群商店與工作室（實驗性）

無須登入即可搜尋免費作品或離線匯入 .mochira 檔案。作品庫保留多個版本，可分開套用游標和動畫、切回舊版或分別重設。套用會修改桌面設定。工作室在本機儲存草稿，可預覽關鍵影格、緩動、貼圖、粒子、拖尾和波紋。Windows 僅改變疊加層，macOS 縮放受系統支援限制，Linux 需要版本完全相符且支援 Feedback2 的修補程式。舊後端保留原有效果。投稿需使用 GitHub 登入並確認散布授權，每個版本均須其他審核員人工核准。

[創作者指南](../../motion/README.md) · [自行架設商店](../../community/README.md)
