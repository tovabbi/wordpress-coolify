# Biweekly redeploy

`.github/workflows/biweekly-redeploy.yml` redeploys this stack through the Coolify API every 2nd Tuesday at 03:00 Europe/Budapest (DST handled in the workflow). Run it by hand from Actions > "Biweekly Coolify redeploy" > Run workflow.

## Repository secrets (Settings > Secrets and variables > Actions)

| Secret | Value | Where in Coolify |
|---|---|---|
| `COOLIFY_URL` | Base URL, e.g. `https://coolify.example.com` (no trailing path) | The address you open Coolify at |
| `COOLIFY_RESOURCE_UUID` | UUID of this Docker Compose resource | Open the resource: the UUID is in the browser URL (`.../application/<uuid>`), also visible under Webhooks |
| `COOLIFY_API_TOKEN` | API token with deploy permission | Keys & Tokens > API tokens > create (enable API access under Settings > Advanced first) |

Never commit these values.

## Notes
- Change `ANCHOR_DATE` in the workflow to shift which Tuesdays run.
- GitHub disables scheduled workflows after 60 days without repo activity; re-enable in the Actions tab if that happens.
- **No backups exist yet.** Add MySQL and `wordpress-files` volume backups before enabling this, since each redeploy pulls new images (including `mysql:8.4` patch versions).
