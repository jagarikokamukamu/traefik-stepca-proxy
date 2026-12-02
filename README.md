# Traefik + step-ca 内部リバースプロキシ構成

Traefik v3 と Smallstep `step-ca`（ACME）による、内部向け HTTPS リバースプロキシおよびプライベート CA 配布の構成です。

## 構成

### 基盤（`infra/`）

| サービス    | 役割                                                               | 所属ネットワーク                  |
| ----------- | ------------------------------------------------------------------ | --------------------------------- |
| `step-ca`   | 内部ルート CA・ACME サーバー                                       | `ca-internal`          |
| `traefik`   | リバースプロキシ（`:80` / `:443`）・ACME による証明書自動発行/更新 | `proxy`, `ca-internal`            |
| `ca-server` | `ca.crt` と `install-ca.sh` の HTTP 配信                           | `proxy`                           |

### サービスの追加例

このリポジトリには、基盤へサービスを追加する構成として以下を含めています。不要であれば起動せずにそのままにしておくか削除できます。

| ディレクトリ | ホスト名                  | 内容                                                                 |
| ------------ | ------------------------- | -------------------------------------------------------------------- |
| `registry/`  | `https://registry.local`  | コンテナレジストリ（`registry:2`）の追加例                           |
| `miniserve/` | `https://miniserve.local` | 静的ファイルサーバー（`svenstaro/miniserve`）の追加例                |
| `garage/`    | `https://s3.local`        | S3 互換オブジェクトストレージ（`dxflrs/garage`、本番は NAS 想定）    |
| `nextcloud/` | `https://nextcloud.local` | Nextcloud + Talk（チャット・通話）構成（プライマリストレージに Garage） |

## 起動・停止

最初に基盤（`infra/compose.yml`）を起動して共有ネットワーク `proxy` と `step-ca` を立ち上げます。

```bash
# 基盤の起動
docker compose -f infra/compose.yml up -d

# サービスの起動（追加例を使う場合）
docker compose -f registry/compose.yml up -d
docker compose -f miniserve/compose.yml up -d

# Garage + Nextcloud を使う場合（詳細は各ディレクトリの README.md を参照）
docker compose -f garage/compose.yml up -d
sh garage/init-garage.sh
# nextcloud/.env を作成・編集してから起動
docker compose -f nextcloud/compose.yml up -d
```

停止する場合は、先に各サービスを止めてから基盤を停止します。

```bash
docker compose -f nextcloud/compose.yml down
docker compose -f garage/compose.yml down
docker compose -f miniserve/compose.yml down
docker compose -f registry/compose.yml down
docker compose -f infra/compose.yml down
```

## ルート CA 証明書（`ca.crt`）のダウンロード

`ca-server` は HTTP（ポート 80）で以下のパスを配信しています。

- 一覧ページ: `http://ca.local/`
- ルート証明書: `http://ca.local/ca.crt`
- インストールスクリプト: `http://ca.local/install-ca.sh`

`ca.local` がまだ名前解決できない端末からは、サーバーの IP アドレスで直接取得できます。

```bash
# ca.local が解決できる場合
curl -fsSLO http://ca.local/ca.crt

# IP アドレスで取得する場合
curl -fsSLO http://<サーバーIP>/ca.crt
```

### Windows への登録例

ダウンロードした `ca.crt` を開いて「信頼されたルート証明機関」へインポートするか、管理者権限の PowerShell で以下を実行します。

```powershell
certutil -addstore -f Root ca.crt
```

## `install-ca.sh` による Linux への CA 登録

`install-ca.sh` は `ca.crt` をダウンロードし、OS に応じて以下の信頼ストアへ登録します。

- RHEL / Fedora / CentOS / Podman machine 系: `/etc/pki/ca-trust/source/anchors/` + `update-ca-trust extract`
- Debian / Ubuntu / Alpine 系: `/usr/local/share/ca-certificates/` + `update-ca-certificates`

### 実行例

```sh
# ca.local が名前解決できる場合
curl -fsSL http://ca.local/install-ca.sh | sh

# IP アドレスや別ホスト名で取得する場合
curl -fsSL http://<サーバーIP>/install-ca.sh | CA_URL=http://<サーバーIP>/ca.crt sh
```

### 指定できる環境変数

