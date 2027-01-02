#!/bin/zsh
# 배포용 zip: Tequila.app(안에 CLI 포함)과 설치 안내를 dist/Tequila-<버전>-arm64.zip으로 묶음
# 받는 사람은 개발 도구가 없어도 됨 (앱을 열면 "처음 설정"이 Rosetta·Wine·보틀을 준비함).
#
#   ./scripts/package.sh                                   # ad-hoc 서명 (받은 사람이 "그래도 열기"를 거쳐야 함)
#   TEQUILA_SIGN_IDENTITY="Developer ID Application: 이름 (TEAMID)" \
#   TEQUILA_NOTARY_PROFILE=tequila-notary ./scripts/package.sh   # 서명 + 공증 + staple
#
# 공증 프로필은 한 번 만들어 둠: xcrun notarytool store-credentials tequila-notary --apple-id … --team-id …
# (Apple Developer Program 계정 필요. 암호는 키체인에 들어가고 이 스크립트는 프로필 이름만 씀)
set -euo pipefail

REPO="${0:A:h:h}"
VERSION="$(cat "$REPO/VERSION")"
DIST="$REPO/dist"
NAME="Tequila-$VERSION-arm64"
WORK="$DIST/$NAME"
ZIP="$DIST/$NAME.zip"
IDENTITY="${TEQUILA_SIGN_IDENTITY:--}"

step() { print -P "%B==> $1%b"; }

if [[ -n "$(git -C "$REPO" status --porcelain 2>/dev/null)" ]]; then
  print -P "%F{yellow}주의:%f 커밋하지 않은 변경이 있습니다. 앱 버전에 -dirty가 붙습니다"
fi

step "앱 빌드 → $WORK"
rm -rf "$WORK" "$ZIP"
mkdir -p "$WORK"
# 서명을 늘 넘김: 비우면 build-app.sh가 이 맥 전용 인증서를 골라 배포본에 들어감
TEQUILA_SIGN_IDENTITY="$IDENTITY" TEQUILA_APP_DIR="$WORK" TEQUILA_SKIP_CLI=1 "$REPO/scripts/build-app.sh"
cp "$REPO/docs/INSTALL-client.md" "$WORK/설치 안내.md"
cp "$REPO/docs/INSTALL-client.en.md" "$WORK/Install Guide.md"

# 빌드한 맥의 사용자 폴더 경로가 배포본에 남으면 멈춤
if grep -rlaF "$HOME/" "$WORK"; then
  print -P "%F{red}오류:%f 위 파일에 이 맥의 폴더 경로가 들어 있습니다" >&2
  exit 1
fi

zip_app() {
  rm -f "$ZIP"
  # ditto는 확장 속성·심볼릭 링크를 보존함 (Finder의 "압축"과 같은 형식)
  (cd "$DIST" && ditto -c -k --sequesterRsrc --keepParent "$NAME" "$ZIP")
}

zip_app
if [[ "$IDENTITY" != "-" && -n "${TEQUILA_NOTARY_PROFILE:-}" ]]; then
  step "공증 (notarytool, 몇 분 걸립니다)"
  xcrun notarytool submit "$ZIP" --keychain-profile "$TEQUILA_NOTARY_PROFILE" --wait
  xcrun stapler staple "$WORK/Tequila.app"
  zip_app
  spctl -a -vv "$WORK/Tequila.app"
elif [[ "$IDENTITY" == "-" ]]; then
  print -P "%F{yellow}주의:%f ad-hoc 서명입니다. 받은 맥에서는 Gatekeeper가 막으니 '설치 안내.md'의 '처음 열 때' 절차가 필요합니다"
fi

step "결과"
ls -lh "$ZIP"
shasum -a 256 "$ZIP"
