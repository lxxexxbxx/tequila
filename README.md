# bottle

macOS(Apple Silicon)에서 Windows 게임을 돌리기 위한 Wine 런처 CLI.
Wine은 [Gcenx/macOS_Wine_builds](https://github.com/Gcenx/macOS_Wine_builds) 빌드를 받아 쓰고,
게임마다 보틀(WINEPREFIX)을 나눠 관리한다. 명세는 [docs/SPEC.md](docs/SPEC.md), 구현 중 확인한 사실은 [docs/NOTES.md](docs/NOTES.md).

## 빌드

```sh
swift build -c release
cp .build/release/bottle ~/bin/   # PATH에 있는 아무 곳
./scripts/test.sh                 # 단위 테스트 (Command Line Tools 환경용 래퍼)
```

필요: macOS 14+, Swift 6 (Command Line Tools), Rosetta 2 (`softwareupdate --install-rosetta --agree-to-license`).

## 빠른 시작

```sh
bottle doctor                       # 환경 점검
bottle runtime install              # 최신 wine-staging 설치 (기본 런타임으로 지정됨)
bottle create jp --jp               # 일본어 로케일 보틀
bottle fonts jp --jp                # MS 고딕/명조 → Hiragino 치환 (실험)
bottle extract ~/Downloads/RJ000000.zip --to ~/games/sample   # Shift-JIS 파일명 zip 풀기
bottle game add sample --bottle jp --exe ~/games/sample/Game.exe --title "예시"
bottle play sample
```

DX10/11 게임(Unity 등)은 wined3d로 장치를 만들지 못하므로 DXVK로 바꾼다:

```sh
bottle renderer jp dxvk             # DXVK-macOS를 받아 prefix에 복사, d3d11/d3d10core를 n,b로
bottle renderer jp wined3d          # 오버라이드만 b로 되돌림 (--restore면 원본 DLL도 복원)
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
| `extract <archive> [--to] [--encoding cp932]` | 압축 해제 |
| `doctor` | 환경 점검 |

종료 코드: 0 성공, 1 입력 오류, 2 환경/외부 오류. `run`/`play`는 Wine 종료 코드를 그대로 돌려준다.

## 데이터 위치

`$BOTTLE_HOME` (기본 `~/Library/Application Support/bottle/`)

```
settings.json  games.json
runtimes/<flavor>-<version>/{runtime.json, Wine Staging.app}
components/dxvk/<version>/{component.json, x64/, x32/}
bottles/<name>/{bottle.json, prefix/, logs/}
cache/downloads/  cache/tmp/
```

실행 로그는 `bottles/<name>/logs/<yyyyMMdd-HHmmss>-<exe>.log`에 남고 보틀당 최근 20개만 유지한다.
삭제 계열 명령은 모두 휴지통으로 보낸다.

## 구조

- `Sources/BottleKit` — 코어 (나중에 SwiftUI GUI에서 재사용). 외부 프로세스는 모두 `ProcessRunner`를 거친다
- `Sources/bottle` — CLI (인자 파싱과 출력만)
- `Tests/BottleKitTests` — Wine 없이 도는 단위 테스트 (가짜 `ProcessRunner`, 임시 `BOTTLE_HOME`)
