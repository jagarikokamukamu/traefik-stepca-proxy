#!/bin/sh
set -eu

SCRIPT_DIR="$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)"
APPS_DIR="$SCRIPT_DIR/apps"
APPS_MANIFEST="${APPS_MANIFEST:-$SCRIPT_DIR/apps.yml}"
mkdir -p "$APPS_DIR"

if [ ! -f "$APPS_MANIFEST" ]; then
  echo "エラー: アプリ一覧ファイルが見つかりません: $APPS_MANIFEST" >&2
  exit 1
fi

BASE_IMAGE="${NEXTCLOUD_IMAGE:-nextcloud:stable-apache}"

# NEXTCLOUD_VERSION 未指定時はベースイメージの version.php から取得する
if [ -z "${NEXTCLOUD_VERSION:-}" ]; then
  echo "ベースイメージ ($BASE_IMAGE) から Nextcloud バージョンを取得しています..."
  NEXTCLOUD_VERSION=$(MSYS_NO_PATHCONV=1 docker run --rm --entrypoint sh "$BASE_IMAGE" \
    -c 'grep -Eo "[0-9]+\.[0-9]+\.[0-9]+" /usr/src/nextcloud/version.php | head -n 1')
fi

if [ -z "$NEXTCLOUD_VERSION" ]; then
  echo "エラー: Nextcloud バージョンを取得できませんでした。NEXTCLOUD_VERSION を指定してください。" >&2
  exit 1
fi

echo "対象 Nextcloud バージョン: $NEXTCLOUD_VERSION"
echo "アプリ定義ファイル: $APPS_MANIFEST"

TMP_JSON="$(mktemp)"
trap 'rm -f "$TMP_JSON"' EXIT

API_URL="https://apps.nextcloud.com/api/v1/platform/${NEXTCLOUD_VERSION}/apps.json"
echo "App Store API から互換アプリ一覧を取得しています ($API_URL)..."
curl -fsSL --compressed --retry 3 --retry-delay 2 "$API_URL" -o "$TMP_JSON"

extract_download_url() {
  app_name="$1"
  target_ver="$2"

  PY_CMD=""
  for candidate in python3 python; do
    if command -v "$candidate" >/dev/null 2>&1 && "$candidate" -c "import json, sys" >/dev/null 2>&1; then
      PY_CMD="$candidate"
      break
    fi
  done

  if [ -n "$PY_CMD" ]; then
    "$PY_CMD" - "$app_name" "$target_ver" < "$TMP_JSON" <<'PYEOF'
import json, sys

app_id, target_ver = sys.argv[1], sys.argv[2].lstrip("v")
apps = json.load(sys.stdin)

for app in apps:
    if app.get("id") == app_id:
        releases = app.get("releases") or []
        if not releases:
            break
        if target_ver == "latest":
            print(releases[0].get("download", ""))
            sys.exit(0)
        for rel in releases:
            if str(rel.get("version", "")).lstrip("v") == target_ver:
                print(rel.get("download", ""))
                sys.exit(0)
        break
sys.exit(1)
PYEOF
  elif command -v jq >/dev/null 2>&1; then
    if [ "$target_ver" = "latest" ]; then
      jq -r --arg id "$app_name" '.[] | select(.id == $id) | .releases[0].download // empty' "$TMP_JSON"
    else
      clean_ver="${target_ver#v}"
      jq -r --arg id "$app_name" --arg ver "$clean_ver" '.[] | select(.id == $id) | .releases[] | select((.version | ltrimstr("v")) == $ver) | .download // empty' "$TMP_JSON" | head -n 1
    fi
  else
    MSYS_NO_PATHCONV=1 docker run --rm -i --entrypoint php "$BASE_IMAGE" -r '
      $apps = json_decode(stream_get_contents(STDIN), true);
      $id = $argv[1];
      $ver = ltrim($argv[2], "v");
      foreach ($apps as $app) {
        if (($app["id"] ?? "") === $id) {
          $releases = $app["releases"] ?? [];
          if (empty($releases)) exit(1);
          if ($ver === "latest") {
            echo $releases[0]["download"] ?? "";
            exit(0);
          }
          foreach ($releases as $rel) {
            if (ltrim((string)($rel["version"] ?? ""), "v") === $ver) {
              echo $rel["download"] ?? "";
              exit(0);
            }
          }
        }
      }
      exit(1);
    ' "$app_name" "$target_ver" < "$TMP_JSON"
  fi
}

fetch_app() {
  app_name="$1"
  target_ver="$2"
  dest="$APPS_DIR/${app_name}.tar.gz"

  download_url=$(extract_download_url "$app_name" "$target_ver" || true)
  if [ -z "$download_url" ]; then
    echo "エラー: Nextcloud $NEXTCLOUD_VERSION に対応する $app_name ($target_ver) のダウンロード URL が見つかりませんでした。" >&2
    exit 1
  fi

  echo "[$app_name] ($target_ver) ダウンロード中: $download_url"
  curl -fsSL "$download_url" -o "$dest"
  echo "[$app_name] 保存完了: $dest"
}

parse_apps_yaml() {
  awk '
    function trim(s) {
      sub(/^[[:space:]]+/, "", s)
      sub(/[[:space:]]+$/, "", s)
      gsub(/^["'\'']|["'\'']$/, "", s)
      return s
    }
    {
      sub(/#.*/, "", $0)
      if ($0 ~ /^[[:space:]]*$/) next
      if ($0 ~ /^apps:[[:space:]]*$/) { in_apps = 1; next }
      if ($0 ~ /^[a-zA-Z0-9_]+:[[:space:]]*$/) {
        if (in_apps && id != "") { print id, (ver != "" ? ver : "latest"); id = ""; ver = "" }
        in_apps = 0; next
      }
      if (!in_apps) next
      if ($0 ~ /^[[:space:]]*-[[:space:]]*id:[[:space:]]*/) {
        if (id != "") print id, (ver != "" ? ver : "latest")
        line = $0
        sub(/^[[:space:]]*-[[:space:]]*id:[[:space:]]*/, "", line)
        id = trim(line)
        ver = "latest"
      } else if ($0 ~ /^[[:space:]]*version:[[:space:]]*/) {
        line = $0
        sub(/^[[:space:]]*version:[[:space:]]*/, "", line)
        ver = trim(line)
      }
    }
    END {
      if (in_apps && id != "") print id, (ver != "" ? ver : "latest")
    }
  ' "$APPS_MANIFEST"
}

parse_apps_yaml | while read -r app_id app_ver; do
  [ -n "$app_id" ] || continue
  fetch_app "$app_id" "$app_ver"
done

echo ""
echo "すべてのアプリ資材の取得が完了しました。"
ls -lh "$APPS_DIR"/*.tar.gz
