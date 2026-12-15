# Host bind mounts (kalaposgomba.hu)

| Host path | Container path | Used by |
| --- | --- | --- |
| `/srv/kalaposgomba.hu/wp` | `/var/www/html` | wordpress, wp-cli, nginx (ro), files-backup (ro) |
| `/srv/kalaposgomba.hu/nginx-conf` | `/etc/nginx/conf.d` (`default.conf`, `snippets/`) | nginx |
| `/srv/kalaposgomba.hu/logs` | `/var/log/nginx` | nginx |

The database stays in the `mysql-data` named volume, backups in `backups`.

## What to copy, and where

| From | To | Copy? |
| --- | --- | --- |
| Docker volume `<uuid>_wordpress-files` (`/var/lib/docker/volumes/<vol>/_data/`) | `/srv/kalaposgomba.hu/wp/` | **Yes**, the whole thing (core, `wp-config.php`, `wp-content/` with uploads, plugins, themes) |
| nginx config | `/srv/kalaposgomba.hu/nginx-conf/` | No. Written automatically on first start. Only if you hand-edited the live config, save it first: `sudo docker cp <nginx-container>:/etc/nginx/conf.d/default.conf ~/` |
| old nginx logs | `/srv/kalaposgomba.hu/logs/` | No. They were only in `docker logs`; new logs start fresh |
| `mysql-data` and `backups` volumes | stay where they are | No |

## Server steps BEFORE deploying (production, do them in order)

1. **Back up first.** Take an Oracle boot-volume/block-volume backup, then:
   ```bash
   DB=$(sudo docker ps --format '{{.Names}}' | grep '^db-backup' | head -1)
   sudo docker exec "$DB" sh -c 'mysqldump -h mysql -u wordpress --single-transaction --no-tablespaces --routines --triggers wordpress | gzip > /backups/db-pre-bindmount.sql.gz'
   sudo docker cp "$DB":/backups/db-pre-bindmount.sql.gz ~/
   ```
2. **Find the current files volume** (Coolify prefixes it with the app uuid):
   ```bash
   sudo docker volume ls | grep wordpress-files
   VOL=<name from above>
   sudo tar czf ~/wordpress-files-pre-bindmount.tar.gz -C /var/lib/docker/volumes/$VOL/_data .
   ```
3. **Create the folders with the right ownership** (www-data = uid/gid 33):
   ```bash
   sudo mkdir -p /srv/kalaposgomba.hu/{wp,nginx-conf,logs}
   sudo chown 33:33 /srv/kalaposgomba.hu/wp   # nginx-conf and logs stay root-owned
   ```
4. **Stop the app in Coolify** (so nothing writes during the copy), then copy, keeping owners, permissions and timestamps:
   ```bash
   sudo rsync -aHAX /var/lib/docker/volumes/$VOL/_data/ /srv/kalaposgomba.hu/wp/
   ```
5. **Verify** before deploying: `ls -la /srv/kalaposgomba.hu/wp` shows `wp-config.php`, `wp-content/` owned by `33 33`, and `sudo du -sh` matches the volume. **Do not deploy against an empty `wp/` folder:** the WordPress image would unpack a fresh core and `wp-content/uploads` would look lost.
6. Nothing to copy for `nginx-conf`: the compose file writes the default config there on first start (only if `default.conf` is missing), after which you can edit it on the host. To reset to the compose defaults, delete `default.conf` and `snippets/` and redeploy.
7. Merge, deploy in Coolify, then check the site, wp-admin, an upload, and `ls /srv/kalaposgomba.hu/logs`.
8. Keep the old `wordpress-files` volume untouched for at least a week. **Rollback:** revert this change and redeploy; the old volume is still there (re-sync any uploads made since the cutover from `wp/`).

## Things that change
- nginx logs are now real files, no longer in `docker logs`, and Docker's log rotation does not apply. Add `/etc/logrotate.d/kalaposgomba-hu-nginx`:
  ```
  /srv/kalaposgomba.hu/logs/*.log {
      weekly
      rotate 8
      compress
      missingok
      notifempty
      copytruncate
  }
  ```
- Edits to the nginx config in this compose file no longer apply automatically (see step 6).
- On an SELinux host (Oracle Linux) bind mounts may need `:z`; Ubuntu does not.
- Files edited on the host as root can break WordPress updates: use `sudo chown -R 33:33 /srv/kalaposgomba.hu/wp` after.

## `dcd` helper (shell into a Coolify container by name)

Add to `~/.bashrc`. Finds a container by its `coolify.name` label and runs `docker exec -it -w <path> <container> <shell>`:

```bash
dcd() {
  # usage: dcd <name-fragment> [workdir] [shell]
  local c
  c=$(sudo docker ps --filter "label=coolify.name" --format '{{.Names}}\t{{.Label "coolify.name"}}' | awk -F'\t' -v n="$1" 'index($2,n){print $1; exit}')
  [ -z "$c" ] && { echo "no container with coolify.name matching '$1'"; return 1; }
  sudo docker exec -it -w "${2:-/}" "$c" "${3:-sh}"
}
# dcd nginx /etc/nginx/conf.d      dcd wordpress /var/www/html bash
```
