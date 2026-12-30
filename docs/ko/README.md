# [Mochira](../../README.md)

**독립적인 비공식 커뮤니티 작품입니다. osu!, ppy Pty Ltd 및 해당 팀과 소속 관계가 없으며 이들의 허가, 후원 또는 보증을 받지 않았습니다.**

## 다운로드

같은 Release의 SHA256SUMS와 대조하십시오. 49개 상태 중 대기와 백그라운드 작업은 48프레임으로 움직입니다. 테마만으로는 클릭에 반응하지 않습니다.

[GitHub Releases](https://github.com/dm192/Mochira/releases) · `sha256sum <file>` · `Get-FileHash <file>`

## [Mochira 데스크톱 미리 보기](../../apps/mochira/README.md)

기본 제공 테마를 미리 보고 설치하거나 적용할 수 있습니다. 제거 전 원래 테마로 복원하세요. 클릭 효과 서비스는 창을 닫아도 계속 실행됩니다. macOS에서는 테마 설치 전에 서비스를 시작하세요. 중지하면 커서가 복원됩니다. Linux에서 효과를 즉시 전환하려면 버전이 맞는 새 패치가 필요합니다. 설치와 복구는 아래 스크립트를 사용하세요.

커뮤니티 사이트의 `/download`에서 데스크톱 미리 보기 버전을 받으세요. 공개된 버전을 고르고 “Mochira에서 설치”를 누르세요. 처음 연결할 때 스토어 도메인을 확인하세요. 익명으로 임시 파일을 받아 미리 본 후 가져오고 라이브러리에서 별도로 적용합니다. 설정에서 신뢰를 취소할 수 있습니다. Windows와 Linux 휴대용 버전은 설정에서 링크를 등록하고 이동 전에 해제하세요. 브라우저가 차단하면 `.mochira` 파일을 직접 가져오세요. 이전 도구는 지원하지 않습니다.

Flutter 3.32.8 · `python3 scripts/build.py desktop` · `dist/preview`

## macOS 13+

> **macOS 버전은 실험 단계입니다.** 클릭 강조만 사용하려면 커서 테마를 꺼 두세요.

macOS 13은 최소 배포 대상입니다. 최초 이식 버전은 Apple Silicon 기반 macOS 27.2에서만 테스트했습니다. 이전 버전과 Intel 기기는 확인하지 않았습니다. 범용 DMG에 포함된 앱은 임시 서명되었으며 Apple 공증을 받지 않았습니다.

사용자마다 한 인스턴스만 테마를 적용할 수 있습니다. 충돌하면 다른 인스턴스를 먼저 종료하세요. 메뉴 막대 앱이 비정상 종료되면 보조 프로세스가 복원을 시도하므로 강제 종료하지 마세요. 시스템 캐시 때문에 클릭 시 축소가 늦거나 보이지 않을 수 있습니다.

아직 크기 조절 검증을 통과한 시스템이 없어 ‘클릭 애니메이션’의 ‘자동’과 ‘기본 커서 크기 조절’은 현재 강조만 표시합니다. 축소를 시험하려면 Mochira 커서 테마를 켜고 ‘테마 이미지’를 선택하세요. 왼쪽 또는 오른쪽 버튼을 누르면 일치하는 정적 커서가 90%까지 서서히 작아집니다. 드래그하는 동안 유지되며 마지막 버튼을 놓으면 튕기듯 돌아옵니다. ‘현재 모드’에서 강조만 표시되는 이유를 확인할 수 있습니다.

Xcode 15 이상과 Python 3.10 이상 가상 환경에서 빌드합니다. 메뉴 막대에서 Mochira 커서 테마와 클릭 효과를 각각 켜고 끌 수 있습니다. 실험용 테마는 macOS 비공개 API로 복원할 수 있는 등록된 커서만 바꿉니다. 앱 자체 커서와 30프레임 무지개 커서는 유지됩니다. 작업 중 애니메이션은 한 바퀴에 24프레임, 792밀리초입니다. 테마를 끄거나 정상 종료하면 이전 커서가 복원됩니다. 강제 종료 후 필요하면 로그아웃하고 다시 로그인하세요.

복원에 반복해서 실패하면 보조 프로세스가 남은 백업을 `recovery-v1.plist`에 저장합니다. 이 파일을 보관하세요. 테마를 다시 켜면 복원부터 재시도하며 복원을 확인할 수 없으면 테마가 꺼진 상태로 유지됩니다.

```sh
python3 -m pip install Pillow resvg-py
python3 platforms/macos/build.py --dmg
open dist/Mochira.app
```

`swift test --package-path platforms/macos`

데스크톱 앱의 서비스 화면에서 시작, 중지 및 로그인 시 자동 시작을 설정합니다. Windows 및 Linux 서비스는 창을 닫아도 백그라운드에서 실행됩니다. Linux에서 서비스를 중지하면 효과가 일시 중지되고 다시 시작하면 이전 설정이 복원됩니다. 실험적 Motion v2는 레이어를 지원합니다. Windows는 물결, 입자, 잔상 및 이미지를 표시합니다. Linux 패치는 크기와 색상만 적용하며 다른 레이어는 미리보기에서만 표시됩니다.

## Windows x64 · 이전 트레이 버전

Setup은 현재 사용자용입니다. 구성표 적용과 로그인 시 시작은 선택 사항입니다. 휴대용은 고정 폴더에 압축을 풀고 마우스 → 포인터에서 파일을 지정한 뒤 Mochira.exe를 실행합니다. 트레이 아이콘을 우클릭하면 버전, 언어, 자동 시작, 정보, 종료를 사용할 수 있습니다. 시스템 포인터를 유지한 채 시각 효과를 더합니다. 아이콘이 없다면 숨겨진 아이콘을 확인하십시오. 휴대용 이동이나 삭제 전 자동 시작을 끄고 종료한 뒤 다른 구성표를 선택하십시오. 설치판은 종료한 뒤 설정에서 제거합니다. 적용된 구성표가 그대로면 백업을 복원합니다.

## Linux · Xcursor

Xcursor를 `~/.local/share/icons/`에 풀고 바탕 화면 설정에서 Mochira를 선택합니다. 삭제 전 다른 테마로 바꾸십시오. 이전 모양을 기억하는 앱은 다시 시작하십시오. 이전 GNOME 확장은 필요 없습니다.

Ubuntu 24.04에서는 GNOME Tweaks의 모양 → 커서에서 Mochira를 선택합니다. Kubuntu 24.04(Plasma 5.27)와 26.04(Plasma 6)에서는 시스템 설정에서 커서를 검색하고 Mochira를 선택한 뒤 적용합니다.

### X11 · Xorg (실험적)

> **설치 전에 Ctrl+Alt+F3으로 텍스트 콘솔에 들어갈 수 있는지 확인하세요.** 모든 사용자가 공유하는 로그인 관리자 설정이 변경됩니다. 실물 GPU의 하드웨어 커서와 그래픽 로그인은 아직 검증되지 않았습니다. 로그인에 실패하면 Tools 디렉터리에서 `bash rollback.sh`를 실행하고 재부팅하세요.

Xorg 패치는 왼쪽이나 오른쪽 버튼을 누르면 커서를 축소하고 드래그 중에 유지하며 마지막 버튼을 놓으면 복원합니다. X11 세션이 있는 테스트 기기에서만 사용하세요. XWayland 앱은 Mutter 또는 KWin을 사용합니다.

| amd64 | xserver-xorg-core | |
| --- | --- | --- |
| Ubuntu / Kubuntu 24.04 | `2:21.1.12-1ubuntu1.9` | GDM / SDDM |
| Kubuntu 26.04 | `2:21.1.22-1ubuntu1.3` | SDDM |

릴리스에서 제외됩니다. 해당 Xorg 대상을 로컬에서 빌드하고 .deb가 있는 디렉터리에 Tools를 풉니다. 설치 시 sudo로 시스템 로그인 관리자 설정을 변경하며 현재 사용자에게만 효과를 켭니다. 로그인 관리자에 맞는 명령 하나만 실행하세요.

- SDDM — `bash install.sh sddm`
- GDM — `bash install.sh gdm`

재부팅 후 X11을 선택하고 `bash verify.sh`를 실행하세요. 복구하려면 같은 계정으로 이 디렉터리에서 `bash rollback.sh`를 실행하고 재부팅하세요. TTY에서도 가능합니다. Xorg를 다운그레이드하지 마세요.

### KDE Plasma Wayland · KWin

표의 패키지 버전과 정확히 일치할 때만 사용하세요. KWin 설치, 확인 및 복구 명령은 아래 Mutter와 같습니다. 대상별로 별도 디렉터리를 사용하세요. KWin은 소프트웨어 커서와 전용 일반 권한 실행 파일을 사용합니다. 앱이 직접 그리거나 버퍼를 읽을 수 없는 커서에는 효과가 없을 수 있습니다. 시스템 업데이트 후 다시 로그인하세요. 확인에 실패하면 TTY에서 복구한 후 세션과 패키지 버전을 확인하세요. 다운그레이드하지 마세요.

| Wayland | amd64 | deb |
| --- | --- | --- |
| Kubuntu 24.04 | Plasma 5.27 | kwin-wayland · kwin-common `4:5.27.11-0ubuntu3` |
| Kubuntu 26.04 | Plasma 6 | kwin-wayland · libkwin6 `4:6.6.7-0ubuntu0.1` |

### GNOME Wayland · Mutter

누르면 작아지고 드래그 중 유지되며 놓으면 돌아오는 기능은 아래 버전과 정확히 일치해야 합니다. Tools를 새 폴더에 풀고 해당 deb를 install.sh 옆에 둡니다. 일반 사용자로 실행하며 패키지 작업만 sudo를 요청합니다. 직접 다시 로그인한 뒤 확인하십시오. 같은 폴더에서 TTY로도 복구할 수 있으며 다시 로그인하면 적용됩니다. 버전이 다르면 다음 로그인부터 기본 라이브러리를 사용합니다. 강제로 다운그레이드하지 마십시오.

Ubuntu 24.04 amd64 · libmutter-14-0 `46.2-1ubuntu0.24.04.18` · gnome-shell `46.0-0ubuntu6~24.04.18`

Ubuntu 26.04 amd64 · libmutter-18-0 `50.1-0ubuntu2.6` · gnome-shell `50.1-0ubuntu1.5`

| Install | Verify | Rollback |
| --- | --- | --- |
| `bash install.sh` | `bash verify.sh` | `bash rollback.sh` |

## 빌드 및 기여

Python 3, Pillow, Inkscape가 필요하며 Linux에서는 DejaVu 글꼴도 필요합니다. Windows에서는 windres가 포함된 x64 MinGW-w64와 Inno Setup 7.1.1을 준비하고 PATH 또는 ISCC로 컴파일러를 지정하십시오. Ubuntu 의존성은 CI 절차를 참고하십시오. 루트에서 필요한 명령을 실행하면 dist/releases에 저장됩니다. 버전을 생략하면 개발판이 됩니다.

```sh
python3 scripts/check.py
python3 scripts/build.py theme --version 1.2.3
python3 scripts/build.py windows --version 1.2.3
python3 scripts/build.py linux --list-targets
python3 scripts/build.py linux --target auto --version 1.2.3
```

`platforms/linux/compositors/`에 버전별 대상, 패치, 테스트, 복구 절차를 추가합니다. `platforms/linux/common/README.md`를 참고하여 격리 환경에서 위젯이 받은 클릭을 검증합니다. 5개 언어를 동기화하십시오. 이름이 x.y.z이고 태그가 x.y.z 또는 vx.y.z인 정식 Release를 게시하면 CI가 실행됩니다.

## 허락과 예시

독립 코드는 기업 내부 사용과 소스 공개 없이 수정 바이너리 무료 공유가 가능합니다. 소스나 프로그램 판매 및 핵심 기능 과금에는 별도 서면 허락이 필요합니다. 선택적인 별도 지원은 유료로 제공할 수 있습니다. 그림에는 별도 제한이 적용됩니다. 영문 원문이 우선하며 구체적인 거래는 법률 전문가와 검토하십시오.

[LICENSE](../../LICENSE) · [NOTICE](../../NOTICE) · [CREDITS](../../CREDITS.md) · [Malsora License 1.0](../../licenses/Malsora-1.0/ko.md) · [English](../../licenses/Malsora-1.0/en.md)

- Code — LicenseRef-Malsora-1.0
- Art — CC BY-NC-SA 4.0
- ppy/osu-resources — CC BY-NC 4.0
- Docs — CC BY-SA 4.0
- Mutter / KWin — GPL-2.0-or-later

### 저작권 양식

```
Copyright © <연도, 권리자>
SPDX-License-Identifier: LicenseRef-Malsora-1.0
```

### 별도 예외 양식

당사자와 권한, 버전, 기능, 경로, 요금, 기간, 해당 조항, 조건, 서명 및 날짜를 기재합니다. 빈 양식은 허락을 부여하지 않습니다.

### 버전 기록

1.0이 첫 버전입니다.

Malsa (dm192) & contributors · AI assistance — OpenAI ChatGPT (Codex)

## 스토어와 스튜디오 (실험적)

로그인 없이 무료 작품을 검색하거나 .mochira 파일을 오프라인으로 가져올 수 있습니다. 라이브러리에서 여러 버전을 보관하고 커서와 모션을 따로 적용하거나 이전 버전으로 복원할 수 있습니다. 적용하면 데스크톱 설정이 바뀝니다. 스튜디오는 초안을 로컬에 저장하며 키프레임, 이징, 이미지, 입자, 잔상, 물결을 미리 보여 줍니다. Windows는 오버레이만 변경하며 macOS 확대는 시스템에 따라 다릅니다. Linux는 버전이 일치하는 Feedback2 패치가 필요합니다. 이전 백엔드는 기존 효과를 유지합니다. 제출에는 GitHub 로그인과 배포 권한 확인이 필요하며 매 버전을 다른 검토자가 직접 승인합니다.

[제작 가이드](../../motion/README.md) · [스토어 자체 호스팅](../../community/README.md)
