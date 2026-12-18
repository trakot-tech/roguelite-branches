#!/usr/bin/env bash
# Deux processus Godot. Le premier est arrêté sans quitter le jeu, uniquement
# après la création et la relecture des deux seuils de recette jetables.
set -euo pipefail
cd "$(dirname "$0")/.."
godot="${GODOT:-godot}"
limit="${CB13_TIMEOUT:-120}"
if ! [[ "$limit" =~ ^[0-9]+$ ]] || (( limit < 1 )); then
  echo "CB13_TIMEOUT doit être un nombre positif de secondes." >&2
  exit 2
fi
case_id="${1:-both}"
case "$case_id" in
  both) cases=(altar landmark); case_args=() ;;
  altar|landmark) cases=("$case_id"); case_args=("--cb13-case=$case_id") ;;
  *) echo "Usage : $0 [altar|landmark|both]" >&2; exit 2 ;;
esac
root="$(mktemp -d /tmp/cb13-profile-crash.XXXXXX)"
mkdir -p "$root"/{data,config,cache}
export XDG_DATA_HOME="$root/data" XDG_CONFIG_HOME="$root/config" XDG_CACHE_HOME="$root/cache"
cmd=("$godot" --headless --path . --max-fps 60 --fixed-fps 60 res://tests/test_runner.tscn
  -- --only=res://tests/suite_cb13_selective_profile.gd "${case_args[@]}")
pid=""
cleanup() {
  if [[ -n "$pid" ]]; then
    kill -KILL "$pid" 2>/dev/null || true
    wait "$pid" 2>/dev/null || true
  fi
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
echo "CB13 preuves : $root"
: >"$root/avant.log"
"${cmd[@]}" "--cb13-write=$root/saves" >"$root/avant.log" 2>&1 &
pid=$!
deadline=$((SECONDS + limit))
until grep -q '^CB13 READY' "$root/avant.log"; do
  if grep -Eq '^SCRIPT ERROR|^[[:space:]]*ECHEC' "$root/avant.log" ||
     ! kill -0 "$pid" 2>/dev/null || (( SECONDS >= deadline )); then
    tail -50 "$root/avant.log" >&2
    exit 1
  fi
  sleep 0.2
done
if grep -Eq '^SCRIPT ERROR|^[[:space:]]*ECHEC' "$root/avant.log"; then
  tail -50 "$root/avant.log" >&2
  exit 1
fi
for case_id in "${cases[@]}"; do
  test -s "$root/saves/$case_id/profil.sav"
  test -s "$root/saves/$case_id/reprise.sav"
done
kill -KILL "$pid"
status=0
wait "$pid" 2>/dev/null || status=$?
pid=""
[[ "$status" -eq 137 ]]
echo "CB13 processus préparateur interrompu : $status"
status=0
timeout -k 5 "$limit" "${cmd[@]}" "--cb13-read=$root/saves" >"$root/apres.log" 2>&1 || status=$?
cat "$root/apres.log"
[[ "$status" -eq 0 ]] &&
  ! grep -Eq '^SCRIPT ERROR|^[[:space:]]*ECHEC' "$root/apres.log" &&
  grep -Eq '^RESULTAT : [1-9][0-9]* ok, 0 echec' "$root/apres.log"
