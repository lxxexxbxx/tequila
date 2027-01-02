# tequila

한국어 | [English](README.en.md)

- macOS(Apple Silicon)에서 Windows 게임을 돌리기 위한 Wine 런처
- CLI(`tequila`)와 GUI 앱(`Tequila.app`)이 같은 데이터를 씀
- Wine은 [Gcenx/macOS_Wine_builds](https://github.com/Gcenx/macOS_Wine_builds) 빌드를 받아 쓰고, 게임마다 보틀(WINEPREFIX)을 나눠 관리함
- 명세: [docs/SPEC.md](docs/SPEC.md)

![윈도우처럼 생긴 바탕화면과 시작 메뉴](docs/images/desktop.png)

![게임 목록과 보틀 설정](docs/images/manage.png)

- 화면 속 게임은 예시

## 알아 둘 점

- 앱과 CLI의 언어: 맥 언어가 한국어면 한국어, 아니면 영어 (`TEQUILA_LANG=ko`나 `en`으로 고정 가능)
- Apple Silicon 맥 전용, macOS 26 이상 권장
- 안티치트를 쓰는 온라인 게임은 대부분 실행 불가
- Wine이 인텔용 프로그램이라 Rosetta 2 필요
- **macOS 28부터는 동작이 불확실함**: Apple이 Rosetta를 일부 오래된 게임용으로만 남길 예정 ([Apple 안내](https://support.apple.com/ko-kr/102527))

## 설치

### 배포 버전 (개발 도구 없이)

- [최신 버전](https://github.com/lxxexxbxx/tequila/releases/latest)에서 `Tequila-<버전>-arm64.zip`을 받아 `Tequila.app`을 응용 프로그램 폴더로 옮기고 열기
- 새 버전이 나오면 앱이 알려 줌: 켤 때 하루 한 번 GitHub에서 버전 번호를 확인하고, 메뉴 Tequila > [새 버전 확인…]으로도 볼 수 있음
- 받는 것은 직접 함
- 처음 열면 "처음 설정" 창이 Rosetta 2 → Wine(검증한 버전) → 보틀 → (선택) 명령줄 도구 순서로 준비함
- 배포용 zip은 `./scripts/package.sh`가 `dist/`에 만듦
- 받는 사람용 안내는 [docs/INSTALL-client.md](docs/INSTALL-client.md) (zip에 `설치 안내.md`로 들어감), 영문은 [docs/INSTALL-client.en.md](docs/INSTALL-client.en.md) (`Install Guide.md`). ad-hoc 서명이라 받은 맥에서는 Gatekeeper가 처음 한 번 막음
- Developer ID가 있으면 `TEQUILA_SIGN_IDENTITY`·`TEQUILA_NOTARY_PROFILE`을 주어 서명·공증함 (`scripts/package.sh` 머리말)

### 소스에서 (개발용, 새 맥 포함)

```sh
git clone <이 레포> && cd tequila
./scripts/install.sh
```

- `install.sh`가 하는 일 (여러 번 실행해도 안전):

1. 개발 도구 확인(`xcode-select -p`): 없으면 `xcode-select --install` 안내 후 중단
2. Apple Silicon이면 Rosetta 2 확인, 없으면 `softwareupdate --install-rosetta` 실행
3. `swift build -c release` → `~/.local/bin/tequila`에 복사 (PATH에 없으면 `~/.zprofile`에 넣을지 물음)
4. `tequila init` 실행

- 필요: macOS 14+, Swift 6 (Command Line Tools면 충분)
- 개발 중 테스트는 `./scripts/test.sh`
- 글 규칙 검사는 `python3 scripts/check-text.py`
- 영어 번역이 빠진 글 검사는 `python3 scripts/check-translations.py`
- `main` 푸시와 PR마다 GitHub Actions가 글 규칙, 시험, 앱 빌드를 확인함 (배포는 직접)

### 다른 기기로 옮기기

- 게임 파일과 설정은 모두 `~/games` 아래에 둠 (없으면 자동 생성, `TEQUILA_GAMES`로 변경 가능)
- 게임 프로필의 exe 경로는 `~/games/...`처럼 홈 기준으로 저장됨 → 사용자명이 달라도 그대로 동작
- `~/games/tequila-setup.json`에 이 기기의 런타임·보틀(로케일, 렌더러, 폰트, env, DLL)·게임 목록이 기록됨
  - `tequila init`을 한 번 실행한 기기에서는 설정이 바뀔 때마다 자동으로 갱신됨 (`tequila export`로 수동 저장)
- 새 기기: `~/games` 폴더를 통째로 복사 → 레포를 받고 `./scripts/install.sh` → 런타임 설치, 보틀 생성, DXVK·폰트 적용, 게임 등록이 자동으로 재현됨
- 세이브도 `~/games/saves/<보틀>/`에 모임 (아래)
  - 새 기기에서 `init`/`create`/`reset` 때 자동으로 연결·복원됨

### 세이브 (`~/games/saves/<보틀>/`)

```
~/games/
  tequila-setup.json
  <게임 폴더>/...               # 게임 폴더 안에 저장하는 게임(RPG Maker, 울프RPG 등)은 여기 그대로
  saves/jp/
    AppData/{Roaming,Local,LocalLow}/...   # prefix의 C:\users\<사용자>\AppData 가 여기로 링크됨
    Saved Games/  Documents/              # 마찬가지 (Documents는 맥 ~/Documents 대신 여기)
    wine-user.reg                         # 게임이 레지스트리(HKCU\Software\<회사>)에 쓴 값
```

- 윈도우에서 쓰던 세이브는 같은 상대 위치에 넣으면 됨
  - 윈도우 사용자 이름은 상관없음
  - 예: `C:\Users\<이름>\AppData\LocalLow\<회사>\<게임>` → `~/games/saves/jp/AppData/LocalLow/<회사>/<게임>`
- 레지스트리 세이브: 게임을 끝내면(`play`/`run`) 자동으로 `wine-user.reg`에 저장되고, `init`/`create`/`reset` 때 보틀로 가져옴
  - 키마다 나중에 쓴 쪽이 이김
  - 윈도우의 레지스트리 값은 윈도우에서 `reg export "HKCU\Software\<회사>" a.reg`로 뽑아 `tequila tool jp regedit`에서 가져오기(Import)
- `tequila saves <보틀> [--open]`: 연결 상태와 레지스트리 키 확인, 양방향 동기화, Finder로 열기
- 보틀을 지우거나 reset해도 세이브 폴더는 남음
  - 같은 이름으로 다시 만들면 다시 연결됨

### 윈도우에서 옮기기 (게임 + 세이브 + 레지스트리)

1. 윈도우에서 레포의 `scripts/windows/tequila-export.ps1`을 받아 PowerShell로 실행함:

   ```powershell
   # 먼저 무엇을 담을지 확인
   powershell -ExecutionPolicy Bypass -File .\tequila-export.ps1 -GamesRoot D:\Games -Out E:\tequila-transfer -DryRun
   # 담기 (게임 폴더를 하나씩 지정해도 됨: -Games "D:\Games\A","D:\Games\B")
   powershell -ExecutionPolicy Bypass -File .\tequila-export.ps1 -GamesRoot D:\Games -Out E:\tequila-transfer
   ```

   - 게임 폴더를 통째로 담고, 그 게임의 세이브를 찾아 함께 담음
     - AppData 전체는 담지 않음 (브라우저 등 무관한 데이터 때문)
   - Unity: `<게임>_Data\app.info`의 회사/제품 → `AppData\LocalLow\<회사>\<제품>`, 레지스트리 `HKCU\Software\<회사>\<제품>`
   - Ren'Py: `options.rpy`의 `config.save_directory` → `AppData\Roaming\RenPy\<이름>`
   - Unreal: `AppData\Local\<프로젝트>\Saved`
   - 그 외: AppData, Saved Games, 문서(My Games)에서 게임·exe·제품 이름과 같은 폴더, 같은 이름의 레지스트리 키
   - RPG Maker·울프RPG 등 게임 폴더 안에 저장하는 게임: `www/save`, `save`, `Save01.rvdata2` 등을 따로 담음 (게임 폴더째 옮기면 그 안에 있고, `-NoGameFiles`여도 세이브만 따로 옮겨짐)
   - 못 찾은 세이브는 `-Extra "$env:APPDATA\Foo"`, 게임 파일 없이 세이브만은 `-NoGameFiles`
2. 전송 폴더(외장 드라이브 등)를 맥에 연결하고:

   ```sh
   tequila import /Volumes/<드라이브>/tequila-transfer --bottle jp --dry-run   # 확인
   tequila import /Volumes/<드라이브>/tequila-transfer --bottle jp
   ```

   - 게임은 `~/games/<이름>`, 세이브는 `~/games/saves/jp/...`, 레지스트리는 보틀(과 `wine-user.reg`)로 들어가고 게임이 등록됨
     - 실행 파일 후보가 여럿이면 물음 (`--yes`면 가장 그럴듯한 것)
     - 이미 있는 파일은 덮어쓰지 않으며, `--update`는 윈도우 쪽이 더 새로운 파일만 바꿈 (기존 파일은 휴지통으로)
     - 게임 데이터는 git 레포가 아니라 `~/games`에만 들어감

   - 게임 파일은 빼고 옮겨도 됨 (용량이 커서 `games/`를 빼고 구글 드라이브 등으로 옮긴 경우)
     - 게임을 맥에서 다시 받아 `~/games/<이름>`이나 `~/games/<아무 폴더>/<이름>`(예: DLsite `~/games/RJ01234567/<이름>`)에 두면 찾아서 등록함
     - `<이름>`은 윈도우의 게임 폴더 이름임
   - 구글 드라이브가 바꾼 파일 이름(`'` → `_` 등)도 찾음
   - 보틀에 이미 있는 레지스트리 키(맥에서 플레이한 기록일 수 있음)는 건드리지 않음
     - `--update`면 윈도우 것으로 덮어씀

### RPG Maker MV/MZ 등 NW.js 게임: 맥용 NW.js로 실행

- 윈도우용 RPG Maker MV/MZ 게임에 들어 있는 32비트 NW.js는 Wine에서 시작하자마자 죽음
- 게임 본체(`www/`)는 HTML5라서 맥용 NW.js로 게임 폴더를 열면 Wine 없이 그대로 돌아감 (더 빠르고, 세이브도 게임 폴더 안 `www/save` 그대로)

```sh
tequila nwjs install                 # nwjs.io 공식 맥 빌드 (체크섬 확인). init이 필요하면 알아서 설치
tequila game launcher <id> nwjs      # 이미 등록한 게임 바꾸기 (wine으로 되돌리기도 가능)
```

- exe 옆에 `nw.dll`과 `package.json`이 있으면 `import`·`game add`가 자동으로 NW.js 실행으로 등록함
- `package.json`의 `name`이 비어 있으면(MV 게임에 흔함) 새 NW.js가 거부하므로, 게임 폴더는 그대로 두고 `nwjs-games/<id>/app`에 이름을 채운 `package.json`과 게임 파일 링크를 만들어 열기
- Electron 게임(예: `resources/app.asar`)은 Wine으로 실행하되, 창이 빈 화면이면 실행 인자로 `--disable-gpu --disable-direct-composition --disable-gpu-compositing --in-process-gpu --no-sandbox`를 줌 (`tequila game add ... -- <인자>`)

## Steam 게임 (steamcmd로 받기)

- 윈도우 Steam 클라이언트는 Wine에서 창이 빈 화면이라 쓸 수 없음
- 대신 Valve의 맥용 steamcmd로 윈도우 빌드를 받아 tequila로 실행함

```sh
tequila steam install                # steamcmd 받기 + 자체 업데이트 (components/steamcmd, Rosetta)
tequila steam login <계정>            # 비밀번호·Steam Guard는 직접 입력. 계정 이름을 settings.json에 기억
tequila steam get <appid>            # ~/games/steam/<제목>에 받고 steam 보틀에 등록. 다시 하면 업데이트
tequila play <id>
```

- appid는 상점 주소 `store.steampowered.com/app/<appid>/`의 숫자
- `get` 옵션: `--id`, `--bottle`(기본 steam), `--dir`, `--validate`(파일 전체 검사), `--no-add`(받기만)
- 보틀이 없으면 먼저 `tequila create steam && tequila renderer steam dxvk`
- 비밀번호 입력은 화면에 보이지 않으므로 입력 소스를 영문으로 두고 침
  - 로그인 정보는 `~/Library/Application Support/Steam`에 steamcmd가 보관하고, 만료되면 `tequila steam login`을 다시 함
- Steam 클라이언트가 없으면 게임 안에서 `SteamAPI_Init`은 실패함, 그래도 계속 진행하는 게임(업적·클라우드 없이)만 됨

### 윈도우 Steam 클라이언트가 필요한 게임 (SteamAPI)

- Steam 클라이언트가 없으면 바로 끝나는 게임은 같은 보틀(steam)에 윈도우 Steam을 설치해 두고 로그인함
- 로그인 창은 Wine에서 빈 화면으로 보이지만 CEF 원격 디버깅(`-cef-enable-debugging`, 127.0.0.1:8080)으로 보고 조작할 수 있음
- QR이나 저장된 계정으로 한 번 로그인하면 이후에는 저장된 로그인으로 들어감
- `tequila play`(GUI의 실행 버튼도)는 Steam 게임이면(게임 폴더에 `steamapps/appmanifest_*.acf`나 `steam_appid.txt`) Steam이 꺼져 있을 때 보틀의 Steam 프로필로 켜고, 로그인이 끝날 때(`steamui_login.txt`의 `Success`)까지 최대 5분 기다린 뒤 실행함
  - 로그인 전에 켜면 `connect to global user failed`로 끝남
  - 기다리지 않으려면 `--no-steam-wait`
- `tequila steam status [보틀]`: 꺼짐 / 로그인 중 / 로그인 완료 (`--wait`이면 끝날 때까지 기다림)

## 게임별 레시피

- 실제로 켜 본 게임 설정이 앱에 들어 있음
- 준비된 게임 목록: `tequila recipe list`
- Steam이나 STOVE에서 게임을 받으면 바탕화면에 아이콘이 생기고, 아이콘으로 켤 때 확인된 설정을 합침
  - 직접 넣은 값이 레시피보다 우선함
- 그래픽 드라이버·DXVK·Mesa·WebView2처럼 빠진 것이 있으면 켜기 전에 무엇을 얼마나 받는지 보여 주고 물음
  - [나중에]를 고르면 아무것도 바꾸지 않음
- 게임 상세 화면의 **레시피** 칸에서 확인한 기기와 알아 둘 것을 보고, 끌 수 있음
- STOVE는 시작 메뉴나 추가 메뉴의 [STOVE 설치…]로 `stove` 보틀에 설치함
  - 로그인은 STOVE 창에서 직접 함
- 레시피 추가: `support/recipes/`에 json을 넣음
  - 절대 경로는 쓰지 않고, `verified`에는 직접 켜 본 기기만 적음

## GUI 앱

- `./scripts/install.sh`가 CLI와 함께 `~/Applications/Tequila.app`도 만듦 (앱만 다시 만들려면 `./scripts/build-app.sh`)
- Xcode 없이 Command Line Tools로 빌드하고 ad-hoc 서명함
- STOVE 같은 클라이언트 창은 화면 기록 권한으로 받아 Windows 화면 안에 그림. ad-hoc 서명은 다시 빌드할 때마다 이 권한이 풀리므로, `./scripts/make-signing-cert.sh`를 한 번 실행해 이 맥 전용 서명 인증서를 만들어 두면 다음 빌드부터 그것으로 서명함
- 게임 목록·검색, 실행/종료(한 번 더 누르면 강제 종료), 마지막 실행 결과와 레지스트리 세이브 저장 알림
- 게임 설정: 제목, 보틀, 실행 방식(Wine/맥용 NW.js), 실행 파일 바꾸기, 실행 인자(공백이 든 인자는 따옴표로), 게임 전용 환경변수·DLL 오버라이드, 게임 폴더 열기, 등록 해제(파일은 그대로), 실행 로그 보기
- 게임 추가(⌘N): exe를 고르고 보틀 선택 (id는 제목에서 자동)
- 압축 파일로 게임 추가(⌘O): zip·7z·rar 등을 `~/games/<압축 파일 이름>`에 풀고(파일 이름 인코딩: 일본어 CP932/한국어 CP949/UTF-8), 실행 파일 후보 중 골라 등록함
  - 이름이 깨져 보이면 [다른 인코딩으로 다시 풀기]
  - 압축 파일이나 exe를 창에 끌어다 놓거나 Finder의 "다음으로 열기 > Tequila"로 열어도 됨
- 보틀 만들기(⇧⌘N): 이름, 런타임, 언어(LANG), 렌더러, 일본어 폰트 치환
  - 진행 상황(wineboot, DXVK 다운로드)을 보여 줌
- 보틀 설정: 런타임·렌더러(wined3d/DXVK 전환, gptk 런타임은 D3DMetal)·언어·일본어 폰트 치환, 환경변수, DLL 오버라이드(렌더러가 넣는 값은 흐리게)를 바로 바꿈
  - 게임이 실행 중이면 잠김
- 세이브(보틀 화면): `~/games/saves/<보틀>`의 AppData·Saved Games·Documents 연결 상태, 세이브 폴더 열기, [연결 확인·레지스트리 동기화](`tequila saves`와 같음)
- 윈도우에서 가져오기(⇧⌘I): tequila-export.ps1로 만든 전송 폴더를 고르면(창에 끌어다 놓아도 됨) 게임 폴더·실행 파일·세이브·레지스트리를 미리 보여 주고, 실행 파일 후보가 여럿이면 고르게 한 뒤 가져옴(`tequila import`와 같음)
- Steam 게임 받기(⌥⌘N): appid나 상점 주소를 넣으면 제목·받을 폴더를 확인하고, 받는 동안 진행률과 steamcmd 출력을 보여 줌
  - 끝나면 고른 보틀에 등록(이미 받았으면 업데이트)
  - 저장된 로그인 정보로만 받고, 로그인이 필요하면 멈춘 뒤 [터미널에서 로그인]으로 터미널을 열어 줌: 비밀번호·Steam Guard는 그 터미널에 직접 입력하고 앱은 받지 않음
- 창은 하나: 앱을 켜면 VM 화면처럼 Windows 화면만 뜨고, 게임·보틀 관리는 그 안에 뜨는 Tequila 창임
  - 작업 표시줄·바탕화면·시작 메뉴의 Tequila(⌘2)로 열고, Steam 창처럼 옮기고·크기를 바꾸고·내릴 수 있음
  - 누른 창이 앞으로 옴
- Windows 화면: 바탕화면·작업 표시줄·시작 메뉴가 있는 화면에서 Steam과 게임을 씀
  - 검게 나오는 Steam 창들(로그인·라이브러리·친구 목록 등)이 이 안에 창으로 뜨고, 화면은 바뀔 때마다 실시간으로 받음(CDP 스크린캐스트)
  - 마우스(이동·호버·드래그·오른쪽 클릭·휠), 키보드(⌘C·⌘V·⌘A 등은 Ctrl로), 한글 입력기를 그대로 보냄
  - 창은 끌어서 옮기고, 크기를 바꾸고, 최소화·최대화함
  - 바탕화면 아이콘과 시작 메뉴로 등록한 게임을 켜고, 시작 메뉴에서 Steam 라이브러리·상점 열기, 다시 켜기, 끄기
  - Steam이 맥에 따로 띄우는 검은 창과 Dock 아이콘은 없앰: 이렇게 켠 Steam에는 작은 라이브러리(`DYLD_INSERT_LIBRARIES`, support/nodock)를 넣어 Steam 창을 투명하게 하고 Dock에 올리지 않음
  - Steam이 켜는 게임(`steamapps` 아래)은 그대로 보임
  - 그래서 Steam은 이 화면 안에서만 씀: Tequila 없이 쓰려면 보틀 화면에서 [Windows 화면에 보이기 허용]을 끄고 Steam을 다시 켬
  - Steam이 없으면 [Steam 설치]가 `steam` 보틀(없으면 DXVK로 새로 만듦)에 Valve의 SteamSetup.exe(`/S`)로 설치하고 화면에 보이기를 켠 채로 켬
  - 게임 화면은 Wine이 직접 그리므로 이 창 안이 아니라 따로 맥 창으로 뜸
  - Steam을 `-cef-enable-debugging`으로 켜야 보이므로 그렇지 않게 켜져 있으면 [Steam 다시 켜기]를 누름(등록된 Steam 프로필에 인자를 넣고 `steam.exe -shutdown`으로 정상 종료한 뒤 다시 켬)
  - 켜 두면 Steam이 켜져 있는 동안 127.0.0.1:8080이 인증 없이 열려 이 맥의 다른 프로그램도 Steam을 조작할 수 있음, 보틀 화면의 [Windows 화면에 보이기 허용]을 끄면 다음에 켤 때부터 닫힘
- Steam을 창 없이 켜기(`-silent`, 새 Steam 프로필의 기본값, 보틀 화면에서 끄고 켬): Steam 게임이 Steam을 켤 때 메인 창을 띄우지 않고 저장된 로그인으로 뒤에서만 켬
  - 로그인이 필요하면 로그인 창이 Windows 화면에 뜸
  - 메인 창은 Windows 화면의 Steam 아이콘으로 열기
- 보틀 도구: drive_c 열기, winecfg·작업 관리자·레지스트리·탐색기, 터미널에서 셸 열기(`tequila shell`)·cmd, 모두 종료, prefix 초기화(DXVK·폰트 치환 다시 적용), 보틀 삭제(휴지통)
- 게임은 새 세션으로 띄우므로 앱을 꺼도 계속 동작함
  - 터미널에서 CLI로 바꾼 내용은 앱으로 돌아오면(⌘R로도) 반영됨
- 설정(⌘,): Wine 런타임(목록·설치·기본 지정·휴지통으로), 맥용 NW.js 설치·업데이트, steamcmd 설치·업데이트와 터미널 로그인, 진단(`tequila doctor`)
- CLI에만 있는 것: `import --dry-run`(GUI는 미리보기로 대신), `run`으로 등록 없이 exe 실행, `info`, `logs`, `setup` 내보내기·가져오기

## 빠른 시작

```sh
tequila doctor                       # 환경 점검
tequila init                         # 런타임 설치 + tequila-setup.json 재현 (install.sh가 실행함)
tequila create jp --jp               # 일본어 로케일 보틀
tequila fonts jp --jp                # MS 고딕/명조 → Hiragino 치환 (실험)
tequila extract ~/Downloads/sample.zip   # ~/games/sample에 풀기 (Shift-JIS 파일명 처리)
tequila game add sample --bottle jp --exe ~/games/sample/Game.exe --title "예시"
tequila play sample
```

- DX10/11 게임(Unity 등)은 wined3d로 장치를 만들지 못하므로 DXVK로 바꿈:

```sh
tequila renderer jp dxvk             # DXVK-macOS를 받아 prefix에 복사, d3d11/d3d10core를 n,b로
tequila renderer jp wined3d          # 오버라이드만 b로 되돌림 (--restore면 원본 DLL도 복원)
```

- 기본 DXVK는 Gcenx/DXVK-macOS의 1.10 계열(MoltenVK)임
- UE 게임처럼 장면이 어둡게 나오거나 느리면 새 DXVK(Gcenx가 Sikarugir-App/dxvk에 내는 2.x 이후)를 씀
- 이 계열은 Vulkan 1.3이 필요해 MoltenVK 대신 Metal 위의 Mesa Vulkan 드라이버 KosmicKrisp(Sikarugir-App/mesa-kosmickrisp, x86_64용)를 함께 받아 그 보틀에서만 `VK_DRIVER_FILES`로 연결함:

```sh
tequila renderer steam dxvk --dxvk-version 3.2             # DXVK 3.2 + KosmicKrisp
tequila renderer steam dxvk --dxvk-version 3.2-gplasync    # 비동기 셰이더 컴파일 버전, DXVK_ASYNC=1을 자동으로 켬
```

- gplasync 버전은 처음 보는 셰이더를 기다리지 않아 끊김이 줄지만, 셰이더가 준비될 때까지 잠깐 물체·효과가 안 보일 수 있음
- 온라인 게임의 안티치트가 문제 삼을 수 있으니 멀티플레이에서는 주의함
- 애플 D3DMetal(DirectX 11/12 → Metal)을 쓰려면 gptk 런타임(Gcenx/game-porting-toolkit, Wine 7.7 기반)으로 보틀을 따로 만듦
- 렌더러는 자동으로 `d3dmetal`이 됨
- D3DMetal은 애플 Game Porting Toolkit 라이선스(게임 개발·테스트·평가용, 비상업 재배포만 허용)를 따름:

```sh
tequila runtime install --flavor gptk
tequila create dx12 --runtime gptk-3.0-3      # 렌더러 d3dmetal, ROSETTA_ADVERTISE_AVX=1
```

- gptk 런타임에서는 DXVK를, WineHQ 런타임에서는 D3DMetal을 쓸 수 없음
- 이미 만든 보틀을 두 계열 사이로 옮길 수는 없어서 새 보틀을 만듦

## 명령

| 명령 | 설명 |
| --- | --- |
| `runtime available [--flavor] [--limit]` | GitHub 릴리스와 asset 목록 (flavor: staging·devel·stable·gptk) |
| `runtime install [<version>] [--flavor] [--asset]` | 런타임 설치 (이미 있으면 다운로드 없이 끝남) |
| `runtime list` / `default <id>` / `remove <id>` | 설치 목록, 기본 지정, 휴지통으로 삭제 |
| `create <name> [--runtime] [--locale \| --jp] [--renderer]` | 보틀 생성 + `wineboot --init` |
| `list` / `info <name>` | 보틀 목록(디스크 사용량), 설정과 합성 환경변수 |
| `set <name> runtime\|locale <값>` | `runtime default`, `locale none`으로 해제 |
| `env <name> set K=V \| unset K \| list` | 보틀 환경변수 |
| `dll <name> set d3d9=n,b \| unset d3d9 \| list` | 보틀 DLL 오버라이드 |
| `reset <name>` / `delete <name>` | prefix 재생성 / 보틀 전체를 휴지통으로 (`--yes`로 확인 생략) |
| `open <name>` | drive_c를 Finder로 |
| `run <name> <exe> [--debug] [--env K=V]... [--detach] [-v] [-- 인자...]` | exe 실행 (macOS 경로 또는 `C:\...`) |
| `tool <name> winecfg\|regedit\|taskmgr\|explorer\|cmd` | Wine 내장 도구 |
| `kill <name>` / `kill --all` | `wineserver -k` |
| `shell <name>` | 합성 환경 + 런타임 bin이 PATH에 들어간 셸 |
| `renderer <name> wined3d\|dxvk\|d3dmetal [--dxvk-version] [--restore]` | 렌더러 전환 (d3dmetal은 gptk 런타임만) |
| `game add\|list\|remove\|launcher`, `play <id> [--no-steam-wait]` | 게임 프로필. `launcher <id> wine\|nwjs`로 실행 방식 전환. Steam 게임은 Steam 로그인을 기다린 뒤 실행 |
| `recipe list\|show <id>\|prepare <게임 id> [--yes]` | 확인된 게임 설정 보기, 빠진 것 받아서 준비 |
| `game recipe <게임 id> on\|off`, `play <id> --no-recipe` | 레시피 켜고 끄기, 이번만 레시피 없이 실행 |
| `client install stove [--yes]` | STOVE 설치 |
| `nwjs install [버전]\|list` | 맥용 NW.js (RPG Maker MV/MZ 등) |
| `steam install\|login [계정]\|get <appid>\|status [보틀]` | 맥용 steamcmd로 Steam 게임 윈도우 빌드 받기·업데이트와 등록, 보틀 안 Steam 클라이언트 로그인 상태 |
| `saves <name> [--open]` | 세이브 폴더 연결 확인과 레지스트리 세이브 동기화 |
| `fonts <name> --jp \| --remove \| --show` | 일본어 폰트 치환 |
| `extract <archive> [--to] [--encoding cp932]` | 압축 해제 (`--to` 생략 시 `~/games/<압축 파일 이름>`) |
| `import <전송 폴더> [--bottle] [--update] [--dry-run] [--yes]` | 윈도우 전송 폴더의 게임·세이브·레지스트리 들이기와 게임 등록 |
| `init [--config <파일>]` | 새 기기 세팅: 게임 폴더·런타임 준비, `tequila-setup.json` 적용, 이후 자동 갱신 켜기 |
| `export [--to <파일>]` | 현재 설정을 `~/games/tequila-setup.json`(또는 지정 위치)에 저장 |
| `doctor` | 환경 점검 |

- 종료 코드: 0 성공, 1 입력 오류, 2 환경/외부 오류
- `run`/`play`는 Wine 종료 코드를 그대로 돌려줌

## 데이터 위치

- `$TEQUILA_HOME` (기본 `~/Library/Application Support/tequila/`)

```
settings.json  games.json  recipe-state.json
recipes/<id>.json                    앱에 든 게임별 레시피
runtimes/<flavor>-<version>/{runtime.json, Wine Staging.app}
components/dxvk/<version>/{component.json, x64/, x32/}
components/nwjs/<version>/nwjs.app
components/steamcmd/                 맥용 steamcmd (tequila steam install)
nwjs-games/<id>/{app/, profile/}   NW.js 게임 래퍼와 사용자 데이터
bottles/<name>/{bottle.json, prefix/, logs/}
cache/downloads/  cache/tmp/
```

- 게임 폴더 `~/games` (`$TEQUILA_GAMES`): 게임 파일, `tequila-setup.json`, `saves/<보틀>/`
- 실행 로그는 `bottles/<name>/logs/<yyyyMMdd-HHmmss>-<exe>.log`에 남고 보틀당 최근 20개만 유지함
- 삭제 계열 명령은 모두 휴지통으로 보냄

## 구조

- `Sources/TequilaKit`: 코어 (CLI·GUI 공용)
  - 외부 프로세스는 모두 `ProcessRunner`를 거침
  - 게임 실행은 `GameLaunch`
- `Sources/tequila`: CLI (인자 파싱과 출력만)
- `Sources/TequilaApp`: SwiftUI GUI (`scripts/build-app.sh`가 `Tequila.app`으로 묶음)
- 화면과 메시지의 글: 한국어로 쓰고 `L("…")`로 감싼 뒤 영어를 `Sources/TequilaKit/Language/English.swift`에 추가
- `Tests/TequilaKitTests`: Wine 없이 도는 단위 테스트 (가짜 `ProcessRunner`, 임시 `TEQUILA_HOME`)

## 라이선스

- 이 저장소의 코드: [MIT](LICENSE)
- 앱이 따로 받는 Wine, DXVK, NW.js, Steam 등은 각자의 라이선스를 따름
