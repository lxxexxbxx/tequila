#!/bin/zsh
# GUI 앱 빌드: TequilaApp(release)을 Tequila.app 번들로 묶어 ~/Applications에 설치함
# Xcode 없이 Command Line Tools만으로 됨. 서명은 scripts/make-signing-cert.sh로 만든 인증서가 있으면 그것으로,
# 없으면 ad-hoc (ad-hoc은 빌드할 때마다 macOS가 다른 앱으로 봐서 화면 기록 권한을 다시 줘야 함).
# CLI(tequila)도 함께 빌드해 앱 안(Contents/Resources/bin/tequila)에 넣고, ~/.local/bin/tequila에도 설치함
# (앱만 새로 깔면 CLI가 옛 버전으로 남던 것). 배포용 zip은 scripts/package.sh.
#
#   ./scripts/build-app.sh                  # ~/Applications/Tequila.app + ~/.local/bin/tequila
#   TEQUILA_APP_DIR=/tmp ./scripts/build-app.sh
#   TEQUILA_SKIP_CLI=1 ./scripts/build-app.sh   # ~/.local/bin은 건드리지 않음 (앱 안에는 넣음)
#
# 환경 변수: TEQUILA_APP_DIR (기본 ~/Applications), TEQUILA_BIN_DIR (기본 ~/.local/bin), TEQUILA_SKIP_CLI,
#   TEQUILA_SIGN_IDENTITY (기본: "Tequila Local Signing"이 있으면 그것, 없으면 "-" = ad-hoc.
#   "Developer ID Application: …"이면 hardened runtime·타임스탬프로 서명),
#   TEQUILA_BUNDLE_ID (기본 local.tequila.app)
# 아이콘은 assets/AppIcon.icns를 씀. 다시 그리려면: swift scripts/make-icon.swift assets/AppIcon.icns assets/AppIcon-1024.png
set -euo pipefail

REPO="${0:A:h:h}"
APP_DIR="${TEQUILA_APP_DIR:-$HOME/Applications}"
APP="$APP_DIR/Tequila.app"
BIN_DIR="${TEQUILA_BIN_DIR:-$HOME/.local/bin}"
ICON="$REPO/assets/AppIcon.icns"
VERSION="$(cat "$REPO/VERSION" 2>/dev/null || echo 0.0.0)"
BUILD="$(git -C "$REPO" describe --always --dirty 2>/dev/null || echo dev)"
LOCAL_IDENTITY="Tequila Local Signing"
IDENTITY="${TEQUILA_SIGN_IDENTITY:-}"
if [[ -z "$IDENTITY" ]]; then
  # 신뢰 설정을 하지 않은 인증서라 -v(유효한 것만)로는 나오지 않음
  if [[ "$(security find-identity -p codesigning)" == *"\"$LOCAL_IDENTITY\""* ]]; then
    IDENTITY="$LOCAL_IDENTITY"
  else
    IDENTITY="-"
  fi
fi
BUNDLE_ID="${TEQUILA_BUNDLE_ID:-local.tequila.app}"

step() { print -P "%B==> $1%b"; }

step "빌드 (release, TequilaApp·tequila)"
swift build -c release --product TequilaApp --package-path "$REPO"
swift build -c release --product tequila --package-path "$REPO"
BIN_PATH="$(swift build -c release --package-path "$REPO" --show-bin-path)"
BIN="$BIN_PATH/TequilaApp"
CLI="$BIN_PATH/tequila"
# Windows 화면의 Steam을 Dock 아이콘 없이 켜는 라이브러리. Wine이 x86_64라 x86_64로 (support/nodock/nodock.m).
# 맥의 소리 출력이 바뀌면 Wine 소리도 따라가게 하는 것도 여기 듦 (audiofollow.m)
NODOCK="$BIN_PATH/libtequila-nodock.dylib"
clang -arch x86_64 -dynamiclib -O2 -fobjc-arc -framework AppKit -framework Carbon -framework AudioToolbox -framework CoreAudio \
  -install_name @rpath/libtequila-nodock.dylib -o "$NODOCK" "$REPO/support/nodock/nodock.m" "$REPO/support/nodock/audiofollow.m"
# DirectX 12 게임용 중계 Vulkan 드라이버 (support/vkshim/vkshim.c)
VKSHIM="$BIN_PATH/libtequila-vkshim.dylib"
clang -arch x86_64 -dynamiclib -O2 -Wall -fvisibility=hidden -install_name @rpath/libtequila-vkshim.dylib -o "$VKSHIM" "$REPO/support/vkshim/vkshim.c"

