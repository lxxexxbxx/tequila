/// 영어 번역표. 왼쪽은 코드에 쓴 한국어 그대로, `{0}`은 값이 들어가는 자리.
/// `{0|game|games}`는 0번 값이 1이면 앞, 아니면 뒤. 빠지거나 남은 것은 `scripts/check-translations.py`가 찾음
enum English {
    static let table: [String: String] = [
        // TequilaApp/ArchiveSheet.swift
        "일본어 (Shift-JIS): DLsite 등":
            "Japanese (Shift-JIS), e.g. DLsite",
        "한국어 (CP949)":
            "Korean (CP949)",
        "압축 파일로 게임 추가":
            "Add Game from Archive",
        "폴더 열기":
            "Open Folder",
        "다른 인코딩으로 다시 풀기":
            "Extract Again with Another Encoding",
        "파일 이름이 깨져 보이면 방금 푼 폴더를 휴지통으로 보내고 다시 풉니다":
            "If file names look garbled, this moves the extracted folder to the Trash and extracts it again",
        "취소":
            "Cancel",
        "닫기":
            "Close",
        "풀기":
            "Extract",
        "추가":
            "Add",
        "압축 파일":
            "Archive",
        "고르지 않음":
            "None selected",
        "고르기…":
            "Choose…",
        "풀 위치":
            "Extract to",
        "파일 이름 인코딩":
            "File name encoding",
        "푸는 중…":
            "Extracting…",
        "zip, 7z, rar, tar 등을 macOS 기본 bsdtar로 풉니다. 창에 압축 파일을 끌어다 놓아도 됩니다.":
            "Extracts zip, 7z, rar, tar and more with macOS's built-in bsdtar. You can also drop an archive on the window.",
        "푼 내용":
            "Extracted files",
        "\n… 외 {0}개":
            "\n… and {0} more",
        "게임 등록":
            "Add as game",
        "실행 파일(.exe)을 찾지 못했습니다. 폴더를 열어 확인한 뒤 게임 추가(⌘N)로 직접 고르세요.":
            "No .exe file was found. Open the folder to check, then pick it yourself with Add Game (⌘N).",
        "실행 파일":
            "Executable",
        "후보가 비슷해 첫 번째를 골라 두었습니다. 맞는지 확인하세요.":
            "Several files looked likely, so the first one is selected. Please check that it is the right one.",
        "제목":
            "Title",
        "보틀":
            "Bottle",
        "게임 압축 파일(zip, 7z, rar 등)을 고르세요":
            "Choose a game archive (zip, 7z, rar and so on)",
        "압축 파일이 아닙니다: {0}":
            "Not an archive: {0}",
        // TequilaApp/BottleActions.swift
        "이미 있는 보틀입니다: {0}":
            "This bottle already exists: {0}",
        "보틀 만드는 중":
            "Creating bottle",
        "{0}(으)로 바꾸는 중":
            "Switching to {0}",
        "오버라이드: {0}":
            "Overrides: {0}",
        "(없음)":
            "(none)",
        "OpenGL을 Mesa로 바꾸는 중":
            "Switching OpenGL to Mesa",
        "OpenGL을 Wine 기본으로 되돌리는 중":
            "Switching OpenGL back to Wine's own",
        "크래시 대화상자 켜는 중":
            "Turning on crash dialogs",
        "크래시 대화상자 끄는 중":
            "Turning off crash dialogs",
        "WebView2 설치 중 (몇 분 걸릴 수 있습니다)":
            "Installing WebView2 (may take a few minutes)",
        "WebView2 {0} 설치 완료":
            "WebView2 {0} installed",
        "일본어 폰트 치환 등록":
            "Setting up Japanese font substitution",
        "일본어 폰트 치환 지우기":
            "Removing Japanese font substitution",
        "prefix 초기화 중":
            "Initializing prefix",
        // TequilaApp/BottleDetailView.swift
        "상속 (설정 안 함)":
            "Inherit (not set)",
        "일본어 (ja_JP.UTF-8)":
            "Japanese (ja_JP.UTF-8)",
        "한국어 (ko_KR.UTF-8)":
            "Korean (ko_KR.UTF-8)",
        "영어 (en_US.UTF-8)":
            "English (en_US.UTF-8)",
        "중국어 간체 (zh_CN.UTF-8)":
            "Chinese, Simplified (zh_CN.UTF-8)",
        "중국어 번체 (zh_TW.UTF-8)":
            "Chinese, Traditional (zh_TW.UTF-8)",
        "설정":
            "Settings",
        "런타임":
            "Runtime",
        "기본 ({0})":
            "Default ({0})",
        "없음":
            "None",
        "{0} (설치 안 됨)":
            "{0} (not installed)",
        "렌더러":
            "Renderer",
        "{0} (이 런타임에서 안 됨)":
            "{0} (not available in this runtime)",
        "GPTK 런타임(Wine 7.7 기반)입니다. WineHQ 런타임과 prefix 형식이 달라 서로 바꿀 수 없습니다.":
            "This bottle uses a GPTK runtime (based on Wine 7.7). Its prefix format differs from WineHQ runtimes, so you cannot switch between them.",
        "DXVK 버전":
            "DXVK version",
        "Vulkan 드라이버":
            "Vulkan driver",
        "MoltenVK (런타임 내장)":
            "MoltenVK (built into the runtime)",
        "언어 (LANG)":
            "Language (LANG)",
        "일본어 폰트 치환":
            "Japanese font substitution",
        "MS 고딕·명조 등을 macOS 히라기노로 바꿔 글자가 □로 나오지 않게 합니다":
            "Replaces MS Gothic, MS Mincho and similar fonts with Hiragino from macOS so text does not show up as □",
        "OpenGL을 Mesa(zink)로":
            "Run OpenGL on Mesa (zink)",
        "Mesa {0}: OpenGL 4.5를 Vulkan(KosmicKrisp) 위에서 돌립니다":
            "Mesa {0}: runs OpenGL 4.5 on top of Vulkan (KosmicKrisp)",
        "Wine의 OpenGL은 2.1까지라 OpenGL 3.3 이상 게임이 회색 화면 뒤 꺼질 때 켭니다":
            "Wine only supports OpenGL up to 2.1. Turn this on if a game that needs OpenGL 3.3 or later quits after a gray screen",
        "크래시 대화상자":
            "Crash dialogs",
        "끄면 프로그램이 죽어도 Wine의 “프로그램 오류” 창을 띄우지 않습니다 (실행 로그에는 남음)":
            "When off, Wine does not show its “Program Error” window if a program crashes (the run log still records it)",
        "설치":
            "Install",
        "STOVE 등 웹 화면을 쓰는 런처에 필요합니다. Microsoft의 설치 프로그램(약 2MB)을 받아 돌리고, 그것이 런타임 본체를 더 받습니다":
            "Needed by launchers that use web pages, such as STOVE. Downloads and runs Microsoft's installer (about 2 MB), which then downloads the runtime itself",
        "디스크 사용량":
            "Disk usage",
        "만든 날":
            "Created",
        "이 보틀에서 게임이 실행 중이라 설정을 바꿀 수 없습니다":
            "A game is running in this bottle, so its settings cannot be changed",
        "환경변수":
            "Environment variables",
        "이 보틀의 모든 게임에 씁니다. 게임마다 다르게 하려면 게임 화면에서 정하세요.":
            "Used by every game in this bottle. To use a different value for one game, set it on that game's page.",
        "DLL 오버라이드":
            "DLL overrides",
        "흐린 줄은 렌더러가 넣는 값입니다. 같은 DLL을 직접 정하면 그 값을 씁니다.":
            "Dimmed rows are set by the renderer. If you set the same DLL yourself, your value is used.",
        "게임":
            "Game",
        "실행 중":
            "Running",
        "도구":
            "Tools",
        "drive_c 열기":
            "Open drive_c",
        "작업 관리자":
            "Task Manager",
        "레지스트리":
            "Registry",
        "탐색기":
            "Explorer",
        "모두 종료":
            "Quit All",
        "이 보틀의 wineserver -k":
            "Runs wineserver -k for this bottle",
        "터미널에서 셸 열기":
            "Open Shell in Terminal",
        "WINEPREFIX 등 이 보틀 환경과 런타임의 wine을 PATH에 넣은 셸 (tequila shell)":
            "A shell with this bottle's environment (WINEPREFIX and so on) and the runtime's wine on PATH (tequila shell)",
        "터미널에서 cmd":
            "cmd in Terminal",
        "이 보틀의 Windows 명령 프롬프트 (tequila tool cmd)":
            "This bottle's Windows command prompt (tequila tool cmd)",
        "Windows 화면에서 Steam 보기":
            "Show Steam on the Windows Desktop",
        "Wine에서 검게 나오는 윈도우용 Steam 창을 Windows 화면 안에서 보고 조작합니다":
            "Lets you see and use the Windows version of Steam, whose windows are black in Wine, inside the Windows desktop",
        "Steam을 창 없이 켜기 (-silent)":
            "Start Steam without a window (-silent)",
        "Steam을 켤 때 Windows 화면에 보이기 허용 (-cef-enable-debugging)":
            "Allow showing Steam on the Windows desktop (-cef-enable-debugging)",
        "윈도우용 Steam":
            "Steam for Windows",
        "창 없이 켜면 저장된 로그인으로 메인 창 없이 켜지고, 로그인이 필요할 때만 로그인 창이 뜹니다. Windows 화면에 보이기를 허용하면 Steam이 켜져 있는 동안 127.0.0.1:{0}이 열려 이 맥의 다른 프로그램도 Steam을 조작할 수 있습니다. 끄면 다음에 Steam을 켤 때부터 닫힙니다.":
            "Without a window, Steam starts with your saved login and no main window. The login window only appears when you need to sign in. If you allow showing it on the Windows desktop, 127.0.0.1:{0} stays open while Steam is running, so other programs on this Mac can also control Steam. After you turn this off, the port stays closed from the next time Steam starts.",
        "관리":
            "Manage",
        "prefix 초기화…":
            "Reset Prefix…",
        "보틀 삭제…":
            "Delete Bottle…",
        "{0}의 prefix를 다시 만들까요?":
            "Recreate the prefix of {0}?",
        "초기화":
            "Reset",
        "prefix(drive_c에 설치한 프로그램 포함)를 휴지통으로 보내고 새로 만듭니다. 보틀 설정, ~/games의 세이브, DXVK·폰트 치환은 다시 적용됩니다.":
            "Moves the prefix, including programs installed in drive_c, to the Trash and creates a new one. Bottle settings, saves in ~/games, DXVK and font substitution are applied again.",
        "{0} 보틀을 휴지통으로 보낼까요?":
            "Move the bottle “{0}” to the Trash?",
        "휴지통으로":
            "Move to Trash",
        "보틀과 게임 등록 {0}개 지우기":
            "Delete Bottle and {0} Game {0|Entry|Entries}",
        "보틀만 지우기":
            "Delete Bottle Only",
        "게임 파일과 ~/games/saves의 세이브는 그대로 둡니다. 같은 이름으로 다시 만들면 세이브가 연결됩니다.":
            "Game files and the saves in ~/games/saves are kept. If you create a bottle with the same name again, the saves are linked to it.",
        "{0} 실패":
            "{0}: failed",
        "{0} 완료":
            "{0}: done",
        "다운로드 {0}%":
            "Downloading {0}%",
        "보틀 만들기":
            "Create Bottle",
        "이름":
            "Name",
        "예: jp, unity, steam":
            "e.g. jp, unity, steam",
        "소문자, 숫자, _, - 만 (최대 32자)":
            "Lowercase letters, digits, _ and - only (32 characters at most)",
        "설치된 Wine 런타임이 없습니다":
            "No Wine runtime is installed",
        "처음 설정…":
            "Setup…",
        "만들기":
            "Create",
        "게임 추가":
            "Add Game",
        "비워 두면 id":
            "Uses the id if left empty",
        "게임 실행 파일(.exe)을 고르세요":
            "Choose the game's executable (.exe)",
        // TequilaApp/BottleTools.swift
        "세이브 확인·동기화":
            "Checking and syncing saves",
        "보틀 {0}에 prefix가 없습니다. prefix를 초기화하세요":
            "Bottle “{0}” has no prefix. Reset the prefix first",
        "세이브 폴더 {0}개 모두 연결됨":
            "{0} save {0|folder|folders} linked",
        "연결 안 됨: {0}":
            "Not linked: {0}",
        "prefix에 있던 {0} 내용을 세이브 폴더로 옮겼습니다":
            "Moved {0} from the prefix to the saves folder",
        "세이브 폴더에 이미 있어 prefix 쪽을 휴지통으로 보냈습니다: {0}":
            "Already in the saves folder, so the copy in the prefix was moved to the Trash: {0}",
        "wine-user.reg에서 {0}개 키를 보틀로 가져왔습니다":
            "Imported {0} {0|key|keys} from wine-user.reg into the bottle",
        "보틀의 {0}개 키를 wine-user.reg에 저장했습니다":
            "Saved {0} {0|key|keys} from the bottle to wine-user.reg",
        "레지스트리 세이브: 없음":
            "Registry saves: none",
        "레지스트리 세이브: ":
            "Registry saves: ",
        "폴더":
            "Folder",
        "비어 있음":
            "Empty",
        " 외 {0}개":
            " and {0} more",
        "prefix의 {0}가 세이브 폴더로 연결돼 있습니다":
            "{0} in the prefix {0|is|are} linked to the saves folder",
        "연결이 끊겼습니다. 연결 확인을 누르세요":
            "The link is broken. Click Check Links",
        "세이브 폴더 열기":
            "Open Saves Folder",
        "연결 확인·레지스트리 동기화":
            "Check Links and Sync Registry",
        "링크를 바로잡고, wine-user.reg의 더 새로운 레지스트리 세이브를 가져온 뒤 다시 저장합니다":
            "Repairs the links, imports newer registry saves from wine-user.reg, then saves them again",
        "세이브":
            "Saves",
        "prefix의 AppData·Saved Games·Documents는 이 폴더에 있어 보틀을 초기화·삭제해도 남습니다. 윈도우에서 가져온 세이브는 같은 위치에 넣으세요 (예: AppData/LocalLow/<회사>/<게임>).":
            "The prefix's AppData, Saved Games and Documents live in this folder, so they survive resetting or deleting the bottle. Put saves from a Windows PC in the same place (e.g. AppData/LocalLow/<company>/<game>).",
        // TequilaApp/ComponentActions.swift
        "최신":
            "latest",
        "Wine {0} {1} 설치":
            "Installing Wine {0} {1}",
        "맥용 NW.js 설치":
            "Installing NW.js for Mac",
        "NW.js {0} 준비 완료":
            "NW.js {0} is ready",
        "steamcmd 업데이트":
            "Updating steamcmd",
        "steamcmd 설치":
            "Installing steamcmd",
        "steamcmd 자체 업데이트 (처음에는 1~2분 걸립니다)":
            "steamcmd is updating itself (the first time takes 1 to 2 minutes)",
        "steamcmd 실행 실패: {0}":
            "steamcmd failed: {0}",
        "steamcmd 준비 완료":
            "steamcmd is ready",
        // TequilaApp/ComponentsView.swift
        "Wine 런타임":
            "Wine Runtimes",
        "진단":
            "Diagnostics",
        "설치된 런타임":
            "Installed runtimes",
        "설치된 런타임이 없습니다. 아래에서 설치하세요.":
            "No runtime is installed. Install one below.",
        "기본":
            "Default",
        "{0} · 보틀 {1}개{2}":
            "{0} · {1} {1|bottle|bottles}{2}",
        "기본으로":
            "Make Default",
        "휴지통으로…":
            "Move to Trash…",
        "런타임 폴더를 휴지통으로 옮깁니다":
            "Moves the runtime folder to the Trash",
        "이 런타임을 쓰는 보틀이 있어 지울 수 없습니다":
            "Bottles are using this runtime, so it cannot be removed",
        "종류":
            "Kind",
        "검증 버전 {0} 설치":
            "Install Tested Version {0}",
        "최신 설치":
            "Install Latest",
        "이 tequila로 확인한 버전입니다. 다른 버전은 목록 불러오기에서 고르세요":
            "The version tested with this Tequila. For other versions, load the list",
        "GitHub의 최신 정식 릴리스":
            "The latest stable release on GitHub",
        "목록 불러오기":
            "Load List",
        "GitHub에서 불러오는 중…":
            "Loading from GitHub…",
        "GStreamer 별도 필요":
            "Needs GStreamer separately",
        "설치됨":
            "Installed",
        "파일 후보가 여럿, CLI에서 --asset":
            "Several matching files. Use --asset in the CLI",
        "staging·devel·stable은 Gcenx/macOS_Wine_builds의 WineHQ 빌드, gptk는 Gcenx/game-porting-toolkit의 애플 Game Porting Toolkit(Wine 7.7 기반 + D3DMetal: DirectX 11/12 → Metal)입니다. 보틀마다 런타임을 고를 수 있고, 고르지 않은 보틀은 기본 런타임을 씁니다.":
            "staging, devel and stable are WineHQ builds from Gcenx/macOS_Wine_builds. gptk is Apple's Game Porting Toolkit from Gcenx/game-porting-toolkit (based on Wine 7.7, with D3DMetal: DirectX 11/12 → Metal). You can choose a runtime for each bottle. Bottles without a choice use the default runtime.",
        "gptk(애플 Game Porting Toolkit, 개발·테스트용 라이선스) 보이기":
            "Show gptk (Apple Game Porting Toolkit, licensed for development and testing)",
        "런타임 {0}을(를) 휴지통으로 옮길까요?":
            "Move the runtime “{0}” to the Trash?",
        "설치된 NW.js가 없습니다":
            "NW.js is not installed",
        "사용 중":
            "In use",
        "최신 안정 버전 설치":
            "Install Latest Stable Version",
        "최신 안정 버전으로 업데이트":
            "Update to Latest Stable Version",
        "맥용 NW.js":
            "NW.js for Mac",
        "RPG Maker MV/MZ처럼 nw.dll·package.json이 있는 게임을 Wine 없이 실행할 때 씁니다. nwjs.io에서 받고 체크섬을 확인합니다.":
            "Runs games that ship with nw.dll and package.json, such as RPG Maker MV/MZ games, without Wine. Downloaded from nwjs.io and checked against its checksum.",
        "업데이트":
            "Update",
        "Steam 게임 받기(⌥⌘N)를 처음 쓸 때 자동으로 설치되므로 따로 설치하지 않아도 됩니다.":
            "Installed automatically the first time you use Download Steam Game (⌥⌘N), so you do not need to install it yourself.",
        "Steam 계정":
            "Steam account",
        "계정 이름 (영문, 숫자, _)":
            "Account name (letters, digits, _)",
        "터미널에서 로그인":
            "Sign In in Terminal",
        "로그인":
            "Sign in",
        "터미널이 열리면 비밀번호와 Steam Guard를 직접 입력하세요 (앱은 비밀번호를 받지 않습니다). 입력은 화면에 보이지 않으니 입력 소스를 영문(ABC)으로 두세요. 받기에 쓰는 계정은 받기 화면에서 정합니다.":
            "When Terminal opens, type your password and Steam Guard code there (the app never receives your password). Nothing appears while you type, so make sure your keyboard is set to English (ABC). You choose the account for downloads in the download window.",
        "점검 중…":
            "Checking…",
        "실행 환경 점검":
            "System check",
        "다시 점검":
            "Check Again",
        "CLI의 tequila doctor와 같습니다. 런타임, Rosetta 2, 디스크 공간, 보틀 상태를 확인합니다.":
            "Same as tequila doctor in the CLI. Checks runtimes, Rosetta 2, disk space and bottles.",
        // TequilaApp/FirstRunSheet.swift
        "Tequila 처음 설정":
            "Set Up Tequila",
        "윈도우 게임을 돌릴 준비를 합니다. 순서대로 진행하세요. 인터넷 연결이 필요합니다.":
            "Gets your Mac ready to run Windows games. Go through the steps in order. You need an internet connection.",
        "진단 다시 하기":
            "Check Again",
        "게임 추가…":
            "Add Game…",
        "완료":
            "Done",
        "나중에":
            "Later",
        "Wine은 인텔(x86_64) 프로그램이라 Apple Silicon 맥에서는 Rosetta 2가 있어야 합니다":
            "Wine is an Intel (x86_64) program, so Apple Silicon Macs need Rosetta 2 to run it",
        "설치하는 중…":
            "Installing…",
        "Rosetta 2 설치":
            "Install Rosetta 2",
        "관리자 암호 창이 뜹니다":
            "macOS will ask for an administrator password",
        "1단계":
            "Step 1",
        "설치하지 못했습니다: {0}. 터미널에서 직접 실행해도 됩니다: softwareupdate --install-rosetta --agree-to-license":
            "Could not install it: {0}. You can also run this in Terminal: softwareupdate --install-rosetta --agree-to-license",
        "wine-staging {0}을 받습니다 (수백 MB, 이 tequila로 확인한 버전)":
            "Downloads wine-staging {0} (several hundred MB, the version tested with this Tequila)",
        "설치됨: {0}":
            "Installed: {0}",
        "wine-staging {0} 설치":
            "Install wine-staging {0}",
        "2단계":
            "Step 2",
        "게임을 넣을 윈도우 환경(C: 드라이브)입니다. 하나로 여러 게임을 돌릴 수 있습니다":
            "A Windows environment (C: drive) to put games in. One bottle can run many games",
        "있음: {0}":
            "Found: {0}",
        "일본어 게임용 (일본어 로캘·폰트)":
            "For Japanese games (Japanese locale and fonts)",
        "렌더러: {0}":
            "Renderer: {0}",
        "DXVK {0} + KosmicKrisp (DirectX 9~11, Unity·Unreal 등)":
            "DXVK {0} + KosmicKrisp (DirectX 9 to 11, Unity, Unreal and so on)",
        "wined3d (macOS 26 미만이라 DXVK 3.2를 쓸 수 없음)":
            "wined3d (DXVK 3.2 needs macOS 26 or later)",
        "3단계":
            "Step 3",
        "명령줄 도구 tequila (선택)":
            "Command-line tool tequila (optional)",
        "터미널에서 tequila를 쓸 수 있습니다":
            "You can use tequila in Terminal",
        "터미널에서도 쓰려면 ~/.local/bin에 연결하고 ~/.zprofile에 PATH를 넣습니다":
            "To use it in Terminal too, this links it into ~/.local/bin and adds that to PATH in ~/.zprofile",
        "명령줄 도구 설치":
            "Install Command-Line Tool",
        "설치했습니다. ~/.zprofile에 PATH를 넣었으니 새 터미널 창부터 쓸 수 있습니다":
            "Installed. PATH was added to ~/.zprofile, so it works in new Terminal windows",
        "설치했습니다":
            "Installed",
        "설치하지 못했습니다: {0}":
            "Could not install it: {0}",
        "이 앱에는 CLI가 들어 있지 않습니다 (swift build로 띄운 개발용 실행)":
            "This app does not include the CLI (development build started with swift build)",
        "4단계 (선택)":
            "Step 4 (optional)",
        // TequilaApp/GameDetailView.swift
        "검게 나오는 Steam 창을 여기서 보고 로그인합니다":
            "See the Steam windows that show up black, and sign in here",
        "기다리기 취소":
            "Stop Waiting",
        "강제 종료":
            "Force Quit",
        "종료":
            "Quit",
        "실행":
            "Play",
        "정상 종료":
            "Exited normally",
        "종료 코드 {0}":
            "Exit code {0}",
        "{0} (없음)":
            "{0} (missing)",
        "실행 방식":
            "Run with",
        "exe 옆에 nw.dll과 package.json이 있는 게임(RPG Maker MV/MZ 등)만 NW.js로 실행할 수 있습니다":
            "Only games with nw.dll and package.json next to the exe (such as RPG Maker MV/MZ) can run with NW.js",
        "맥용 NW.js가 아직 없습니다":
            "NW.js for Mac is not installed yet",
        "NW.js 설치":
            "Install NW.js",
        "바꾸기…":
            "Change…",
        "게임 폴더 열기":
            "Open Game Folder",
        "등록 해제…":
            "Remove from List…",
        "게임 환경변수·DLL·실행 인자":
            "Game environment variables, DLLs and arguments",
        "{0}에서 켜지는 게임에는 적용되지 않습니다. 보틀 설정을 쓰세요":
            "These do not apply to games started from {0}. Use the bottle settings instead",
        "보틀 설정 열기":
            "Open Bottle Settings",
        "게임 환경변수":
            "Game environment variables",
        "보틀 환경변수보다 우선합니다.":
            "These take priority over the bottle's environment variables.",
        "게임 DLL 오버라이드":
            "Game DLL overrides",
        "보틀·렌더러 설정보다 우선합니다. 게임 폴더에 넣은 DLL(모드 등)을 쓰려면 n,b로 정하세요.":
            "These take priority over the bottle and renderer settings. To use DLLs placed in the game folder (mods and so on), choose n,b.",
        "실행 로그":
            "Run logs",
        "아직 없습니다":
            "None yet",
        "보기":
            "View",
        "{0} 등록을 해제할까요?":
            "Remove {0} from the list?",
        "등록 해제":
            "Remove from List",
        "게임 목록에서만 지웁니다. 게임 파일과 세이브는 그대로 둡니다.":
            "This only removes it from the game list. Game files and saves are kept.",
        "Steam 로그인이 끝나면 실행합니다 · {0}":
            "Starts after you sign in to Steam · {0}",
        "실행 중 · {0} · PID {1}":
            "Running · {0} · PID {1}",
        "아직 실행하지 않음":
            "Not played yet",
        "마지막 실행 {0}":
            "Last played {0}",
        "새 실행 파일(.exe, .bat, .msi)을 고르세요":
            "Choose the new executable (.exe, .bat or .msi)",
        "새로 고침":
            "Refresh",
        "다른 앱으로 열기":
            "Open in Another App",
        // TequilaApp/ImportSheet.swift
        "윈도우에서 가져오기":
            "Importing from Windows",
        "게임 파일 {0}개 복사":
            "{0} game {0|file|files} copied",
        "세이브 파일 {0}개":
            "{0} save {0|file|files}",
        "게임 폴더 안 세이브 {0}개":
            "{0} {0|save|saves} inside the game folder",
        "{0}개 새것으로 교체":
            "{0} replaced with newer ones",
        "이미 있어 건너뜀 {0}개":
            "{0} skipped (already there)",
        "레지스트리 키 {0}개":
            "{0} registry {0|key|keys}",
        "이미 있는 레지스트리 키 {0}개 건너뜀":
            "{0} existing registry {0|key|keys} skipped",
        "이미 등록됨":
            "Already added",
        "등록함":
            "Added",
        " (맥용 NW.js로 실행)":
            " (runs with NW.js for Mac)",
        "  주의: {0}":
            "  Note: {0}",
        "추가 세이브 파일 {0}개":
            "{0} extra save {0|file|files}",
        "가져오기":
            "Import",
        "이 보틀에서 다른 작업이 진행 중입니다":
            "Another task is running in this bottle",
        "이 보틀에서 게임이 실행 중입니다. 끈 뒤에 가져오세요":
            "A game is running in this bottle. Quit it before importing",
        "전송 폴더":
            "Transfer folder",
        "윈도우 쪽이 더 새로운 파일·레지스트리는 바꾸기":
            "Replace files and registry keys that are newer on the Windows PC",
        "바뀌는 기존 파일은 휴지통으로 보냅니다. 끄면 이미 있는 것은 건너뜁니다":
            "Replaced files are moved to the Trash. When off, anything that already exists is skipped",
        "윈도우에서 tequila-export.ps1로 만든 폴더(manifest.json이 있는 폴더)를 고르세요. 게임은 ~/games로, 세이브는 ~/games/saves/<보틀>로 복사합니다. 여러 번 해도 안전합니다.":
            "Choose the folder made by tequila-export.ps1 on Windows (it contains manifest.json). Games are copied to ~/games and saves to ~/games/saves/<bottle>. It is safe to do this more than once.",
        "전송 폴더를 살펴보는 중…":
            "Reading the transfer folder…",
        "게임 폴더":
            "Game folder",
        "등록":
            "Register",
        "이미 등록됨 ({0})":
            "Already added ({0})",
        "찾지 못함, 나중에 게임 추가로":
            "Not found, add it later with Add Game",
        "등록하지 않음":
            "Do not add",
        "세이브 {0}곳":
            "{0} save {0|location|locations}",
        "게임 폴더 안 세이브 {0}곳":
            "{0} save {0|location|locations} inside the game folder",
        " ({0}개는 보틀에 이미 있음{1})":
            " ({0} already in the bottle{1})",
        ": 덮어씀":
            ": overwrite",
        ": 건너뜀":
            ": skip",
        "전송 폴더에서 {0}개 항목을 찾지 못했습니다":
            "{0} {0|item|items} listed in the transfer folder could not be found",
        "{0} 게임은 대개 DXVK 보틀이 필요합니다":
            "{0} games usually need a DXVK bottle",
        "게임에 묶이지 않은 세이브 {0}곳도 세이브 폴더로 복사합니다":
            "{0} save {0|location|locations} not tied to a game will also be copied to the saves folder",
        "전송 폴더에 가져올 것이 없습니다":
            "There is nothing to import in the transfer folder",
        "가져오기 실패":
            "Import failed",
        "가져오기 완료":
            "Import finished",
        "가져오는 중…":
            "Importing…",
        "{0} (이미 있음: 없는 파일만 복사)":
            "{0} (already there: copies only missing files)",
        "{0} (새로 복사)":
            "{0} (new copy)",
        "{0} (이 맥에 있음)":
            "{0} (on this Mac)",
        "전송 폴더에 없음, {0}에 두면 등록됩니다":
            "Not in the transfer folder. Put it in {0} to add it",
        "윈도우에서 만든 전송 폴더(manifest.json이 있는 폴더)를 고르세요":
            "Choose the transfer folder made on Windows (it contains manifest.json)",
        // TequilaApp/Library.swift
        "Steam에서 켜는 중입니다":
            "Starting through Steam",
        "Steam 상태 확인 중":
            "Checking Steam",
        // TequilaApp/OverrideEditors.swift
        "지우기":
            "Remove",
        "WINEDLLOVERRIDES는 DLL 오버라이드·렌더러 설정과 합쳐집니다 (같은 DLL은 이 값이 이김). 아래 DLL 오버라이드를 권장합니다":
            "WINEDLLOVERRIDES is merged with the DLL overrides and renderer settings (this value wins for the same DLL). We recommend using DLL overrides below",
        "WINEPREFIX를 바꾸면 이 보틀의 prefix 대신 다른 경로를 씁니다":
            "Changing WINEPREFIX makes games use another path instead of this bottle's prefix",
        "직접 바꾼 값 사용":
            "Using your own value",
        "레시피":
            "Recipe",
        "n,b: 게임 폴더 것 먼저":
            "n,b: game folder first",
        "n: 게임 폴더 것만":
            "n: game folder only",
        "b: Wine 것만":
            "b: Wine only",
        "b,n: Wine 것 먼저":
            "b,n: Wine first",
        "끔: 불러오지 않음":
            "Off: do not load",
        "{0} (렌더러 {1})":
            "{0} (renderer {1})",
        "끔":
            "Off",
        "DLL 이름 (예: d3d9, xinput1_3)":
            "DLL name (e.g. d3d9, xinput1_3)",
        "실행 인자":
            "Arguments",
        "예: -windowed \"-name=두 단어\"":
            "e.g. -windowed \"-name=two words\"",
        // TequilaApp/RecipeActions.swift
        "설치된 게임을 확인하지 못했습니다: {0}":
            "Could not check installed games: {0}",
        "켜기 전에 준비할 것이 있습니다: {0}":
            "Some things are needed before it can start: {0}",
        "바탕화면에 추가했습니다.":
            "Added to the desktop.",
        "{0} 보틀에서 다른 작업을 하고 있습니다. 끝난 뒤 다시 눌러 주세요":
            "The bottle {0} is busy with another task. Try again when it is finished",
        "게임이 돌고 있습니다 ({0}). 게임을 끈 뒤 다시 눌러 주세요":
            "A game is running ({0}). Quit it and try again",
        "이 레시피에는 macOS {0} 이상이 필요합니다. 게임 상세 화면에서 레시피를 끄면 지금 설정으로 켤 수 있습니다":
            "This recipe needs macOS {0} or later. You can turn the recipe off on the game's page and start it with the current settings",
        "필요한 것이 다 있습니다":
            "Everything needed is in place",
        "{0} 준비 중":
            "Preparing {0}",
        "Wine 런타임이 없습니다. 처음 설정을 먼저 하세요":
            "There is no Wine runtime. Run Setup first",
        "{0} 설치에는 macOS {1} 이상이 필요합니다":
            "Installing {0} needs macOS {1} or later",
        "{0} 설치 중":
            "Installing {0}",
        "설치했습니다. 창이 뜨면 로그인하세요.":
            "Installed. Sign in when the window appears.",
        // TequilaApp/RecipeViews.swift
        "확인한 버전은 DXVK {0}, 지금은 {1}입니다.":
            "Tested with DXVK {0}. You have {1}.",
        "이 게임을 켜려면 다음이 필요합니다.":
            "This game needs the following before it can start.",
        "이 보틀에서 다른 작업을 하고 있습니다":
            "This bottle is busy with another task",
        "이대로 켜기":
            "Start Anyway",
        "이대로 쓰기":
            "Keep This",
        "바꾸기":
            "Change",
        "다시 시도":
            "Try Again",
        "준비하기":
            "Prepare",
        "{0} 설치":
            "Install {0}",
        "확인한 설치 파일과 다릅니다. {0}가 새 버전을 냈을 수 있습니다.":
            "This is not the installer we tested. {0} may have released a new version.",
        "그만두기":
            "Stop",
        "계속":
            "Continue",
        "받을 것":
            "Downloads",
        "이미 있는 \"{0}\" 보틀에 설치합니다. 그 보틀에서 켜져 있는 프로그램은 끕니다.":
            "Installs into the existing bottle \"{0}\". Programs running in that bottle will be closed.",
        "\"{0}\" 보틀을 새로 만듭니다. Steam과는 따로 돕니다.":
            "Creates a new bottle, \"{0}\". It runs separately from Steam.",
        "설치 창이 뜨면 직접 누르세요. 로그인은 설치가 끝나면 {0} 창에서 합니다.":
            "When the installer window appears, click through it yourself. After installation, sign in in the {0} window.",
        "숨기기":
            "Hide",
        "설치는 계속됩니다":
            "Installation continues in the background",
        "받기":
            "Download",
        "확인된 설정 쓰기":
            "Use tested settings",
        "이 게임의 레시피를 찾을 수 없습니다 ({0}). 앱을 업데이트하거나 레시피를 끄세요":
            "The recipe for this game could not be found ({0}). Update the app or turn the recipe off",
        "앱에 들어 있는, 실제로 켜 본 설정입니다. 끄면 값과 준비 확인을 쓰지 않습니다. 켜는 방법은 그대로입니다.":
            "Settings built into the app that were tested by actually running the game. When off, its values and checks are not used. How the game starts stays the same.",
        "이 게임에는 확인된 설정이 있습니다. 직접 넣은 값 중 다른 것은 그대로 두고 먼저 씁니다.":
            "There are tested settings for this game. Values you set yourself that differ are kept and used first.",
        "레시피 사용":
            "Use Recipe",
        "확인한 기기":
            "Tested on",
        "이 기기에서는 아직 확인하지 않았습니다":
            "Not tested on this Mac model yet",
        "알아 둘 것":
            "Good to know",
        "이 레시피에는 macOS {0} 이상이 필요합니다":
            "This recipe needs macOS {0} or later",
        "빠진 것: {0}":
            "Missing: {0}",
        "준비하기…":
            "Prepare…",
        "확인한 버전은 DXVK {0}, 지금은 {1}입니다":
            "Tested with DXVK {0}. You have {1}",
        // TequilaApp/RendererChoices.swift
        "wined3d: DX9 이하, 2D 게임":
            "wined3d: DX9 and older, 2D games",
        "DXVK: DX10/11 (Unity, Unreal 등)":
            "DXVK: DX10/11 (Unity, Unreal and so on)",
        "D3DMetal: DX11/12 (애플 GPTK)":
            "D3DMetal: DX11/12 (Apple GPTK)",
        // TequilaApp/SteamActions.swift
        "준비 중":
            "Preparing",
        "로그인 필요":
            "Sign-in needed",
        "취소됨":
            "Canceled",
        "실패":
            "Failed",
        "다른 게임을 받는 중입니다. 끝난 뒤에 받으세요":
            "Another game is downloading. Try again when it is finished",
        "보틀이 없습니다: {0}":
            "No such bottle: {0}",
        "앱 {0}":
            "App {0}",
        "steamcmd를 받습니다":
            "Downloading steamcmd",
        "상점 정보에 윈도우 버전이 없습니다":
            "The store page does not list a Windows version",
        "받기를 마치지 못했습니다 (steamcmd 종료 코드 {0}){1}":
            "The download did not finish (steamcmd exit code {0}){1}",
        " (빌드 {0})":
            " (build {0})",
        "받기 완료{0}":
            "Download finished{0}",
        "받기 완료{0}. 이미 등록된 게임입니다: {1}":
            "Download finished{0}. This game is already added: {1}",
        "받기 완료{0}. {1} 보틀에 등록했습니다: {2}":
            "Download finished{0}. Added to the bottle {1}: {2}",
        "받기 완료{0}. 실행 파일(.exe)을 찾지 못해 등록하지 않았습니다. 게임 추가로 직접 등록하세요":
            "Download finished{0}. No .exe file was found, so it was not added. Add it yourself with Add Game",
        "받기 완료{0}. 실행 파일 후보가 여러 개라 등록하지 않았습니다. 게임 추가로 직접 고르세요:\n":
            "Download finished{0}. There are several possible executables, so it was not added. Choose one yourself with Add Game:\n",
        "받기 완료{0}. 등록 실패: {1}":
            "Download finished{0}. Could not add it: {1}",
        // TequilaApp/SteamViewerActions.swift
        "Steam 설치 중":
            "Installing Steam",
        "SteamSetup.exe 받는 중":
            "Downloading SteamSetup.exe",
        "Steam이 90초 안에 꺼지지 않았습니다. Steam 창을 닫거나 보틀의 '모두 종료'로 끈 뒤 다시 켜세요":
            "Steam did not quit within 90 seconds. Close the Steam window or use Quit All on the bottle's page, then start it again",
        // TequilaApp/SteamViews.swift
        "appid 또는 상점 주소":
            "App ID or store link",
        "1234560 또는 store.steampowered.com/app/…":
            "1234560 or store.steampowered.com/app/…",
        "확인":
            "OK",
        "상점 정보 확인 중…":
            "Checking the store page…",
        "업데이트할 폴더":
            "Folder to update",
        "받을 폴더":
            "Download to",
        "Steam 게임 받기":
            "Download Steam Game",
        "Steam 맥용 steamcmd로 윈도우 빌드만 받습니다. 게임 안에서 Steam 연결(업적·클라우드)은 되지 않고, Steam 클라이언트가 꼭 있어야 하는 게임은 실행되지 않습니다.":
            "Downloads only the Windows build with Steam's steamcmd for Mac. Steam features in the game (achievements, cloud saves) do not work, and games that require the Steam client will not start.",
        "받은 뒤 게임으로 등록":
            "Add as a game after downloading",
        "보틀이 없어 받기만 합니다. 보틀을 만든 뒤 게임 추가로 등록하세요":
            "There is no bottle, so this only downloads the game. Create a bottle, then add it with Add Game",
        "받은 파일 전체 검사 (깨진 파일 복구)":
            "Verify all downloaded files (repairs damaged files)",
        "저장된 로그인 정보로 받습니다. 처음이거나 만료됐으면 터미널을 열어 직접 로그인하게 안내합니다. 비밀번호는 앱이 받지 않습니다.":
            "Uses your saved login. The first time, or when it has expired, Terminal opens so you can sign in yourself. The app never receives your password.",
        "다른 게임을 받는 중입니다. 끝난 뒤에 받을 수 있습니다":
            "Another game is downloading. You can start this one when it is finished",
        "새로 받기":
            "New download",
        "steamcmd 준비·로그인 중…":
            "Preparing steamcmd and signing in…",
        "등록할 보틀":
            "Add to bottle",
        "{0}. 터미널에서 직접 로그인한 뒤 다시 받으세요.":
            "{0}. Sign in yourself in Terminal, then download again.",
        "비밀번호 입력은 화면에 보이지 않습니다. 입력 소스를 영문(ABC)으로 두고 입력하세요. Steam Guard 코드를 묻거나 휴대폰 Steam 앱에 승인 요청이 오면 처리하세요.":
            "Your password does not appear while you type it. Set your keyboard to English (ABC) first. If you are asked for a Steam Guard code or get a request in the Steam mobile app, respond to it.",
        "다시 받기":
            "Download Again",
        "취소했습니다. 다시 받으면 받은 부분부터 이어 받습니다.":
            "Canceled. If you download again, it continues from where it stopped.",
        "게임으로 가기":
            "Go to Game",
        "steamcmd 출력":
            "steamcmd output",
        "전체 로그":
            "Full Log",
        // TequilaApp/TequilaApp.swift
        "새 버전 확인…":
            "Check for New Version…",
        "압축 파일로 게임 추가…":
            "Add Game from Archive…",
        "보틀 만들기…":
            "Create Bottle…",
        "Steam 게임 받기…":
            "Download Steam Game…",
        "윈도우에서 가져오기…":
            "Import from Windows…",
        "게임·보틀 관리 (Tequila 창)":
            "Manage Games and Bottles (Tequila Window)",
        "보틀이 없습니다. 보틀을 먼저 만드세요 (⇧⌘N)":
            "There is no bottle. Create one first (⇧⌘N)",
        "압축 파일, exe, 전송 폴더가 아닙니다: {0}":
            "Not an archive, exe or transfer folder: {0}",
        "게임 검색":
            "Search games",
        "Steam 받기":
            "Steam Downloads",
        "처음 설정이 필요합니다":
            "Setup needed",
        "Wine 런타임을 받고 보틀을 만들면 게임을 추가할 수 있습니다":
            "Download a Wine runtime and create a bottle, then you can add games",
        "게임이나 보틀을 고르세요":
            "Select a Game or Bottle",
        "왼쪽 목록에서 고르거나 + 로 게임 추가·보틀 만들기·Steam 게임 받기. 압축 파일이나 exe를 창에 끌어다 놓아도 됩니다":
            "Pick one from the list on the left, or use + to add a game, create a bottle or download a Steam game. You can also drop an archive or exe on the window",
        // TequilaApp/UpdateActions.swift
        "앱의 버전 번호를 알 수 없어 새 버전을 확인하지 못했습니다":
            "Could not check for a new version because the app's version number is unknown",
        "새 버전이 나왔습니다":
            "A new version is available",
        "Tequila {0} (지금 쓰는 버전 {1})":
            "Tequila {0} (you have {1})",
        "최신 버전입니다 ({0})":
            "You have the latest version ({0})",
        "새 버전을 확인하지 못했습니다. 인터넷 연결을 확인하고 다시 해 보세요.\n{0}":
            "Could not check for a new version. Check your internet connection and try again.\n{0}",
        // TequilaApp/WindowsDesktopView.swift
        "Steam을 끄고 창 보기를 켠 채로 다시 켤까요?":
            "Quit Steam and start it again with window viewing on?",
        "Steam 다시 켜기":
            "Restart Steam",
        "Windows 화면에 Steam을 보이려면 Steam을 원격 디버깅을 켠 채로 켜야 합니다. Steam에 정상 종료를 요청하고, 꺼지면 바로 다시 켭니다. 로그인은 보통 자동으로 다시 됩니다.":
            "To show Steam on the Windows desktop, Steam has to be started with remote debugging on. This asks Steam to quit normally and starts it again right after. You are usually signed in again automatically.",
        "화면 기록 권한이 필요합니다":
            "Screen Recording Permission Needed",
        "STOVE 같은 클라이언트 창을 Windows 화면 안에 보이려면 Tequila가 그 창 화면을 받아야 합니다. 시스템 설정 › 개인정보 보호 및 보안 › 화면 및 시스템 오디오 녹음의 위쪽 목록(아래쪽 \u{2018}시스템 오디오만 녹음\u{2019}이 아님)에서 Tequila를 켠 뒤 Tequila를 다시 여세요. 이미 켜져 있으면 −로 지우고 +로 다시 추가하세요.":
            "To show windows from clients such as STOVE inside the Windows desktop, Tequila has to capture them. Go to System Settings › Privacy & Security › Screen & System Audio Recording, turn on Tequila in the upper list (not \u{2018}System Audio Recording Only\u{2019} below), then reopen Tequila. If it is already on, remove it with − and add it again with +.",
        "시스템 설정 열기":
            "Open System Settings",
        "Steam을 다시 켜는 중…":
            "Restarting Steam…",
        "꺼지기를 기다린 뒤 창 보기를 켠 채로 켭니다.":
            "Waits for Steam to quit, then starts it with window viewing on.",
        "Steam(윈도우)이 아직 없습니다":
            "Steam for Windows Is Not Installed Yet",
        "{0} 보틀에 Valve의 SteamSetup.exe로 윈도우용 Steam을 설치합니다. 보틀이 없으면 DXVK로 새로 만듭니다. 설치 뒤 Steam이 켜지면 여기에 로그인 창이 뜹니다.":
            "Installs Steam for Windows into the bottle “{0}” with Valve's SteamSetup.exe. If the bottle does not exist, it is created with DXVK. When Steam starts after installation, the login window appears here.",
        "Steam 설치":
            "Install Steam",
        "Tequila 열기":
            "Open Tequila",
        "Steam이 꺼져 있습니다":
            "Steam Is Not Running",
        "Steam을 켜면 로그인 창이나 라이브러리가 여기에 창으로 뜹니다.":
            "When you start Steam, its login window or library opens here.",
        "Steam 켜기":
            "Start Steam",
        "Steam이 창 보기 없이 켜져 있습니다":
            "Steam Is Running without Window Viewing",
        "이 보틀에서 게임이 실행 중입니다. 게임을 끈 뒤 Steam을 다시 켜세요.":
            "A game is running in this bottle. Quit the game, then restart Steam.",
        "Steam을 원격 디버깅을 켠 채로 다시 켜야 화면이 보입니다.":
            "Steam has to be restarted with remote debugging on before it can be shown.",
        "Steam 다시 켜기…":
            "Restart Steam…",
        "Steam을 업데이트하는 중":
            "Updating Steam",
        "Steam 화면을 가져오지 못했습니다":
            "Could Not Get the Steam Windows",
        "Steam이 창 없이 켜져 있습니다":
            "Steam Is Running without a Window",
        "작업 표시줄의 Steam이나 바탕화면의 Steam 아이콘으로 창을 엽니다.":
            "Open its window from Steam in the taskbar or the Steam icon on the desktop.",
        "Steam 열기":
            "Open Steam",
        "최소화":
            "Minimize",
        "이전 크기로":
            "Restore",
        "최대화":
            "Maximize",
        "창 숨기기 (Steam은 계속 켜져 있습니다)":
            "Hide window (Steam keeps running)",
        "크기 조절":
            "Resize",
        "Tequila: 보틀 {0}":
            "Tequila: Bottle “{0}”",
        "{0} 설치…":
            "Install {0}…",
        "게임 추가 / 보틀 만들기 / Steam 게임 받기 / 윈도우에서 가져오기":
            "Add a game, create a bottle, download a Steam game or import from Windows",
        "시작":
            "Start",
        "Tequila (게임·보틀 관리)":
            "Tequila (manage games and bottles)",
        "{0} (실행 중: 맥 창으로 떠 있습니다)":
            "{0} (running in its own Mac window)",
        "{0} 끝내기":
            "Quit {0}",
        "Steam 로그인됨":
            "Signed in to Steam",
        "Steam 로그인 중":
            "Signing in to Steam",
        "Steam 꺼짐":
            "Steam is off",
        "Steam 없음":
            "Steam not installed",
        "등록된 게임이 없습니다. Tequila에서 게임을 추가하세요.":
            "No games yet. Add one in Tequila.",
        "찾는 게임이 없습니다":
            "No matching games",
        "열기":
            "Open",
        "라이브러리":
            "Library",
        "상점":
            "Store",
        "다시 켜기…":
            "Restart…",
        "끄기":
            "Quit",
        "게임 창은 맥 창으로 따로 뜹니다":
            "Games open in their own Mac window",
        // TequilaKit/Bottle/BottleActivity.swift
        "돌고 있는 프로그램을 확인하지 못했습니다 (ps 종료 코드 {0})":
            "Could not check which programs are running (ps exit code {0})",
        "보틀 {0}의 프로그램이 30초 안에 꺼지지 않았습니다. 잠시 뒤 다시 해 보세요":
            "Programs in the bottle “{0}” did not quit within 30 seconds. Try again in a moment",
        // TequilaKit/Bottle/BottleHelpers.swift
        "레지스트리 쓰기 실패 (reg 종료 코드 {0}): {1}":
            "Could not write to the registry (reg exit code {0}): {1}",
        "WebView2가 설치되지 않았습니다 (설치 프로그램 종료 코드 {0}). 인터넷 연결을 확인하고 다시 해 보세요":
            "WebView2 was not installed (installer exit code {0}). Check your internet connection and try again",
        // TequilaKit/Bottle/BottleManager.swift
        "보틀 {0}의 렌더러 {1}는 런타임 {2}에서 쓸 수 없습니다. D3DMetal은 gptk 런타임에서만 됩니다 (`tequila renderer {3} wined3d`로 바꾸세요)":
            "The renderer {1} of the bottle “{0}” cannot be used with the runtime “{2}”. D3DMetal only works with gptk runtimes (switch with `tequila renderer {3} wined3d`)",
        "보틀 {0}의 DXVK가 쓰는 KosmicKrisp {1}이 없습니다. `tequila renderer {2} dxvk --dxvk-version {3}`로 다시 받으세요":
            "KosmicKrisp {1}, used by DXVK in the bottle “{0}”, is missing. Download it again with `tequila renderer {2} dxvk --dxvk-version {3}`",
        "prefix 초기화 중 ({0}, wineboot --init)…":
            "Initializing prefix ({0}, wineboot --init)…",
        "prefix 초기화 실패 (wineboot 종료 코드 {0}, wineserver -w 종료 코드 {1})\n{2}":
            "Could not initialize the prefix (wineboot exit code {0}, wineserver -w exit code {1})\n{2}",
        "보틀 {0}에서 Wine이 실행 중이라 레지스트리 세이브를 가져오지 못했습니다. 게임을 끄고 `tequila saves {1}`을 실행하세요":
            "Wine is running in the bottle “{0}”, so registry saves could not be imported. Quit the game and run `tequila saves {1}`",
        "prefix를 휴지통으로 옮겼습니다":
            "Moved the prefix to the Trash",
        "prefix 초기화 중 (wineboot --init)…":
            "Initializing prefix (wineboot --init)…",
        "\n(전체 로그: {0})":
            "\n(full log: {0})",
        // TequilaKit/Bottle/BottleOperations.swift
        "D3DMetal은 gptk 런타임에서만 쓸 수 있습니다. --runtime으로 gptk 런타임을 고르세요":
            "D3DMetal only works with gptk runtimes. Choose a gptk runtime with --runtime",
        "보틀 생성 완료: {0}":
            "Bottle created: {0}",
        "렌더러를 DXVK로 바꿉니다":
            "Switching the renderer to DXVK",
        "렌더러를 D3DMetal로 바꿉니다":
            "Switching the renderer to D3DMetal",
        "렌더러가 dxvk라 DXVK DLL을 다시 복사합니다":
            "The renderer is dxvk, so the DXVK DLLs are copied again",
        "OpenGL이 Mesa라 Mesa DLL을 다시 넣습니다":
            "OpenGL uses Mesa, so the Mesa DLLs are added again",
        "일본어 폰트 치환을 다시 등록합니다":
            "Setting up Japanese font substitution again",
        "초기화 완료: {0}":
            "Reset finished: {0}",
        "DXVK {0} 사용 (이미 받음)":
            "Using DXVK {0} (already downloaded)",
        "다운로드 완료":
            "Download finished",
        "sha256 일치: {0}":
            "sha256 matches: {0}",
        "sha256 (API digest 없음, 기록만): {0}":
            "sha256 (no API digest, recorded only): {0}",
        "DXVK {0} 준비 완료: x64 {1} / x32 {2}":
            "DXVK {0} is ready: x64 {1} / x32 {2}",
        "MoltenVK: {0} 확인":
            "MoltenVK: {0} found",
        "Vulkan 드라이버: KosmicKrisp {0}{1}":
            "Vulkan driver: KosmicKrisp {0}{1}",
        " 설치 완료":
            " installed",
        " 사용 (이미 받음)":
            " in use (already downloaded)",
        "  백업 {0}":
            "  Backed up {0}",
        "  복사 {0}":
            "  Copied {0}",
        "  복원 {0}":
            "  Restored {0}",
        "DLL 파일은 그대로 두고 오버라이드만 바꿉니다":
            "DLL files are left as they are and only the overrides change",
        // TequilaKit/Bottle/BottleStore.swift
        "보틀 없음: {0}, `tequila list`로 확인하세요":
            "No such bottle: {0}. Check with `tequila list`",
        // TequilaKit/Bottle/EnvironmentBuilder.swift
        "이름=모드 형식이 아닙니다: '{0}' (예: d3d11=n,b)":
            "Not in name=mode format: '{0}' (e.g. d3d11=n,b)",
        "DLL 이름이 잘못됐습니다: '{0}'":
            "Invalid DLL name: '{0}'",
        "DLL 모드가 잘못됐습니다: '{0}' (n, b, n,b, b,n 또는 빈 값)":
            "Invalid DLL mode: '{0}' (n, b, n,b, b,n or empty)",
        // TequilaKit/Bottle/GameStore.swift
        "게임 프로필 없음: {0}, `tequila game list`로 확인하세요":
            "No such game profile: {0}. Check with `tequila game list`",
        "이미 있는 게임 id입니다: {0}":
            "This game id already exists: {0}",
        "게임 프로필 없음: {0}":
            "No such game profile: {0}",
        // TequilaKit/Bottle/TerminalScript.swift
        "경고: ":
            "Warning: ",
        "보틀 {0} 셸 ({1}). wine, wineserver를 바로 쓸 수 있습니다. exit로 나갑니다.":
            "Shell for the bottle “{0}” ({1}). wine and wineserver are ready to use. Type exit to leave.",
        "보틀 {0}의 Windows 명령 프롬프트 ({1}). exit로 나갑니다.":
            "Windows command prompt for the bottle “{0}” ({1}). Type exit to leave.",
        // TequilaKit/Clients/ClientInstaller.swift
        "{0} (받아 둔 파일 사용)":
            "{0} (using the downloaded file)",
        "{0} (받기 {1})":
            "{0} (download {1})",
        "수백 MB":
            "several hundred MB",
        "여기서 설치할 수 없는 클라이언트입니다: {0}":
            "This client cannot be installed here: {0}",
        "{0} 설치 파일":
            "{0} installer",
        "{0}에는 macOS {1} 이상이 필요합니다":
            "{0} needs macOS {1} or later",
        "{0} 보틀 준비":
            "Preparing the bottle “{0}”",
        "{0}가 이미 설치돼 있습니다":
            "{0} is already installed",
        "{0} 설치 파일 받기":
            "Downloading the {0} installer",
        "WebView2 설치 (인터넷에서 수백 MB를 받습니다)":
            "Installing WebView2 (downloads several hundred MB)",
        "{0} 설치 완료":
            "{0} installed",
        "받아 둔 설치 파일을 씁니다":
            "Using the installer that was already downloaded",
        "확인한 설치 파일과 다릅니다. {0}가 새 버전을 냈을 수 있습니다. 설치하지 않았습니다":
            "This is not the installer we tested. {0} may have released a new version. Nothing was installed",
        "{0}가 설치되지 않았습니다 (설치 프로그램 종료 코드 {1})":
            "{0} was not installed (installer exit code {1})",
        // TequilaKit/Doctor/Doctor.swift
        "CPU 아키텍처":
            "CPU architecture",
        "arm64 (Apple Silicon): Wine(x86_64)은 Rosetta 2로 실행":
            "arm64 (Apple Silicon): Wine (x86_64) runs through Rosetta 2",
        "{0}: Rosetta 없이 실행":
            "{0}: runs without Rosetta",
        "Intel Mac이라 필요 없음":
            "Not needed on an Intel Mac",
        "설치되지 않음, Wine 바이너리(x86_64)를 실행할 수 없음":
            "Not installed, so Wine (x86_64) cannot run",
        "터미널에서 직접 실행: softwareupdate --install-rosetta --agree-to-license":
            "Run this in Terminal: softwareupdate --install-rosetta --agree-to-license",
        "macOS 버전":
            "macOS version",
        "sw_vers로 확인하지 못함":
            "Could not check with sw_vers",
        "{0}: Gcenx Wine 빌드는 Catalina(10.15) 이상 필요":
            "{0}: Gcenx Wine builds need Catalina (10.15) or later",
        "{0}: KosmicKrisp(DXVK 2.x 이후, Mesa)는 macOS {1} 이상에서만 돕니다. DXVK는 1.10 계열(MoltenVK)만 쓸 수 있습니다":
            "{0}: KosmicKrisp (used by DXVK 2.x and later, and Mesa) only runs on macOS {1} or later. Only the DXVK 1.10 series (MoltenVK) can be used",
        "macOS {0} 이상으로 업데이트":
            "Update to macOS {0} or later",
        "런타임 없음":
            "No runtime",
        "런타임 없음 (설치된 런타임 {0}개, 기본값 미지정)":
            "No runtime ({0} installed, no default set)",
        "기본 런타임":
            "Default runtime",
        "tequila runtime install 또는 tequila runtime default <id>":
            "tequila runtime install or tequila runtime default <id>",
        "wine 실행":
            "Running wine",
        "{0} --version 실패":
            "{0} --version failed",
        "Rosetta 2 설치 여부를 확인하고, 안 되면 런타임을 다시 설치하세요":
            "Check that Rosetta 2 is installed. If it still fails, install the runtime again",
        "quarantine 속성":
            "quarantine attribute",
        "{0}개 항목에 남아 있음":
            "Still set on {0} {0|item|items}",
        "SSH 세션":
            "SSH session",
        "로컬/화면 공유 세션":
            "local or screen sharing session",
        "GUI 세션":
            "GUI session",
        "콘솔 사용자 = {0} ({1})":
            "Console user = {0} ({1})",
        "로그인한 사용자가 없음 (콘솔 사용자 root, {0}): Wine 창이 뜨지 않을 수 있음":
            "No user is logged in (console user root, {0}): Wine windows may not appear",
        "화면 공유로 {0} 계정에 로그인하세요":
            "Log in as {0} through Screen Sharing",
        "콘솔 사용자 {0} ≠ 현재 사용자 {1} ({2}): Wine 창이 뜨지 않을 수 있음":
            "Console user {0} ≠ current user {1} ({2}): Wine windows may not appear",
        "디스크 여유 공간":
            "Free disk space",
        "확인하지 못함 ({0})":
            "Could not check ({0})",
        "{0} 남음 ({1})":
            "{0} free ({1})",
        "10GB 이상 확보하세요. `tequila list`로 보틀별 사용량을 볼 수 있습니다":
            "Free up at least 10 GB. `tequila list` shows how much each bottle uses",
        "보틀 상태":
            "Bottles",
        "보틀 없음":
            "No bottles",
        "보틀 {0}개, prefix 모두 있음":
            "{0} {0|bottle|bottles}, no missing prefix",
        "prefix가 없는 보틀: {0}":
            "Bottles without a prefix: {0}",
        // TequilaKit/Import/TransferManifest.swift
        "전송 폴더가 아닙니다 (manifest.json 없음): {0}, 윈도우에서 scripts/windows/tequila-export.ps1로 만드세요":
            "Not a transfer folder (no manifest.json): {0}. Make one on Windows with scripts/windows/tequila-export.ps1",
        "manifest.json을 읽지 못했습니다: {0}":
            "Could not read manifest.json: {0}",
        "tequila 전송 폴더가 아닙니다 (format={0})":
            "Not a tequila transfer folder (format={0})",
        "지원하지 않는 전송 폴더 버전입니다: {0}":
            "Unsupported transfer folder version: {0}",
        "게임 이름":
            "game name",
        "레지스트리 파일":
            "registry file",
        "게임 폴더 안 세이브":
            "save inside the game folder",
        "게임 폴더 안 세이브 위치":
            "save location inside the game folder",
        "세이브 위치":
            "save location",
        "세이브 위치는 {0} 아래여야 합니다: {1}":
            "Saves must be inside {0}: {1}",
        "manifest.json의 {0} 경로가 올바르지 않습니다: {1}":
            "Invalid path in manifest.json ({0}): {1}",
        // TequilaKit/Import/WindowsImporter.swift
        "보틀 {0}에 prefix가 없습니다. `tequila reset {1}`":
            "Bottle “{0}” has no prefix. `tequila reset {1}`",
        "{0}: 게임 폴더 복사 → {1}":
            "{0}: copying game folder → {1}",
        "{0}: 게임 폴더 {1}":
            "{0}: game folder {1}",
        "전송 폴더에 세이브가 없습니다: {0}":
            "A save is missing from the transfer folder: {0}",
        "{0}: 세이브 {1}":
            "{0}: saves {1}",
        "{0}: 게임 폴더 안 세이브 {1}":
            "{0}: saves inside the game folder {1}",
        "전송 폴더에 레지스트리 파일이 없습니다: {0}":
            "A registry file is missing from the transfer folder: {0}",
        "{0}: 레지스트리 {1}":
            "{0}: registry {1}",
        "레지스트리를 가져오지 못했습니다: {0}":
            "Could not import the registry: {0}",
        "게임 폴더를 찾지 못해 등록하지 않았습니다":
            "The game folder was not found, so the game was not added",
        " (세이브는 넣었습니다)":
            " (its saves were copied)",
        " (세이브는 이미 들어 있습니다)":
            " (its saves are already there)",
        ". 게임 폴더 안에 들어갈 세이브 {0}개는 넣지 못했습니다":
            ". {0} {0|save|saves} that belong inside the game folder could not be copied",
        ". 게임을 {0} (또는 ~/games/<아무 폴더>/{1})에 두고 다시 import하세요":
            ". Put the game in {0} (or ~/games/<any folder>/{1}) and import again",
        "추가 세이브 {0}":
            "Extra saves {0}",
        "실행 파일(.exe)을 찾지 못했습니다. `tequila game add`로 직접 등록하세요":
            "No .exe file was found. Add it yourself with `tequila game add`",
        "실행 파일을 고르지 않아 등록하지 않았습니다":
            "No executable was chosen, so the game was not added",
        "{0} 게임은 대개 DirectX 11 이상이라 DXVK가 필요합니다: tequila renderer {1} dxvk":
            "{0} games usually use DirectX 11 or later and need DXVK: tequila renderer {1} dxvk",
        // TequilaKit/Japanese/JapaneseSupport.swift
        "레지스트리 가져오기 실패 (regedit 종료 코드 {0}): {1}":
            "Could not import into the registry (regedit exit code {0}): {1}",
        "압축 파일이 없습니다: {0}":
            "No such archive: {0}",
        "대상 디렉터리가 이미 있고 비어 있지 않습니다: {0}, --to로 다른 위치를 지정하세요":
            "The destination already exists and is not empty: {0}. Choose another place with --to",
        "압축 안 파일 이름을 {0}(으)로 읽을 수 없습니다. 다른 인코딩을 고르세요 (CLI: --encoding)":
            "File names in the archive cannot be read as {0}. Choose another encoding (CLI: --encoding)",
        "압축 해제 실패 (종료 코드 {0}): {1}":
            "Could not extract the archive (exit code {0}): {1}",
        // TequilaKit/Launch/ExecutableTarget.swift
        "실행 파일 경로가 비어 있습니다":
            "The executable path is empty",
        "파일이 없습니다: {0}":
            "No such file: {0}",
        // TequilaKit/Launch/GameLaunch.swift
        "{0}을 읽지 못해 레시피 없이 켭니다: {1}":
            "Could not read {0}, so the game starts without a recipe: {1}",
        "{0} 보틀":
            "bottle {0}",
        "맥용 NW.js가 없습니다. 먼저 설치하세요: tequila nwjs install":
            "NW.js for Mac is not installed. Install it first: tequila nwjs install",
        "NW.js 게임 폴더가 아닙니다 (exe 옆에 nw.dll, package.json 필요): {0}, Wine으로 실행하려면 tequila game launcher {1} wine":
            "Not an NW.js game folder (needs nw.dll and package.json next to the exe): {0}. To run it with Wine: tequila game launcher {1} wine",
        "맥용 NW.js {0}":
            "NW.js for Mac {0}",
        "레지스트리 세이브 저장: {0} (키 {1}개 갱신)":
            "Registry saves stored: {0} ({1} {1|key|keys} updated)",
        "레지스트리 세이브 저장 실패: {0}":
            "Could not store registry saves: {0}",
        // TequilaKit/Launch/LogWriter.swift
        "# tequila 실행 로그\n":
            "# tequila run log\n",
        "명령: {0}\n":
            "Command: {0}\n",
        "런타임: {0}\n":
            "Runtime: {0}\n",
        "렌더러: {0}\n":
            "Renderer: {0}\n",
        "작업 디렉터리: {0}\n":
            "Working directory: {0}\n",
        "시작: {0}\n":
            "Started: {0}\n",
        "레시피: {0}\n":
            "Recipe: {0}\n",
        "환경변수:\n":
            "Environment:\n",
        "----- Wine 출력 -----\n":
            "----- Wine output -----\n",
        "실행: {0}\n":
            "Running: {0}\n",
        "----- 출력 -----\n":
            "----- Output -----\n",
        "----- 종료 -----\n종료: {0}\n종료 코드: {1}\n":
            "----- End -----\nEnded: {0}\nExit code: {1}\n",
        // TequilaKit/Launch/WineLauncher.swift
        "보틀 {0}에 prefix가 없습니다. `tequila reset {1}`으로 다시 만드세요":
            "Bottle “{0}” has no prefix. Create it again with `tequila reset {1}`",
        "세이브 폴더 연결 실패: {0}":
            "Could not link the saves folder: {0}",
        "실행 파일 폴더의 MSVC 런타임을 씁니다: {0}":
            "Using the MSVC runtime from the executable's folder: {0}",
        // TequilaKit/NWJS/NWJSManager.swift
        "NW.js 버전 목록을 읽지 못했습니다: {0}":
            "Could not read the list of NW.js versions: {0}",
        "NW.js {0}은(는) 이미 설치되어 있습니다":
            "NW.js {0} is already installed",
        "NW.js {0}에 맥({1})용 파일이 없습니다: {2}":
            "NW.js {0} has no file for Mac ({1}): {2}",
        "내려받는 중: {0}":
            "Downloading: {0}",
        "NW.js 체크섬이 맞지 않습니다 ({0}): {1} ≠ {2}":
            "The NW.js checksum does not match ({0}): {1} ≠ {2}",
        "NW.js 압축 해제 실패: {0}":
            "Could not extract NW.js: {0}",
        "내려받은 NW.js에 nwjs.app이 없습니다":
            "The NW.js download does not contain nwjs.app",
        "NW.js {0} 설치: {1}":
            "NW.js {0} installed: {1}",
        "네트워크 오류: {0}":
            "Network error: {0}",
        "package.json을 읽지 못했습니다: {0}":
            "Could not read package.json: {0}",
        // TequilaKit/Recipes/LaunchTarget.swift
        "이 버전이 모르는 클라이언트입니다: {0}. 앱을 업데이트하세요":
            "This version does not know this client: {0}. Update the app",
        "{0}에서 게임 시작을 누르세요":
            "Start the game in the {0} window",
        "{0}에서 켜지는 게임에는 환경변수를 따로 줄 수 없습니다 ({1}). 보틀 설정을 쓰세요: tequila env {2} set 이름=값":
            "Games started from {0} cannot have their own environment variables ({1}). Use the bottle settings: tequila env {2} set NAME=VALUE",
        // TequilaKit/Recipes/Recipe.swift
        "JSON 형식이 잘못됐습니다":
            "Invalid JSON",
        "이 버전이 모르는 형식입니다 (schema {0})":
            "This version does not know this format (schema {0})",
        "항목이 없거나 값이 잘못됐습니다: {0}":
            "A field is missing or has an invalid value: {0}",
        "모르는 항목입니다: {0}{1}":
            "Unknown field: {0}{1}",
        "제목이 없습니다":
            "There is no title",
        "match에는 steamAppId와 client 중 하나만 씁니다":
            "match must have only one of steamAppId and client",
        "모르는 클라이언트입니다: {0}":
            "Unknown client: {0}",
        "match.exe는 Windows 경로여야 합니다: {0}":
            "match.exe must be a Windows path: {0}",
        "match에 steamAppId나 client가 있어야 합니다":
            "match needs steamAppId or client",
        "match.exe는 게임 폴더 기준 상대 경로여야 합니다: {0}":
            "match.exe must be a path relative to the game folder: {0}",
        "Steam으로 켜려면 match.steamAppId가 있어야 합니다":
            "Starting through Steam needs match.steamAppId",
        "클라이언트로 켜려면 match.client가 있어야 합니다":
            "Starting through a client needs match.client",
        "{0}로 켜는 레시피에는 env·dllOverrides·vulkanDriver를 쓸 수 없습니다":
            "Recipes that start through {0} cannot use env, dllOverrides or vulkanDriver",
        "환경변수 이름이 잘못됐습니다: {0}":
            "Invalid environment variable name: {0}",
        "레시피에 쓸 수 없는 환경변수입니다: {0}":
            "This environment variable is not allowed in recipes: {0}",
        "경로는 쓸 수 없습니다: {0}":
            "Paths are not allowed: {0}",
        "needs의 값이 잘못됐습니다: {0}":
            "Invalid value in needs: {0}",
        "모르는 실행 방법: {0}":
            "Unknown way to start: {0}",
        // TequilaKit/Recipes/RecipeLayer.swift
        "{0}에 필요한 그래픽 드라이버 KosmicKrisp가 없습니다. `tequila recipe prepare`로 준비하세요":
            "The graphics driver KosmicKrisp, needed by {0}, is missing. Prepare it with `tequila recipe prepare`",
        "{0}에 필요한 중계 드라이버가 없습니다. Tequila 앱을 한 번 열면 들어갑니다":
            "The relay driver needed by {0} is missing. Opening the Tequila app once adds it",
        // TequilaKit/Recipes/RecipeNeeds.swift
        "{0} (받기 수백 MB)":
            "{0} (download, several hundred MB)",
        "{0} (받기)":
            "{0} (download)",
        "그래픽 드라이버 KosmicKrisp {0}":
            "Graphics driver KosmicKrisp {0}",
        "확인한 버전은 KosmicKrisp {0}, 지금은 {1}입니다":
            "Tested with KosmicKrisp {0}. You have {1}",
        "보틀 언어를 {0}로 바꾸기":
            "Change the bottle language to {0}",
        "확인한 보틀 언어는 {0}, 지금은 {1}입니다":
            "Tested with the bottle language {0}. It is now {1}",
        "보틀에 DLL 설정 넣기":
            "Add DLL settings to the bottle",
        "확인한 DLL 설정은 {0}={1}, 지금은 {2}={3}입니다":
            "Tested with the DLL setting {0}={1}. It is now {2}={3}",
        "확인한 버전은 Mesa {0}, 지금은 {1}입니다":
            "Tested with Mesa {0}. You have {1}",
        "{0} 보틀의 다른 게임에도 적용됩니다: {1}":
            "This also applies to other games in the bottle {0}: {1}",
        "켜져 있으면 껐다 켭니다: {0}":
            "If running, these are closed: {0}",
        // TequilaKit/Recipes/RecipePreparer.swift
        "{0} 보틀의 프로그램을 끄는 중":
            "Closing programs in the bottle “{0}”",
        // TequilaKit/Recipes/RecipeStore.swift
        "파일 이름과 id가 다릅니다: {0}":
            "The file name and id do not match: {0}",
        "앱 안에 레시피가 없습니다: {0}":
            "The app contains no recipes: {0}",
        // TequilaKit/Recipes/RecipeSync.swift
        "{0}에 맞는 레시피가 없습니다. `tequila recipe list`로 확인하세요":
            "No recipe matches {0}. Check with `tequila recipe list`",
        "이 게임은 레시피를 쓰지 않습니다: {0}":
            "This game does not use a recipe: {0}",
        // TequilaKit/Renderer/KosmicKrisp.swift
        "{0}/{1}에서 {2}이 있는 릴리스를 찾지 못했습니다. 최근 릴리스: {3}":
            "No release with {2} was found in {0}/{1}. Recent releases: {3}",
        "asset URL이 잘못됐습니다: {0}":
            "Invalid asset URL: {0}",
        "KosmicKrisp sha256 불일치 (기대 {0}, 실제 {1}). 받은 파일은 휴지통으로 옮겼습니다":
            "The sha256 of KosmicKrisp does not match (expected {0}, got {1}). The downloaded file was moved to the Trash",
        "KosmicKrisp 압축을 풀지 못했습니다 (ditto 종료 코드 {0}): {1}":
            "Could not extract KosmicKrisp (ditto exit code {0}): {1}",
        "KosmicKrisp 압축 안에 {0}·{1}이 없습니다":
            "The KosmicKrisp archive does not contain {0} and {1}",
        "KosmicKrisp 서명(ad-hoc)에 실패했습니다: {0}":
            "Could not sign KosmicKrisp (ad hoc): {0}",
        // TequilaKit/Renderer/Mesa.swift
        "Mesa {0} 사용 (이미 받음)":
            "Using Mesa {0} (already downloaded)",
        "{0}/{1}에서 msvc용 Mesa 릴리스를 찾지 못했습니다. 최근 릴리스: {2}":
            "No Mesa release for msvc was found in {0}/{1}. Recent releases: {2}",
        "Mesa sha256 불일치 (기대 {0}, 실제 {1}). 받은 파일은 휴지통으로 옮겼습니다":
            "The sha256 of Mesa does not match (expected {0}, got {1}). The downloaded file was moved to the Trash",
        "Mesa {0} 설치 완료":
            "Mesa {0} installed",
        "Mesa 압축에서 {0}을 풀지 못했습니다: {1}":
            "Could not extract {0} from the Mesa archive: {1}",
        "보틀 {0}의 prefix가 초기화되지 않았습니다. `tequila reset {1}`":
            "The prefix of the bottle “{0}” is not initialized. `tequila reset {1}`",
        "{0}/{1} (원래 없던 파일이라 뺌)":
            "{0}/{1} (removed, it was not there originally)",
        // TequilaKit/Renderer/RendererManager.swift
        "DXVK 릴리스 {0}을(를) 찾을 수 없습니다. 최근 릴리스: {1}":
            "DXVK release {0} was not found. Recent releases: {1}",
        "DXVK 릴리스 {0}에서 받을 파일을 고르지 못했습니다: {1}":
            "Could not choose a file to download from DXVK release {0}: {1}",
        "DXVK sha256 불일치 (기대 {0}, 실제 {1}). 받은 파일은 휴지통으로 옮겼습니다":
            "The sha256 of DXVK does not match (expected {0}, got {1}). The downloaded file was moved to the Trash",
        "DXVK 압축 안에서 x64/x32 디렉터리를 찾지 못했습니다: {0}":
            "The DXVK archive has no x64/x32 folders: {0}",
        "DXVK x64 디렉터리에 DLL이 없습니다":
            "The DXVK x64 folder contains no DLLs",
        "--restore는 wined3d·d3dmetal로 되돌릴 때만 쓸 수 있습니다":
            "--restore can only be used when switching back to wined3d or d3dmetal",
        "이 런타임({0})은 Vulkan(MoltenVK)을 포함하지 않아 DXVK를 쓸 수 없습니다":
            "This runtime ({0}) does not include Vulkan (MoltenVK), so DXVK cannot be used",
        "DXVK {0}은 KosmicKrisp 드라이버를 Vulkan 로더로 불러 쓰는데, 이 런타임({1})에는 libvulkan.1.dylib가 없습니다. DXVK 1.10 계열을 쓰세요":
            "DXVK {0} loads the KosmicKrisp driver through the Vulkan loader, but this runtime ({1}) has no libvulkan.1.dylib. Use the DXVK 1.10 series",
        "D3DMetal은 gptk 런타임에서만 쓸 수 있습니다 (보틀 {0}의 런타임: {1}). `tequila runtime install --flavor gptk`로 설치하고 gptk 보틀을 새로 만드세요":
            "D3DMetal only works with gptk runtimes (runtime of the bottle {0}: {1}). Install one with `tequila runtime install --flavor gptk` and create a new gptk bottle",
        "{0} 디렉터리가 없습니다: {1}":
            "The {0} folder is missing: {1}",
        // TequilaKit/Runtime/Extractor.swift
        "압축 해제 실패: {0}{1}":
            "Could not extract the archive: {0}{1}",
        // TequilaKit/Runtime/GitHubReleaseClient.swift
        ". 환경변수 GITHUB_TOKEN을 설정하면 한도가 늘어납니다":
            ". Set the GITHUB_TOKEN environment variable to raise the limit",
        "GitHub API 요청 한도 초과 (HTTP {0}){1}":
            "GitHub API rate limit exceeded (HTTP {0}){1}",
        "GitHub API 오류: HTTP {0} ({1})":
            "GitHub API error: HTTP {0} ({1})",
        "GitHub API 응답을 해석할 수 없습니다: {0}":
            "Could not read the GitHub API response: {0}",
        "네트워크 오류: 응답 없음":
            "Network error: no response",
        "다운로드 실패: HTTP {0} ({1})":
            "Download failed: HTTP {0} ({1})",
        "받은 파일을 옮기지 못했습니다: {0}":
            "Could not move the downloaded file: {0}",
        "다운로드 실패: {0}":
            "Download failed: {0}",
        "내부 오류: 결과 없음":
            "Internal error: no result",
        // TequilaKit/Runtime/RuntimeManager.swift
        "릴리스 {0}을(를) 찾을 수 없습니다. 최근 릴리스: {1}":
            "Release {0} was not found. Recent releases: {1}",
        "asset {0}을(를) 가진 릴리스를 찾을 수 없습니다":
            "No release contains the asset {0}",
        "{0} 빌드가 있는 릴리스를 찾지 못했습니다. `tequila runtime available`로 확인하세요":
            "No release with a {0} build was found. Check with `tequila runtime available`",
        "릴리스 {0}에 {1}이(가) 없습니다. asset 목록:\n":
            "Release {0} does not contain {1}. Assets:\n",
        "릴리스 {0}에서 {1} 빌드를 찾지 못했습니다. --asset <이름>으로 직접 고르세요. asset 목록:\n":
            "No {1} build was found in release {0}. Choose one yourself with --asset <name>. Assets:\n",
        "릴리스 {0}에 {1} 후보가 여럿입니다. --asset <이름>으로 고르세요:\n":
            "Release {0} has several {1} files. Choose one with --asset <name>:\n",
        "{0}은(는) GStreamer.framework를 포함하지 않습니다. 동영상 재생에 시스템 GStreamer 설치가 필요할 수 있습니다 ({1} 이상 권장)":
            "{0} does not include GStreamer.framework. Playing videos may need GStreamer installed on your Mac ({1} or later recommended)",
        "sha256 불일치로 설치를 중단합니다 (기대 {0}, 실제 {1}). 받은 파일은 휴지통으로 옮겼습니다":
            "Installation stopped because the sha256 does not match (expected {0}, got {1}). The downloaded file was moved to the Trash",
        "압축 안에서 .app 번들을 찾지 못했습니다: {0}":
            "The archive contains no .app bundle: {0}",
        "번들이 여러 개라 첫 번째를 씁니다: {0}":
            "There are several bundles, so the first one is used: {0}",
        "quarantine 속성을 지우지 못했습니다 ({0}개 남음)":
            "Could not remove the quarantine attribute ({0} left)",
        "번들 안에서 wine 바이너리를 찾지 못했습니다: {0}":
            "The bundle contains no wine binary: {0}",
        "이미 같은 이름의 디렉터리가 있습니다: {0}":
            "A folder with the same name already exists: {0}",
        "GPTK의 D3DMetal은 애플 Game Porting Toolkit 라이선스를 따릅니다 (게임 개발·테스트·평가용, 비상업 재배포만 허용)":
            "D3DMetal in GPTK is covered by Apple's Game Porting Toolkit license (for developing, testing and evaluating games, non-commercial redistribution only)",
        "wine --version 실행 실패 (종료 코드 {0}){1}. Rosetta 2가 설치돼 있는지 확인하세요":
            "wine --version failed (exit code {0}){1}. Check that Rosetta 2 is installed",
        "런타임 {0}을(를) 쓰는 보틀이 있어 삭제할 수 없습니다: {1}":
            "The runtime {0} is used by these bottles, so it cannot be deleted: {1}",
        "릴리스 {0}: {1} ({2})":
            "Release {0}: {1} ({2})",
        "이미 설치됨: {0} ({1})":
            "Already installed: {0} ({1})",
        "경고: {0}":
            "Warning: {0}",
        "캐시 사용: {0}":
            "Using cached file: {0}",
        "압축 해제 중…":
            "Extracting…",
        "quarantine 속성 제거":
            "Removing the quarantine attribute",
        "wine 확인: {0} --version":
            "Checking wine: {0} --version",
        "설치 완료: {0} ({1})":
            "Installed: {0} ({1})",
        ": 기본 런타임으로 지정":
            ": set as the default runtime",
        // TequilaKit/Runtime/RuntimeStore.swift
        "런타임 없음: {0}, `tequila runtime list`로 설치된 런타임을 확인하세요":
            "No such runtime: {0}. Check installed runtimes with `tequila runtime list`",
        "지원하지 않는 런타임: {0} (source={1})":
            "Unsupported runtime: {0} (source={1})",
        "런타임 없음: 기본 런타임이 지정되지 않았습니다. `tequila runtime install`로 설치하세요":
            "No runtime: no default runtime is set. Install one with `tequila runtime install`",
        "렌더러가 d3dmetal이라 {0}로 바꿀 수 없습니다. 먼저 렌더러를 wined3d나 dxvk로 바꾸세요":
            "The renderer is d3dmetal, so the bottle cannot switch to {0}. Change the renderer to wined3d or dxvk first",
        "{0}와 {1}는 prefix 형식이 달라 바꿀 수 없습니다 (GPTK는 Wine 7.7 기반). 새 보틀을 만드세요":
            "Cannot switch between {0} and {1} because their prefix formats differ (GPTK is based on Wine 7.7). Create a new bottle",
        // TequilaKit/Saves/SaveManager.swift
        "WINE REGISTRY Version 2\n;; tequila: 보틀 {0}에서 게임이 HKCU\\Software에 저장한 키 (Wine user.reg 형식).\n;; tequila init / create / reset 때 이 기기의 보틀로 가져옴. 키마다 나중에 쓴 쪽이 이김\n\n":
            "WINE REGISTRY Version 2\n;; tequila: keys saved by games to HKCU\\Software in the bottle “{0}” (Wine user.reg format).\n;; Imported into this Mac's bottle by tequila init / create / reset. For each key, the most recently written value wins\n\n",
        // TequilaKit/Setup/SetupManager.swift
        "지원하지 않는 설정 파일 버전입니다: {0} ({1})":
            "Unsupported setup file version: {0} ({1})",
        "런타임이 없어 검증한 wine-staging {0}을 설치합니다":
            "There is no runtime, so the tested wine-staging {0} will be installed",
        "런타임 {0} 설치":
            "Installing the runtime “{0}”",
        "기본 런타임: {0}":
            "Default runtime: {0}",
        "보틀 {0}: 설정 갱신":
            "Bottle {0}: settings updated",
        "보틀 {0}: prefix가 없어 다시 만듭니다":
            "Bottle {0}: no prefix, creating it again",
        "보틀 {0} 생성 (wineboot --init)…":
            "Creating the bottle “{0}” (wineboot --init)…",
        "보틀 {0}: 렌더러 dxvk":
            "Bottle {0}: renderer dxvk",
        "보틀 {0}: 렌더러 {1}":
            "Bottle {0}: renderer {1}",
        "보틀 {0}: 일본어 폰트 치환":
            "Bottle {0}: Japanese font substitution",
        "보틀 {0}: OpenGL을 Mesa(zink)로":
            "Bottle {0}: OpenGL on Mesa (zink)",
        "보틀 {0}: WebView2 설치 (인터넷에서 수백 MB를 받습니다)":
            "Bottle {0}: installing WebView2 (downloads several hundred MB)",
        "보틀 {0}: WebView2 {1}":
            "Bottle {0}: WebView2 {1}",
        "보틀 {0}: {1}를 세이브 폴더로 옮김":
            "Bottle {0}: moved {1} to the saves folder",
        "보틀 {0}: 세이브 폴더에 이미 있어 prefix 쪽을 휴지통으로 보냄 ({1})":
            "Bottle {0}: already in the saves folder, so the copy in the prefix was moved to the Trash ({1})",
        "보틀 {0}: 레지스트리 세이브 {1}개 키 가져옴":
            "Bottle {0}: imported {1} registry save {1|key|keys}",
        "보틀 {0}: 세이브 연결 실패: {1}":
            "Bottle {0}: could not link saves: {1}",
        "게임 {0}: 보틀 {1}이(가) 설정 파일에 없어 건너뜁니다":
            "Game {0}: skipped because the bottle “{1}” is not in the setup file",
        "게임 {0}: 실행 파일이 이 기기에 없습니다 ({1})":
            "Game {0}: its executable is not on this Mac ({1})",
        "NW.js로 실행하는 게임이 있어 맥용 NW.js를 설치합니다":
            "Some games run with NW.js, so NW.js for Mac will be installed",
        "맥용 NW.js 설치 실패: {0}, 나중에 `tequila nwjs install`":
            "Could not install NW.js for Mac: {0}. Try later with `tequila nwjs install`",
        // TequilaKit/Shell/LiveProcessRunner.swift
        "내부 오류: capture 출력은 run()에서만 쓸 수 있습니다":
            "Internal error: capture output only works with run()",
        "작업 디렉터리를 설정할 수 없습니다: {0}":
            "Could not set the working directory: {0}",
        "프로세스를 시작할 수 없습니다 ({0}): {1}":
            "Could not start the process ({0}): {1}",
        // TequilaKit/Steam/SteamCMD.swift
        "steamcmd가 이미 설치되어 있습니다: {0}":
            "steamcmd is already installed: {0}",
        "steamcmd 압축 해제 실패: {0}":
            "Could not extract steamcmd: {0}",
        "내려받은 파일에 steamcmd.sh가 없습니다":
            "The download does not contain steamcmd.sh",
        "steamcmd 설치: {0}":
            "steamcmd installed: {0}",
        "steamcmd가 없습니다: tequila steam install":
            "steamcmd is not installed: tequila steam install",
        "Steam 계정 이름이 올바르지 않습니다: '{0}' (영문, 숫자, _)":
            "Invalid Steam account name: '{0}' (letters, digits, _)",
        // TequilaKit/Steam/SteamClient.swift
        "이 보틀에 Steam이 없습니다":
            "Steam is not installed in this bottle",
        "Steam 로그인 완료":
            "Signed in to Steam",
        "Steam 로그인을 기다리는 중 (Steam 창에서 계정을 고르거나 로그인하세요)":
            "Waiting for you to sign in to Steam (choose an account or sign in in the Steam window)",
        "Steam 서버에 연결하는 중":
            "Connecting to Steam",
        "Steam 사용자 데이터를 불러오는 중":
            "Loading Steam user data",
        "Steam 로그인 중 ({0})":
            "Signing in to Steam ({0})",
        "Steam이 시작하는 중":
            "Steam is starting",
        "Steam이 꺼졌습니다. Steam을 다시 켜고 로그인한 뒤 실행하세요":
            "Steam has quit. Start Steam, sign in, then start the game again",
        "Steam 로그인이 {0}분 안에 끝나지 않았습니다 ({1}). 로그인을 마친 뒤 다시 실행하세요":
            "You were not signed in to Steam within {0} minutes ({1}). Sign in, then start the game again",
        // TequilaKit/Steam/SteamDownload.swift
        "받는 중":
            "Downloading",
        "파일 검사 중":
            "Verifying files",
        "공간 확보 중":
            "Reserving space",
        "설치 마무리 중":
            "Finishing installation",
        "appid가 올바르지 않습니다: {0}":
            "Invalid App ID: {0}",
        "다른 게임이 받아진 폴더입니다: {0}, 다른 폴더를 고르세요":
            "This folder contains another downloaded game: {0}. Choose another folder",
        "steamcmd가 없습니다":
            "steamcmd is not installed",
        "저장된 Steam 로그인 정보가 없거나 만료됐습니다":
            "There is no saved Steam login, or it has expired",
        "Steam Guard 확인이 필요합니다":
            "Steam Guard confirmation is needed",
        "Steam에 로그인하지 못했습니다":
            "Could not sign in to Steam",
        "#!/bin/zsh\ncd {0} || exit 1\necho \"Steam 로그인 ({1})\"\necho \"password: 입력은 화면에 보이지 않습니다. 입력 소스를 영문(ABC)으로 두고 입력하세요.\"\necho \"Steam Guard 코드를 묻거나 휴대폰 Steam 앱에 승인 요청이 오면 처리하세요.\"\necho\n./steamcmd.sh {2}\necho\necho \"끝났으면 이 창을 닫고 Tequila로 돌아가 '다시 받기'를 누르세요.\"\n":
            "#!/bin/zsh\ncd {0} || exit 1\necho \"Steam login ({1})\"\necho \"password: nothing appears while you type. Set your keyboard to English (ABC) first.\"\necho \"If you are asked for a Steam Guard code or get a request in the Steam mobile app, respond to it.\"\necho\n./steamcmd.sh {2}\necho\necho \"When you are done, close this window, go back to Tequila and click Download Again.\"\n",
        // TequilaKit/Steam/SteamInstaller.swift
        "Steam이 이미 설치돼 있습니다":
            "Steam is already installed",
        "SteamSetup.exe 받는 중 ({0})":
            "Downloading SteamSetup.exe ({0})",
        "Steam 설치 프로그램 실행":
            "Running the Steam installer",
        "Steam이 설치되지 않았습니다 (설치 프로그램 종료 코드 {0}). 인터넷 연결을 확인하고 다시 해 보세요":
            "Steam was not installed (installer exit code {0}). Check your internet connection and try again",
        "Steam 설치 완료":
            "Steam installed",
        // TequilaKit/Steam/SteamViewer.swift
        "127.0.0.1:{0}에 Steam이 아닌 프로그램이 있습니다. 그 프로그램을 끄고 다시 시도하세요":
            "A program other than Steam is using 127.0.0.1:{0}. Quit it and try again",
        "127.0.0.1:{0}의 디버깅 대상이 Steam이 아닙니다. 그 프로그램을 끄고 다시 시도하세요":
            "The debugging target at 127.0.0.1:{0} is not Steam. Quit that program and try again",
        "Steam 창 연결을 닫았습니다":
            "The connection to the Steam window was closed",
        "Steam 창 요청 실패: {0}":
            "The Steam window request failed: {0}",
        "Steam 창 화면을 읽지 못했습니다":
            "Could not read the Steam window image",
        // TequilaKit/Support/ArgumentLine.swift
        "따옴표가 닫히지 않았습니다: {0}":
            "A quotation mark is not closed: {0}",
        // TequilaKit/Support/FileOps.swift
        "휴지통으로 옮기지 못했습니다: {0} ({1})":
            "Could not move to the Trash: {0} ({1})",
        "파일을 열 수 없습니다: {0}":
            "Could not open the file: {0}",
        "폴더를 읽을 수 없습니다: {0}":
            "Could not read the folder: {0}",
        // TequilaKit/Support/Identifiers.swift
        "{0} 이름이 규칙에 맞지 않습니다: '{1}' (소문자, 숫자, _, - 만 사용, 영숫자로 시작, 최대 32자)":
            "{0} name is not valid: '{1}' (use only lowercase letters, digits, _ and -, start with a letter or digit, 32 characters at most)",
        "KEY=VALUE 형식이 아닙니다: '{0}'":
            "Not in KEY=VALUE format: '{0}'",
        "환경변수 이름이 잘못됐습니다: '{0}'":
            "Invalid environment variable name: '{0}'",
        // TequilaKit/Support/JSONFile.swift
        "파일을 읽을 수 없습니다: {0}":
            "Could not read the file: {0}",
        "JSON 형식이 잘못됐습니다: {0} ({1})":
            "Invalid JSON: {0} ({1})",
        "필드 없음: {0}":
            "missing field: {0}",
        "타입 불일치: {0}":
            "wrong type: {0}",
        // tequila/BottleCommands.swift
        "보틀 생성 후 prefix 초기화":
            "Create a bottle and initialize its prefix",
        "보틀 이름 (소문자, 숫자, _, -)":
            "Bottle name (lowercase letters, digits, _, -)",
        "런타임 id. 생략하면 기본 런타임":
            "Runtime id. Uses the default runtime if omitted",
        "LANG, LC_ALL 값 (예: ja_JP.UTF-8)":
            "LANG and LC_ALL value (e.g. ja_JP.UTF-8)",
        "--locale ja_JP.UTF-8 의 줄임":
            "Short for --locale ja_JP.UTF-8",
        "렌더러 (wined3d, dxvk, d3dmetal). 생략하면 gptk 런타임은 d3dmetal, 그 외는 wined3d":
            "Renderer (wined3d, dxvk, d3dmetal). If omitted, d3dmetal for gptk runtimes and wined3d for others",
        "--jp와 --locale은 함께 쓸 수 없습니다":
            "--jp and --locale cannot be used together",
        "보틀 목록: 이름, 런타임, 렌더러, 로케일, 디스크 사용량":
            "List bottles: name, runtime, renderer, locale, disk usage",
        "보틀이 없습니다. `tequila create <이름>`으로 만드세요.":
            "There are no bottles. Create one with `tequila create <name>`.",
        "{0} (기본)":
            "{0} (default)",
        "로케일":
            "Locale",
        "디스크":
            "Disk",
        "보틀 설정 전체와 최종 합성 환경변수 출력":
            "Print all bottle settings and the final environment",
        "보틀 이름":
            "Bottle name",
        "경로: {0}":
            "Path: {0}",
        "  (없음)":
            "  (none)",
        "합성 환경변수 (현재 환경과 다른 것)":
            "Final environment (differences from the current one)",
        "  (상속 환경에서 제거: {0})":
            "  (removed from the inherited environment: {0})",
        "환경을 합성할 수 없습니다: {0}":
            "Could not build the environment: {0}",
        "보틀 설정 변경":
            "Change bottle settings",
        "tequila set <이름> runtime <id|default>   # default면 기본 런타임을 따름\ntequila set <이름> locale <값|none>   # none이면 상속값 유지\ntequila set <이름> crash-dialog <on|off>   # off면 프로그램이 죽어도 Wine 크래시 대화상자를 띄우지 않음":
            "tequila set <name> runtime <id|default>   # default follows the default runtime\ntequila set <name> locale <value|none>   # none keeps the inherited value\ntequila set <name> crash-dialog <on|off>   # off hides Wine's crash dialog when a program crashes",
        "바꿀 항목 (runtime, locale, crash-dialog)":
            "Setting to change (runtime, locale, crash-dialog)",
        "값":
            "Value",
        "crash-dialog 값은 on 또는 off입니다":
            "crash-dialog must be on or off",
        "null (기본 런타임)":
            "null (default runtime)",
        "null (상속값 유지)":
            "null (inherited value)",
        "보틀 환경변수 관리":
            "Manage bottle environment variables",
        "tequila env <이름> set KEY=VALUE\ntequila env <이름> unset KEY\ntequila env <이름> list":
            "tequila env <name> set KEY=VALUE\ntequila env <name> unset KEY\ntequila env <name> list",
        "동작 (set, unset, list)":
            "Action (set, unset, list)",
        "KEY=VALUE 또는 KEY":
            "KEY=VALUE or KEY",
        "{0}에는 {1}가 필요합니다":
            "{0} needs {1}",
        "WINEDLLOVERRIDES는 dllOverrides·렌더러 설정과 합쳐집니다 (같은 DLL은 이 값이 이김). `tequila dll`을 권장합니다":
            "WINEDLLOVERRIDES is merged with dllOverrides and the renderer settings (this value wins for the same DLL). We recommend `tequila dll`",
        "WINEPREFIX를 바꾸면 이 보틀의 prefix 대신 다른 경로를 쓰게 됩니다":
            "Changing WINEPREFIX makes programs use another path instead of this bottle's prefix",
        "설정돼 있지 않은 변수입니다: {0}":
            "This variable is not set: {0}",
        "지웠습니다: {0}":
            "Removed: {0}",
        "보틀 DLL 오버라이드 관리 (bottle.json의 dllOverrides)":
            "Manage bottle DLL overrides (dllOverrides in bottle.json)",
        "tequila dll <이름> set d3d9=n,b   # 모드: n, b, n,b, b,n, 빈 값(비활성)\ntequila dll <이름> unset d3d9\ntequila dll <이름> list":
            "tequila dll <name> set d3d9=n,b   # modes: n, b, n,b, b,n, empty (disabled)\ntequila dll <name> unset d3d9\ntequila dll <name> list",
        "이름=모드 또는 이름":
            "name=mode or name",
        "{0}에는 DLL 이름이 필요합니다":
            "{0} needs a DLL name",
        "{0}={1}  (렌더러 {2})":
            "{0}={1}  (renderer {2})",
        "설정돼 있지 않은 DLL입니다: {0}":
            "This DLL is not set: {0}",
        "prefix/만 휴지통으로 보내고 다시 초기화. 설정은 유지":
            "Move only prefix/ to the Trash and initialize it again. Settings are kept",
        "확인 없이 진행":
            "Do not ask for confirmation",
        "보틀 {0}의 prefix(설치한 게임 데이터 포함)를 휴지통으로 보내고 다시 만들까요?":
            "Move the prefix of the bottle “{0}” (including installed game data) to the Trash and create it again?",
        "취소했습니다.":
            "Canceled.",
        "보틀 디렉터리 전체를 휴지통으로. 이 보틀을 쓰는 게임 프로필도 함께 지울지 물음":
            "Move the whole bottle folder to the Trash. Asks whether to delete the game profiles that use it too",
        "확인 없이 진행 (게임 프로필도 함께 삭제)":
            "Do not ask for confirmation (also deletes game profiles)",
        "보틀 {0}을(를) 휴지통으로 옮길까요?":
            "Move the bottle “{0}” to the Trash?",
        "이 보틀을 쓰는 게임 프로필:":
            "Game profiles that use this bottle:",
        "게임 프로필도 함께 지울까요? (게임 파일은 건드리지 않습니다)":
            "Delete the game profiles too? (Game files are not touched)",
        "휴지통으로 옮겼습니다: {0}":
            "Moved to the Trash: {0}",
        "세이브 폴더는 남겨 두었습니다: {0} (같은 이름으로 다시 만들면 연결됩니다)":
            "The saves folder was kept: {0} (it is linked again if you create a bottle with the same name)",
        "게임 프로필 {0}개를 지웠습니다":
            "Deleted {0} game {0|profile|profiles}",
        "남은 게임 프로필은 보틀이 없어 실행되지 않습니다: {0}":
            "The remaining game profiles have no bottle and will not start: {0}",
        "prefix/drive_c를 Finder로 열기":
            "Open prefix/drive_c in Finder",
        "drive_c가 없습니다: {0}, `tequila reset {1}`":
            "There is no drive_c: {0}. `tequila reset {1}`",
        "Finder로 열지 못했습니다: {0}":
            "Could not open in Finder: {0}",
        // tequila/BottleExtrasCommands.swift
        "OpenGL을 Mesa(zink → Vulkan)로 돌리기 (on, off, status)":
            "Run OpenGL on Mesa (zink → Vulkan) (on, off, status)",
        "Wine의 macOS OpenGL은 2.1까지라 OpenGL 3.3 이상을 요구하는 게임은 회색 화면 뒤 꺼짐\non: pal1000/mesa-dist-win의 opengl32.dll·libgallium_wgl.dll을 prefix의 system32·syswow64에 넣고(원본은 백업)\n    opengl32=n,b, GALLIUM_DRIVER=zink, MESA_GL_VERSION_OVERRIDE=4.5COMPAT, MESA_GLSL_VERSION_OVERRIDE=450을 씀\n    zink가 쓸 Vulkan 드라이버 KosmicKrisp가 없으면 함께 받음\noff: 원본 DLL로 되돌리고 설정을 뺌\n보틀 전체에 적용됨: Wine 내장 Direct3D(wined3d)도 OpenGL을 쓰므로 wined3d 게임도 Mesa를 거침":
            "Wine's OpenGL on macOS only goes up to 2.1, so games that need OpenGL 3.3 or later quit after a gray screen\non: puts opengl32.dll and libgallium_wgl.dll from pal1000/mesa-dist-win into the prefix's system32 and syswow64 (originals are backed up)\nand sets opengl32=n,b, GALLIUM_DRIVER=zink, MESA_GL_VERSION_OVERRIDE=4.5COMPAT, MESA_GLSL_VERSION_OVERRIDE=450\nAlso downloads KosmicKrisp, the Vulkan driver zink uses, if it is missing\noff: restores the original DLLs and removes the settings\nApplies to the whole bottle: Wine's built-in Direct3D (wined3d) also uses OpenGL, so wined3d games go through Mesa too",
        "동작 (on, off, status)":
            "Action (on, off, status)",
        "{0}: OpenGL → Wine 기본":
            "{0}: OpenGL → Wine's own",
        "Wine 기본":
            "Wine's own",
        "받아 둔 Mesa: {0}":
            "Downloaded Mesa: {0}",
        "Microsoft Edge WebView2 런타임 설치·확인 (install, status)":
            "Install or check the Microsoft Edge WebView2 runtime (install, status)",
        "STOVE처럼 웹 화면을 쓰는 런처는 WebView2가 없으면 powershell로 설치하려다(Wine에서는 동작하지 않음) 조용히 꺼짐\ninstall: Microsoft의 부트스트래퍼(MicrosoftEdgeWebview2Setup.exe, 약 2MB)를 받아 보틀에서 /silent /install로 돌림\n         부트스트래퍼가 런타임 본체(수백 MB)를 인터넷에서 더 받음":
            "Without WebView2, launchers that use web pages, such as STOVE, try to install it with powershell (which does not work in Wine) and quit silently\ninstall: downloads Microsoft's bootstrapper (MicrosoftEdgeWebview2Setup.exe, about 2 MB) and runs it in the bottle with /silent /install\nThe bootstrapper then downloads the runtime itself (several hundred MB)",
        "동작 (install, status)":
            "Action (install, status)",
        "{0}: WebView2 {1}이 이미 있습니다":
            "{0}: WebView2 {1} is already installed",
        "WebView2 설치 중… (몇 분 걸릴 수 있습니다)":
            "Installing WebView2… (may take a few minutes)",
        "부트스트래퍼 받는 중 {0}%":
            "Downloading the bootstrapper {0}%",
        "{0}: WebView2 {1} 설치 완료":
            "{0}: WebView2 {1} installed",
        // tequila/ClientCommands.swift
        "게임 클라이언트(STOVE) 설치":
            "Install a game client (STOVE)",
        "클라이언트를 전용 보틀에 설치":
            "Install a client into its own bottle",
        "보틀 준비 → 설치 파일 받기와 확인 → 설치 → WebView2 순서로 함. 실패한 뒤 다시 실행하면 이어서 함\n설치 창이 뜨면 직접 누름. --yes여도 받은 파일이 확인한 것과 다르면 멈춤":
            "Prepares the bottle, downloads and checks the installer, installs the client, then installs WebView2. If it fails, run it again to continue\nClick through the installer window yourself. Even with --yes, it stops if the downloaded file is not the one we tested",
        "클라이언트 (stove)":
            "Client (stove)",
        "묻지 않고 진행":
            "Do not ask questions",
        "모르는 클라이언트입니다: {0} (쓸 수 있는 것: {1})":
            "Unknown client: {0} (available: {1})",
        "macOS {0} 이상이 필요합니다":
            "macOS {0} or later is needed",
        "{0}가 이미 설치돼 있습니다 ({1} 보틀)":
            "{0} is already installed (bottle {1})",
        "받을 것:":
            "To download:",
        "\"{0}\" 보틀을 씁니다. 켜져 있는 프로그램은 끕니다":
            "Uses the bottle \"{0}\". Programs running in it will be closed",
        "\"{0}\" 보틀을 새로 만듭니다":
            "Creates a new bottle, \"{0}\"",
        "설치할까요?":
            "Install it?",
        "그만두었습니다":
            "Stopped",
        "확인한 설치 파일과 다릅니다. {0}가 새 버전을 냈을 수 있습니다 ({1})":
            "This is not the installer we tested. {0} may have released a new version ({1})",
        "그래도 계속할까요?":
            "Continue anyway?",
        "Tequila 앱에서 {0}를 열고 로그인하세요":
            "Open {0} in the Tequila app and sign in",
        // tequila/Console.swift
        "오류: {0}":
            "Error: {0}",
        "경고:":
            "Warning:",
        "확인이 필요한 작업입니다. 터미널에서 실행하거나 --yes를 붙이세요":
            "This action needs confirmation. Run it in a terminal or add --yes",
        // tequila/DoctorCommand.swift
        "실행 환경을 점검하고 항목별 OK/WARN/FAIL과 해결 방법을 출력함":
            "Check the system and print OK/WARN/FAIL for each item with how to fix it",
        // tequila/GameCommands.swift
        "게임 프로필 관리 (games.json)":
            "Manage game profiles (games.json)",
        "게임 프로필 등록":
            "Add a game profile",
        "예: tequila game add sample-rpg --bottle jp --exe ~/Games/rpg/Game.exe --title \"예시 RPG\" -- -windowed":
            "e.g. tequila game add sample-rpg --bottle jp --exe ~/Games/rpg/Game.exe --title \"Sample RPG\" -- -windowed",
        "게임 id (소문자, 숫자, _, -)":
            "Game id (lowercase letters, digits, _, -)",
        "실행할 보틀":
            "Bottle to run it in",
        "실행 파일 (macOS 경로 또는 C:\\ 경로)":
            "Executable (macOS path or C:\\ path)",
        "표시 이름":
            "Display name",
        "게임 전용 환경변수 KEY=VALUE (여러 번 가능)":
            "Environment variable for this game only, KEY=VALUE (repeatable)",
        "게임 전용 DLL 오버라이드 이름=모드 (여러 번 가능)":
            "DLL override for this game only, name=mode (repeatable)",
        "실행 방식: wine 또는 nwjs (맥용 NW.js). 생략하면 exe 옆에 nw.dll·package.json이 있을 때 nwjs":
            "How to run it: wine or nwjs (NW.js for Mac). If omitted, nwjs when nw.dll and package.json are next to the exe",
        "게임에 넘길 인자 (-- 뒤)":
            "Arguments passed to the game (after --)",
        "등록했습니다: {0} → {1} : {2}":
            "Added: {0} → {1} : {2}",
        "게임 폴더({0}) 밖의 경로입니다. 다른 기기에서도 쓰려면 게임 폴더 아래로 옮기는 것을 권장합니다.":
            "This path is outside the game folder ({0}). To use it on other Macs too, we recommend moving it into the game folder.",
        "등록된 게임과 마지막 실행 시각":
            "List games and when they were last played",
        "등록된 게임이 없습니다. `tequila game add`로 등록하세요.":
            "There are no games. Add one with `tequila game add`.",
        "마지막 실행":
            "Last played",
        "게임 실행 방식 바꾸기: wine(보틀의 Wine) 또는 nwjs(맥용 NW.js)":
            "Change how a game runs: wine (the bottle's Wine) or nwjs (NW.js for Mac)",
        "게임 id":
            "Game id",
        "wine 또는 nwjs":
            "wine or nwjs",
        "NW.js 게임 폴더가 아닙니다 (exe 옆에 nw.dll, package.json 필요): {0}":
            "Not an NW.js game folder (needs nw.dll and package.json next to the exe): {0}",
        "맥용 NW.js로 실행":
            "runs with NW.js for Mac",
        "Wine으로 실행":
            "runs with Wine",
        "프로필만 삭제. 게임 파일은 건드리지 않음":
            "Delete only the profile. Game files are not touched",
        "프로필을 지웠습니다: {0} (게임 파일은 그대로)":
            "Profile deleted: {0} (game files are kept)",
        "게임 프로필대로 실행하고 마지막 실행 시각 갱신. Wine 종료 코드를 그대로 돌려줌":
            "Start a game with its profile and record when it was played. Returns Wine's exit code",
        "이번 실행에만 쓸 환경변수 KEY=VALUE":
            "Environment variable for this run only, KEY=VALUE",
        "시작만 하고 PID와 로그 경로를 출력한 뒤 종료":
            "Only start it, print the PID and log path, then exit",
        "Wine 출력을 터미널에도 표시":
            "Also show Wine output in the terminal",
        "Steam 게임이어도 Steam 클라이언트 로그인을 기다리지 않음":
            "Do not wait for the Steam client to sign in, even for Steam games",
        "이번 한 번만 레시피의 값과 준비 확인 없이 켬 (켜는 방법은 그대로)":
            "Start without the recipe's values and checks this one time (how it starts stays the same)",
        "이 레시피에는 macOS {0} 이상이 필요합니다. 레시피 없이 켜려면 --no-recipe":
            "This recipe needs macOS {0} or later. To start without the recipe: --no-recipe",
        "빠진 것이 있어 켜지 않았습니다: {0}\n준비하려면: tequila recipe prepare {1}":
            "Not started because something is missing: {0}\nTo prepare it: tequila recipe prepare {1}",
        "확인한 버전은 DXVK {0}, 지금은 {1}입니다 (바꾸려면 tequila recipe prepare {2})":
            "Tested with DXVK {0}. You have {1} (to change: tequila recipe prepare {2})",
        "Steam을 켭니다 ({0} 보틀, PID {1})":
            "Starting Steam (bottle {0}, PID {1})",
        "로그: {0}":
            "Log: {0}",
        "5초 안에 끝나지 않아 강제 종료":
            "It did not quit within 5 seconds, so it was forced to quit",
        "  맥용 NW.js로 실행합니다 (Wine 없이). 세이브는 게임 폴더 안 그대로":
            "  Running with NW.js for Mac (without Wine). Saves stay in the game folder",
        "맥용 NW.js가 아직 없습니다: tequila nwjs install":
            "NW.js for Mac is not installed yet: tequila nwjs install",
        // tequila/ImportCommand.swift
        "윈도우에서 만든 전송 폴더(tequila-export.ps1)의 게임·세이브·레지스트리를 들이고 게임 등록":
            "Import games, saves and registry keys from a transfer folder made on Windows (tequila-export.ps1) and add the games",
        "윈도우에서 (PowerShell):\n  powershell -ExecutionPolicy Bypass -File tequila-export.ps1 -Games \"D:\\Games\\RJ01234567\" -Out E:\\tequila-transfer\n맥에서:\n  tequila import /Volumes/<드라이브>/tequila-transfer --bottle jp\n\n게임 폴더는 ~/games/<이름>으로, 세이브는 ~/games/saves/<보틀>/ 아래 원래 위치(AppData/... 등)로 복사함\n이미 있는 파일은 덮어쓰지 않음. --update를 주면 윈도우 쪽이 더 새로운 파일만 바꾸고 기존 파일은 휴지통으로 보냄\n여러 번 실행해도 안전함":
            "On Windows (PowerShell):\npowershell -ExecutionPolicy Bypass -File tequila-export.ps1 -Games \"D:\\Games\\RJ01234567\" -Out E:\\tequila-transfer\nOn the Mac:\ntequila import /Volumes/<drive>/tequila-transfer --bottle jp\n\nGame folders are copied to ~/games/<name>, and saves to their original places (AppData/... and so on) under ~/games/saves/<bottle>/\nExisting files are not overwritten. With --update, only files that are newer on Windows are replaced, and the old ones go to the Trash\nIt is safe to run this more than once",
        "전송 폴더 (manifest.json이 있는 폴더)":
            "Transfer folder (contains manifest.json)",
        "게임을 넣을 보틀. 보틀이 하나뿐이면 생략 가능":
            "Bottle to put the games in. Can be omitted if there is only one bottle",
        "이미 있는 파일 중 윈도우 쪽이 더 새로운 것은 바꿈 (기존 파일은 휴지통으로)":
            "Replace existing files when the Windows copy is newer (old files go to the Trash)",
        "복사하지 않고 무엇을 어디로 옮길지만 출력":
            "Only print what would be copied where, without copying",
        "실행 파일을 묻지 않고 가장 그럴듯한 것으로 고름":
            "Choose the most likely executable without asking",
        "전송 폴더: {0} (만든 시각 {1})":
            "Transfer folder: {0} (made {1})",
        "보틀: {0}":
            "Bottle: {0}",
        "  게임 폴더 → {0}{1}":
            "  Game folder → {0}{1}",
        " (이미 있음: 없는 파일만 복사)":
            " (already there: copies only missing files)",
        "  게임 폴더: {0} ({1})":
            "  Game folder: {0} ({1})",
        "찾음":
            "found",
        "이미 있음":
            "already there",
        "  게임 폴더: 못 찾음, {0} 또는 ~/games/<아무 폴더>/{1}에 두면 등록됩니다":
            "  Game folder: not found. Put it in {0} or ~/games/<any folder>/{1} to add it",
        "  세이브 → {0}{1}":
            "  Saves → {0}{1}",
        " (전송 폴더에 없음)":
            " (missing from the transfer folder)",
        "  게임 폴더 안 세이브 → {0}":
            "  Saves inside the game folder → {0}",
        " (게임 폴더가 없어 넣지 못함)":
            " (no game folder, so not copied)",
        "  레지스트리 → 보틀 {0}: {1}":
            "  Registry → bottle {0}: {1}",
        " (이미 있음: 덮어씀)":
            " (already there: overwrite)",
        " (이미 있음: 건너뜀, --update면 덮어씀)":
            " (already there: skip, or overwrite with --update)",
        "추가 세이브 → {0}":
            "Extra saves → {0}",
        "(--dry-run: 아무것도 바꾸지 않았습니다)":
            "(--dry-run: nothing was changed)",
        "게임 폴더 안 세이브 파일 {0}개":
            "{0} save {0|file|files} inside the game folder",
        "이미 있는 레지스트리 키 {0}개 건너뜀 (--update면 덮어씀)":
            "{0} existing registry {0|key|keys} skipped (--update overwrites them)",
        "  실행: tequila play {0}":
            "  To play: tequila play {0}",
        "세이브 폴더: {0}":
            "Saves folder: {0}",
        "보틀 없음: {0}, 먼저 만드세요: tequila create {1} --jp":
            "No such bottle: {0}. Create it first: tequila create {1} --jp",
        "보틀이 없습니다. 먼저 만드세요: tequila create jp --jp":
            "There is no bottle. Create one first: tequila create jp --jp",
        "보틀이 여러 개입니다. --bottle로 지정하세요: {0}":
            "There are several bottles. Choose one with --bottle: {0}",
        "  실행 파일: 찾지 못함":
            "  Executable: not found",
        "  실행 파일: {0}{1}":
            "  Executable: {0}{1}",
        " (후보 여럿, 가져올 때 묻습니다)":
            " (several candidates, you will be asked when importing)",
        "    후보: {0}":
            "    Candidate: {0}",
        "{0}: 실행 파일을 고르세요":
            "{0}: choose the executable",
        "  0) 등록하지 않음":
            "  0) Do not add",
        "번호 [1]: ":
            "Number [1]: ",
        // tequila/InitCommands.swift
        "tequila-setup.json 갱신 실패: {0}":
            "Could not update tequila-setup.json: {0}",
        "이 기기 세팅: 게임 폴더 준비, 런타임 설치, tequila-setup.json대로 보틀·게임 재현":
            "Set up this Mac: prepare the game folder, install a runtime, and recreate bottles and games from tequila-setup.json",
        "다른 맥에서 옮겨 온 ~/games/tequila-setup.json이 있으면 그대로 적용함 (런타임 설치, 보틀 생성,\n렌더러·폰트 적용, 게임 등록). 없으면 런타임만 설치함. 여러 번 실행해도 안전함\n끝나면 이 기기의 상태를 tequila-setup.json에 쓰고, 이후 설정이 바뀔 때마다 자동으로 갱신함":
            "If there is a ~/games/tequila-setup.json from another Mac, it is applied as is (installs runtimes, creates bottles,\nsets renderers and fonts, adds games). If not, only a runtime is installed. It is safe to run this more than once\nAt the end, this Mac's state is written to tequila-setup.json, which is then updated whenever settings change",
        "적용할 설정 파일. 생략하면 게임 폴더의 tequila-setup.json":
            "Setup file to apply. Uses tequila-setup.json in the game folder if omitted",
        "데이터: {0}":
            "Data: {0}",
        "게임 폴더: {0}":
            "Game folder: {0}",
        "Rosetta 2가 없습니다. 먼저 설치하세요: softwareupdate --install-rosetta --agree-to-license":
            "Rosetta 2 is not installed. Install it first: softwareupdate --install-rosetta --agree-to-license",
        "설정 파일이 없습니다: {0}":
            "No such setup file: {0}",
        "설정 파일: {0}":
            "Setup file: {0}",
        "설정 파일 없음, 런타임만 준비합니다":
            "No setup file, preparing only a runtime",
        "세팅 완료":
            "Setup finished",
        "설치한 런타임":
            "Installed runtimes",
        "만든 보틀":
            "Created bottles",
        "설정을 맞춘 보틀":
            "Updated bottles",
        "등록한 게임":
            "Added games",
        "갱신한 게임":
            "Updated games",
        "레지스트리 세이브를 가져온 보틀":
            "Bottles with imported registry saves",
        "  게임 파일 없음(복사 필요): {0}":
            "  Game files missing (copy them): {0}",
        "  설정 파일: {0} (설정이 바뀌면 자동 갱신)":
            "  Setup file: {0} (updated automatically when settings change)",
        "이 기기의 런타임·보틀·게임 설정을 tequila-setup.json으로 저장 (다른 기기에서 tequila init으로 재현)":
            "Save this Mac's runtimes, bottles and games to tequila-setup.json (recreate them on another Mac with tequila init)",
        "저장할 위치. 생략하면 게임 폴더의 tequila-setup.json":
            "Where to save. Uses tequila-setup.json in the game folder if omitted",
        "저장했습니다: {0}":
            "Saved: {0}",
        "  런타임 {0}, 보틀 {1}개, 게임 {2}개":
            "  Runtime {0}, {1} {1|bottle|bottles}, {2} {2|game|games}",
        // tequila/JapaneseCommands.swift
        "일본어 폰트 치환 (실험). MS Gothic/Mincho 등을 macOS 기본 일본어 폰트(Hiragino)로 바꿈":
            "Japanese font substitution (experimental). Replaces MS Gothic, MS Mincho and so on with the Japanese font in macOS (Hiragino)",
        "등록한 치환 값 지우기":
            "Remove the substitutions",
        "현재 치환 값만 출력":
            "Only print the current substitutions",
        "--jp, --remove, --show 중 하나를 지정하세요":
            "Use one of --jp, --remove and --show",
        "(치환 없음)":
            "(no substitutions)",
        "일본어 폰트 치환을 등록했습니다. 실행 중인 게임은 다시 시작하세요.":
            "Japanese font substitution is set up. Restart games that are running.",
        "압축 해제. DLsite zip의 Shift-JIS(CP932) 파일명을 올바르게 풀기":
            "Extract an archive, reading Shift-JIS (CP932) file names in DLsite zips correctly",
        "풀 위치. 생략하면 게임 폴더(~/games) 아래 압축 파일 이름의 폴더":
            "Where to extract. If omitted, a folder named after the archive in the game folder (~/games)",
        "압축 안 파일명 인코딩 (cp932, utf-8 등)":
            "Encoding of file names in the archive (cp932, utf-8 and so on)",
        "풀었습니다: {0}":
            "Extracted: {0}",
        "  … 외 {0}개":
            "  … and {0} more",
        "등록 예: tequila game add <id> --bottle <보틀> --exe \"{0}/<실행 파일>.exe\"":
            "To add it: tequila game add <id> --bottle <bottle> --exe \"{0}/<executable>.exe\"",
        // tequila/NWJSCommands.swift
        "맥용 NW.js 관리. RPG Maker MV/MZ 등 NW.js 게임을 Wine 없이 실행할 때 씀":
            "Manage NW.js for Mac, used to run NW.js games such as RPG Maker MV/MZ without Wine",
        "윈도우용 RPG Maker MV/MZ 게임에 든 32비트 NW.js는 Wine에서 시작하자마자 죽음\n게임 본체(www/, js/)는 HTML5라서 맥용 NW.js로 게임 폴더를 열면 그대로 돌아감\nnw.dll과 package.json이 있는 게임은 import·game add 때 자동으로 NW.js 실행으로 등록됨":
            "The 32-bit NW.js shipped with RPG Maker MV/MZ games for Windows crashes right away in Wine\nThe game itself (www/, js/) is HTML5, so it runs as is when NW.js for Mac opens the game folder\nGames with nw.dll and package.json are set to run with NW.js automatically by import and game add",
        "nwjs.io에서 맥용 NW.js를 받아 설치 (체크섬 확인)":
            "Download NW.js for Mac from nwjs.io and install it (verifies the checksum)",
        "버전 (예: 0.121.0). 생략하면 현재 안정 버전":
            "Version (e.g. 0.121.0). Uses the current stable version if omitted",
        "설치된 맥용 NW.js 버전":
            "List installed versions of NW.js for Mac",
        "설치된 NW.js가 없습니다: tequila nwjs install":
            "NW.js is not installed: tequila nwjs install",
        "{0} (사용)":
            "{0} (in use)",
        // tequila/RecipeCommands.swift
        "확인된 게임 설정(레시피) 보기와 준비 (list, show, prepare)":
            "View and prepare tested game settings (recipes) (list, show, prepare)",
        "레시피는 앱에 들어 있고, 게임을 켤 때 값을 합침: 보틀 → 레시피 → 게임에 직접 넣은 값.\n게임마다 켜고 끄기: tequila game recipe <게임> on|off":
            "Recipes are built into the app. Their values are merged when a game starts: bottle → recipe → values set on the game itself.\nTurn it on or off for each game: tequila game recipe <game> on|off",
        "레시피, 확인한 기기, 이 맥에 설치됐는지":
            "List recipes, the Macs they were tested on, and whether the game is installed here",
        "레시피가 없습니다. Tequila 앱을 한 번 열면 들어갑니다":
            "There are no recipes. Opening the Tequila app once adds them",
        "설치된 곳":
            "Installed in",
        "건너뛴 파일 {0}: {1}":
            "Skipped file {0}: {1}",
        "레시피의 값과 알아 둘 것":
            "Show a recipe's values and what to know about it",
        "레시피 id (tequila recipe list)":
            "Recipe id (tequila recipe list)",
        "그런 레시피가 없습니다: {0}, `tequila recipe list`로 확인하세요":
            "No such recipe: {0}. Check with `tequila recipe list`",
        "켜는 방법: 게임을 바로":
            "How it starts: the game directly",
        "켜는 방법: Steam을 거쳐":
            "How it starts: through Steam",
        "켜는 방법: {0}에서 시작":
            "How it starts: from {0}",
        "그래픽 드라이버 {0}":
            "Graphics driver {0}",
        "필요한 것":
            "Needs",
        "macOS {0} 이상":
            "macOS {0} or later",
        "보틀 언어 {0}":
            "Bottle language {0}",
        "보틀 DLL {0}={1}":
            "Bottle DLL {0}={1}",
        "게임의 레시피에 필요한 것을 받아 보틀에 넣음":
            "Download what a game's recipe needs and put it into the bottle",
        "받을 것과 영향을 보여 주고 확인을 받음. 보틀에서 게임이 돌고 있으면 시작하지 않음":
            "Shows what will be downloaded and changed, then asks. Does not start while a game is running in the bottle",
        "이 게임은 레시피를 쓰지 않습니다. 켜려면 `tequila game recipe {0} on`":
            "This game does not use a recipe. To turn it on: `tequila game recipe {0} on`",
        "{0}: 필요한 것이 다 있습니다":
            "{0}: everything needed is in place",
        "{0}에 필요한 것:":
            "{0} needs:",
        "  확인한 버전은 DXVK {0}, 지금은 {1}입니다":
            "  Tested with DXVK {0}. You have {1}",
        "준비할까요?":
            "Prepare it?",
        "DXVK {0}로 바꿀까요?":
            "Switch to DXVK {0}?",
        "지금 버전을 그대로 씁니다. 다시 묻지 않습니다":
            "Keeping the current version. You will not be asked again",
        "준비를 마쳤습니다: tequila play {0}":
            "Ready: tequila play {0}",
        "껐으니 다시 켜서 쓰세요: {0}":
            "These were closed, so start them again: {0}",
        "받는 중 {0}%":
            "Downloading {0}%",
        "게임에 레시피(확인된 설정) 쓰기: on 또는 off":
            "Use a recipe (tested settings) for a game: on or off",
        "on: 게임에 직접 넣은 값 중 레시피와 같은 것은 빼고, 다른 것은 그대로 두어 레시피보다 먼저 씀":
            "on: removes values set on the game that match the recipe. Values that differ are kept and used before the recipe's",
        "on 또는 off":
            "on or off",
        "{0}: 레시피 {1} 사용":
            "{0}: using the recipe {1}",
        "{0}: 레시피를 쓰지 않습니다 (켜는 방법은 그대로)":
            "{0}: not using a recipe (how it starts stays the same)",
        // tequila/RendererCommand.swift
        "렌더러 전환 (wined3d, dxvk, d3dmetal)":
            "Switch the renderer (wined3d, dxvk, d3dmetal)",
        "dxvk: DXVK-macOS DLL을 prefix에 복사하고 n,b로 오버라이드 (원본은 prefix/.bottle-backup에 백업)\nwined3d: 오버라이드만 b로 바꿈. --restore를 주면 백업한 원본 DLL도 되돌림\nd3dmetal: gptk 런타임 보틀 전용. 내장 d3d11/d3d12/dxgi(= D3DMetal)를 쓰도록 b로 바꾸고 ROSETTA_ADVERTISE_AVX=1을 넣음":
            "dxvk: copies the DXVK-macOS DLLs into the prefix and overrides them with n,b (originals are backed up in prefix/.bottle-backup)\nwined3d: only changes the overrides to b. With --restore, the original DLLs are restored too\nd3dmetal: only for bottles on gptk runtimes. Sets b so the built-in d3d11/d3d12/dxgi (= D3DMetal) are used, and sets ROSETTA_ADVERTISE_AVX=1",
        "렌더러 (wined3d, dxvk, d3dmetal)":
            "Renderer (wined3d, dxvk, d3dmetal)",
        "DXVK 버전 (예: 1.10.3-20230507-repack, 3.2). 생략하면 설치된 최신, 없으면 Gcenx/DXVK-macOS 최신. 2.x 이후(Sikarugir-App/dxvk)는 Vulkan 드라이버 KosmicKrisp도 받아 씀. `3.2-gplasync`처럼 쓰면 비동기 셰이더 컴파일 버전을 받고 DXVK_ASYNC=1을 켬":
            "DXVK version (e.g. 1.10.3-20230507-repack, 3.2). If omitted, the latest installed one, or the latest from Gcenx/DXVK-macOS. 2.x and later (Sikarugir-App/dxvk) also download the Vulkan driver KosmicKrisp. `3.2-gplasync` downloads the version with asynchronous shader compilation and sets DXVK_ASYNC=1",
        "wined3d로 되돌릴 때 백업한 원본 DLL도 복원":
            "When switching back to wined3d, also restore the backed-up original DLLs",
        "--restore는 wined3d·d3dmetal과 함께만 쓸 수 있습니다":
            "--restore can only be used with wined3d or d3dmetal",
        "--dxvk-version은 dxvk와 함께만 쓸 수 있습니다":
            "--dxvk-version can only be used with dxvk",
        "{0}: 렌더러 {1}":
            "{0}: renderer {1}",
        "  오버라이드 {0}":
            "  Overrides {0}",
        "다운로드 중 {0}%":
            "Downloading {0}%",
        // tequila/RunCommands.swift
        "5초 안에 끝나지 않아 wineserver -k 실행":
            "It did not quit within 5 seconds, running wineserver -k",
        "\n중단 요청: Wine에 SIGINT 전달 (5초 뒤에도 실행 중이면 wineserver -k)":
            "\nInterrupted: sent SIGINT to Wine (runs wineserver -k if it is still running after 5 seconds)",
        "exe 실행. 작업 디렉터리는 exe가 있는 디렉터리":
            "Run an exe. The working directory is the folder that contains it",
        "<exe>는 macOS 경로 또는 C:\\ 로 시작하는 Windows 경로. .msi는 msiexec /i, .bat는 cmd /c로 실행함\n게임에 넘길 인자는 -- 뒤에 적음: tequila run jp Game.exe -- -fullscreen\n종료 코드는 Wine 프로세스의 종료 코드를 그대로 돌려줌":
            "<exe> is a macOS path or a Windows path starting with C:\\. .msi runs with msiexec /i and .bat with cmd /c\nPut arguments for the game after --: tequila run jp Game.exe -- -fullscreen\nReturns the exit code of the Wine process",
        "추가 환경변수 KEY=VALUE (여러 번 가능)":
            "Extra environment variable KEY=VALUE (repeatable)",
        "Wine 내장 도구 실행 (winecfg, regedit, taskmgr, explorer, cmd)":
            "Run a tool built into Wine (winecfg, regedit, taskmgr, explorer, cmd)",
        "도구 (winecfg, regedit, taskmgr, explorer, cmd)":
            "Tool (winecfg, regedit, taskmgr, explorer, cmd)",
        "시작만 하고 종료":
            "Only start it, then exit",
        "도구에 넘길 인자 (-- 뒤)":
            "Arguments passed to the tool (after --)",
        "cmd는 터미널에서 대화형으로 실행하므로 --detach를 쓸 수 없습니다":
            "cmd runs interactively in the terminal, so --detach cannot be used",
        "보틀(또는 --all이면 전체)의 wineserver에 -k를 보내 Wine 프로세스를 모두 끝냄":
            "Send -k to the wineserver of a bottle (or of all bottles with --all) and end all its Wine processes",
        "모든 보틀":
            "All bottles",
        "보틀 이름 또는 --all 중 하나를 지정하세요":
            "Give a bottle name or --all",
        "(실행 중인 wineserver 없음)":
            "(no wineserver running)",
        "합성 환경을 적용한 채로 $SHELL 실행. PATH 앞에 런타임 bin 추가":
            "Run $SHELL with the bottle's environment. Adds the runtime's bin to the front of PATH",
        "보틀 {0} 셸 ({1}). exit로 나갑니다.":
            "Shell for the bottle “{0}” ({1}). Type exit to leave.",
        // tequila/RuntimeCommands.swift
        "Wine 런타임(Gcenx WineHQ 빌드, GPTK 빌드) 다운로드와 관리":
            "Download and manage Wine runtimes (Gcenx WineHQ builds, GPTK builds)",
        "GitHub의 릴리스 목록과 asset 이름 출력":
            "List releases and asset names on GitHub",
        "표시할 flavor (staging, devel, stable, gptk)":
            "Flavor to show (staging, devel, stable, gptk)",
        "표시할 릴리스 수":
            "Number of releases to show",
        "    {0} 후보가 여럿, install 때 --asset으로 고르세요":
            "    Several {0} files. Choose one with --asset when installing",
        "* = {0} 설치 시 선택되는 파일":
            "* = file chosen when installing {0}",
        "런타임 설치. version을 생략하면 검증한 버전(staging {0}), latest면 최신":
            "Install a runtime. Without a version, installs the tested one (staging {0}). latest installs the newest",
        "릴리스 버전 (예: 11.23, gptk는 3.0-3, 최신은 latest)":
            "Release version (e.g. 11.23, 3.0-3 for gptk, latest for the newest)",
        "flavor (staging, devel, stable, gptk). gptk는 애플 Game Porting Toolkit (D3DMetal 포함, Wine 7.7 기반)":
            "flavor (staging, devel, stable, gptk). gptk is Apple's Game Porting Toolkit (includes D3DMetal, based on Wine 7.7)",
        "자동 매칭 대신 쓸 asset 파일 이름":
            "Asset file name to use instead of automatic matching",
        "설치된 런타임, 기본값, 사용 중인 보틀 수":
            "List installed runtimes, the default, and how many bottles use each",
        "설치된 런타임이 없습니다. `tequila runtime install`로 설치하세요.":
            "No runtime is installed. Install one with `tequila runtime install`.",
        "WINE 버전":
            "Wine version",
        "설치 시각":
            "Installed at",
        "기본 런타임 지정":
            "Set the default runtime",
        "런타임 id (예: staging-11.23)":
            "Runtime id (e.g. staging-11.23)",
        "런타임을 휴지통으로 이동. 사용 중인 보틀이 있으면 거부":
            "Move a runtime to the Trash. Refused if bottles use it",
        "런타임 id":
            "Runtime id",
        "다운로드 중 {0}% ({1} / {2})":
            "Downloading {0}% ({1} / {2})",
        // tequila/SavesCommand.swift
        "세이브 폴더(~/games/saves/<보틀>) 연결 확인과 레지스트리 세이브 동기화":
            "Check the saves folder (~/games/saves/<bottle>) links and sync registry saves",
        "보틀의 AppData, Saved Games, Documents는 게임 폴더의 saves/<보틀>/ 아래에 있음\n게임이 레지스트리(HKCU\\Software\\<회사>)에 저장한 값은 saves/<보틀>/wine-user.reg에 함께 보관함\n윈도우에서 가져온 세이브는 이 폴더의 같은 위치에 넣으면 됨\n예: C:\\Users\\<이름>\\AppData\\LocalLow\\<회사>\\<게임> → ~/games/saves/<보틀>/AppData/LocalLow/<회사>/<게임>\n\n이 명령은 링크를 바로잡고, wine-user.reg의 더 새로운 키를 보틀로 가져온 뒤, 보틀의 키를 다시 내보냄":
            "A bottle's AppData, Saved Games and Documents live in saves/<bottle>/ in the game folder\nValues games save to the registry (HKCU\\Software\\<company>) are kept with them in saves/<bottle>/wine-user.reg\nPut saves from a Windows PC in the same place in this folder\ne.g. C:\\Users\\<name>\\AppData\\LocalLow\\<company>\\<game> → ~/games/saves/<bottle>/AppData/LocalLow/<company>/<game>\n\nThis command repairs the links, imports newer keys from wine-user.reg into the bottle, then exports the bottle's keys again",
        "세이브 폴더를 Finder로 열기":
            "Open the saves folder in Finder",
        "연결됨":
            "linked",
        "연결 안 됨":
            "not linked",
        "  prefix에 있던 {0} 내용을 세이브 폴더로 옮겼습니다":
            "  Moved {0} from the prefix to the saves folder",
        "레지스트리 세이브: {0}":
            "Registry saves: {0}",
        // tequila/SteamCommands.swift
        "맥용 steamcmd로 Steam 게임의 윈도우 빌드를 받아 등록":
            "Download the Windows build of a Steam game with steamcmd for Mac and add it",
        "윈도우 Steam 클라이언트는 Wine에서 창이 빈 화면이라, Valve의 맥용 steamcmd로 게임 파일만 받음\n처음 한 번 `tequila steam login <계정>`으로 직접 로그인(비밀번호·Steam Guard)하면 이후에는 계정 이름만으로 받음\nSteam 클라이언트가 꼭 있어야 하는 게임(SteamAPI)은 보틀에 윈도우 Steam을 설치해 두면 `tequila play`가\nSteam을 켜고 로그인이 끝날 때까지 기다린 뒤 실행함 (`tequila steam status <보틀>`로 상태 확인).\n\n예:\n  tequila steam login myaccount\n  tequila steam get 1234560          # ~/games/steam/<제목>에 받고 steam 보틀에 등록\n  tequila steam get 1234560          # 다시 하면 업데이트\n  tequila steam status steam         # steam 보틀의 윈도우 Steam 클라이언트 로그인 상태":
            "Steam for Windows shows blank windows in Wine, so this downloads only the game files with Valve's steamcmd for Mac\nSign in once with `tequila steam login <account>` (password and Steam Guard). After that, only the account name is needed\nFor games that need the Steam client (SteamAPI), install Steam for Windows in the bottle. `tequila play` then\nstarts Steam, waits until you are signed in, and starts the game (check with `tequila steam status <bottle>`).\n\ne.g.\ntequila steam login myaccount\ntequila steam get 1234560          # download to ~/games/steam/<title> and add it to the steam bottle\ntequila steam get 1234560          # run again to update\ntequila steam status steam         # login state of Steam for Windows in the steam bottle",
        "보틀 안 윈도우 Steam 클라이언트 상태 (꺼짐 / 로그인 중 / 로그인 완료). 로그인 완료면 종료 코드 0":
            "Show the state of Steam for Windows in a bottle (off / signing in / signed in). The exit code is 0 when signed in",
        "로그인이 끝날 때까지 기다림 (최대 5분, 꺼져 있으면 켜지 않고 끝)":
            "Wait until signed in (5 minutes at most. If Steam is off, it ends without starting it)",
        "steamcmd를 받아 설치하고 자체 업데이트":
            "Download, install and update steamcmd",
        "steamcmd 실행 실패 (종료 코드 {0})":
            "steamcmd failed (exit code {0})",
        "steamcmd 준비 완료. 다음: tequila steam login <계정>":
            "steamcmd is ready. Next: tequila steam login <account>",
        "Steam에 로그인 (비밀번호·Steam Guard는 직접 입력). 계정 이름을 기억함":
            "Sign in to Steam (you type the password and Steam Guard code yourself). Remembers the account name",
        "Steam 계정 이름. 생략하면 지난번 계정":
            "Steam account name. Uses the last account if omitted",
        "계정 이름을 주세요: tequila steam login <계정>":
            "Give an account name: tequila steam login <account>",
        "password: 입력은 화면에 보이지 않습니다. 입력 소스를 영문(ABC)으로 두고 입력하세요.":
            "password: nothing appears while you type. Set your keyboard to English (ABC) first.",
        "Steam Guard 코드를 묻거나 휴대폰 Steam 앱에 승인 요청이 오면 처리하세요.":
            "If you are asked for a Steam Guard code or get a request in the Steam mobile app, respond to it.",
        "로그인하지 못했습니다 (steamcmd 종료 코드 {0}). 위 출력을 확인하고 다시 시도하세요":
            "Could not sign in (steamcmd exit code {0}). Check the output above and try again",
        "로그인 정보를 저장했습니다. 이제 받기: tequila steam get <appid>":
            "Your login is saved. Now download a game: tequila steam get <appid>",
        "윈도우 빌드를 ~/games/steam/<제목>에 받고 게임으로 등록. 이미 받은 게임이면 업데이트":
            "Download the Windows build to ~/games/steam/<title> and add it as a game. Updates it if already downloaded",
        "appid는 상점 주소 store.steampowered.com/app/<appid>/ 의 숫자":
            "appid is the number in the store link store.steampowered.com/app/<appid>/",
        "등록할 게임 id. 생략하면 제목에서 만듦":
            "Game id to add it as. Made from the title if omitted",
        "Steam 계정 이름. 생략하면 tequila steam login으로 저장한 계정":
            "Steam account name. Uses the account saved by tequila steam login if omitted",
        "받을 폴더. 생략하면 ~/games/steam/<제목> (이미 받은 적 있으면 그 폴더)":
            "Folder to download to. If omitted, ~/games/steam/<title> (or the folder used before)",
        "받은 파일 전체를 다시 검사 (깨진 파일 복구)":
            "Verify all downloaded files again (repairs damaged files)",
        "받기만 하고 게임으로 등록하지 않음":
            "Only download, do not add it as a game",
        "먼저 로그인하세요: tequila steam login <계정>":
            "Sign in first: tequila steam login <account>",
        "보틀이 없습니다: {0}, 만들기: tequila create {1} && tequila renderer {2} dxvk (또는 --bottle, --no-add)":
            "No such bottle: {0}. To create it: tequila create {1} && tequila renderer {2} dxvk (or use --bottle or --no-add)",
        "{0}: 상점 정보에 윈도우 버전이 없습니다":
            "{0}: the store page does not list a Windows version",
        "받기를 마치지 못했습니다 (steamcmd 종료 코드 {0}). 위 steamcmd 출력을 확인하세요.\n로그인 정보가 없거나 만료됐으면: tequila steam login {1}":
            "The download did not finish (steamcmd exit code {0}). Check the steamcmd output above.\nIf there is no saved login or it has expired: tequila steam login {1}",
        "받기 완료: {0}{1}":
            "Download finished: {0}{1}",
        "이미 등록된 게임입니다: {0}, 실행: tequila play {1}":
            "This game is already added: {0}. To play: tequila play {1}",
        "DirectX 11 이상 게임(Unity 등)은 DXVK가 필요합니다: tequila renderer {0} dxvk":
            "Games that use DirectX 11 or later (Unity and so on) need DXVK: tequila renderer {0} dxvk",
        "실행: tequila play {0}":
            "To play: tequila play {0}",
        "실행 파일(.exe)을 찾지 못했습니다. tequila game add로 직접 등록하세요":
            "No .exe file was found. Add it yourself with tequila game add",
        "실행 파일 후보가 여러 개라 등록하지 않았습니다:":
            "There are several possible executables, so it was not added:",
        "직접 등록: tequila game add <id> --bottle {0} --exe \"{1}/<위 경로>\"":
            "To add it: tequila game add <id> --bottle {0} --exe \"{1}/<path above>\"",
        // tequila/TequilaCLI.swift
        "macOS용 Wine 런처: Windows 게임을 보틀(WINEPREFIX) 단위로 관리하고 실행함":
            "Wine launcher for macOS: runs Windows games and manages them in bottles (WINEPREFIX)",
        "데이터 위치: $TEQUILA_HOME (기본 ~/Library/Application Support/tequila)\n종료 코드: 0 성공, 1 입력 오류, 2 환경/외부 오류. run/play는 Wine의 종료 코드를 그대로 돌려줌":
            "Data: $TEQUILA_HOME (default ~/Library/Application Support/tequila)\nExit codes: 0 success, 1 input error, 2 environment or external error. run and play return Wine's exit code",
    ]
}
