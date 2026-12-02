#!/bin/sh
set -eu

if [ -z "${TRUST_CA_URL:-}" ]; then
  exit 0
fi

CA_DEST="/usr/local/share/ca-certificates/internal-ca.crt"

if curl -fsSL "$TRUST_CA_URL" -o "$CA_DEST"; then
  update-ca-certificates
  echo "CA certificate installed from $TRUST_CA_URL"
else
  echo "Warning: Failed to fetch CA certificate from $TRUST_CA_URL (continuing anyway)" >&2
fi
