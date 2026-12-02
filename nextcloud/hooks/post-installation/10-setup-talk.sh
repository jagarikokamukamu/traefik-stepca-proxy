#!/bin/sh
set -eu

APPS_MANIFEST="/etc/nextcloud/apps.yml"

enable_from_manifest() {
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
      if ($0 ~ /^apps:[[:space:]]*$/) {
        if (section == "apps" && id != "" && enabled != "false") print id
        section = "apps"; id = ""; enabled = "true"; next
      }
      if ($0 ~ /^builtin_enable:[[:space:]]*$/) {
        if (section == "apps" && id != "" && enabled != "false") print id
        section = "builtin"; id = ""; enabled = "true"; next
      }
      if ($0 ~ /^[a-zA-Z0-9_]+:[[:space:]]*$/) {
        if (section == "apps" && id != "" && enabled != "false") print id
        section = ""; id = ""; next
      }
      if (section == "apps") {
        if ($0 ~ /^[[:space:]]*-[[:space:]]*id:[[:space:]]*/) {
          if (id != "" && enabled != "false") print id
          line = $0
          sub(/^[[:space:]]*-[[:space:]]*id:[[:space:]]*/, "", line)
          id = trim(line)
          enabled = "true"
        } else if ($0 ~ /^[[:space:]]*enabled:[[:space:]]*/) {
          line = $0
          sub(/^[[:space:]]*enabled:[[:space:]]*/, "", line)
          enabled = tolower(trim(line))
        }
      } else if (section == "builtin") {
        if ($0 ~ /^[[:space:]]*-[[:space:]]*/) {
          line = $0
          sub(/^[[:space:]]*-[[:space:]]*/, "", line)
          b = trim(line)
          if (b != "") print b
        }
      }
    }
    END {
      if (section == "apps" && id != "" && enabled != "false") print id
    }
  ' "$APPS_MANIFEST"
}

if [ -f "$APPS_MANIFEST" ]; then
  echo "Enabling apps from $APPS_MANIFEST..."
  for app in $(enable_from_manifest); do
    echo "Enabling $app..."
    php /var/www/html/occ app:enable "$app"
  done
else
  echo "Enabling pre-installed Nextcloud Calendar and Talk (spreed)..."
  php /var/www/html/occ app:enable calendar
  php /var/www/html/occ app:enable spreed
fi

echo "Configuring background jobs and region defaults..."
php /var/www/html/occ background:cron
php /var/www/html/occ config:system:set default_phone_region --value="JP"
