#!/usr/bin/env bash
set -euo pipefail

cd "$(dirname "$0")"

CA_DIR="ca"
SERVER_DIR="server"
SERVER_CN="${SERVER_CN:-registry.local}"
SERVER_DAYS="${SERVER_DAYS:-365}"

if [[ ! -f "$CA_DIR/ca.key" || ! -f "$CA_DIR/ca.crt" ]]; then
  echo "Error: $CA_DIR/ca.key and $CA_DIR/ca.crt are required. Run ./init-ca.sh first." >&2
  exit 1
fi

if [[ ! -f san.ext ]]; then
  echo "Error: san.ext not found." >&2
  exit 1
fi

mkdir -p "$SERVER_DIR"

TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

openssl req -newkey rsa:2048 -nodes \
  -keyout "$TMP_DIR/server.key" \
  -out "$TMP_DIR/server.csr" \
  -subj "/CN=${SERVER_CN}"

openssl x509 -req -in "$TMP_DIR/server.csr" \
  -CA "$CA_DIR/ca.crt" -CAkey "$CA_DIR/ca.key" -CAcreateserial \
  -sha256 -days "$SERVER_DAYS" \
  -extfile san.ext \
  -out "$TMP_DIR/server.crt"

openssl verify -CAfile "$CA_DIR/ca.crt" "$TMP_DIR/server.crt"

mv "$TMP_DIR/server.key" "$SERVER_DIR/server.key"
mv "$TMP_DIR/server.crt" "$SERVER_DIR/server.crt"
chmod 600 "$SERVER_DIR/server.key"
chmod 644 "$SERVER_DIR/server.crt"

echo "Server certificate issued:"
openssl x509 -in "$SERVER_DIR/server.crt" -noout -subject -issuer -dates -ext subjectAltName
