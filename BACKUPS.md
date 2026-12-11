# Backups

Two helper services in `docker-compose.yml` back up the site every 24 hours (first run
5 and 15 minutes after a deploy):

| Service | What | Where |
| --- | --- | --- |
| `db-backup` | `mysqldump` of the `wordpress` database, gzipped | `/backups/db-*.sql.gz` |
| `files-backup` | `wp-content/` and `wp-config.php` (not core), tar.gz | `/backups/files-*.tar.gz` |

Both keep the 7 newest files in the `backups` Docker volume. **That volume is on the same
server as the site**, so it only protects against mistakes, not against losing the VM. For
real protection set the variables below so `files-backup` also uploads to an off-server
bucket (30 days of history, older files deleted there).

## Coolify environment variables (off-server copy)

| Variable | Example |
| --- | --- |
| `BACKUP_BUCKET` | `wp-backups` |
| `OCI_S3_ENDPOINT` | `https://<namespace>.compat.objectstorage.<region>.oraclecloud.com` |
| `OCI_S3_REGION` | `eu-frankfurt-1` |
| `OCI_S3_ACCESS_KEY` / `OCI_S3_SECRET_KEY` | from OCI Console > Profile > Customer secret keys |

Create a **private** bucket in Oracle Object Storage first. The files archive contains
`wp-config.php` (database password and salts), so never make the bucket public.

## Check it works

```bash
FB=$(sudo docker ps --format '{{.Names}}' | grep '^files-backup' | head -1)
DB=$(sudo docker ps --format '{{.Names}}' | grep '^db-backup' | head -1)
sudo docker logs --tail 20 "$DB"
sudo docker logs --tail 20 "$FB"
sudo docker exec "$FB" ls -lh /backups
```

## Restore

```bash
DB=$(sudo docker ps --format '{{.Names}}' | grep '^db-backup' | head -1)
FB=$(sudo docker ps --format '{{.Names}}' | grep '^files-backup' | head -1)
WP=$(sudo docker ps --format '{{.Names}}' | grep '^wp-cli' | head -1)
# database (pick a file from `ls /backups`)
sudo docker exec "$DB" sh -c 'gunzip -c /backups/db-YYYYMMDD-HHMMSS.sql.gz | mysql -h mysql -u wordpress wordpress'
# files: files-backup mounts the site read-only, so extract through wp-cli (same files, uid 33)
sudo docker cp "$FB":/backups/files-YYYYMMDD-HHMMSS.tar.gz /tmp/files.tar.gz
sudo docker cp /tmp/files.tar.gz "$WP":/tmp/files.tar.gz
sudo docker exec "$WP" tar xzf /tmp/files.tar.gz -C /var/www/html
```

Practise a restore on a throwaway deployment before you need it.