step "번들: $APP"
STAGE="$(mktemp -d "${TMPDIR:-/tmp}/tequila-app.XXXXXX")"
trap 'rm -rf "$STAGE"' EXIT
mkdir -p "$STAGE/Tequila.app/Contents/MacOS" "$STAGE/Tequila.app/Contents/Resources/bin"
cp "$BIN" "$STAGE/Tequila.app/Contents/MacOS/TequilaApp"
# 앱의 "처음 설정 > 명령줄 도구 설치"가 ~/.local/bin/tequila를 이 파일로 연결함 (CLIInstaller.embeddedPath)
cp "$CLI" "$STAGE/Tequila.app/Contents/Resources/bin/tequila"
# 디버그 정보에는 빌드한 맥의 폴더 경로(사용자명)가 들어 있어 지움
strip -S "$STAGE/Tequila.app/Contents/MacOS/TequilaApp" "$STAGE/Tequila.app/Contents/Resources/bin/tequila"
# 앱이 켜질 때 데이터 폴더(components/nodock)로 복사해 씀 (SteamNoDock.install)
mkdir -p "$STAGE/Tequila.app/Contents/Resources/lib"
cp "$NODOCK" "$STAGE/Tequila.app/Contents/Resources/lib/libtequila-nodock.dylib"
# components/vkshim으로 복사해 씀 (VulkanShim.install)
cp "$VKSHIM" "$STAGE/Tequila.app/Contents/Resources/lib/libtequila-vkshim.dylib"
# 확인된 게임 설정. 앱이 켜질 때 데이터 폴더의 recipes/를 이것과 똑같이 맞춤 (RecipeStore.install)
mkdir -p "$STAGE/Tequila.app/Contents/Resources/recipes"
cp "$REPO"/support/recipes/*.json "$STAGE/Tequila.app/Contents/Resources/recipes/"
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
  <key>CFBundleIdentifier</key><string>${BUNDLE_ID}</string>
  <key>CFBundleExecutable</key><string>TequilaApp</string>
  <key>CFBundleIconFile</key><string>AppIcon</string>
  <key>CFBundleIconName</key><string>AppIcon</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleShortVersionString</key><string>${VERSION}</string>
  <key>CFBundleVersion</key><string>${BUILD}</string>
  <key>CFBundleDevelopmentRegion</key><string>en</string>
  <key>CFBundleLocalizations</key><array><string>en</string><string>ko</string></array>
  <key>LSMinimumSystemVersion</key><string>14.0</string>
  <key>LSApplicationCategoryType</key><string>public.app-category.games</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
  <key>NSMicrophoneUsageDescription</key><string>Windows games use the microphone for voice chat.</string>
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
# macOS가 그리는 메뉴와 권한 창의 언어. 앱의 글은 Sources/TequilaKit/Language가 맡음.
# 맥 언어가 한국어도 영어도 아니면 둘 다 영어 (CFBundleDevelopmentRegion, Language.resolve)
mkdir -p "$STAGE/Tequila.app/Contents/Resources/en.lproj" "$STAGE/Tequila.app/Contents/Resources/ko.lproj"
echo '"NSMicrophoneUsageDescription" = "Windows games use the microphone for voice chat.";' > "$STAGE/Tequila.app/Contents/Resources/en.lproj/InfoPlist.strings"
echo '"NSMicrophoneUsageDescription" = "Windows 게임의 음성 채팅에 마이크를 씁니다.";' > "$STAGE/Tequila.app/Contents/Resources/ko.lproj/InfoPlist.strings"
if [[ "$IDENTITY" == "-" || "$IDENTITY" == "$LOCAL_IDENTITY" ]]; then
  step "서명: $IDENTITY"
  codesign --force --sign "$IDENTITY" "$STAGE/Tequila.app/Contents/Resources/bin/tequila"
  codesign --force --sign "$IDENTITY" "$STAGE/Tequila.app/Contents/Resources/lib/libtequila-nodock.dylib"
  codesign --force --sign "$IDENTITY" "$STAGE/Tequila.app/Contents/Resources/lib/libtequila-vkshim.dylib"
  codesign --force --sign "$IDENTITY" "$STAGE/Tequila.app"
else
  # 공증(notarytool)을 받으려면 hardened runtime과 보안 타임스탬프가 있어야 함. 안쪽 실행 파일부터 서명
  step "서명: $IDENTITY"
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$STAGE/Tequila.app/Contents/Resources/bin/tequila"
  codesign --force --timestamp --sign "$IDENTITY" "$STAGE/Tequila.app/Contents/Resources/lib/libtequila-nodock.dylib"
  codesign --force --timestamp --sign "$IDENTITY" "$STAGE/Tequila.app/Contents/Resources/lib/libtequila-vkshim.dylib"
  codesign --force --options runtime --timestamp --sign "$IDENTITY" "$STAGE/Tequila.app"
fi
codesign --verify --strict "$STAGE/Tequila.app"

mkdir -p "$APP_DIR"
if [[ -d "$APP" ]]; then
  # 실행 중이어도 교체할 수 있게 통째로 바꿈 (이전 번들은 지움: 빌드 산출물)
  rm -rf "$APP.old"
  mv "$APP" "$APP.old"
fi
mv "$STAGE/Tequila.app" "$APP"
rm -rf "$APP.old"
# Finder·Dock이 예전 아이콘을 캐시해 두지 않게 번들 갱신을 알림
touch "$APP"
echo "설치: $APP"

if [[ "${TEQUILA_SKIP_CLI:-}" == "1" ]]; then
  echo "CLI 설치 건너뜀 (TEQUILA_SKIP_CLI=1)"
  exit 0
fi

# 앱만 갱신하면 CLI가 옛 버전으로 남음: install.sh와 같은 방식으로 교체함
step "설치: $BIN_DIR/tequila"
mkdir -p "$BIN_DIR"
cp -f "$CLI" "$BIN_DIR/tequila.new"
mv -f "$BIN_DIR/tequila.new" "$BIN_DIR/tequila"
chmod +x "$BIN_DIR/tequila"
echo "설치: $BIN_DIR/tequila"
