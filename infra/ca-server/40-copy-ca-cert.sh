#!/bin/sh
set -eu

SRC="/etc/step-ca/certs/root_ca.crt"
DST="/srv/ca/ca.crt"

if [ ! -f "$SRC" ]; then
    echo "Error: $SRC not found." >&2
    exit 1
fi

mkdir -p /srv/ca
install -m 0644 "$SRC" "$DST"
