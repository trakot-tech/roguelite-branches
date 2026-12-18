#!/usr/bin/env bash
set -u
cd "$(dirname "$0")/.."
d=${OUT:-$(mktemp -d /tmp/cb28-reprise-primaire.XXXXXX)}; mkdir -p "$d"/{data,cache,config}
d=$(cd "$d" && pwd)
export XDG_DATA_HOME="$d/data" XDG_CACHE_HOME="$d/cache" XDG_CONFIG_HOME="$d/config"
echo "journaux $d"
port=${CB16_PORT:-28328}
common=("${GODOT:-godot}" --headless --max-fps 60 --path . res://scenes/ui/main_menu.tscn -- --port="$port" --net-test-legacy-coop --lag=80 --loss=0.02)
host() { "${common[@]}" --host --bind=127.0.0.1 --hero=sabreur "--save-dir=$d/host" --net-test=cb16_reward_replay --cb28-primary-replay "$@"; }
guest() { "${common[@]}" --join=127.0.0.1 --token=cb16-recette-persistante --hero=mage "--save-dir=$d/guest" --cb16-ledger "--net-test=$1"; }
trap 'kill ${h:-} ${g:-} 2>/dev/null || true' EXIT
# La fonction Bash est lancée via sous-shell et exec, pour que SIGKILL tue Godot.
( exec "${common[@]}" --host --bind=127.0.0.1 --hero=sabreur "--save-dir=$d/host" --net-test=cb16_reward_replay --cb28-primary-replay "--marker=$d/kill" ) >"$d/host-first.log" 2>&1 & h=$!
sleep 1.5
guest expect_host_loss >"$d/guest-first.log" 2>&1 & g=$!
n=0; while [[ ! -f "$d/kill" && $n -lt 600 ]]; do
  kill -0 "$h" "$g" 2>/dev/null || break
  sleep .10; ((n+=1))
done
if [[ ! -f "$d/kill" ]]; then grep -Eh 'CB16|CB28|NETRESULT|ERROR' "$d"/host-*.log "$d"/guest-*.log; exit 1; fi
kill -KILL "$h"; wait "$h"; code=$?
if [[ "$code" != 137 ]]; then exit 1; fi
wait "$g" || exit 1
sleep .8
host --resume --cb16-return "--cb16-native-marker=$d/kill" >"$d/host-return.log" 2>&1 & h=$!
sleep 1.5
guest relay_client >"$d/guest-return.log" 2>&1 & g=$!
wait "$h"; a=$?; wait "$g"; b=$?
grep -Eh 'CB16|CB28|NETRESULT|ERROR' "$d"/host-*.log "$d"/guest-*.log
[[ $a == 0 && $b == 0 ]]
