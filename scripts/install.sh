#!/bin/zsh
# 새 맥 세팅: tequila 빌드 → ~/.local/bin에 설치 → GUI 앱(~/Applications/Tequila.app) → tequila init 실행.
# 여러 번 실행해도 안전하다 (이미 된 단계는 건너뛴다).
#
#   ./scripts/install.sh                 # ~/games/tequila-setup.json이 있으면 그대로 재현
#   ./scripts/install.sh --config x.json # 다른 설정 파일로 재현
#
# 환경 변수: TEQUILA_BIN_DIR (기본 ~/.local/bin), TEQUILA_HOME, TEQUILA_GAMES
set -euo pipefail

REPO="${0:A:h:h}"
BIN_DIR="${TEQUILA_BIN_DIR:-$HOME/.local/bin}"

step() { print -P "%B==> $1%b"; }
fail() { print -P "%F{red}오류:%f $1" >&2; exit 2; }

step "개발 도구 확인"
# /usr/bin/swift는 개발 도구가 없어도 있는 껍데기라 command -v로는 알 수 없다. 실행하면 설치 창만 뜬다
if ! /usr/bin/xcode-select -p >/dev/null 2>&1; then
  fail "swift가 없습니다. 먼저 실행하세요: xcode-select --install (설치 후 이 스크립트를 다시 실행)"
fi
swift --version 2>&1 | head -1

if [[ "$(uname -m)" == "arm64" ]]; then
  step "Rosetta 2 확인"
  if /usr/bin/arch -x86_64 /usr/bin/true >/dev/null 2>&1; then
    echo "설치됨"
  else
    echo "Rosetta 2를 설치합니다 (Wine은 x86_64 프로그램이라 필요). 관리자 암호를 물을 수 있습니다."
    softwareupdate --install-rosetta --agree-to-license
  fi
fi

step "빌드 (release)"
swift build -c release --package-path "$REPO"
BUILT="$(swift build -c release --package-path "$REPO" --show-bin-path)/tequila"

step "설치: $BIN_DIR/tequila"
mkdir -p "$BIN_DIR"
cp -f "$BUILT" "$BIN_DIR/tequila.new"
mv -f "$BIN_DIR/tequila.new" "$BIN_DIR/tequila"
chmod +x "$BIN_DIR/tequila"

if [[ ":$PATH:" != *":$BIN_DIR:"* ]] && ! grep -qs '^[^#]*PATH.*\.local/bin' ~/.zprofile ~/.zshrc ~/.zshenv; then
  LINE='export PATH="$HOME/.local/bin:$PATH"  # tequila'
  print -P "%F{yellow}주의:%f $BIN_DIR 가 PATH에 없습니다. ~/.zprofile에 다음 줄을 넣어야 터미널에서 tequila를 쓸 수 있습니다:"
  echo "  $LINE"
  if [[ -t 0 ]] && read -q "?지금 넣을까요? [y/N] "; then
    echo
    print -r -- "$LINE" >> ~/.zprofile
    echo "넣었습니다. 새 터미널 창부터 적용됩니다"
  else
    echo
  fi
fi

step "GUI 앱: ~/Applications/Tequila.app"
TEQUILA_SKIP_CLI=1 "$REPO/scripts/build-app.sh"

step "레시피 (확인된 게임 설정)"
# 앱을 한 번도 열지 않아도 CLI가 읽을 수 있게 넣는다. 앱은 켜질 때마다 스스로 맞춘다
RECIPES="${TEQUILA_HOME:-$HOME/Library/Application Support/tequila}/recipes"
mkdir -p "$RECIPES"
rsync -a --delete --include='*.json' --exclude='*' "$REPO/support/recipes/" "$RECIPES/"

step "tequila init"
"$BIN_DIR/tequila" init "$@"
