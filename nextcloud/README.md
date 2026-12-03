# Nextcloud + Talk / Calendar (Garage S3 連携)

Nextcloud と Nextcloud Talk（チャット・通話）・Calendar（予定管理）の構成です。
ファイルストレージのプライマリ領域（`OBJECTSTORE_S3_*`）として Garage（S3 互換ストレージ）を使用します。
事前にアプリ資材（`calendar`, `spreed`）を組み込むカスタムイメージ構成になっているため、オンライン検証・閉域 LAN（オフライン）本番環境のどちらでも同じ構成で動作します。

## 構成

| サービス          | イメージ                                               | 役割                                                |
| ----------------- | ------------------------------------------------------ | --------------------------------------------------- |
| `nextcloud`       | `nextcloud-custom:stable-apache`（`./Dockerfile`）     | Nextcloud 本体・Talk・Calendar（自動有効化）        |
| `nextcloud-db`    | `postgres:16-alpine`                                   | データベース                                        |
| `nextcloud-redis` | `redis:7-alpine`                                       | キャッシュ・ファイルロック・Talk 用セッション       |
| `nextcloud-cron`  | `nextcloud-custom:stable-apache`（`./Dockerfile`）     | バックグラウンドジョブ（`/cron.sh`）                |

## 起動手順（オンライン環境での検証）

事前に基盤（`infra/compose.yml`）と Garage（`garage/compose.yml`）を起動し、`sh garage/init-garage.sh` でバケットとアクセスキーを作成しておきます。

### 1. アプリ資材の取得

`nextcloud/apps.yml` に定義されたアプリ（`spreed`, `calendar`, `contacts`, `tasks`, `deck`, `forms`, `collectives`, `notes`, `groupfolders`, `drawio`）の互換リリースアーカイブを `nextcloud/apps/` へ取得します。導入するアプリやバージョンの変更は `nextcloud/apps.yml` を編集してください。

```bash
sh nextcloud/fetch-apps.sh
```

### 2. 環境変数ファイルの作成

```bash
cp nextcloud/.env.example nextcloud/.env
```

`nextcloud/.env` を開き、以下を設定します。

- `POSTGRES_PASSWORD`: 任意のパスワード
- `NEXTCLOUD_ADMIN_PASSWORD`: 管理者ユーザーのパスワード
- `S3_ACCESS_KEY` / `S3_SECRET_KEY`: `garage/init-garage.sh` で発行された値

### 3. ビルドと起動

```bash
docker compose -f nextcloud/compose.yml up -d --build
```

初回起動時はデータベース初期化と `calendar`・`spreed` の有効化が自動で行われるため、完了まで 1〜2 分かかります。ログは以下で確認できます。

```bash
docker logs -f nextcloud
```

起動完了後、`https://nextcloud.local` にアクセスしてログインします。上部メニューの「Calendar」および「Talk」アイコンから、Nextcloud Web UI 内で完結して予定管理やチャット・通話が利用できます。

## オフライン本番環境（閉域 LAN）への持ち込み手順

### 1. オンライン環境で資材を準備する

オンライン端末でこのリポジトリ一式を用意し、アプリ資材と公式 Docker イメージを取得します。

```bash
# アプリアーカイブ（nextcloud/apps.yml 定義分）の取得
sh nextcloud/fetch-apps.sh

# 使用する公式 Docker イメージを crane で直接 tar に取得
# （取得元と本番環境のアーキテクチャが異なる場合は --platform linux/amd64 等を指定）
crane pull \
  smallstep/step-ca:latest \
  traefik:v3 \
  nginx:alpine \
  dxflrs/garage:v1.0.1 \
  postgres:16-alpine \
  redis:7-alpine \
  nextcloud:stable-apache \
  images.tar
```

> [!NOTE]
> 単に個別の `.tar` にしたい場合は、1 イメージごとに `crane pull` を実行します。
>
> ```bash
> mkdir -p images
> for img in smallstep/step-ca:latest traefik:v3 nginx:alpine dxflrs/garage:v1.0.1 postgres:16-alpine redis:7-alpine nextcloud:stable-apache; do
>   crane pull "$img" "images/$(echo "$img" | tr '/:' '_').tar"
> done
> ```

