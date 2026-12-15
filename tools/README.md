# Container nicknames (`tools/dnick.sh`)

Coolify names containers like `nginx-8uwwcrgmaebnwgtuudroq3pp-20261215T131537`, and the
timestamp changes on every deploy. `dnick.sh` gives each container a stable nickname
built from the resource's name in the Coolify dashboard plus its compose service, so on
the server you can type `dsh kalaposgomba-nginx` instead. The names are read from
Coolify's own database (the `coolify-db` container), cached in `~/.dnick-coolify` and
re-read every hour; run `drefresh` right after you rename or add something in Coolify.
If that database can't be read, the container labels are used instead. Nothing in the apps or compose files changes.

## 1. Check the labels first

```bash
sudo docker ps --format '{{.Names}} | res={{.Label "coolify.resourceName"}} | svc={{.Label "com.docker.compose.service"}}'
```

If `res=` is filled in, the nicknames will read well. If it is empty for some
container, that container gets a nickname from its name (uuid and timestamp removed),
and you can give it a better one in `~/.dnicks` (step 3).

## 2. Install

```bash
curl -fsSL https://raw.githubusercontent.com/tovabbi/wordpress-coolify/main/tools/dnick.sh -o ~/.dnick.sh
grep -q dnick.sh ~/.bashrc || echo '[ -f ~/.dnick.sh ] && . ~/.dnick.sh' >> ~/.bashrc
. ~/.dnick.sh
dls
```

## 3. Use

| Command | What it does |
| --- | --- |
| `dls` | nicknames, state and real container names |
| `drefresh` | re-read the names from Coolify now |
| `dsh <nick> [dir]` | shell in the container (bash if present, else sh), optionally starting in `dir` |
| `dcd <nick> [mount]` | cd to a mount's folder on the host; `mount` is a number, volume name or part of the path inside the container (e.g. `html`) |
| `dmounts <nick>` | the container's mounts with their host paths |
| `dname <nick>` | the current container name, for other commands: `WEB=$(dname kalaposgomba-nginx)` |
| `dlogs <nick>` | follow the last 100 log lines |

Tab completes nicknames, and for `dcd` the mount names too.

Docker volume folders under `/var/lib/docker` are readable only by root, so for those
`dcd` opens a root shell in that folder; type `exit` to come back.

Own names, one per line in `~/.dnicks` (a regex on the real container name or on the
automatic nickname; the first match wins):

```
kg          ^kalaposgomba-nginx$
decidim-db  ^q0o0kgw84ksg4c0s8ww4oc0k$
```

If your user is in the `docker` group, add `export DNICK_DOCKER=docker` before the
source line in `~/.bashrc` to skip `sudo`.