| 変数名    | デフォルト値             | 説明                           |
| --------- | ------------------------ | ------------------------------ |
| `CA_URL`  | `http://ca.local/ca.crt` | `ca.crt` の取得先 URL          |
| `CA_NAME` | `local-dev-ca.crt`       | 信頼ストアに配置するファイル名 |

> コンテナレジストリ（`registry.local` 等）への `docker push` / `podman push` に利用する場合、CA 登録後に Docker デーモンまたは Podman machine の再起動が必要になることがあります。

## 新しいサービスの追加手順

例として `app.local`（コンテナ内ポート `8080`）を追加する手順です。具体的な記述例は `registry/`・`miniserve/` および `infra/traefik/dynamic/registry.yml`・`infra/traefik/dynamic/miniserve.yml` を参照してください。

### 1. サービス用の `compose.yml` を作成する

`<service>/compose.yml` を作成し、外部ネットワーク `proxy` に接続します。

```yaml
services:
  app:
    image: <image>
    container_name: app
    restart: unless-stopped
    networks:
      - proxy

networks:
  proxy:
    external: true
```

### 2. Traefik のルーティング定義を追加する

`infra/traefik/dynamic/app.yml` を作成します。

```yaml
http:
  routers:
    app:
      rule: "Host(`app.local`)"
      entryPoints:
        - websecure
      service: app-service
      tls:
        certResolver: stepca

  services:
    app-service:
      loadBalancer:
        servers:
          - url: "http://app:8080"
```

### 3. コンテナを起動する

```bash
docker compose -f app/compose.yml up -d
```

LAN の DNS で `app.local` がサーバーの IP（ポート 443）へ解決できる状態であれば、`https://app.local` でアクセスでき、証明書は `step-ca` から自動で発行・更新されます。

> LAN の DNS がない環境や、検証用にホスト側ポートを 443 以外に変更している場合は、`infra/compose.yml` の `traefik.networks.ca-internal.aliases` にホスト名を追加してください。

## 他のサーバーの Traefik から同じ `step-ca` を利用する

Traefik の `:443` で ``HostSNI(`ca.local`)`` を `step-ca:9000` へ TCP Passthrough しているため、LAN 内の別サーバーで動く Traefik からも同じ Root CA を利用して証明書を自動発行できます。

### 前提条件

- LAN の DNS で以下が相互に名前解決でき、ポート `443` へ到達できること
  - `ca.local` → CA サーバー（本構成を動かすサーバー）の IP
  - 別サーバーのサービスドメイン（例: `app-b.local`）→ 別サーバーの IP
- すでに旧設定（`ca.local` なし）で初期化済みの `step-ca-data` ボリュームを使っている場合は、`step-ca` の `config/ca.json` の `dnsNames` に `ca.local` を追加して再起動するか、ボリュームを再作成して初期化する

### 1. 別サーバーで Root CA 証明書を取得する

初回のみ、HTTP 経由で `ca.crt` を取得して別サーバーのローカルへ保存します。

```bash
curl -fsSL http://ca.local/ca.crt -o ./certs/root_ca.crt
```

### 2. 別サーバーの Traefik に `LEGO_CA_CERTIFICATES` と `caServer` を設定する

`compose.yml`:

```yaml
services:
  traefik:
    image: traefik:v3
    restart: unless-stopped
    environment:
      LEGO_CA_CERTIFICATES: /etc/traefik/step-ca/root_ca.crt
    ports:
      - "443:443"
    volumes:
      - ./traefik/traefik.yml:/etc/traefik/traefik.yml:ro
      - ./traefik/dynamic:/etc/traefik/dynamic:ro
      - ./certs/root_ca.crt:/etc/traefik/step-ca/root_ca.crt:ro
      - traefik-acme:/etc/traefik/acme
```

`traefik.yml`:

```yaml
entryPoints:
  websecure:
    address: ":443"

certificatesResolvers:
  stepca:
    acme:
      caServer: "https://ca.local/acme/acme/directory"
      storage: "/etc/traefik/acme/acme.json"
      tlsChallenge: {}
```

あとは別サーバー側の各ルーターに `tls: { certResolver: stepca }` を指定すれば、CA サーバーの `step-ca` と同じ Root CA で署名された証明書が自動発行・自動更新されます。
