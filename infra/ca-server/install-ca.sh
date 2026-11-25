#!/usr/bin/env sh
set -eu

CA_URL="${CA_URL:-http://ca.local/ca.crt}"
CA_NAME="${CA_NAME:-local-dev-ca.crt}"

TMP_CERT="$(mktemp)"
trap 'rm -f "$TMP_CERT"' EXIT

echo "Downloading CA certificate from ${CA_URL}..."
if command -v curl >/dev/null 2>&1; then
    curl -fsSL "$CA_URL" -o "$TMP_CERT"
elif command -v wget >/dev/null 2>&1; then
    wget -qO "$TMP_CERT" "$CA_URL"
else
    echo "Error: curl or wget is required." >&2
    exit 1
fi

if [ "$(id -u)" -eq 0 ]; then
    SUDO=""
elif command -v sudo >/dev/null 2>&1; then
    SUDO="sudo"
else
    echo "Error: root privileges or sudo are required." >&2
    exit 1
fi

if command -v update-ca-trust >/dev/null 2>&1; then
    TARGET="/etc/pki/ca-trust/source/anchors/${CA_NAME}"
    $SUDO install -m 0644 "$TMP_CERT" "$TARGET"
    $SUDO update-ca-trust extract
    echo "Installed CA certificate to ${TARGET} (update-ca-trust)."
elif command -v update-ca-certificates >/dev/null 2>&1; then
    TARGET="/usr/local/share/ca-certificates/${CA_NAME}"
    $SUDO install -m 0644 "$TMP_CERT" "$TARGET"
    $SUDO update-ca-certificates
    echo "Installed CA certificate to ${TARGET} (update-ca-certificates)."
else
    echo "Error: Neither update-ca-trust nor update-ca-certificates was found." >&2
    exit 1
fi
