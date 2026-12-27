> 이 명세의 CLI 이름 `bottle`은 구현에서 `tequila`로 바뀌었다 (환경 변수 `BOTTLE_HOME` → `TEQUILA_HOME`). [NOTES.md](NOTES.md) 참고.

# bottle CLI 구현 명세 (Wine 런처 for macOS)

Dec 6, 2026

## 개요

맥에서 Windows 게임(Steam, DLsite)을 실행하기 위한 Wine 런처 `bottle`을 CLI로 먼저 만든다. Wine 자체는 빌드하지 않고 Gcenx의 WineHQ macOS 빌드를 받아 쓴다. 나중에 GUI(SwiftUI)를 얹을 수 있도록 코어 로직과 CLI를 분리한다.

### 범위

| 구분 | 내용 |
| --- | --- |
| 포함 | Wine 런타임 다운로드/관리, 보틀(WINEPREFIX) 생성/삭제, 실행, 보틀별 환경변수, 일본어 로케일, 렌더러 전환(WineD3D, DXVK), 게임 프로필, 실행 로그, 환경 점검(doctor) |
| 제외 | GUI, Apple Game Porting Toolkit 및 D3DMetal(2026-12-07 사용자 결정으로 도입, 아래 참고), Wine 소스 빌드, 코드 서명/공증(스크립트만 준비, 아래 참고), Steam 클라이언트 전용 최적화 |

런타임 계층은 추상화해 두되, 이번 범위에서 구현하는 런타임 소스는 Gcenx WineHQ 빌드 하나뿐이다.

