#!/bin/sh
# swift test 래퍼.
# Xcode 없이 Command Line Tools만 설치된 환경에서는 SwiftPM이 swift-testing 프레임워크 경로를
# 테스트 러너에 넘기지 않아 테스트가 하나도 실행되지 않음. 경로를 직접 넘겨 줌
set -eu
cd "$(dirname "$0")/.."
# 시험은 한국어 문구를 확인함. 영어 맥(GitHub 러너 등)에서도 같게
export TEQUILA_LANG=ko
DEV=/Library/Developer/CommandLineTools/Library/Developer
if [ -d "$DEV/Frameworks/Testing.framework" ] && ! xcode-select -p | grep -q Xcode.app; then
  exec swift test \
    -Xswiftc -F -Xswiftc "$DEV/Frameworks" \
    -Xlinker -rpath -Xlinker "$DEV/Frameworks" \
    -Xlinker -rpath -Xlinker "$DEV/usr/lib" \
    "$@"
fi
exec swift test "$@"
