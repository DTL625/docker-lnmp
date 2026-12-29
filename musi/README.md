# MUSI 專用環境

測試機與生產機共用的 Docker 設定：Nginx、PHP 8.4、MySQL 8.4、Redis 與排程。
與本 repo 根目錄的 `docker-compose.yml` 各自獨立，不共用容器或資料。

> 這個 repo 是公開的。密碼、主機名稱與網址只能放在 `.env`，不可 commit。

## 目錄配置

| 路徑 | 內容 |
| --- | --- |
| `/srv/musi/docker-lnmp` | 本 repo |
| `/srv/musi/app` | musi 程式碼，由 `deploy.sh` 切換版本，不要手動修改 |
| `/srv/musi/backups` | 備份 |

## 指令

都在本目錄以一般使用者執行，該使用者需能使用 Docker。

| 指令 | 用途 |
| --- | --- |
| `./init.sh staging https://主機.tailnet.ts.net` | 第一次使用，產生兩份 `.env`；已存在時不覆蓋 |
| `./deploy.sh origin/develop --seed` | 測試機第一次部署 |
| `./deploy.sh origin/develop` | 測試機更新 |
| `./deploy.sh v0.1.0` | 生產機更新，只接受版本 tag，會先備份 |
| `./backup.sh` | 手動備份，自動保留最近 30 份 |
| `docker compose ps` | 查看狀態 |
| `docker compose logs --tail 100 php` | 查看記錄 |

網站只綁定 `127.0.0.1:8080`，由 Tailscale Serve 提供 HTTPS。MySQL 與 Redis 不對主機開放。

## 還原備份

會覆蓋現有資料。執行前先跑一次 `./backup.sh before-restore`。

```bash
B=/srv/musi/backups/要還原的目錄
docker compose stop scheduler nginx
docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot -e "DROP DATABASE musi; CREATE DATABASE musi"'
gunzip -c "$B/db.sql.gz" | docker compose exec -T mysql sh -c 'MYSQL_PWD="$MYSQL_ROOT_PASSWORD" mysql -uroot musi'
tar -C /srv/musi/app -xzf "$B/files.tar.gz" storage/app
docker compose up -d --wait nginx scheduler
```

若備份來自較舊的版本，還原後再部署當時的 tag。換到新主機時，還要從 `files.tar.gz` 取回 `.env` 的 `APP_KEY`。
