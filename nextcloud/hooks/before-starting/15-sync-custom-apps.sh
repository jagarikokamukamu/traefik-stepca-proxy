#!/bin/sh
set -eu

SRC_DIR="/usr/src/nextcloud/custom_apps"
DST_DIR="/var/www/html/custom_apps"

if [ ! -d "$SRC_DIR" ] || [ ! -f /var/www/html/config/config.php ]; then
  exit 0
fi

mkdir -p "$DST_DIR"
for app_dir in "$SRC_DIR"/*; do
  [ -d "$app_dir" ] || continue
  app_name="$(basename "$app_dir")"
  if [ ! -d "$DST_DIR/$app_name" ]; then
    echo "Syncing custom app '$app_name' into $DST_DIR..."
    cp -a "$app_dir" "$DST_DIR/$app_name"
  fi
done