(2026-12-07) 사용자 결정으로 두 번째 런타임 소스 `gcenx-gptk`(flavor `gptk`)를 넣었다. [Gcenx/game-porting-toolkit](https://github.com/Gcenx/game-porting-toolkit/releases)의 `game-porting-toolkit-<버전>.tar.xz`를 같은 절차로 받고, 렌더러 `d3dmetal`(DirectX 11/12 → Metal)을 쓴다. D3DMetal은 애플 GPTK 라이선스(게임 개발·테스트·평가용, 비상업 재배포만 허용)를 따르므로 설치할 때 그 내용을 알린다.

### 대상 환경

- 기기: Apple Silicon 맥 (RAM 16GB, SSD 512GB)
- CPU 아키텍처: arm64. Wine 바이너리는 x86\_64이므로 Rosetta 2 필요
- 접속: 화면 앞, SSH, 화면 공유
- 주요 사용처: DLsite 2D 게임(RPG Maker, Wolf RPG, Unity 등), 일부 Steam 게임
- macOS 버전: 구현 시작 시 `sw_vers`로 확인해 이 문서에 기록할 것

## 기술 결정

Swift 패키지 하나에 코어 라이브러리 `BottleKit`과 CLI 타깃 `bottle`을 나눠 만든다. GUI는 나중에 같은 `BottleKit`을 import해서 붙인다.

| 항목 | 결정 | 이유 |
| --- | --- | --- |
| 언어 | Swift 6 (Xcode Command Line Tools) | 이후 SwiftUI GUI와 코어 공유, macOS API(URLSession, FileManager, Process) 바로 사용 |
| CLI 파서 | swift-argument-parser | 서브커맨드 구조, 도움말 자동 생성 |
| 외부 의존성 | swift-argument-parser 외에는 추가하지 않음 | 유지보수 최소화 |
| 설정 포맷 | JSON (Codable) | 의존성 없이 읽고 쓰기, GUI에서도 그대로 사용 |
| 다운로드 | URLSession + GitHub REST API | `gh`나 Homebrew에 의존하지 않음 |
| 압축 해제 | `/usr/bin/tar` 호출 | macOS 기본 bsdtar가 tar.xz 지원 |
| CLI 출력 언어 | 한국어 | 사용자 본인 전용 도구 |

### 패키지 구조

```
bottle/
  Package.swift
  Sources/
    BottleKit/              # 코어. GUI에서 재사용
      Paths.swift           # 데이터 디렉터리 경로 계산
      Models/               # Settings, RuntimeInfo, BottleConfig, GameProfile
      Runtime/              # RuntimeManager, GitHubReleaseClient, Extractor
      Bottle/               # BottleManager, EnvironmentBuilder
      Launch/               # WineLauncher, LogWriter
      Renderer/             # RendererManager (wined3d, dxvk)
      Doctor/               # 환경 점검
      Shell/                # ProcessRunner 프로토콜 + 실제 구현
    bottle/                 # CLI. 인자 파싱과 출력만 담당
  Tests/
    BottleKitTests/
```

외부 프로세스 실행은 모두 `ProcessRunner` 프로토콜을 거친다. 테스트에서는 가짜 구현으로 바꿔 끼워 Wine 없이도 명령 조합과 환경변수를 검증한다.

### 데이터 디렉터리

기본 위치는 `~/Library/Application Support/bottle/`이고, 환경변수 `BOTTLE_HOME`으로 바꿀 수 있다. 경로에 공백이 있으므로 모든 프로세스 호출은 인자 배열로 넘기고 셸 문자열을 조합하지 않는다.

```
$BOTTLE_HOME/
  settings.json                # 기본 런타임 id 등 전역 설정
  runtimes/
    wine-staging-11.15/
      runtime.json             # 출처 URL, 버전, sha256, 설치 시각, wine 바이너리 상대 경로
      Wine Staging.app/
  components/
    dxvk/<version>/x64, x32/   # DXVK-macOS DLL (2.x 이후는 Sikarugir-App/dxvk)
    kosmickrisp/<tag>/         # Vulkan 드라이버 KosmicKrisp (ICD json + dylib). DXVK 2.x 이후용
  bottles/
    jp/
      bottle.json              # 보틀 설정
      prefix/                  # 실제 WINEPREFIX (drive_c 등)
      logs/                    # 실행 로그
  games.json                   # 게임 프로필 목록
  recipes/<id>.json            # 앱에 든 게임별 레시피의 사본 (앱·install.sh가 똑같이 맞춘다)
  recipe-state.json            # 게임마다 쓰는 레시피·켬/끔·켜는 방법, 등록 해제한 것, 그대로 쓰기로 한 DXVK 판
  cache/downloads/             # 받은 압축 파일
```

보틀 설정(`bottle.json`)과 WINEPREFIX(`prefix/`)를 분리해서, 보틀을 초기화할 때 설정은 남기고 prefix만 다시 만들 수 있게 한다.

## Wine 런타임 관리

런타임은 [Gcenx/macOS\_Wine\_builds](https://github.com/Gcenx/macOS_Wine_builds/releases) GitHub 릴리스에서 받는다. Homebrew의 wine 캐스크는 Gatekeeper 문제로 2026-09-01부터 비활성화돼 쓰지 않는다. 문서 작성일 기준 최신 릴리스는 11.23(2026-12-04)이며, 이 버전은 GStreamer.framework를 번들에 포함하고 macOS Catalina 이상을 요구한다. 11.18 이전 릴리스는 GStreamer.framework를 시스템에 별도 설치해야 하므로 기본 추천 대상에서 뺀다.

### 설치 절차 (`bottle runtime install`)

1. `GET https://api.github.com/repos/Gcenx/macOS_Wine_builds/releases`로 릴리스 목록을 받는다. 인증 없이 호출하고, 환경변수 `GITHUB_TOKEN`이 있으면 헤더에 붙인다.
2. 사용자가 고른 태그(기본: 최신)와 flavor(`staging` 기본, `devel`, `stable`)에 맞는 asset을 고른다. asset 파일명 규칙은 문서에 확정하지 않는다. 첫 구현 때 API 응답의 `assets[].name`을 출력해 확인하고, flavor 이름이 들어간 `.tar.xz` 파일을 고르는 매칭 규칙을 코드와 이 문서에 기록한다.
   - (2026-12-06 확정) 파일명은 `wine-<flavor>-<태그>-macos-x64.tar.xz`. 규칙: `wine-<flavor>-`로 시작하고 `.tar.xz`로 끝나는 것이 후보, 여럿이면 `macos`/`osx` 포함 → `x64`/`x86_64` 포함 순으로 좁히고, 그래도 여럿이면 `--asset`으로 고르게 한다. 자세한 내용은 docs/NOTES.md.
3. `cache/downloads/`에 받는다. 이미 같은 파일이 있고 크기가 같으면 다시 받지 않는다.
4. API 응답에 asset `digest`(sha256)가 있으면 받은 파일과 대조하고, 다르면 설치를 중단한다. 없으면 직접 계산한 sha256만 `runtime.json`에 기록한다.
5. 임시 디렉터리에 `/usr/bin/tar -xf`로 풀고, 결과물에서 `*.app` 번들을 찾는다.
6. `xattr -dr com.apple.quarantine <번들>`로 격리 속성을 지운다.
7. `runtimes/<flavor>-<version>/`으로 옮기고 `runtime.json`을 쓴다. 중간에 실패하면 임시 디렉터리만 지우고 기존 런타임은 건드리지 않는다.
8. 설치된 런타임이 하나뿐이면 `settings.json`의 기본 런타임으로 지정한다.

### Wine 바이너리 탐색

번들 내부 경로를 하드코딩하지 않는다. 아래 순서로 찾아 첫 번째로 존재하는 것을 `runtime.json`에 상대 경로로 저장한다.

1. `<번들>/Contents/Resources/wine/bin/wine`
2. `<번들>/Contents/Resources/wine/bin/wine64`
3. 번들 아래 `bin/wine*` 재귀 탐색(깊이 4)

`wineserver`도 같은 디렉터리에서 찾는다. 찾은 뒤 `wine --version`을 실행해 버전 문자열을 `runtime.json`에 기록하고, 실패하면 설치 실패로 처리한다.

### runtime.json 예시

```json
{
  "id": "staging-11.23",
  "source": "gcenx-winehq",
  "flavor": "staging",
  "version": "11.23",
  "assetURL": "https://github.com/Gcenx/macOS_Wine_builds/releases/download/...",
  "sha256": "...",
  "bundlePath": "Wine Staging.app",
  "wineBinary": "Wine Staging.app/Contents/Resources/wine/bin/wine",
  "wineserverBinary": "Wine Staging.app/Contents/Resources/wine/bin/wineserver",
  "wineVersionString": "wine-11.23 (Staging)",
  "installedAt": "2026-12-06T12:00:00Z"
}
```

`source` 필드는 런타임 종류를 구분하기 위해 둔다. 지금은 `gcenx-winehq`만 구현하고, 다른 값이 들어오면 "지원하지 않는 런타임" 오류를 낸다.

## 보틀 모델과 환경변수 합성

보틀 하나는 `bottles/<name>/` 디렉터리 하나이고, 실행 환경은 `EnvironmentBuilder`라는 순수 함수가 설정 값들을 합쳐서 만든다. 이 함수는 파일이나 프로세스에 접근하지 않아서 단위 테스트로 전부 검증할 수 있어야 한다.

### 보틀 이름 규칙

정규식 `^[a-z0-9][a-z0-9_-]{0,31}$`. 어기면 생성을 거부한다. 경로 조작(`..`, `/`)을 막는 목적도 있다.

### bottle.json

```json
{
  "name": "jp",
  "runtime": null,
  "renderer": "wined3d",
  "locale": "ja_JP.UTF-8",
  "env": {},
  "dllOverrides": {},
  "createdAt": "2026-12-06T12:00:00Z"
}
```

| 필드 | 의미 |
| --- | --- |
| runtime | 런타임 id. `null`이면 `settings.json`의 기본 런타임 |
| renderer | `wined3d` 또는 `dxvk` |
| locale | `LANG`, `LC_ALL`에 넣을 값. `null`이면 상속값 유지 |
| env | 보틀 전용 환경변수 |
| dllOverrides | DLL 이름 → 모드(`n,b`, `b`, `""` 등) |

Phase 4부터는 `rendererDlls`(DXVK 전환 때 복사한 DLL 이름 배열)와 `dxvkVersion` 필드가 추가된다. 자세한 내용은 렌더러 섹션에 있다.

### 합성 순서

뒤에 오는 단계가 앞 단계를 덮어쓴다.

1. 상속 환경: 현재 프로세스 환경에서 `WINE`로 시작하는 변수를 모두 제거한 나머지
2. 기본값: `WINEPREFIX=<bottle>/prefix`, `WINEDEBUG=-all`
3. 로케일: `locale`이 있으면 `LANG`, `LC_ALL`
4. 렌더러가 요구하는 DLL 오버라이드 (Mesa를 켠 보틀이면 `opengl32=n,b`와 zink 환경변수도), 그다음 실행 파일 폴더에 든 MSVC 런타임(`vcruntime140` 등)의 `n,b`
5. 보틀 `env`, `dllOverrides`
6. 게임 레시피의 값 (`recipes/<id>.json`의 `env`, `dllOverrides`, 드라이버 경로). `games.json`에 복사하지 않고 켤 때 합친다
7. 게임 프로필의 `env`, `dllOverrides` (사용자가 직접 넣은 값)
8. CLI 인자 `--env KEY=VALUE`, `--debug`(이때 `WINEDEBUG=err+all,warn+module`)

DLL 오버라이드는 4\~8단계의 딕셔너리를 합친 뒤 한 번에 `WINEDLLOVERRIDES` 문자열로 만든다. 직렬화 형식은 `이름=모드`를 `;`로 이은 것이고, 같은 모드끼리 묶지 않으며 이름 순으로 정렬해 결과가 항상 같게 한다. 보틀·게임 `env`나 `--env`에 `WINEDLLOVERRIDES`를 직접 적으면 Wine 형식(`a,b=n,b;c=`)으로 읽어 그 단계의 오버라이드로 합친다. 통째로 바꾸지 않으므로 `--env WINEDLLOVERRIDES=x=n`을 줘도 렌더러·보틀 오버라이드는 남는다.

### prefix 초기화

`bottle create`는 디렉터리와 `bottle.json`을 만든 뒤 `wine wineboot --init`을 실행하고 `wineserver -w`로 끝날 때까지 기다린다. 실패하면 방금 만든 보틀 디렉터리를 지우고 오류를 보고한다.

## CLI 명령 명세

모든 명령은 `bottle <그룹> <동사>` 또는 `bottle <동사>` 형태다. 종료 코드는 성공 0, 사용자 입력 오류 1, 환경/외부 오류(네트워크, 런타임 없음) 2로 통일한다. `bottle run`과 `bottle play`는 예외로 Wine 프로세스의 종료 코드를 그대로 돌려준다.

### runtime

| 명령 | 동작 |
| --- | --- |
| `bottle runtime available [--flavor staging] [--limit 10]` | GitHub의 릴리스 목록과 asset 이름 출력 |
| `bottle runtime install [<version>] [--flavor staging]` | 런타임 설치. version 생략 시 최신 |
| `bottle runtime list` | 설치된 런타임, 기본값 표시, 사용 중인 보틀 수 |
| `bottle runtime default <id>` | 기본 런타임 지정 |
| `bottle runtime remove <id>` | 휴지통으로 이동. 사용 중인 보틀이 있으면 거부하고 보틀 목록 출력 |

### 보틀

| 명령 | 동작 |
| --- | --- |
| `bottle create <name> [--runtime <id>] [--locale <값> 또는 --jp] [--renderer wined3d]` | 보틀 생성 후 prefix 초기화. `--jp`는 `--locale ja_JP.UTF-8`의 줄임 |
| `bottle list` | 이름, 런타임, 렌더러, 로케일, 디스크 사용량 |
| `bottle info <name>` | 설정 전체와 최종 합성 환경변수 출력 |
| `bottle set <name> <runtime\|locale> <값>` | 설정 변경. locale을 지우려면 `none` |
| `set <name> crash-dialog <on\|off>` | Wine 크래시 대화상자(`HKCU\Software\Wine\WineDbg\ShowCrashDialog`) 켜고 끄기 |
| `webview2 <name> [install\|status]` | Microsoft Edge WebView2 런타임 확인·설치 (부트스트래퍼를 `/silent /install`로 직접 실행. Wine의 powershell은 빈 껍데기라 런처의 자동 설치가 안 된다) |
| `bottle env <name> set KEY=VALUE` / `unset KEY` / `list` | 보틀 환경변수 관리 |
| `bottle reset <name>` | 확인 후 `prefix/`만 휴지통으로 보내고 다시 초기화. 설정은 유지 |
| `bottle delete <name>` | 확인 후 보틀 디렉터리 전체를 휴지통으로. 이 보틀을 쓰는 게임 프로필이 있으면 목록을 보여주고 함께 지울지 묻는다 |
| `bottle open <name>` | `prefix/drive_c`를 Finder로 열기 |

삭제 계열은 모두 `FileManager.trashItem`으로 휴지통에 보낸다. 영구 삭제는 구현하지 않는다. 확인 프롬프트는 `--yes`로 건너뛸 수 있다.

### 실행

| 명령 | 동작 |
| --- | --- |
| `bottle run <name> <exe> [--debug] [--env K=V]... [--detach] [-- <게임 인자>...]` | exe 실행. 작업 디렉터리는 exe가 있는 디렉터리 |
| `bottle tool <name> <winecfg\|regedit\|taskmgr\|explorer\|cmd>` | Wine 내장 도구 실행 |
| `bottle kill <name>` / `bottle kill --all` | 해당 보틀(또는 전체)에 `wineserver -k` |
| `bottle shell <name>` | 합성 환경을 적용한 채로 `$SHELL` 실행. PATH 앞에 런타임 bin 추가 |

`<exe>` 처리 규칙:

- macOS 경로면 절대 경로로 바꾼다. 파일이 없으면 오류 1.
- `C:\`처럼 드라이브 문자로 시작하면 Windows 경로로 보고 그대로 Wine에 넘긴다. 작업 디렉터리는 `winepath -u`로 변환해 정한다.
- `.msi`는 `wine msiexec /i`, `.bat`는 `wine cmd /c`로 실행한다.
- 기본은 프로세스 종료까지 기다리고 종료 코드를 돌려준다. `--detach`면 시작만 하고 PID와 로그 경로를 출력한 뒤 종료한다.
- Ctrl+C를 받으면 자식 프로세스에 SIGINT를 전달하고, 5초 안에 끝나지 않으면 `wineserver -k`.

### 렌더러

| 명령 | 동작 |
| --- | --- |
| `bottle renderer <name> <wined3d\|dxvk\|d3dmetal> [--dxvk-version <v>]` | 렌더러 전환. 세부 동작은 다음 섹션 |
| `mesa <name> [on\|off\|status]` | OpenGL을 Mesa(pal1000/mesa-dist-win, zink → KosmicKrisp Vulkan)로. on은 `opengl32.dll`·`libgallium_wgl.dll`을 system32·syswow64에 넣고(원본은 `prefix/.bottle-backup/mesa`) `opengl32=n,b`, `GALLIUM_DRIVER=zink`, `MESA_GL_VERSION_OVERRIDE=4.5COMPAT`, `MESA_GLSL_VERSION_OVERRIDE=450`. off는 원본으로 되돌린다 |

### 게임 프로필

| 명령 | 동작 |
| --- | --- |
| `bottle game add <id> --bottle <name> --exe <path> [--title <표시명>] [--env K=V]... [-- <인자>...]` | `games.json`에 등록. id는 보틀 이름과 같은 규칙 |
| `bottle game list` | 등록된 게임과 마지막 실행 시각 |
| `bottle game remove <id>` | 프로필만 삭제. 게임 파일은 건드리지 않음 |
| `bottle play <id> [--debug]` | 프로필대로 `run` 실행 후 마지막 실행 시각 갱신 |

```json
[
  {
    "id": "sample-rpg",
    "title": "예시 RPG",
    "bottle": "jp",
    "exe": "/Users/me/Games/sample-rpg/Game.exe",
    "args": [],
    "env": {},
    "dllOverrides": {},
    "lastPlayedAt": null
  }
]
```

### 게임별 레시피

실제로 켜 본 설정을 `support/recipes/<id>.json`에 두고 앱에 넣는다. 설계는 `docs/superpowers/specs/2026-12-27-game-recipes-design.md`.

- 찾기: 보틀의 `steamapps/appmanifest_<appid>.acf`(StateFlags의 4)와 실행 파일, 클라이언트 게임은 정해진 실행 파일 경로로 설치를 알아보고 게임을 등록한다
- 켜는 방법 `launch`: `exe`(바로), `steam`(`steam://rungameid`), `client`(클라이언트를 연다). 뒤의 둘은 게임이 클라이언트 환경을 물려받아 게임별 환경변수가 닿지 않는다
- `needs`: 최소 macOS, KosmicKrisp, DXVK, Mesa, WebView2, 보틀 언어, 보틀 DLL 오버라이드. 빠지면 켜기 전에 묻고, 준비할 때 받기 → 보틀 끄기 → 적용 순서로 한다
- 절대 경로는 적지 않는다. 드라이버 경로는 `vulkanDriver`를 보고 켤 때 채운다
- `verified`에는 직접 켜 본 기기만 적는다

| 명령 | 동작 |
| --- | --- |
| `tequila recipe list` / `show <id>` | 레시피와 설치 여부 / 필요한 것, 알아 둘 것, 확인한 기기 |
| `tequila recipe prepare <게임 id> [--yes]` | 빠진 것을 받아 적용. `--yes`는 확인한 DXVK 판으로도 바꾼다 |
| `tequila game recipe <게임 id> on\|off` | 레시피 켜고 끄기 |
| `tequila play <id> --no-recipe` | 이번만 레시피와 준비 확인 없이 |
| `tequila client install stove [--yes]` | STOVE 설치 |

### 점검

| 명령 | 동작 |
| --- | --- |
| `bottle doctor` | 아래 항목을 확인하고 항목별 OK/WARN/FAIL과 해결 방법 출력 |

- CPU가 arm64인지, Rosetta 2 설치 여부(`arch -x86_64 /usr/bin/true` 성공 여부)
- macOS 버전(`sw_vers`)
- 기본 런타임 존재 여부, `wine --version` 실행 가능 여부, quarantine 속성 남아 있는지
- GUI 세션 접근 가능 여부(아래 위험 섹션 참고)
- `$BOTTLE_HOME` 디스크 여유 공간(10GB 미만이면 WARN)
- `bottle.json`이 있는데 `prefix/`가 없는 보틀

## 렌더러, 일본어 처리, 로그

렌더러 전환은 DLL 오버라이드만 바꾸는 방식으로 구현한다. DLL 파일을 다시 복사하거나 지우지 않아서 전환이 빠르고 되돌리기 쉽다.

### 렌더러

| 렌더러 | 대상 | 동작 |
| --- | --- | --- |
| `wined3d` | DX9 이하, 2D 게임, RPG Maker, Wolf RPG | Wine 내장 DLL 사용. 렌더러 관련 오버라이드를 모두 `b`(builtin)로 |
| `dxvk` | DX10/11 게임 | DXVK-macOS DLL을 prefix에 복사하고 해당 DLL을 `n,b`로 오버라이드 |
| `d3dmetal` | DX11/12 게임 (gptk 런타임 전용) | GPTK 번들의 D3DMetal DLL(builtin)을 쓴다. 오버라이드는 `b`, 실행 환경에 `ROSETTA_ADVERTISE_AVX=1` |

gptk 런타임에는 MoltenVK가 없어 `dxvk`를 쓸 수 없고, WineHQ 런타임에는 D3DMetal이 없어 `d3dmetal`을 쓸 수 없다. gptk 런타임 보틀의 기본 렌더러는 `d3dmetal`이다. 초기화된 prefix는 Wine 7.7(GPTK)과 11.x(WineHQ) 사이로 옮기지 않는다 (런타임 바꾸기를 거부하고 새 보틀을 만들게 한다).

`dxvk`로 처음 전환할 때의 절차:

1. [Gcenx/DXVK-macOS](https://github.com/Gcenx/DXVK-macOS/releases) 릴리스를 받아 `components/dxvk/<version>/`에 푼다. 런타임과 같은 방식(GitHub API, 캐시, sha256 기록)을 재사용한다.
2. 현재 런타임 번들 안에 `libMoltenVK.dylib`가 있는지 확인한다. 없으면 "이 런타임은 Vulkan(MoltenVK)을 포함하지 않아 DXVK를 쓸 수 없다"는 오류로 중단한다. 실제로 포함돼 있는지는 첫 구현 때 확인해 이 문서에 적는다.
3. 복사할 DLL의 원본을 `prefix/.bottle-backup/<system32|syswow64>/`에 백업한다. 이미 백업이 있으면 덮어쓰지 않는다.
4. 압축 안 `x64/*.dll`은 `drive_c/windows/system32`, `x32/*.dll`은 `drive_c/windows/syswow64`에 복사한다.
5. 복사한 DLL 이름 목록을 `bottle.json`의 `rendererDlls`에 저장하고, 각각 `n,b`로 오버라이드한다. DLL 목록은 하드코딩하지 않고 압축 안 파일명에서 얻는다.

`--dxvk-version 3.2-gplasync`처럼 `-gplasync`를 붙이면 같은 릴리스의 gplasync판을 받아 `components/dxvk/3.2-gplasync/`에 따로 두고, dxvk 렌더러 환경에 `DXVK_ASYNC=1`을 넣는다. 버전을 안 주면 같은 버전 중 기본판을 쓴다.

원본이 없던 DLL(Wine 11 prefix의 `system32/d3d8.dll` 등)은 백업 자리에 `<이름>.absent` 표시를 남긴다. 다음 전환 때 tequila가 넣은 DXVK 파일을 원본으로 백업하지 않게 하고, `--restore` 때는 그 파일을 빼서 원래처럼 없게 한다.

`--dxvk-version`을 주면 Gcenx/DXVK-macOS에 없는 버전은 [Sikarugir-App/dxvk](https://github.com/Sikarugir-App/dxvk/releases)에서 찾는다 (gplasync판이 아닌 기본판).
2.x 이후 DXVK는 Vulkan 1.3과 `shaderCullDistance`를 요구해 MoltenVK에서는 어댑터를 찾지 못한다(`No adapters found`). 그래서:

1. 런타임 번들에 Vulkan 로더(`wine/lib/libvulkan.1.dylib`)가 있는지 확인한다. 없으면 중단한다.
2. [Sikarugir-App/mesa-kosmickrisp](https://github.com/Sikarugir-App/mesa-kosmickrisp/releases)에서 가장 늦게 발행한 정식 릴리스의 `kosmickrisp-x86_64.zip`을 받아(이미 있으면 그것을 쓴다) sha256을 확인하고 `components/kosmickrisp/<tag>/`에 푼다. dylib는 ad-hoc 서명한다.
3. `bottle.json`의 `kosmicKrispVersion`에 태그를 적는다. dxvk 렌더러 환경에는 `MVK_CONFIG_LOG_LEVEL=1` 대신 `VK_DRIVER_FILES=<ICD json>`을 넣는다. 드라이버 폴더가 사라졌으면 실행 전에 다시 받으라는 오류를 낸다. 1.10 계열로 돌아가거나 `--restore`하면 지운다.

`wined3d`로 되돌릴 때는 `rendererDlls`의 오버라이드를 `b`로 바꾸기만 한다. `bottle renderer <name> wined3d --restore`를 주면 백업에서 원본 DLL도 되돌린다.

### 일본어 처리

DLsite 게임 대부분은 일본어 로케일이 없으면 글자가 깨지거나 실행 자체가 안 된다.

- 로케일: `bottle create --jp`가 `LANG`, `LC_ALL`을 `ja_JP.UTF-8`로 설정한다.
- 폰트(Phase 5, 실험): `bottle fonts <name> --jp`. 먼저 레지스트리 `HKCU\Software\Wine\Fonts\Replacements`에 `MS Gothic`, `MS PGothic`, `MS UI Gothic`, `MS Mincho`, `MS PMincho`를 macOS 기본 일본어 폰트(`Hiragino Sans` 등)로 치환해 본다. 테스트 게임에서 여전히 깨지면 Noto Sans JP를 받아 `drive_c/windows/Fonts`에 넣고 그 폰트로 치환하는 방식으로 바꾼다. 어느 쪽이 됐는지 문서에 기록한다.
- 압축 해제(Phase 5): `bottle extract <archive> [--to <dir>] [--encoding cp932]`. DLsite zip은 파일명이 Shift-JIS인 경우가 많다. `bsdtar --options hdrcharset=CP932 -xf`로 구현하고, 동작하지 않으면 다른 방법을 찾되 외부 패키지 설치는 사용자에게 먼저 묻는다.

### 로그

- `run`/`play`마다 `bottles/<name>/logs/<yyyyMMdd-HHmmss>-<exe 이름>.log` 파일을 만든다.
- 파일 머리에 실행 명령, 런타임 id, 렌더러, 합성된 환경변수 중 `WINE*`, `LANG`, `LC_*`만, 시작 시각을 적는다. 끝에 종료 시각과 종료 코드를 적는다.
- Wine의 stdout/stderr는 기본적으로 파일에만 쓰고, 터미널에는 로그 경로만 출력한다. `--verbose`면 터미널에도 함께 출력한다.
- 보틀당 최근 20개만 남기고 오래된 로그는 지운다. 이 도구가 만든 로그 파일에만 적용한다.

## 구현 단계

Phase 0부터 순서대로 진행하고, 각 Phase의 완료 기준을 맥에서 실제로 확인한 뒤 커밋하고 다음으로 넘어간다. 완료 기준 중 창이 뜨는지 눈으로 봐야 하는 항목은 사용자에게 확인을 요청한다.

### Phase 0. 뼈대와 점검

- [x] Swift 패키지 생성(`BottleKit`, `bottle`, `BottleKitTests`), swift-argument-parser 추가
- [x] `Paths`(BOTTLE\_HOME 처리), `ProcessRunner` 프로토콜과 실제 구현
- [x] `bottle doctor`(런타임 관련 항목은 "런타임 없음"으로 표시)

완료 기준: `swift build -c release`와 `swift test` 통과. `bottle doctor`가 arm64, Rosetta 2, macOS 버전을 올바르게 보고.

### Phase 1. 런타임

- [x] `runtime available`, `install`, `list`, `default`, `remove`
- [x] asset 매칭 규칙 확정 후 이 문서의 런타임 섹션에 기록

완료 기준: `bottle runtime install`로 최신 staging을 설치하고 `runtime.json`에 `wine --version` 결과가 들어간다. 같은 명령을 다시 실행하면 다운로드 없이 "이미 설치됨"으로 끝난다. 번들에 quarantine 속성이 없다.

### Phase 2. 보틀과 실행

- [x] `create`, `list`, `info`, `reset`, `delete`, `open`
- [x] `run`, `tool`, `kill`, `shell`, 로그 기록
- [x] `EnvironmentBuilder` 기본 단계(1, 2, 7) 구현과 단위 테스트

완료 기준: `bottle create test` 후 `bottle tool test winecfg`와 `bottle run test 'C:\windows\notepad.exe'`의 창이 화면에 뜬다. 로그 파일이 생기고, `bottle kill test` 후 해당 wineserver 프로세스가 없다. `bottle delete test`가 휴지통으로 옮긴다.

### Phase 3. 설정과 게임 프로필

- [x] `set`, `env`, `create --jp`
- [x] `game add`, `list`, `remove`, `play`
- [x] `EnvironmentBuilder` 전체 단계와 `WINEDLLOVERRIDES` 직렬화 테스트

완료 기준: 사용자가 제공한 DLsite 게임 하나(RPG Maker 또는 Wolf RPG)를 `bottle play`로 실행해 타이틀 화면이 뜬다. 글자 깨짐은 기록만 하고 Phase 5에서 다룬다.

### Phase 4. DXVK

- [x] DXVK-macOS 다운로드, MoltenVK 확인, 백업, 복사, 오버라이드 전환, `--restore`

완료 기준: DX11 프로그램을 `WINEDEBUG=+loaddll`로 실행했을 때 로그에 `d3d11.dll`이 native로 로드됐다고 찍힌다. `wined3d`로 되돌리면 builtin으로 로드된다.

### Phase 5. 일본어 편의 기능

- [x] `bottle fonts <name> --jp`
- [x] `bottle extract`

완료 기준: Phase 3의 게임에서 메뉴와 대사가 일본어로 보인다. Shift-JIS 파일명이 들어있는 zip을 풀었을 때 Finder에서 일본어 파일명이 정상으로 보인다.

## 테스트, 위험, 작업 규칙

Wine이 필요 없는 로직은 전부 단위 테스트로 덮고, Wine이 필요한 부분은 각 Phase의 완료 기준으로 수동 확인한다.

### 단위 테스트 대상

모든 테스트는 임시 디렉터리를 `BOTTLE_HOME`으로 쓰고, 실제 데이터 디렉터리를 건드리지 않는다.

- `EnvironmentBuilder`: 합성 순서, `WINE*` 상속 변수 제거, `--debug` 처리
- `WINEDLLOVERRIDES` 직렬화: 병합 우선순위, 이름 정렬, 빈 모드
- 보틀/게임 id 검증: 허용/거부 예시 각 5개 이상
- exe 경로 분류: macOS 경로, `C:\` 경로, `.msi`, `.bat`
- GitHub 릴리스 asset 매칭: 실제 API 응답을 `Tests/Fixtures/`에 저장해 사용
- `runtime.json`, `bottle.json`, `games.json` 인코딩/디코딩 왕복
- 로그 정리: 21번째부터 삭제되고 다른 파일은 남는지
- `ProcessRunner` 가짜 구현으로 `run`이 만드는 인자 배열과 작업 디렉터리 검증

### 알려진 위험

| 위험 | 내용 | 대응 |
| --- | --- | --- |
| SSH에서 GUI 실행 | SSH 세션은 로그인한 사용자의 GUI 세션 밖이라 Wine 창이 안 뜨거나 실행이 실패할 수 있음. 재부팅 후 아무도 로그인하지 않은 상태에서도 마찬가지 | Phase 2 첫 테스트를 SSH와 화면 공유 터미널 양쪽에서 해본다. SSH에서 실패하면 `launchctl asuser <uid>`로 감싼 실행을 시도하고 결과를 기록한다. `doctor`는 콘솔 사용자(`stat -f %Su /dev/console`)가 현재 사용자인지 보고한다 |
| Rosetta 의존 | Wine 바이너리가 x86\_64라 Rosetta 2 없이는 동작하지 않음. Apple이 Rosetta 지원 범위를 줄여갈 가능성 | 런타임 계층 추상화를 유지해 나중에 런타임 소스를 교체할 수 있게 한다 |
| Gcenx 빌드 구조 변경 | asset 이름이나 번들 내부 경로가 바뀔 수 있음 | 하드코딩 대신 탐색 로직. 매칭 실패 시 asset 목록을 보여주고 `--asset <이름>`으로 직접 고를 수 있게 한다 |
| 리소스 | RAM 16GB, SSD 512GB. prefix 하나가 수 GB까지 커질 수 있음 | `bottle list`에 디스크 사용량 표시, `doctor`에서 여유 공간 경고 |
| 안티치트 게임 | 커널 수준 안티치트는 Wine에서 구조적으로 동작하지 않음(예: 니케, 젠레스 존 제로) | 범위 밖. 이 도구에서 대응하지 않는다 |
| Steam 클라이언트 | 웹뷰 기반 UI라 Wine 버전에 따라 로그인 화면이 깨질 수 있음 | 이번 범위에서는 최적화하지 않고, 동작 여부만 기록한다 |

### Claude Code 작업 규칙

- 작업은 개발용 맥에서 한다. 레포 위치는 시작 전에 사용자에게 확인한다.
- Phase마다 완료 기준을 확인한 뒤 커밋한다. 커밋 메시지는 `phase N: <요약>` 형식.
- 이 문서에서 "확인해 기록"하라고 한 항목(asset 파일명, MoltenVK 포함 여부, SSH GUI 실행, 폰트 방식, macOS 버전)은 레포의 `docs/NOTES.md`에 결과와 날짜를 적는다.
- `sudo`를 쓰지 않는다. Rosetta 설치처럼 권한이 필요한 작업은 명령을 안내하고 사용자가 실행하게 한다.
- Homebrew 등 외부 패키지를 설치해야 하면 먼저 묻는다.
- 영구 삭제(`rm -rf`)를 코드와 작업 중 모두 쓰지 않는다. 예외는 임시 디렉터리와 이 도구가 만든 로그 정리뿐이다.
- `$BOTTLE_HOME`과 레포 밖에는 쓰지 않는다. 게임 파일과 런타임 바이너리는 레포에 커밋하지 않는다(`.gitignore`).
- ~~GPTK/D3DMetal 관련 코드는 넣지 않는다.~~ (2026-12-07 사용자 결정으로 도입. 범위 절 참고)

## 배포 준비 (2026-12-09)

- 배포용 zip: `scripts/package.sh` → `dist/Tequila-<VERSION>-arm64.zip` (Tequila.app + `설치 안내.md`). 앱 안 `Contents/Resources/bin/tequila`에 CLI가 들어 있다
- 처음 설정(GUI): 런타임이나 보틀이 없으면 창이 뜬다. Rosetta 2(관리자 암호 창) → wine-staging 검증판 → 보틀(macOS 26 이상이면 DXVK 3.2) → (선택) CLI를 `~/.local/bin`에 연결하고 `~/.zprofile`에 PATH
- 검증한 판 고정(`Pinned`): 버전을 고르지 않으면 wine-staging 11.23, DXVK 3.2(macOS 26 미만은 1.10.3-20230507-repack), KosmicKrisp 20261128_1, Mesa 26.3.1. 받은 파일은 GitHub digest가 없어도 고정한 sha256과 대조한다. `tequila runtime install latest`는 최신
- gptk(애플 GPTK) 런타임은 라이선스가 개발·테스트용이라 GUI에서 기본으로 숨긴다 (설정 `showGPTK`, 런타임 탭의 체크박스)
- 서명: 기본 ad-hoc. `scripts/make-signing-cert.sh`로 만든 이 맥 전용 인증서가 있으면 `build-app.sh`가 그것을 쓴다(배포 zip에는 쓰지 않음). Developer ID와 공증 프로필이 있으면 `TEQUILA_SIGN_IDENTITY`, `TEQUILA_NOTARY_PROFILE`로 hardened runtime 서명·공증·staple (계정이 없어 아직 실행해 보지 않음)

