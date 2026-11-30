#!/bin/bash
# Creates a local, self-signed code-signing identity named "AltTabGesture Local Signing" in your
# login keychain, so rebuilt copies of AltTabGesture keep the same identity and macOS does not ask
# you to re-grant Accessibility after every rebuild. Run once. macOS will ask for your password
# to trust the certificate for code signing.
set -euo pipefail

NAME="AltTabGesture Local Signing"
KEYCHAIN="$HOME/Library/Keychains/login.keychain-db"

if security find-identity -p codesigning 2>/dev/null | grep -q "\"$NAME\""; then
    echo "Identity \"$NAME\" already exists."
    exit 0
fi

WORK="$(mktemp -d)"
trap 'rm -rf "$WORK"' EXIT
PASS="$(openssl rand -hex 16)"

cat > "$WORK/openssl.cnf" <<CNF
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

openssl req -x509 -newkey rsa:2048 -nodes -days 3650 \
    -keyout "$WORK/key.pem" -out "$WORK/cert.pem" -config "$WORK/openssl.cnf"
openssl pkcs12 -export -inkey "$WORK/key.pem" -in "$WORK/cert.pem" \
    -out "$WORK/identity.p12" -passout "pass:$PASS"

security import "$WORK/identity.p12" -k "$KEYCHAIN" -P "$PASS" -T /usr/bin/codesign
# Trust the certificate for code signing (macOS shows an authentication prompt).
security add-trusted-cert -p codeSign -k "$KEYCHAIN" "$WORK/cert.pem"

security find-identity -p codesigning | grep "$NAME" || {
    echo "error: the identity was imported but is not valid for code signing yet." >&2
    exit 1
}
echo "Created identity \"$NAME\". Rebuild with scripts/build-app.sh."
