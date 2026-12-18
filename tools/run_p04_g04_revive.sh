#!/usr/bin/env bash
# Recette à deux processus, profils temporaires. Syntaxe : native|pilot 80|100 [port].
set -u
cd "$(dirname "$0")/.." || exit 1
mode=${1:-native}
lag=${2:-80}
port=${3:-28815}
case "$lag" in 80) loss=0.02 ;; 100) loss=0.03 ;; *) echo "Latence attendue : 80 ou 100." >&2; exit 2 ;; esac
case "$mode" in native) pilot=() ;; pilot) pilot=(--p04-g04-puits) ;; *) echo "Mode attendu : native ou pilot." >&2; exit 2 ;; esac
d=$(mktemp -d "${TMPDIR:-/tmp}/g04-revive.XXXXXXXX") || exit 1
echo "Journaux : $d"
g=("${GODOT:-godot}" --headless --path . res://scenes/ui/main_menu.tscn --)
common=(--lag="$lag" --loss="$loss" --port="$port" --no-guide)
h= c=
close_children() {
 if [[ -n "$h" ]]; then kill "$h" 2>/dev/null || true; fi
 if [[ -n "$c" ]]; then kill "$c" 2>/dev/null || true; fi
}
trap close_children EXIT
env XDG_DATA_HOME="$d/h/data" XDG_CONFIG_HOME="$d/h/config" XDG_CACHE_HOME="$d/cache" timeout 330 "${g[@]}" --host --bind=127.0.0.1 --hero=sabreur --net-test=cb05_revive_h --cb05-count=20 --save-dir="$d/save" "${common[@]}" "${pilot[@]}" >"$d/host" 2>&1 & h=$!
for ((i=0;i<100;i++)); do
 if grep -Fq 'NET pilote : scenario=cb05_revive_h' "$d/host"; then break; fi
 if ! kill -0 "$h" 2>/dev/null; then cat "$d/host"; exit 1; fi
 sleep 0.2
done
env XDG_DATA_HOME="$d/c/data" XDG_CONFIG_HOME="$d/c/config" XDG_CACHE_HOME="$d/cache" timeout 330 "${g[@]}" --join=127.0.0.1 --hero=mage --token=jeton-essai-g04 --net-test=relay_client "${common[@]}" "${pilot[@]}" >"$d/guest" 2>&1 & c=$!
hr=0; cr=0
wait "$h" || hr=$?
h=
if [[ $hr -eq 0 ]]; then
 for ((i=0;i<20;i++)); do
  kill -0 "$c" 2>/dev/null || break
  sleep 0.2
 done
fi
if kill -0 "$c" 2>/dev/null; then kill "$c" 2>/dev/null || true; fi
wait "$c" || cr=$?
c=
grep -E 'CB05RESULT|SCRIPT ERROR|NET ECHEC|NETRESULT' "$d/host" || true
if grep -Eq '^SCRIPT ERROR:' "$d/host" "$d/guest"; then exit 1; fi
[[ $hr -eq 0 && $cr -eq 0 ]] && [[ $(grep -c '^CB05RESULT ' "$d/host") -eq 20 ]] \
 && ! grep '^CB05RESULT ' "$d/host" | grep -q '"ok":false' \
 && grep -Fq 'NETRESULT: 21 ok, 0 echec(s)' "$d/host"
