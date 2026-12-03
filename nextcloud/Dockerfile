FROM nextcloud:stable-apache

# オフライン環境でもビルドできるようネットワーク通信を行わず、
# 事前に nextcloud/apps/ へ取得したアーカイブのみを展開して組み込む
COPY apps/ /tmp/apps/

RUN mkdir -p /usr/src/nextcloud/custom_apps \
    && for archive in /tmp/apps/*.tar.gz; do \
         if [ -f "$archive" ]; then \
           tar -xzf "$archive" -C /usr/src/nextcloud/custom_apps; \
         fi; \
       done \
    && chown -R www-data:www-data /usr/src/nextcloud/custom_apps \
    && rm -rf /tmp/apps

# nextcloud/certs/*.crt が配置されている場合はビルド時に CA 信頼ストアへ登録する
COPY certs/ /tmp/certs/

RUN ca_updated=false \
    && for cert in /tmp/certs/*.crt; do \
         if [ -f "$cert" ]; then \
           install -m 0644 "$cert" /usr/local/share/ca-certificates/; \
           ca_updated=true; \
         fi; \
       done \
    && if [ "$ca_updated" = "true" ]; then update-ca-certificates; fi \
    && rm -rf /tmp/certs