`images.tar` とこのリポジトリ一式（`nextcloud/apps/*.tar.gz` を含む）をオフライン環境へ持ち込みます。

### 2. オフライン環境でイメージを読み込み・起動する

```bash
# イメージの読み込み
docker load -i images.tar

# 基盤起動（NAS 側で Garage を別途動かす場合は NAS で garage/ を起動・初期化）
docker compose -f infra/compose.yml up -d
```

`nextcloud/.env` を作成し、オフライン設定と NAS 上の Garage 接続先を設定します。

```dotenv
# オフラインモードを有効化（has_internet_connection=false / App Store 無効 / Talk 外部 STUN 無効）
OFFLINE_MODE=true
```

その後、ネットワーク通信なしでビルド・起動します。

```bash
docker compose -f nextcloud/compose.yml up -d --build
```

> `OFFLINE_MODE` は起動時フック（`before-starting/20-configure-offline.sh`）で反映されるため、後から値を変更して `docker compose -f nextcloud/compose.yml up -d` で再起動することでも切り替えできます。

## 本番環境（NAS 上の Garage への接続）

本番環境で Garage を NAS 上に配置する場合、Nextcloud 側の `nextcloud/.env` で接続先を変更します。

### パターン A: LAN 内 HTTP で直接接続する場合

```dotenv
S3_HOSTNAME=<NASのIPアドレスまたはホスト名>
S3_PORT=3900
S3_USE_SSL=false
```

### パターン B: NAS 側の Traefik（`step-ca` 証明書）経由で HTTPS 接続する場合

```dotenv
S3_HOSTNAME=s3.local
S3_PORT=443
S3_USE_SSL=true
```

内部ルート CA 証明書（`step-ca`）で署名された HTTPS エンドポイントに接続する場合は、ビルド前に `nextcloud/certs/` へ証明書（`*.crt`）を配置してビルドします（`Dockerfile` がビルド時に `/usr/local/share/ca-certificates/` へ登録します）。

```bash
curl -fsSL http://ca.local/ca.crt -o nextcloud/certs/ca.crt
docker compose -f nextcloud/compose.yml up -d --build
```

> 既にローカルの Garage で初期化済みの環境を後から NAS へ切り替える場合は、事前に既存の S3 バケット内容を NAS 側のバケットへ同期し、`/var/www/html/config/config.php` 内の `objectstore` 設定も更新してください。

## オフライン環境向けの追加設定・連携手順

### 1. 別立て Draw.io サーバーとの連携

閉域環境ではデフォルトの `embed.diagrams.net` に接続できないため、自前で立てている Draw.io インスタンスへ接続先を切り替えます。

1. Draw.io サーバーを Traefik + `step-ca` 配下等で **HTTPS** 公開しておく（ブラウザの iframe / 混在コンテンツ制約のため HTTPS が必要）。
2. Nextcloud の **管理設定 → Draw.io（Diagramming）** を開き、Draw.io URL に自前サーバーの URL（例: `https://drawio.local`）を設定する。

### 2. 外部通信前提の標準アプリの無効化（任意）

`OFFLINE_MODE=true` に加えて、外部サーバーへ定期アクセスする標準アプリを無効化しておくと管理画面の警告や不要なタイムアウトログを抑えられます。

```bash
docker exec -u www-data nextcloud php /var/www/html/occ app:disable \
  weather_status nextcloud_announcements survey_client updatenotification lookup_server_connector
```

### 3. Nextcloud Talk の閉域 LAN 通話について

`OFFLINE_MODE=true` を設定すると、外部のパブリック STUN サーバー（`stun.nextcloud.com:443`）への接続は無効化されます。
同一 LAN セグメント内でのチャット・1対1 通話はそのまま動作しますが、異なるサブネット/VLAN 越えや厳格なファイアウォール環境で音声・ビデオ通話が確立できない場合は、LAN 内に TURN サーバー（coturn 等）を立てて **管理設定 → Talk** に登録してください。

### 4. LDAP + Groupfolders 連携（任意）

`nextcloud/apps.yml` の `builtin_enable` で `user_ldap` を有効化（または `occ app:enable user_ldap`）し、**管理設定 → LDAP / AD 統合** を設定すると、LDAP グループが Nextcloud のグループとして認識され、`groupfolders` のアクセス権限にそのまま割り当てられます。
