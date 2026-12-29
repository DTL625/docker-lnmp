#!/usr/bin/env bash
# 部署指定版本。
#   測試機：./deploy.sh origin/develop（或 commit）
#   生產機：./deploy.sh v0.1.0（只接受版本 tag，更新前自動備份）
#   第一次部署加上 --seed，建立角色、平台與測試帳號（生產機不會建立測試帳號）
set -Eeuo pipefail
cd "$(dirname "$(readlink -f "$0")")"
[[ -f .env ]] || { echo "找不到 .env，請先執行 init.sh"; exit 1; }
set -a; . ./.env; set +a

ref=${1:-} seed=${2:-}
[[ -n $ref && ( -z $seed || $seed == --seed ) ]] || { echo "用法：./deploy.sh <版本> [--seed]"; exit 1; }
exec 9> .deploy.lock
flock -n 9 || { echo "另一個部署正在執行"; exit 1; }

dc() { docker compose "$@" < /dev/null; }
php() { dc run --rm --no-deps -T php "$@"; }
app() { git -C "$APP_DIR" "$@"; }

app fetch --quiet --prune --tags origin
if [[ $DEPLOY_ENV == production ]]; then
  [[ $ref =~ ^v[0-9] ]] && app show-ref --verify --quiet "refs/tags/$ref" \
    || { echo "生產機只能部署已存在的版本 tag，例如 v0.1.0"; exit 1; }
  ref="refs/tags/$ref"
fi
commit=$(app rev-parse --verify --quiet "$ref^{commit}") || { echo "找不到版本：$ref"; exit 1; }

# 建置會改寫 public/ 下由套件產生的檔案，先還原；其他改動一律停止，不覆蓋。
app restore --staged --worktree public
if [[ -n $(app status --porcelain --untracked-files=no) ]]; then
  echo "程式目錄有未提交的修改，停止部署："; app status --short --untracked-files=no; exit 1
fi

installed=false; [[ -f $APP_DIR/vendor/autoload.php ]] && installed=true
previous=$(app rev-parse HEAD)
trap 'echo "部署失敗。網站可能仍在維護模式；修正後重跑，或部署前一版：$previous"' ERR

echo "==> 部署 ${commit:0:7}（$DEPLOY_ENV）"
dc build php
dc up -d --wait mysql redis php

if $installed; then
  [[ $DEPLOY_ENV != production ]] || ./backup.sh predeploy
  dc stop scheduler
  dc exec -T php php artisan down || echo "無法進入維護模式（可能上次部署未完成），繼續部署"
fi

app checkout --quiet --detach "$commit"
# 測試機的測試帳號 seeder 需要開發用套件 Faker
no_dev=; [[ $DEPLOY_ENV != production ]] || no_dev=--no-dev
php composer install --no-interaction --prefer-dist --optimize-autoloader $no_dev
php php artisan vendor:publish --tag=livewire:assets --force
dc run --rm -T node sh -c 'npm ci --no-audit --no-fund && npm run build'
php php artisan migrate --force ${seed:+--seed}
php sh setup.sh

# 關閉了 opcache 檢查，必須重新啟動才會載入新程式
dc up -d --wait --force-recreate php scheduler nginx
$installed && dc exec -T php php artisan up

for _ in $(seq 15); do
  curl -fsS -o /dev/null "http://127.0.0.1:${HTTP_PORT:-8080}/up" 2>/dev/null && ok=1 && break
  sleep 2
done
[[ ${ok:-} == 1 ]] || { echo "健康檢查 /up 未通過"; false; }
echo "$(date '+%F %T') $commit $1" >> deploy.log
echo "==> 完成"
