#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

CA_DIR="ca"
CA_SUBJECT="${CA_SUBJECT:-/CN=Internal Root CA}"
CA_DAYS="${CA_DAYS:-3650}"
FORCE="${1:-}"

if [[ -f "$CA_DIR/ca.key" || -f "$CA_DIR/ca.crt" ]] && [[ "$FORCE" != "--force" ]]; then
  echo "Error: $CA_DIR/ca.key or $CA_DIR/ca.crt already exists." >&2
  echo "Regenerating the root CA will invalidate trust on all clients." >&2
  echo "Pass --force if you really want to overwrite them." >&2
  exit 1
fi

mkdir -p "$CA_DIR"

openssl genrsa -out "$CA_DIR/ca.key" 4096
chmod 600 "$CA_DIR/ca.key"

openssl req -x509 -new -key "$CA_DIR/ca.key" \
  -sha256 -days "$CA_DAYS" \
  -subj "$CA_SUBJECT" \
  -extfile ca.ext \
  -out "$CA_DIR/ca.crt"

echo "Root CA generated:"
openssl x509 -in "$CA_DIR/ca.crt" -noout -subject -dates
