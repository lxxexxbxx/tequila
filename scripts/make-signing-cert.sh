#!/bin/zsh
# 이 맥에서만 쓰는 코드 서명 인증서("Tequila Local Signing")를 로그인 키체인에 만든다. 한 번만 하면 된다.
#
# ad-hoc 서명은 빌드할 때마다 서명 식별값(cdhash)이 달라져, macOS가 매번 다른 앱으로 보고 화면 기록 권한을 막는다.
# 이 인증서로 서명하면 식별 기준이 "번들 ID + 인증서"가 되어 다시 빌드해도 권한이 남는다.
# scripts/build-app.sh가 이 인증서를 찾으면 알아서 쓴다. 배포(package.sh)에는 쓰지 않는다.
#
# 개인 키는 키체인 밖으로 내보낼 수 없게(-x) 넣고, codesign만 쓸 수 있게(-T) 한다. 신뢰 설정은 바꾸지 않는다.
# 지우려면: 키체인 접근 > 로그인 > "Tequila Local Signing" 삭제 (지우면 빌드가 다시 ad-hoc이 된다)
set -euo pipefail

NAME="Tequila Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-certificate -c "$NAME" "$KEYCHAIN" >/dev/null 2>&1; then
  echo "이미 있습니다: $NAME"
  exit 0
fi

umask 077
WORK="$(mktemp -d "${TMPDIR:-/tmp}/tequila-cert.XXXXXX")"
trap 'rm -rf "$WORK"' EXIT

cat > "$WORK/cert.cnf" <<CNF
[req]
distinguished_name = dn
x509_extensions = ext
prompt = no
[dn]
CN = $NAME
[ext]
basicConstraints = critical,CA:false
keyUsage = critical,digitalSignature
extendedKeyUsage = critical,codeSigning
CNF
/usr/bin/openssl req -x509 -newkey rsa:2048 -nodes -sha256 -days 3650 -config "$WORK/cert.cnf" \
  -keyout "$WORK/key.pem" -out "$WORK/cert.pem" 2>/dev/null
# 키체인에 넣는 동안만 쓰는 임시 암호 (파일은 끝나면 지운다)
PASS="$(/usr/bin/openssl rand -hex 24)"
print -r -- "$PASS" > "$WORK/pass"
/usr/bin/openssl pkcs12 -export -name "$NAME" -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
  -out "$WORK/cert.p12" -passout "file:$WORK/pass"
security import "$WORK/cert.p12" -k "$KEYCHAIN" -P "$PASS" -x -T /usr/bin/codesign
echo "만들었습니다: $NAME ($KEYCHAIN)"
