#!/bin/zsh
# GUI 앱 빌드: TequilaApp(release)을 Tequila.app 번들로 묶어 ~/Applications에 설치한다.
# Xcode 없이 Command Line Tools만으로 된다. 서명은 ad-hoc(이 맥에서만 실행).
#
#   ./scripts/build-app.sh            # ~/Applications/Tequila.app
#   TEQUILA_APP_DIR=/tmp ./scripts/build-app.sh
set -euo pipefail

REPO="${0:A:h:h}"
APP_DIR="${TEQUILA_APP_DIR:-$HOME/Applications}"
APP="$APP_DIR/Tequila.app"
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
cat > "$STAGE/Tequila.app/Contents/Info.plist" <<PLIST
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>Tequila</string>
  <key>CFBundleDisplayName</key><string>Tequila</string>
  <key>CFBundleIdentifier</key><string>local.tequila.app</string>
  <key>CFBundleExecutable</key><string>TequilaApp</string>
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
echo "설치: $APP"
