#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

CA_CERT="ca/ca.crt"
SERVER_CERT="server/server.crt"

if [[ -f "$CA_CERT" ]]; then
  echo "=== Root CA ($CA_CERT) ==="
  openssl x509 -in "$CA_CERT" -noout -subject -issuer -dates
else
  echo "$CA_CERT not found."
fi

echo ""

if [[ -f "$SERVER_CERT" ]]; then
  echo "=== Server Certificate ($SERVER_CERT) ==="
  openssl x509 -in "$SERVER_CERT" -noout -subject -issuer -dates -ext subjectAltName
else
  echo "$SERVER_CERT not found."
fi

echo ""

if [[ -f "$CA_CERT" && -f "$SERVER_CERT" ]]; then
  echo "=== Verification ==="
  openssl verify -CAfile "$CA_CERT" "$SERVER_CERT"
fi
