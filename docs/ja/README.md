# [Mochira](../../README.md)

**独立した非公式コミュニティ作品です。osu!、ppy Pty Ltd および各チームとの所属関係はなく、許諾、協賛、推薦を受けていません。**

## ダウンロード

同じ Release の SHA256SUMS と照合してください。49 状態のうち待機とバックグラウンド処理は 48 フレームで動きます。テーマ単体ではクリックに反応しません。

[GitHub Releases](https://github.com/dm192/Mochira/releases) · `sha256sum <file>` · `Get-FileHash <file>`

## [Mochira デスクトッププレビュー](../../apps/mochira/README.md)

内蔵テーマのプレビュー、インストール、適用ができます。削除前に元のテーマに戻してください。クリック効果のサービスはウィンドウを閉じても動作します。macOS ではテーマのインストール前にサービスを起動し、停止するとカーソルが元に戻ります。Linux で効果を即時に切り替えるには対応する新版パッチが必要です。導入と復元には下記スクリプトを使用します。

コミュニティサイトの `/download` からデスクトッププレビュー版を入手してください。公開済みのバージョンを選び「Mochira でインストール」を押します。初回はストアのドメインを確認します。匿名で一時ファイルを取得し、プレビュー後にインポートします。適用はライブラリから行います。設定で信頼を取り消せます。Windows と Linux のポータブル版は設定でリンクを登録し、移動前に解除してください。開けない場合は `.mochira` を手動でインポートしてください。旧ツールは非対応です。

Flutter 3.32.8 · `python3 scripts/build.py desktop` · `dist/preview`

## macOS 13+

> **macOS 版は実験段階です。** クリックの強調表示だけを使う場合はテーマをオフのままにしてください。

macOS 13 は最小デプロイ対象です。初期移植版の動作確認は Apple シリコンの macOS 27.2 のみです。旧バージョンと Intel 実機は未確認です。ユニバーサル DMG 内のアプリはアドホック署名で、Apple の公証を受けていません。

同じユーザーが同時にテーマを適用できるのは 1 インスタンスのみです。競合時はもう一方を終了してください。メニューバーアプリが異常終了するとヘルパーが復元を試みます。ヘルパーは強制終了しないでください。システムのキャッシュにより押下時の縮小が遅れたり見えなかったりします。

「クリックアニメーション」の「自動」と「ネイティブ拡縮」は、検証済みのシステムがまだないため、現在はハイライトのみです。縮小を試すには Mochira カーソルを有効にして「テーマ画像」を選びます。左右いずれかのボタンを押すと、一致する静止カーソルが徐々に 90% まで縮みます。ドラッグ中も維持され、最後のボタンを離すと弾むように戻ります。「現在のモード」でハイライトのみになる理由を確認できます。

Xcode 15 以上と Python 3.10 以上の仮想環境でビルドします。メニューバーから Mochira カーソルとクリック効果を個別に切り替えられます。試験的なテーマは macOS の非公開 API で復元可能な登録済みカーソルのみを変更します。独自描画カーソルと 30 フレームのビーチボールは対象外です。処理中のアニメーションは 1 周 792 ミリ秒、24 フレームです。テーマをオフにするか通常終了すると元に戻ります。強制終了後に必要なら再ログインしてください。

復元に繰り返し失敗すると、ヘルパーは未復元のバックアップを `recovery-v1.plist` に保存します。このファイルは削除しないでください。テーマを再度オンにすると先に復元を試み、復元を確認できない場合はオフのままにします。

```sh
python3 -m pip install Pillow resvg-py
python3 platforms/macos/build.py --dmg
open dist/Mochira.app
```

`swift test --package-path platforms/macos`

デスクトップ版のサービス画面で起動、停止、ログイン時の自動起動を設定します。Windows と Linux ではウィンドウを閉じてもバックグラウンドで動作します。Linux では停止時に効果を一時停止し、再起動時に元の設定を復元します。実験的な Motion v2 はレイヤーに対応します。Windows は波紋、粒子、軌跡、画像を描画できます。Linux パッチは拡大縮小と着色のみで、他のレイヤーはプレビュー専用です。

## Windows x64 · 旧トレイ版

Setup は現在のユーザー用です。配色の適用とサインイン時の起動は任意です。ポータブル版は固定フォルダーに展開し、マウス → ポインターでファイルを指定し Mochira.exe を起動します。トレイを右クリックするとバージョン、言語、自動起動、情報、終了を選べます。システムポインターを表示したまま視覚効果を加えます。見当たらなければ隠れたアイコンを確認します。移動や削除の前に自動起動を解除し、終了して別の配色に切り替えます。インストール版は終了後に設定から削除します。配色が変更されず有効ならバックアップを復元します。

## Linux · Xcursor

Xcursor を `~/.local/share/icons/` に展開しデスクトップ設定で Mochira を選びます。削除前に他のテーマに戻してください。表示が古ければアプリを再起動します。旧 GNOME 拡張は不要です。

Ubuntu 24.04 では GNOME Tweaks の「外観 → カーソル」で Mochira を選択します。Kubuntu 24.04（Plasma 5.27）と 26.04（Plasma 6）ではシステム設定で「カーソル」を検索し、Mochira を選んで適用します。

### X11 · Xorg (実験的)

> **インストール前に Ctrl+Alt+F3 でテキストコンソールに入れることを確認してください。** 全ユーザー共通のログインマネージャー設定が変更されます。実機の GPU カーソルとログインは未検証です。画面からログインできない場合は Tools ディレクトリで `bash rollback.sh` を実行し、再起動してください。

Xorg パッチで左右いずれかのボタンを押すとカーソルが縮小し、ドラッグ中も維持され、両方を離すと戻ります。既存の X11 セッションがあるテスト機でのみ使用してください。XWayland には Mutter または KWin を使用します。

| amd64 | xserver-xorg-core | |
| --- | --- | --- |
| Ubuntu / Kubuntu 24.04 | `2:21.1.12-1ubuntu1.9` | GDM / SDDM |
| Kubuntu 26.04 | `2:21.1.22-1ubuntu1.3` | SDDM |

リリース対象外です。対応する Xorg をローカルでビルドし、.deb と同じ場所に Tools を展開します。sudo でシステムのログインマネージャー設定を変更し、現在のユーザーだけに効果を有効化します。該当するコマンドを一つ選びます。

- SDDM — `bash install.sh sddm`
- GDM — `bash install.sh gdm`

再起動後に X11 を選択し、`bash verify.sh` を実行します。元に戻すには同じユーザーでこのディレクトリから `bash rollback.sh` を実行して再起動します。TTY でも操作できます。Xorg をダウングレードしないでください。

### KDE Plasma Wayland · KWin

表のバージョンと完全に一致する場合のみ使用してください。KWin の導入、確認、復旧コマンドは下記の Mutter と共通です。対象ごとに別のディレクトリを使用してください。KWin ではソフトウェアカーソルと専用の非特権実行ファイルを使用します。アプリ独自のカーソルや読み取れないバッファには効果が出ない場合があります。更新後は再ログインし、確認に失敗した場合は TTY から復旧してセッションとパッケージを確認してください。ダウングレードは避けてください。

| Wayland | amd64 | deb |
| --- | --- | --- |
| Kubuntu 24.04 | Plasma 5.27 | kwin-wayland · kwin-common `4:5.27.11-0ubuntu3` |
| Kubuntu 26.04 | Plasma 6 | kwin-wayland · libkwin6 `4:6.6.7-0ubuntu0.1` |

### GNOME Wayland · Mutter

押すと縮み、ドラッグ中も保持し、離すと戻る機能は以下の厳密な版のみ対応します。Tools を新しい場所に展開し対応する deb を install.sh と同じ場所に置きます。一般ユーザーで実行しパッケージ操作のみ sudo を使います。手動で再ログインして検証します。同じ場所で TTY からも復旧でき、再ログインで反映されます。版が異なると次回は標準ライブラリを使います。ダウングレードは避けてください。

Ubuntu 24.04 amd64 · libmutter-14-0 `46.2-1ubuntu0.24.04.18` · gnome-shell `46.0-0ubuntu6~24.04.18`

Ubuntu 26.04 amd64 · libmutter-18-0 `50.1-0ubuntu2.6` · gnome-shell `50.1-0ubuntu1.5`

| Install | Verify | Rollback |
| --- | --- | --- |
| `bash install.sh` | `bash verify.sh` | `bash rollback.sh` |

## ビルドと貢献

Python 3、Pillow、Inkscape、Linux では DejaVu フォントも必要です。Windows では windres 付き x64 MinGW-w64 と Inno Setup 7.1.1 を用意し、PATH または ISCC でコンパイラを指定します。Ubuntu の依存関係は CI 手順を参照してください。ルートで必要なコマンドを実行します。出力先は dist/releases です。版を省略すると開発版になります。

```sh
python3 scripts/check.py
python3 scripts/build.py theme --version 1.2.3
python3 scripts/build.py windows --version 1.2.3
python3 scripts/build.py linux --list-targets
python3 scripts/build.py linux --target auto --version 1.2.3
```

`platforms/linux/compositors/` に版別の対象、パッチ、試験、復旧処理を追加します。`platforms/linux/common/README.md` を参照し、隔離環境でウィジェットが受け取るクリックを検証します。5 言語を同期してください。名前 x.y.z と対応タグ x.y.z または vx.y.z の正式 Release 公開で CI が動きます。

## 許諾と例

独立コードは社内利用とソース非公開での変更バイナリの無償共有が可能です。ソース、プログラムの販売や中核機能の課金には別途書面許諾が必要です。任意の独立サポートは有料にできます。画像には別条件が適用されます。英語正文が優先します。具体的な取引は法律専門家に相談してください。

[LICENSE](../../LICENSE) · [NOTICE](../../NOTICE) · [CREDITS](../../CREDITS.md) · [Malsora License 1.0](../../licenses/Malsora-1.0/ja.md) · [English](../../licenses/Malsora-1.0/en.md)

- Code — LicenseRef-Malsora-1.0
- Art — CC BY-NC-SA 4.0
- ppy/osu-resources — CC BY-NC 4.0
- Docs — CC BY-SA 4.0
- Mutter / KWin — GPL-2.0-or-later

### 著作権表示例

```
Copyright © <年、権利者>
SPDX-License-Identifier: LicenseRef-Malsora-1.0
```

### 個別例外の書式

当事者と権限、版、機能、経路、料金、期間、該当条項、条件、署名、日付を記入します。書式のみでは許諾されません。

### 版履歴

1.0 が初版です。

Malsa (dm192) & contributors · AI assistance — OpenAI ChatGPT (Codex)

## ストアとスタジオ（実験的）

ログインせず無料作品の検索や .mochira のオフライン読み込みができます。ライブラリは複数の版を保持し、カーソルと動作を個別に適用、復元できます。適用するとデスクトップ設定が変わります。スタジオは下書きをローカルに保存し、キーフレーム、イージング、画像、粒子、軌跡、波紋をプレビューします。Windows はオーバーレイのみ、macOS の拡大縮小はシステム依存、Linux は完全一致する Feedback2 対応パッチが必要です。旧版では従来の効果が続きます。投稿には GitHub ログインと配布許可の確認が必要です。すべての版を別の担当者が審査します。

[制作ガイド](../../motion/README.md) · [セルフホスト](../../community/README.md)
