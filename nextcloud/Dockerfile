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
