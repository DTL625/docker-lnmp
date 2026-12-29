#!/usr/bin/env bash
# 備份資料庫、storage/app 與應用程式 .env。用法：./backup.sh [標籤]
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"
set -a; . ./.env; set +a
umask 077

dest="$BACKUP_DIR/$(date +%Y%m%d-%H%M%S)-${1:-manual}"
mkdir -p "$dest.partial"
docker compose exec -T mysql sh -c \
  'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" exec mysqldump -uroot --single-transaction --routines --no-tablespaces musi' \
  | gzip > "$dest.partial/db.sql.gz"
# mysqldump 正常結束時最後一行會是 Dump completed
gzip -dc "$dest.partial/db.sql.gz" | tail -n 1 | grep -q 'Dump completed' || { echo "資料庫備份不完整"; exit 1; }
tar -C "$APP_DIR" -czf "$dest.partial/files.tar.gz" storage/app .env
git -C "$APP_DIR" rev-parse HEAD > "$dest.partial/commit"
mv "$dest.partial" "$dest"

# 保留最近 30 份
find "$BACKUP_DIR" -mindepth 1 -maxdepth 1 -type d -name '20*' ! -name '*.partial' | sort | head -n -30 | xargs -r rm -rf --
echo "備份完成：$dest"
