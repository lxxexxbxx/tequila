# tequila

macOS(Apple Silicon)에서 Windows 게임을 돌리기 위한 Wine 런처 CLI.
Wine은 [Gcenx/macOS_Wine_builds](https://github.com/Gcenx/macOS_Wine_builds) 빌드를 받아 쓰고,
게임마다 보틀(WINEPREFIX)을 나눠 관리한다. 명세는 [docs/SPEC.md](docs/SPEC.md), 구현 중 확인한 사실은 [docs/NOTES.md](docs/NOTES.md).

## 설치 (새 맥 포함)

```sh
git clone <이 레포> && cd tequila
./scripts/install.sh
```

`install.sh`가 하는 일 (여러 번 실행해도 안전):

1. Swift 확인 — 없으면 `xcode-select --install` 안내 후 중단
2. Apple Silicon이면 Rosetta 2 확인, 없으면 `softwareupdate --install-rosetta` 실행
3. `swift build -c release` → `~/.local/bin/tequila`에 복사 (PATH에 없으면 `~/.zshrc`에 넣을 줄 안내)
4. `tequila init` 실행

필요: macOS 14+, Swift 6 (Command Line Tools면 충분). 개발 중 테스트는 `./scripts/test.sh`.

### 다른 기기로 옮기기

게임 파일과 설정은 모두 `~/games` 아래에 둔다 (없으면 자동 생성, `TEQUILA_GAMES`로 변경 가능).

- 게임 프로필의 exe 경로는 `~/games/...`처럼 홈 기준으로 저장된다 → 사용자명이 달라도 그대로 동작
- `~/games/tequila-setup.json`에 이 기기의 런타임·보틀(로케일, 렌더러, 폰트, env, DLL)·게임 목록이 기록된다.
  `tequila init`을 한 번 실행한 기기에서는 설정이 바뀔 때마다 자동으로 갱신된다 (`tequila export`로 수동 저장)
- 새 기기: `~/games` 폴더를 통째로 복사 → 레포를 받고 `./scripts/install.sh` →
  런타임 설치, 보틀 생성, DXVK·폰트 적용, 게임 등록이 자동으로 재현된다
- prefix(세이브 데이터 등)는 옮기지 않는다. 세이브를 옮기려면 `tequila open <보틀>`로 연 drive_c에서 직접 복사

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

DX10/11 게임(Unity 등)은 wined3d로 장치를 만들지 못하므로 DXVK로 바꾼다:

```sh
tequila renderer jp dxvk             # DXVK-macOS를 받아 prefix에 복사, d3d11/d3d10core를 n,b로
tequila renderer jp wined3d          # 오버라이드만 b로 되돌림 (--restore면 원본 DLL도 복원)
```

## 명령

| 명령 | 설명 |
| --- | --- |
| `runtime available [--flavor] [--limit]` | GitHub 릴리스와 asset 목록 |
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
| `renderer <name> wined3d\|dxvk [--dxvk-version] [--restore]` | 렌더러 전환 |
| `game add\|list\|remove`, `play <id>` | 게임 프로필 |
| `fonts <name> --jp \| --remove \| --show` | 일본어 폰트 치환 |
| `extract <archive> [--to] [--encoding cp932]` | 압축 해제 (`--to` 생략 시 `~/games/<압축 파일 이름>`) |
| `init [--config <파일>]` | 새 기기 세팅: 게임 폴더·런타임 준비, `tequila-setup.json` 적용, 이후 자동 갱신 켜기 |
| `export [--to <파일>]` | 현재 설정을 `~/games/tequila-setup.json`(또는 지정 위치)에 저장 |
| `doctor` | 환경 점검 |

종료 코드: 0 성공, 1 입력 오류, 2 환경/외부 오류. `run`/`play`는 Wine 종료 코드를 그대로 돌려준다.

## 데이터 위치

`$TEQUILA_HOME` (기본 `~/Library/Application Support/tequila/`)

```
settings.json  games.json
runtimes/<flavor>-<version>/{runtime.json, Wine Staging.app}
components/dxvk/<version>/{component.json, x64/, x32/}
bottles/<name>/{bottle.json, prefix/, logs/}
cache/downloads/  cache/tmp/
```

게임 폴더 `~/games` (`$TEQUILA_GAMES`): 게임 파일, `tequila-setup.json`

실행 로그는 `bottles/<name>/logs/<yyyyMMdd-HHmmss>-<exe>.log`에 남고 보틀당 최근 20개만 유지한다.
삭제 계열 명령은 모두 휴지통으로 보낸다.

## 구조

- `Sources/TequilaKit` — 코어 (나중에 SwiftUI GUI에서 재사용). 외부 프로세스는 모두 `ProcessRunner`를 거친다
- `Sources/tequila` — CLI (인자 파싱과 출력만)
- `Tests/TequilaKitTests` — Wine 없이 도는 단위 테스트 (가짜 `ProcessRunner`, 임시 `TEQUILA_HOME`)
