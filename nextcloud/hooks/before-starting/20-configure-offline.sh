#!/bin/sh
set -eu

if [ ! -f /var/www/html/config/config.php ]; then
  exit 0
fi

if [ "${OFFLINE_MODE:-false}" = "true" ]; then
  echo "Applying offline mode configuration..."
  php /var/www/html/occ config:system:set has_internet_connection --value=false --type=boolean
  php /var/www/html/occ config:system:set appstoreenabled --value=false --type=boolean
  php /var/www/html/occ config:app:set spreed stun_servers --value="[]"
else
  php /var/www/html/occ config:system:set has_internet_connection --value=true --type=boolean
  php /var/www/html/occ config:system:set appstoreenabled --value=true --type=boolean
fi
