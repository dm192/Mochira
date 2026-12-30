// Each key has one value for each supported locale, in selector order.
export const languages = {
  "zh-CN": "简体中文",
  "zh-TW": "繁體中文",
  en: "English",
  ja: "日本語",
  ko: "한국어",
};
export type Lang = keyof typeof languages;
const words = {
  layersSupport:
    "Windows 多层叠加 · Linux 缩放与着色 · 空闲和取消特效仅限预览|Windows 多層疊加 · Linux 縮放與著色 · 閒置和取消特效僅限預覽|Windows layers · Linux scale and tint · Idle and cancel effects in previews only|Windows 多層表示 · Linux 拡縮と着色 · 待機・キャンセル効果はプレビューのみ|Windows 다중 레이어 · Linux 크기와 색상 · 대기 및 취소 효과는 미리 보기 전용",
  getApp: "下载 Mochira|下載 Mochira|Get Mochira|Mochira を入手|Mochira 다운로드",
  openApp:
    "在 Mochira 中安装|在 Mochira 中安裝|Install in Mochira|Mochira でインストール|Mochira에서 설치",
  opening:
    "请在浏览器中允许打开 Mochira，然后在客户端预览并确认导入。|請在瀏覽器中允許開啟 Mochira，然後在用戶端預覽並確認匯入。|Allow your browser to open Mochira. Preview and confirm the import in the app.|ブラウザで Mochira を開くことを許可し、アプリでプレビューしてからインポートしてください。|브라우저에서 Mochira 열기를 허용하고 앱에서 미리 본 후 가져오세요.",
  again: "重新打开|重新開啟|Open again|もう一度開く|다시 열기",
  copyLink: "复制安装链接|複製安裝連結|Copy install link|インストールリンクをコピー|설치 링크 복사",
  desktopOnly:
    "请在桌面电脑上用 Mochira 打开此链接。|請在桌上型電腦以 Mochira 開啟此連結。|Open this link with Mochira on a desktop computer.|パソコンの Mochira でこのリンクを開いてください。|컴퓨터에서 Mochira로 이 링크를 여세요.",
  desktopIntro:
    "在桌面上预览、安装和混搭指针主题与点按动画。|在桌面上預覽、安裝和混搭游標主題與點按動畫。|Preview, install and mix cursor themes and click animations on your desktop.|カーソルテーマとクリックアニメーションをデスクトップでプレビューし、自由に組み合わせよう。|데스크톱에서 커서 테마와 클릭 애니메이션을 미리 보고 설치하고 조합하세요.",
  previewApp: "桌面预览版|桌面預覽版|Desktop preview|デスクトッププレビュー版|데스크톱 미리 보기",
  packages: "选择平台|選擇平台|Choose a platform|プラットフォームを選択|플랫폼 선택",
  buildGuide: "查看构建指南|查看建置指南|Build from source|ビルド手順|빌드 가이드",
  notPublished:
    "暂无可下载的客户端安装包|暫無可下載的用戶端安裝套件|No client builds published yet|クライアントはまだ未公開です|아직 출시된 설치 파일이 없습니다",
  offlineList:
    "暂时无法刷新版本，请查看 GitHub Releases。|暫時無法更新版本，請查看 GitHub Releases。|Release data may be out of date. Check GitHub Releases.|更新できませんでした。GitHub Releases をご確認ください。|버전 정보를 갱신하지 못했습니다. GitHub Releases를 확인하세요.",
  setupHelp: "安装与权限|安裝與權限|Installation and permissions|インストールと権限|설치 및 권한",
  winHelp:
    "运行安装程序。便携版请解压到固定目录，在设置中注册网页唤起。|執行安裝程式。可攜版請解壓縮至固定目錄，在設定中註冊網頁連結。|Run Setup. For ZIP, extract to a permanent folder and register web links in Settings.|セットアップを実行します。ZIP 版は固定フォルダーに展開し、設定でリンクを登録します。|설치 프로그램을 실행하세요. ZIP은 고정 폴더에 풀고 설정에서 링크를 등록하세요.",
  macHelp:
    "macOS 13 及以上。将应用拖入“应用程序”。预览版仅临时签名，未经公证，系统可能阻止打开。指针替换为实验功能。|macOS 13 以上。將程式拖入「應用程式」。預覽版僅臨時簽署且未公證，系統可能阻止開啟。游標替換為實驗功能。|macOS 13+. Drag Mochira to Applications. This ad hoc signed, unnotarized preview may be blocked. Cursor replacement is experimental.|macOS 13 以降。アプリケーションへ移動します。仮署名・未公証のため起動が制限される場合があります。カーソル変更は実験的です。|macOS 13 이상. 응용 프로그램으로 옮기세요. 임시 서명된 미공증 앱으로 실행이 차단될 수 있습니다. 커서 변경은 실험적입니다.",
  linuxHelp:
    "Ubuntu / Kubuntu 24.04、26.04 使用 DEB。便携版需在设置中注册链接。合成器补丁属于独立实验功能。|Ubuntu / Kubuntu 24.04、26.04 使用 DEB。可攜版需在設定中註冊連結。合成器修補程式為獨立實驗功能。|Use DEB on Ubuntu / Kubuntu 24.04 or 26.04. Register portable links in Settings. Compositor patches are separate and experimental.|Ubuntu / Kubuntu 24.04・26.04 では DEB を使用します。ポータブル版は設定でリンクを登録します。コンポジターパッチは別途提供の実験機能です。|Ubuntu / Kubuntu 24.04, 26.04에서는 DEB를 사용하세요. 휴대용 버전은 설정에서 링크를 등록하세요. 컴포지터 패치는 별도의 실험 기능입니다.",
  faq: "无法打开 Mochira？|無法開啟 Mochira？|Mochira won’t open?|Mochira が開きませんか？|Mochira가 열리지 않나요?",
  faqText:
    "安装最新客户端并允许浏览器打开外部应用。若仍失败，可下载 .mochira 文件，在本地库中手动导入。|安裝最新用戶端並允許瀏覽器開啟外部程式。若仍失敗，可下載 .mochira 檔案並在本機收藏庫手動匯入。|Update the app and allow external links in your browser. You can also download the .mochira file and import it in your library.|最新版に更新し、ブラウザで外部アプリを許可してください。.mochira ファイルをダウンロードしてライブラリに手動で追加することもできます。|최신 앱을 설치하고 브라우저에서 외부 앱을 허용하세요. .mochira 파일을 다운로드하여 라이브러리에 직접 가져올 수도 있습니다.",
  runtime:
    "兼容性与依赖|相容性與相依套件|Compatibility and dependencies|互換性と依存関係|호환성 및 의존성",
  runtimeText:
    "作品要求更高版本时请先更新客户端。Windows 和 macOS 需安装 Python 3.10+ 及以下依赖。|作品要求更高版本時請先更新用戶端。Windows 和 macOS 需安裝 Python 3.10+ 及以下相依套件。|Update if a work requires a newer version. Windows and macOS require Python 3.10+ with these dependencies.|作品が新しいバージョンを要求する場合は更新してください。Windows と macOS は Python 3.10 以降と以下の依存関係が必要です。|더 높은 버전이 필요하면 앱을 업데이트하세요. Windows 및 macOS는 Python 3.10 이상과 다음 의존성이 필요합니다.",
  sourceCode: "源代码|原始碼|Source code|ソースコード|소스 코드",
  changes: "更新记录|更新記錄|Changelog|変更履歴|변경 내역",
  explore: "探索|探索|Explore|探す|탐색",
  saved: "我的收藏|我的收藏|Favorites|お気に入り|즐겨찾기",
  studio: "创作者中心|創作者中心|Creator hub|クリエイターセンター|크리에이터 센터",
  review: "审核队列|審核佇列|Review queue|審査待ち|검토 대기열",
  upload: "上传作品|上傳作品|Upload work|作品を投稿|작품 업로드",
  login: "登录|登入|Sign in|ログイン|로그인",
  logout: "退出登录|登出|Sign out|ログアウト|로그아웃",
  demo: "本地演示|本機示範|Local demo|ローカルデモ|로컬 데모",
  creator: "创作者|創作者|Creator|作者|크리에이터",
  reviewer: "审核员|審核員|Reviewer|審査担当|검토자",
  theme: "外观|外觀|Appearance|外観|화면 모드",
  language: "语言|語言|Language|言語|언어",
  light: "浅色|淺色|Light|ライト|라이트",
  dark: "深色|深色|Dark|ダーク|다크",
  system: "跟随系统|跟隨系統|System|システム|시스템",
  check: "棋盘格|棋盤格|Checkerboard|市松模様|체크 무늬",
  search:
    "搜索作品、标签或 ID|搜尋作品、標籤或 ID|Search works, tags or ID|作品・タグ・ID を検索|작품, 태그, ID 검색",
  featured: "社区精选|社群精選|Community pick|おすすめ|커뮤니티 추천",
  try: "按下、拖动，试试效果|按下、拖曳，試試效果|Press and drag to try|押してドラッグして体験|누르고 드래그해 보세요",
  details: "查看详情|檢視詳情|View details|詳細を見る|상세 보기",
  discover: "发现作品|探索作品|Discover|作品を探す|작품 둘러보기",
  all: "全部|全部|All|すべて|전체",
  cursor: "指针主题|游標主題|Cursors|カーソル|커서",
  motion: "点击动画|點擊動畫|Motion|アニメーション|클릭 효과",
  bundle: "组合包|組合包|Bundles|セット|번들",
  latest: "最新发布|最新發佈|Newest|新着順|최신순",
  popular: "最多下载|最多下載|Most downloaded|ダウンロード順|다운로드순",
  favorites: "最多收藏|最多收藏|Most saved|お気に入り順|즐겨찾기순",
  previous: "上一页|上一頁|Previous|前へ|이전",
  next: "下一页|下一頁|Next|次へ|다음",
  preview: "试玩|試玩|Try it|試す|미리보기",
  download: "下载|下載|Download|ダウンロード|다운로드",
  save: "收藏|收藏|Save|保存|저장",
  unsave: "取消收藏|取消收藏|Unsave|保存を解除|저장 취소",
  report: "举报|檢舉|Report|通報|신고",
  reports: "被举报|被檢舉|Reported|通報あり|신고됨",
  approve: "批准发布|核准發佈|Approve|承認|승인",
  reject: "拒绝|拒絕|Reject|却下|거절",
  remove: "下架|下架|Remove|公開停止|게시 중단",
  feature: "设为精选|設為精選|Feature|おすすめに追加|추천 설정",
  unfeature: "取消精选|取消精選|Unfeature|おすすめ解除|추천 해제",
  submit: "提交审核|提交審核|Submit for review|審査に提出|검토 요청",
  checking: "校验中|驗證中|Validating|検証中|검증 중",
  draft: "草稿|草稿|Draft|下書き|초안",
  pending: "待审核|待審核|Pending review|審査待ち|검토 대기",
  published: "已发布|已發佈|Published|公開中|게시됨",
  rejected: "已拒绝|已拒絕|Rejected|却下済み|거절됨",
  invalid: "校验失败|驗證失敗|Invalid|検証失敗|검증 실패",
  removed: "已下架|已下架|Removed|公開停止中|게시 중단됨",
  reason: "请填写原因|請填寫原因|Enter a reason|理由を入力|사유 입력",
  cancel: "取消|取消|Cancel|キャンセル|취소",
  confirm: "确认|確認|Confirm|確認|확인",
  close: "关闭|關閉|Close|閉じる|닫기",
  back: "返回|返回|Back|戻る|뒤로",
  done: "操作成功|操作成功|Done|完了|완료",
  loading: "加载中…|載入中…|Loading…|読み込み中…|불러오는 중…",
  retry: "重试|重試|Retry|再試行|다시 시도",
  error:
    "请求失败，请检查网络或作品信息|請求失敗，請檢查網路或作品資訊|Check your connection or work details|接続または作品情報を確認してください|연결 또는 작품 정보를 확인하세요",
  missing:
    "作品不存在或已下架|作品不存在或已下架|Work unavailable|作品が見つかりません|작품을 찾을 수 없습니다",
  denied:
    "请检查登录状态和权限|請檢查登入狀態和權限|Check your sign-in and permissions|ログインと権限を確認してください|로그인 및 권한 확인",
  empty: "暂无作品|暫無作品|No works here yet|まだ作品がありません|아직 작품이 없습니다",
  first:
    "用 Mochira Studio 创作并分享你的第一件作品|用 Mochira Studio 創作並分享你的第一件作品|Create and share your first work with Mochira Studio|Mochira Studio で最初の作品を作って投稿しましょう|Mochira Studio에서 첫 작품을 만들고 공유하세요",
  clear: "清除筛选|清除篩選|Clear filters|絞り込み解除|필터 초기화",
  works: "我的作品|我的作品|My works|自分の作品|내 작품",
  versions: "版本历史|版本紀錄|Versions|バージョン履歴|버전 기록",
  info: "作品信息|作品資訊|About|作品情報|작품 정보",
  license: "许可与署名|授權與署名|License & credits|ライセンスとクレジット|라이선스 및 출처",
  tech: "技术信息|技術資訊|Technical details|技術情報|기술 정보",
  requires: "最低应用版本|最低應用程式版本|Minimum app version|必要バージョン|최소 앱 버전",
  roles: "指针状态|游標狀態|Cursor roles|カーソルの種類|커서 상태",
  notes: "更新说明|更新說明|Release notes|更新内容|변경 사항",
  drop: "拖入或选择 .mochira 文件|拖入或選擇 .mochira 檔案|Drop or choose a .mochira file|.mochira をドロップまたは選択|.mochira 파일을 끌어 놓거나 선택하세요",
  consent:
    "我有权分发此作品及其素材|我有權發佈此作品及其素材|I have permission to distribute this work and its assets|作品と素材を配布する権利があります|작품과 소재를 배포할 권한이 있습니다",
  badfile:
    "文件无效或超过 50 MiB|檔案無效或超過 50 MiB|Invalid file or over 50 MiB|無効なファイルまたは50 MiB超過|잘못된 파일 또는 50 MiB 초과",
  own: "不能审核自己的作品|不能審核自己的作品|You cannot review your own work|自分の作品は審査できません|자신의 작품은 검토할 수 없습니다",
  reset: "刷新|重新整理|Refresh|更新|새로고침",
  ripple: "波纹|波紋|Ripple|波紋|물결",
  particles: "粒子|粒子|Particles|粒子|입자",
  trail: "拖尾|拖尾|Trail|軌跡|잔상",
  sprite: "贴图|貼圖|Sprite|スプライト|스프라이트",
};
export function translator(lang: Lang) {
  const index = Object.keys(languages).indexOf(lang);
  return (key: string) => words[key as keyof typeof words]?.split("|")[index] ?? key;
}
export type T = ReturnType<typeof translator>;
