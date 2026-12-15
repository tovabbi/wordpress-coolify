# dnick: stable nicknames for Coolify containers.
# Source it from ~/.bashrc:   [ -f ~/.dnick.sh ] && . ~/.dnick.sh
#
#   dls                 list nicknames, state, real container name
#   dsh  <nick> [dir]   shell in the container (bash if it has one, else sh)
#   dcd  <nick> [mount] cd to a mount's folder on the host (name, path part or number)
#   dmounts <nick>      list the container's mounts with their host paths
#   dname <nick>        print the current container name, e.g. WEB=$(dname kalaposgomba-nginx)
#   dlogs <nick> [...]  docker logs -f --tail 100 (extra args passed on)
#
#   drefresh            re-read the resource names from Coolify (also runs by itself hourly)
#
# Nicknames come from the names in the Coolify dashboard (read from Coolify's own
# database by drefresh, cached in ~/.dnick-coolify) or else from the container labels,
# so they survive redeploys:
#   <resource name>-<compose service>   e.g. kalaposgomba-nginx, kalaposgomba-mysql
#   <resource name>                     for single-container apps and databases
# Own names go in ~/.dnicks, one per line:  <nickname> <regex on container name or auto nickname>
#   kg      ^kalaposgomba-nginx$
#   decidim ^decidim-app
# Set DNICK_DOCKER="docker" if your user is in the docker group (default: sudo docker).

DNICK_DOCKER=${DNICK_DOCKER:-sudo docker}

DNICK_MAP=${DNICK_MAP:-$HOME/.dnick-coolify}

# uuid <TAB> name of every application, service and database, from Coolify's database.
drefresh() {
  local t out=""
  for t in applications services standalone_postgresqls standalone_mysqls standalone_mariadbs \
           standalone_redis standalone_mongodbs standalone_keydbs standalone_dragonflies standalone_clickhouses; do
    out+=$($DNICK_DOCKER exec coolify-db psql -U coolify -d coolify -At -F $'\t' \
             -c "select uuid, name from $t" 2>/dev/null)$'\n'
  done
  out=$(printf '%s' "$out" | sed '/^$/d')
  if [ -z "$out" ]; then
    echo "dnick: could not read names from the coolify-db container; using labels" >&2
    touch "$DNICK_MAP"; return 1
  fi
  printf '%s\n' "$out" > "$DNICK_MAP"
  [ "$1" = -q ] || echo "dnick: $(wc -l < "$DNICK_MAP") Coolify names loaded"
}

