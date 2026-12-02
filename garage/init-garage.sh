#!/bin/sh
set -eu

BUCKET_NAME="${1:-nextcloud}"
KEY_NAME="${2:-nextcloud-key}"
ZONE="${GARAGE_ZONE:-dc1}"
CAPACITY="${GARAGE_CAPACITY:-100G}"

echo "Garage ノード状態を確認しています..."
NODE_ID=$(docker exec garage /garage status | awk '/^[0-9a-f]{16}/ {print $1; exit}')

if [ -z "$NODE_ID" ]; then
  echo "エラー: Garage ノード ID を取得できませんでした。コンテナが起動しているか確認してください。" >&2
  exit 1
fi

echo "ノード ID: $NODE_ID"

if docker exec garage /garage layout show | grep -q "No nodes currently have a role"; then
  echo "レイアウトを割り当てます (zone=$ZONE, capacity=$CAPACITY)..."
  docker exec garage /garage layout assign -z "$ZONE" -c "$CAPACITY" "$NODE_ID"
  docker exec garage /garage layout apply --version 1
else
  echo "レイアウトは既に適用済みです。"
fi

if docker exec garage /garage bucket info "$BUCKET_NAME" >/dev/null 2>&1; then
  echo "バケット '$BUCKET_NAME' は既に存在します。"
else
  echo "バケット '$BUCKET_NAME' を作成します..."
  docker exec garage /garage bucket create "$BUCKET_NAME"
fi

if docker exec garage /garage key info "$KEY_NAME" >/dev/null 2>&1; then
  echo "アクセスキー '$KEY_NAME' は既に存在します。現在のキー情報を表示します:"
  docker exec garage /garage key info --show-secret "$KEY_NAME"
else
  echo "アクセスキー '$KEY_NAME' を作成します..."
  docker exec garage /garage key create "$KEY_NAME"
fi

echo "バケット '$BUCKET_NAME' への権限を付与します..."
docker exec garage /garage bucket allow --read --write --owner "$BUCKET_NAME" --key "$KEY_NAME"

echo ""
echo "完了しました。上記の Key ID と Secret key を nextcloud/.env の S3_ACCESS_KEY / S3_SECRET_KEY に設定してください。"
