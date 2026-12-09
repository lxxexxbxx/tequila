#!/bin/zsh
# GUI 앱 빌드: TequilaApp(release)을 Tequila.app 번들로 묶어 ~/Applications에 설치한다.
# Xcode 없이 Command Line Tools만으로 된다. 서명은 ad-hoc(이 맥에서만 실행).
# 앱만 새로 깔면 ~/.local/bin의 CLI가 옛 버전으로 남으므로 tequila(release)도 함께 빌드해 설치한다.
#
#   ./scripts/build-app.sh                  # ~/Applications/Tequila.app + ~/.local/bin/tequila
#   TEQUILA_APP_DIR=/tmp ./scripts/build-app.sh
#   TEQUILA_SKIP_CLI=1 ./scripts/build-app.sh   # CLI는 건드리지 않음
#
# 환경 변수: TEQUILA_APP_DIR (기본 ~/Applications), TEQUILA_BIN_DIR (기본 ~/.local/bin), TEQUILA_SKIP_CLI
# 아이콘은 assets/AppIcon.icns를 쓴다. 다시 그리려면: swift scripts/make-icon.swift assets/AppIcon.icns assets/AppIcon-1024.png
set -euo pipefail

REPO="${0:A:h:h}"
APP_DIR="${TEQUILA_APP_DIR:-$HOME/Applications}"
APP="$APP_DIR/Tequila.app"
BIN_DIR="${TEQUILA_BIN_DIR:-$HOME/.local/bin}"
ICON="$REPO/assets/AppIcon.icns"
VERSION="$(git -C "$REPO" describe --always --dirty 2>/dev/null || echo dev)"

step() { print -P "%B==> $1%b"; }

step "빌드 (release, TequilaApp)"
swift build -c release --product TequilaApp --package-path "$REPO"
BIN="$(swift build -c release --package-path "$REPO" --show-bin-path)/TequilaApp"

step "번들: $APP"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/tequila-app.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Tequila.app/Contents/MacOS" "$STAGE/Tequila.app/Contents/Resources"
cp "$BIN" "$STAGE/Tequila.app/Contents/MacOS/TequilaApp"
if [[ -f "$ICON" ]]; then
  cp "$ICON" "$STAGE/Tequila.app/Contents/Resources/AppIcon.icns"
else
  print -P "%F{yellow}주의:%f $ICON 이 없어 기본 아이콘으로 묶습니다 (swift scripts/make-icon.swift $ICON 로 생성)"
fi
cat > "$STAGE/Tequila.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Tequila</string>
  <key>CFBundleDisplayName</key><string>Tequila</string>
  <key>CFBundleIdentifier</key><string>local.tequila.app</string>
  <key>CFBundleExecutable</key><string>TequilaApp</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>0.1</string>
  <key>CFBundleVersion</key><string>${VERSION}</string>
  <key>CFBundleDevelopmentRegion</key><string>ko</string>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>CFBundleDocumentTypes</key>
  <array>
    <dict>
      <key>CFBundleTypeName</key><string>Game Archive</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>public.zip-archive</string>
        <string>org.7-zip.7-zip-archive</string>
        <string>com.rarlab.rar-archive</string>
        <string>public.tar-archive</string>
        <string>org.gnu.gnu-zip-archive</string>
      </array>
    </dict>
    <dict>
      <key>CFBundleTypeName</key><string>Windows Executable</string>
      <key>CFBundleTypeRole</key><string>Viewer</string>
      <key>LSHandlerRank</key><string>Alternate</string>
      <key>LSItemContentTypes</key>
      <array>
        <string>com.microsoft.windows-executable</string>
      </array>
    </dict>
  </array>
</dict>
</plist>
PLIST
codesign --force --sign - "$STAGE/Tequila.app"

mkdir -p "$APP_DIR"
if [[ -d "$APP" ]]; then
  # 실행 중이어도 교체할 수 있게 통째로 바꾼다 (이전 번들은 지운다: 빌드 산출물)
  rm -rf "$APP.old"
  mv "$APP" "$APP.old"
fi
mv "$STAGE/Tequila.app" "$APP"
rm -rf "$APP.old"
# Finder·Dock이 예전 아이콘을 캐시해 두지 않게 번들 갱신을 알린다
touch "$APP"
echo "설치: $APP"

if [[ "${TEQUILA_SKIP_CLI:-}" == "1" ]]; then
  echo "CLI 설치 건너뜀 (TEQUILA_SKIP_CLI=1)"
  exit 0
fi

# 앱만 갱신하면 CLI가 옛 버전으로 남는다: install.sh와 같은 방식으로 교체한다
step "빌드 (release, tequila)"
swift build -c release --product tequila --package-path "$REPO"
CLI="$(swift build -c release --package-path "$REPO" --show-bin-path)/tequila"

step "설치: $BIN_DIR/tequila"
mkdir -p "$BIN_DIR"
cp -f "$CLI" "$BIN_DIR/tequila.new"
mv -f "$BIN_DIR/tequila.new" "$BIN_DIR/tequila"
chmod +x "$BIN_DIR/tequila"
echo "설치: $BIN_DIR/tequila"
