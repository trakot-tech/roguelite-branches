#!/usr/bin/env bash
# CB16 : ENet loopback, vraie coupure + durée monotone produit (120 secondes).
set -euo pipefail
cd "$(dirname "$0")/.."
GODOT=${GODOT:-godot}
root=${OUT:-$(mktemp -d /tmp/cb16-exit.XXXXXX)}
mkdir -p "$root"
root=$(cd "$root" && pwd)
export XDG_DATA_HOME="$root/data" XDG_CONFIG_HOME="$root/config" XDG_CACHE_HOME="$root/cache"
port=${CB16_PORT:-24881}
run() { timeout --kill-after=5 270 "$GODOT" --headless --path . res://scenes/ui/main_menu.tscn -- "$@"; }
guard_failure() {
  local rc=$?
  if (( rc != 0 )); then tail -n 25 "$root"/*.log >&2 || true; fi
  jobs -pr | xargs -r kill 2>/dev/null || true
}
trap guard_failure EXIT
host_args=(--host --bind=127.0.0.1 --port="$port" --hero=sabreur --save-dir="$root/hote")
guest_args=(--join=127.0.0.1 --port="$port" --hero=mage --net-test=relay_client)
marker="$root/refuge"
test ! -e "$marker" || { echo "Choisir un nouveau OUT ; marqueur déjà présent." >&2; exit 2; }
run "${host_args[@]}" --cb16-exit --net-test=coop_c1_absence --marker="$marker" >"$root/hote.log" 2>&1 &
h=$!
sleep 4
run "${guest_args[@]}" --token=ancien-cb16 --save-dir="$root/ancien" >"$root/ancien-coupe.log" 2>&1 &
c=$!
cc=0
wait "$c" || cc=$?
test "$cc" -eq 137
grep -q '^NET COUPURE SECOURS' "$root/ancien-coupe.log"
for _ in $(seq 1 980); do
  [ -s "$marker" ] && break
  kill -0 "$h" 2>/dev/null || break
  sleep .2
done
read -r gold xp hash < "$marker"
run "${guest_args[@]}" --token=nouveau-cb16 --save-dir="$root/nouveau" >"$root/nouveau.log" 2>&1 &
c=$!
wait "$c"
wait "$h"
run "${host_args[@]}" --net-test=coop_cb16_wallet_restart --cb16-gold="$gold" --cb16-xp="$xp" --cb16-wallet-hash="$hash" >"$root/hote-redemarre.log" 2>&1 &
h=$!
sleep 4
run "${guest_args[@]}" --token=ancien-cb16 --save-dir="$root/ancien" >"$root/ancien-retour.log" 2>&1 &
c=$!
wait "$c"
wait "$h"
grep -E '^NET (ok|ECHEC)|^NETRESULT' "$root/hote.log" "$root/hote-redemarre.log"
! grep -q '^SCRIPT ERROR' "$root"/*.log
