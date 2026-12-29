#!/usr/bin/env bash
# 產生本機的 musi/.env 與應用程式 .env（含隨機密碼），密碼不會顯示在畫面上。
# 用法：./init.sh staging|production https://主機名稱.tailnet名稱.ts.net [應用程式目錄]
set -euo pipefail
cd "$(dirname "$(readlink -f "$0")")"

env_name=${1:-} url=${2:-} app_dir=${3:-/srv/musi/app}
[[ $env_name == staging || $env_name == production ]] || { echo "第一個參數須為 staging 或 production"; exit 1; }
[[ $url =~ ^https://[A-Za-z0-9.-]+$ ]] || { echo "第二個參數須為 https 網址，結尾不加斜線"; exit 1; }
[[ $(id -u) != 0 ]] || { echo "請勿以 root 執行"; exit 1; }
[[ -d $app_dir/.git ]] || { echo "找不到 $app_dir，請先 clone musi"; exit 1; }
for f in .env "$app_dir/.env"; do
  [[ ! -e $f ]] || { echo "$f 已存在，為避免覆蓋密碼而停止"; exit 1; }
done

umask 077
db_password=$(openssl rand -hex 24)

cat > .env <<EOF
DEPLOY_ENV=$env_name
APP_DIR=$app_dir
APP_UID=$(id -u)
APP_GID=$(id -g)
HTTP_PORT=8080
BACKUP_DIR=/srv/musi/backups
DB_PASSWORD=$db_password
DB_ROOT_PASSWORD=$(openssl rand -hex 24)
EOF

cat > "$app_dir/.env" <<EOF
APP_NAME=MUSI
APP_ENV=$env_name
APP_KEY=base64:$(openssl rand -base64 32)
APP_DEBUG=false
APP_URL=$url
APP_LOCALE=zh_TW
APP_FALLBACK_LOCALE=zh_TW

LOG_CHANNEL=stack
LOG_STACK=daily
LOG_LEVEL=$([[ $env_name == production ]] && echo warning || echo debug)

DB_CONNECTION=mysql
DB_HOST=mysql
DB_PORT=3306
DB_DATABASE=musi
DB_USERNAME=musi
DB_PASSWORD=$db_password

REDIS_CLIENT=phpredis
REDIS_HOST=redis
REDIS_PORT=6379
CACHE_STORE=redis
SESSION_DRIVER=redis
SESSION_SECURE_COOKIE=true
QUEUE_CONNECTION=sync
FILESYSTEM_DISK=local
MAIL_MAILER=log
EOF
echo "已建立 .env 與 $app_dir/.env"
