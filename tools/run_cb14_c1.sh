#!/usr/bin/env bash
# C1 : deux processus Godot ENet réels et une troisième invocation pour le retour.
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
root=${OUT:-$(mktemp -d /tmp/cb14-c1.XXXXXX)}
mkdir -p "$root"
root=$(cd "$root" && pwd)
export XDG_DATA_HOME="$root/data" XDG_CONFIG_HOME="$root/config"
run() { timeout -k 5 190 "$GODOT" --headless --path . res://scenes/ui/main_menu.tscn -- "$@"; }
run_case() {
  local case_id=$1 port=$2 dir="$root/$1" h c hc cc args=()
  mkdir -p "$dir"
  [ "$case_id" != retour ] || args=(--c1-return)
  [ "$case_id" != ame ] || args=(--cb16-soul)
  local token=jeton-c1-"$case_id"
  run --host --bind=127.0.0.1 --port="$port" --hero=sabreur --net-test=coop_c1_absence --save-dir="$dir/hote" --marker="$dir/ready" "${args[@]}" >"$dir/hote.log" 2>&1 &
  h=$!
  sleep 4
  run --join=127.0.0.1 --port="$port" --hero=mage --token="$token" --net-test=relay_client --save-dir="$dir/invite" >"$dir/invite-coupe.log" 2>&1 &
  c=$!
  cc=0
  wait "$c" || cc=$?
  if [ "$cc" -ne 137 ] || ! grep -q '^NET COUPURE SECOURS' "$dir/invite-coupe.log"; then
    tail -40 "$dir/hote.log" "$dir/invite-coupe.log"; return 1
  fi
  if [ "$case_id" = retour ]; then
    for _ in $(seq 1 400); do
      [ -s "$dir/ready" ] && break
      kill -0 "$h" 2>/dev/null || break
      sleep .2
    done
    if [ ! -s "$dir/ready" ]; then tail -40 "$dir/hote.log"; return 1; fi
    run --join=127.0.0.1 --port="$port" --hero=mage --token="$token" --net-test=relay_client --save-dir="$dir/invite" --diverge >"$dir/invite-reprise.log" 2>&1 &
    c=$!
    cc=0
    wait "$c" || cc=$?
    test "$cc" -eq 0
  fi
  hc=0
  wait "$h" || hc=$?
  grep -E '^NET (ok|ECHEC)|^NETRESULT' "$dir/hote.log"
  test "$hc" -eq 0
  ! grep -q '^SCRIPT ERROR' "$dir/hote.log"
}
port_base=${CB14_C1_PORT:-24859}
if ! [[ "$port_base" =~ ^[1-9][0-9]{3,4}$ ]] || (( port_base > 65534 )); then
  echo "CB14_C1_PORT : le port de départ doit laisser le second port disponible." >&2
  exit 2
fi
echo "CB14 preuves : $root"
case ${1:-both} in
  ame) run_case ame "$port_base" ;;
  sans-retour) run_case sans-retour "$port_base" ;;
  retour) run_case retour "$((port_base + 1))" ;;
  both) run_case sans-retour "$port_base"; run_case retour "$((port_base + 1))" ;;
  *) exit 2 ;;
esac
