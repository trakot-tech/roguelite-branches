#!/usr/bin/env bash
# Recette opt-in locale : deux Godot à la fois, profils jetables et trois hôtes
# successifs dont le premier est arrêté sans passer par le menu.
set -euo pipefail
cd "$(dirname "$0")/.."
root="$(mktemp -d /tmp/cb14-c3.XXXXXX)"
mkdir -p "$root"/{data,cache,config,marks}
export XDG_DATA_HOME="$root/data" XDG_CACHE_HOME="$root/cache" XDG_CONFIG_HOME="$root/config"
port="${1:-29791}"
godot="${GODOT:-godot}"
common=("$godot" --headless --max-fps 60 --path . res://scenes/ui/main_menu.tscn
  -- "--port=$port" --net-test-legacy-coop --net-test=cb14_c3 --lag=80 --loss=0.02
  "--cb14-markers=$root/marks")
echo "CB14 C3 preuves : $root"
h= g=
cleanup() {
  local pid
  for pid in "$h" "$g"; do
    if [[ -n "$pid" ]]; then kill "$pid" 2>/dev/null || true; fi
  done
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
start_pair() {
  local host_phase="$1" guest_phase="$2" token="$3" guest_dir="$4"
  "${common[@]}" --host --bind=127.0.0.1 --hero=sabreur "--save-dir=$root/host" "--cb14-phase=$host_phase" >"$root/$host_phase.log" 2>&1 & h=$!
  sleep 1
  "${common[@]}" --join=127.0.0.1 "--token=$token" --hero=mage "--save-dir=$root/$guest_dir" "--cb14-phase=$guest_phase" >"$root/$guest_phase.log" 2>&1 & g=$!
}
show() {
  grep -hE 'C3|ERROR' "$root"/*.log || true
}
wait_bounded() {
  local pid="$1" deadline=$((SECONDS + 90)) status=0
  until ! kill -0 "$pid" 2>/dev/null; do
    if (( SECONDS >= deadline )); then
      kill -KILL "$pid" 2>/dev/null || true
      wait "$pid" 2>/dev/null || true
      return 124
    fi
    sleep .2
  done
  wait "$pid" || status=$?
  return "$status"
}
start_pair host_crash guest_first cb14-original-000 guest-original
deadline=$((SECONDS + 75))
until [[ -f "$root/marks/kill-host" ]]; do
  if ! kill -0 "$h" "$g" 2>/dev/null || (( SECONDS >= deadline )); then show; exit 1; fi
  sleep .10
done
kill -KILL "$h"
rc_h=0; wait "$h" 2>/dev/null || rc_h=$?; h=
[[ "$rc_h" == 137 ]] || { show; exit 1; }
echo "CB14 C3 panne hôte : $rc_h"
wait_bounded "$g" || { show; exit 1; }; g=
sleep .8
start_pair host_other guest_other cb14-autre-000 guest-other
wait_bounded "$h" || { show; exit 1; }; h=
wait_bounded "$g" || { show; exit 1; }; g=
sleep .8
start_pair host_return guest_return cb14-original-000 guest-original
wait_bounded "$h" || { show; exit 1; }; h=
wait_bounded "$g" || { show; exit 1; }; g=
show
! grep -hEq '^SCRIPT ERROR|C3 ECHEC' "$root"/*.log