# Prints: nick <TAB> container <TAB> state, one line per container (newest first).
_dnick_table() {
  local fmt='{{.Names}}\t{{.State}}\t{{.Label "coolify.resourceName"}}\t{{.Label "coolify.name"}}\t{{.Label "com.docker.compose.service"}}\t{{.Label "com.docker.compose.project"}}'
  [ -n "$(find "$DNICK_MAP" -mmin -60 2>/dev/null)" ] || drefresh -q
  $DNICK_DOCKER ps -a --format "$fmt" 2>/dev/null | awk -F'\t' -v OFS='\t' -v over="$HOME/.dnicks" -v map="$DNICK_MAP" '
    function slug(s) { s = tolower(s); gsub(/[^a-z0-9]+/, "-", s); gsub(/^-+|-+$/, "", s); return s }
    function isid(s) { return length(s) >= 20 && s ~ /^[a-z0-9]+$/ && (s ~ /[0-9]/ || length(s) == 24) }
    BEGIN {
      n = 0
      while ((getline line < over) > 0) {
        if (line ~ /^[ \t]*(#|$)/) continue
        split(line, f, /[ \t]+/); if (f[1] == "") { f[1] = f[2]; f[2] = f[3] }
        n++; onick[n] = f[1]; orx[n] = f[2]
      }
      while ((getline line < map) > 0) { split(line, f, "\t"); if (f[1] != "") cname[f[1]] = f[2] }
    }
    {
      name = $1; state = $2; res = slug($3); svc = slug($5); proj = $6
      # drop the app uuid and the deploy timestamp from the container name
      k = split(name, part, "-"); base = ""; uid = ""
      for (j = 1; j <= k; j++) {
        if ((part[j] in cname) && uid == "") uid = part[j]
        if (isid(part[j]) || part[j] ~ /^[0-9]+T[0-9]+$/ || (part[j] ~ /^[0-9]+$/ && length(part[j]) >= 10)) continue
        base = base (base == "" ? "" : "-") part[j]
      }
      base = slug(base)
      if (proj in cname) uid = proj
      if (uid != "") res = slug(cname[uid])
      if (res == "" || isid(res)) res = ""
      if (svc != "" && (isid(svc) || svc == res)) svc = ""
      if (res != "" && svc != "") nick = res "-" svc
      else if (res != "") nick = res
      else if (base != "") nick = base
      else nick = name
      for (i = 1; i <= n; i++) if (name ~ orx[i] || nick ~ orx[i]) { nick = onick[i]; break }
      print nick, name, state
    }'
}

# Resolve a nickname (or a real container name) to the newest running container.
dname() {
  [ -n "$1" ] || { echo "usage: dname <nick>" >&2; return 2; }
  local t c
  t=$(_dnick_table)
  c=$(printf '%s\n' "$t" | awk -F'\t' -v n="$1" '$1==n && $3=="running" {print $2; exit}')
  [ -n "$c" ] || c=$(printf '%s\n' "$t" | awk -F'\t' -v n="$1" '$1==n || $2==n {print $2; exit}')
  [ -n "$c" ] || { echo "dnick: no container called '$1' (try dls)" >&2; return 1; }
  printf '%s\n' "$c"
}

dls() {
  _dnick_table | sort -t$'\t' -k1,1 -s | awk -F'\t' '
    BEGIN { printf "%-32s %-10s %s\n", "NICK", "STATE", "CONTAINER" }
    { printf "%-32s %-10s %s\n", $1, $3, $2 }'
}

dsh() {
  [ -n "$1" ] || { echo "usage: dsh <nick> [dir]" >&2; return 2; }
  local c w=()
  c=$(dname "$1") || return
  [ -n "$2" ] && w=(-w "$2")
  if $DNICK_DOCKER exec "$c" sh -c 'command -v bash' >/dev/null 2>&1; then
    $DNICK_DOCKER exec -it "${w[@]}" "$c" bash
  else
    $DNICK_DOCKER exec -it "${w[@]}" "$c" sh
  fi
}

# TYPE <TAB> NAME <TAB> HOST PATH <TAB> PATH IN CONTAINER
_dnick_mounts() {
  $DNICK_DOCKER inspect -f '{{range .Mounts}}{{.Type}}{{"\t"}}{{.Name}}{{"\t"}}{{.Source}}{{"\t"}}{{.Destination}}{{"\n"}}{{end}}' "$1" | sed '/^$/d'
}

dmounts() {
  [ -n "$1" ] || { echo "usage: dmounts <nick>" >&2; return 2; }
  local c; c=$(dname "$1") || return
  _dnick_mounts "$c" | awk -F'\t' '{ printf "%2d  %-6s %-28s %s\n      -> %s\n", NR, $1, ($2==""?"-":$2), $4, $3 }'
}

dcd() {
  [ -n "$1" ] || { echo "usage: dcd <nick> [mount name | path part | number]" >&2; return 2; }
  local c m p
  c=$(dname "$1") || return
  m=$(_dnick_mounts "$c")
  [ -n "$m" ] || { echo "dnick: $c has no mounts" >&2; return 1; }
  if [ -z "$2" ]; then
    p=$(printf '%s\n' "$m" | head -1 | cut -f3)
    [ "$(printf '%s\n' "$m" | wc -l)" -gt 1 ] && { dmounts "$1"; echo "(first one; pick another with: dcd $1 <number|name>)"; }
  elif [[ "$2" =~ ^[0-9]+$ ]]; then
    p=$(printf '%s\n' "$m" | sed -n "${2}p" | cut -f3)
  else
    p=$(printf '%s\n' "$m" | awk -F'\t' -v q="$2" '$2==q || $4==q {print $3; exit}')
    [ -n "$p" ] || p=$(printf '%s\n' "$m" | awk -F'\t' -v q="$2" 'index($2,q) || index($4,q) {print $3; exit}')
  fi
  [ -n "$p" ] || { echo "dnick: no mount '$2' on $c" >&2; dmounts "$1"; return 1; }
  if cd "$p" 2>/dev/null; then
    pwd
  else
    # Docker volume folders are root-only: open a root shell there; "exit" brings you back.
    echo "$p is root-only: opening a root shell there (exit to return)"
    sudo bash -c 'cd "$1" && exec bash' _ "$p"
  fi
}

dlogs() {
  [ -n "$1" ] || { echo "usage: dlogs <nick> [docker logs options]" >&2; return 2; }
  local c; c=$(dname "$1") || return; shift
  $DNICK_DOCKER logs -f --tail 100 "$@" "$c"
}

_dnick_complete() {
  local cur=${COMP_WORDS[COMP_CWORD]}
  if [ "$COMP_CWORD" -eq 1 ]; then
    COMPREPLY=($(compgen -W "$(_dnick_table | cut -f1 | sort -u)" -- "$cur"))
  elif [ "$COMP_CWORD" -eq 2 ] && [ "${COMP_WORDS[0]}" = dcd ]; then
    local c; c=$(dname "${COMP_WORDS[1]}" 2>/dev/null) || return
    COMPREPLY=($(compgen -W "$(_dnick_mounts "$c" | awk -F'\t' '{n=split($4,a,"/"); print a[n]}')" -- "$cur"))
  fi
}
complete -F _dnick_complete dsh dcd dmounts dname dlogs
