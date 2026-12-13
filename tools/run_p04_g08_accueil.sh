#!/usr/bin/env bash
# P04 G08 : deux instances natives, paramètres ON opposés ; profils temporaires uniquement.
set -euo pipefail
cd "$(dirname "$0")/.."
mode="${1:-on}"
port="${2:-29641}"
out=$(mktemp -d)
echo "Journaux : $out"
H=()
C=()
case "$mode" in
  on) H+=(--p04-g08-accueil) ;;
  off) C+=(--p04-g08-accueil) ;;
  *) exit 2 ;;
esac
g=("${GODOT:-godot}" --headless --path . res://scenes/ui/main_menu.tscn --)
opts=(--coop-biomes-trial --port="$port" --no-guide --lag=100 --loss=0.03)
h= c=
trap 'for job in "$h" "$c"; do [[ -z "$job" ]] || kill "$job" 2>/dev/null || true; done' EXIT
run() {
  local role=$1; shift
  mkdir -p "$out/$role/"{data,config,cache}
  exec env XDG_DATA_HOME="$out/$role/data" XDG_CONFIG_HOME="$out/$role/config" XDG_CACHE_HOME="$out/$role/cache" \
    timeout 250 "${g[@]}" "${opts[@]}" "$@" >"$out/$role.log" 2>&1
}
run host --host --bind=127.0.0.1 --net-test=g08_accueil_host --save-dir=user://cb10-g08 --resume "${H[@]}" & h=$!
for ((i=0;i<440;i++)); do
  if grep -q '^NET pilote' "$out/host.log" 2>/dev/null; then break; fi
  kill -0 "$h" 2>/dev/null || break
  sleep .25
done
run guest --join=127.0.0.1 --hero=mage --net-test=g08_accueil_client --save-dir=user://cb10-g08 "${C[@]}" & c=$!
hr=0; cr=0
wait "$h" || hr=$?
h=
if [[ "$hr" != 0 ]]; then kill "$c" 2>/dev/null || true; fi
wait "$c" || cr=$?
c=
grep -hE 'NET (ok|ECHEC)|NETRESULT|SCRIPT ERROR|Parse Error' "$out/"{host,guest}.log || true
[[ "$hr" == 0 && "$cr" == 0 ]] && grep -Eq '^NETRESULT: [1-9][0-9]* ok, 0 echec' "$out/host.log" \
  && ! grep -hEq '^SCRIPT ERROR:|Parse Error' "$out/"{host,guest}.log
