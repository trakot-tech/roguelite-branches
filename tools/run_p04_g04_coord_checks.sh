#!/usr/bin/env bash
set -u
cd "${CB07_PROJECT:-$(dirname "$0")/..}" || exit 1
kind="${1:-native}"; p="${2:-29115}"; d=$(mktemp -d /tmp/cb07-net.XXXXXX); echo "$d"
G=("${GODOT:-godot}" --headless --path . res://scenes/ui/main_menu.tscn --)
net=(--port="$p" --lag=100 --loss=0.03 --no-guide)
H=(); C=(--p04-g04-puits)
h= c=
stop() { for pid in "$h" "$c"; do [[ -z "$pid" ]] || kill "$pid" 2>/dev/null || true; done; }
trap stop EXIT
hs=cb07_mode_h; cs=cb07_mode_c
case "$kind" in
  native) ;;
  legacy) H+=(--cb07-legacy-host) ;;
  pilot) H+=(--p04-g04-puits); C+=(--cb07-expect-pilot) ;;
  gate) H+=(--p04-g04-puits); hs=cb07_gate_h; cs=cb07_gate_c ;;
  refuse) H+=(--p04-g04-puits --g04-test-join-seconds=35); hs=p04_g04_refusal_h; cs=p04_g04_refusal_c; C=() ;;
  *) exit 2 ;;
esac
env XDG_DATA_HOME="$d/h/data" XDG_CONFIG_HOME="$d/h/config" XDG_CACHE_HOME="$d/cache" timeout 65 "${G[@]}" --host --bind=127.0.0.1 --net-test="$hs" "${net[@]}" "${H[@]}" >"$d/host" 2>&1 & h=$!
for i in {1..100}; do
 grep -q 'NET pilote' "$d/host" && break
 kill -0 "$h" 2>/dev/null || break
 sleep .2
done
env XDG_DATA_HOME="$d/c/data" XDG_CONFIG_HOME="$d/c/config" XDG_CACHE_HOME="$d/cache" timeout 59 "${G[@]}" --join=127.0.0.1 --hero=mage --net-test="$cs" --save-dir=user://cb07-natif "${net[@]}" "${C[@]}" >"$d/guest" 2>&1 & c=$!
hr=0; cr=0
wait "$h" || hr=$?
h=
if [[ "$hr" != 0 ]]; then kill "$c" 2>/dev/null || true; fi
wait "$c" || cr=$?
c=
grep -hE 'NET (ok|ECHEC)|NETRESULT|SCRIPT ERROR' "$d"/{host,guest} || true
echo "CB07RUN $kind h=$hr c=$cr"
if grep -hEq "^SCRIPT ERROR:" "$d"/{host,guest}; then exit 1; fi
[[ $hr -eq 0 && $cr -eq 0 ]] && grep -Eq "^NETRESULT: [1-9][0-9]* ok, 0 echec" "$d/host"
