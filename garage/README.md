# Garage (S3互換オブジェクトストレージ)

Nextcloud のプライマリストレージとして利用する Garage の構成です。
ローカル検証時はこのサーバー上で起動し、本番環境では NAS 上で同等の構成を起動して接続する想定です。

## ローカル検証での起動と初期化

### 1. 起動

```bash
docker compose -f garage/compose.yml up -d
```

### 2. レイアウト適用とバケット・キー作成

```bash
sh garage/init-garage.sh
```

スクリプトは以下を自動で実行します。

1. ノード ID の取得とレイアウト適用（`zone=dc1`, `capacity=100G`）
2. `nextcloud` バケットの作成
3. `nextcloud-key` アクセスキーの作成とバケット権限の付与

出力された `Key ID` と `Secret key` を `nextcloud/.env` の `S3_ACCESS_KEY` / `S3_SECRET_KEY` に設定してください。

## 本番環境（NAS）での運用

本番環境で Garage を NAS 上に配置する場合は、NAS 側で以下を調整して起動します。

1. `garage/garage.toml` の `rpc_secret`・`admin_token`・`metrics_token` をランダムな値に変更する。
2. `garage/compose.yml` の変更点：
   - `networks` の `proxy` を削除（または NAS 側のリバースプロキシ構成に合わせる）
   - `ports` のコメントを外して `"3900:3900"` を公開する（NAS 側の別 Traefik で HTTPS 終端する場合は不要）
   - `volumes` の `garage-meta` / `garage-data` を NAS の永続ストレージパス（例: `/volume1/garage/meta`, `/volume1/garage/data`）にバインドマウントする
3. NAS 上で `sh garage/init-garage.sh` を実行し、バケットとキーを作成する。
4. Nextcloud サーバー側の `nextcloud/.env` で接続先を NAS に向ける：
   - LAN 内 HTTP で直接接続する場合: `S3_HOSTNAME=<NASのIPまたはホスト名>`, `S3_PORT=3900`, `S3_USE_SSL=false`
   - NAS 側の Traefik（`step-ca` 証明書）経由で HTTPS 接続する場合: `S3_HOSTNAME=s3.local`, `S3_PORT=443`, `S3_USE_SSL=true`
