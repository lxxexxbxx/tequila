#!/bin/sh
# swift test 래퍼.
# Xcode 없이 Command Line Tools만 설치된 환경에서는 SwiftPM이 swift-testing 프레임워크 경로를
# 테스트 러너에 넘기지 않아 테스트가 하나도 실행되지 않는다. 경로를 직접 넘겨 준다.
set -eu
cd "$(dirname "$0")/.."
DEV=/Library/Developer/CommandLineTools/Library/Developer
if [ -d "$DEV/Frameworks/Testing.framework" ] && ! xcode-select -p | grep -q Xcode.app; then
  exec swift test \
    -Xswiftc -F -Xswiftc "$DEV/Frameworks" \
    -Xlinker -rpath -Xlinker "$DEV/Frameworks" \
    -Xlinker -rpath -Xlinker "$DEV/usr/lib" \
    "$@"
fi
exec swift test "$@"
