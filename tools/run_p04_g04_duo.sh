#!/bin/bash
set -u
# Scénarios du pilote G04 (Godot 4.7.2, loopback et profils jetables).
cd "$(dirname "$0")/.."
m=${1:-host}; port=${2:-28750}
case "$m" in host|off|refusal_h) ;; *) echo "Usage: $0 [host|off|refusal_h] [port]" >&2; exit 2 ;; esac
dir=$(mktemp -d /tmp/g042-run.XXXXXXXX)
echo "$dir"
mkdir -p "$dir"/{hc,hd,cc,cd,cache}
g=("${GODOT:-godot}" --headless --path . res://scenes/ui/main_menu.tscn --)
net=(--port="$port" --lag="${G04_LAG_MS:-80}" --loss="${G04_LOSS:-0.02}" --no-guide)
hf=(--p04-g04-puits); cf=(--p04-g04-puits)
c=relay_client
if [[ $m == off ]]; then hf=(); cf=(); fi
if [[ $m == refusal_h ]]; then cf=(); c=p04_g04_refusal_c; fi
h=0; a=0; b=0
env XDG_CONFIG_HOME="$dir/hc" XDG_DATA_HOME="$dir/hd" XDG_CACHE_HOME="$dir/cache" timeout 135 "${g[@]}" --host --bind=127.0.0.1 --hero=sabreur --net-test="p04_g04_${m}" --marker="$dir/marker" "${net[@]}" "${hf[@]}" >"$dir/host" 2>&1 & hpid=$!
sleep 1
go() {
 env XDG_CONFIG_HOME="$dir/cc" XDG_DATA_HOME="$dir/cd" XDG_CACHE_HOME="$dir/cache" timeout 130 "${g[@]}" --join=127.0.0.1 --hero=mage --token=jeton-test-g04 --net-test="$c" "${net[@]}" "${cf[@]}" "$@"
}
if [[ $m == host ]]; then
 go --couper-au-seuil >"$dir/guest1" 2>&1 & apid=$!
 for i in {1..470}; do
   if [[ -f $dir/marker ]]; then break; fi
   kill -0 "$hpid" 2>/dev/null || break
   sleep 0.2
 done
 if [[ -f $dir/marker ]]; then
   go >"$dir/guest2" 2>&1 & bpid=$!
   wait "$bpid" || b=$?
 fi
 wait "$apid" || a=$?
else
 go >"$dir/guest1" 2>&1 & apid=$!
 wait "$apid" || a=$?
fi
wait "$hpid" || h=$?
echo "RESULT mode=$m h=$h a=$a b=$b dir=$dir"
grep -hE 'NET (ok|ECHEC|lot|pilote)|NETRESULT|SCRIPT ERROR|Parse Error' "$dir"/host "$dir"/guest*
if grep -hEq '^SCRIPT ERROR:' "$dir"/host "$dir"/guest*; then exit 1; fi
grep -Eq '^NETRESULT: [1-9][0-9]* ok, 0 echec' "$dir/host" || exit 1
if [[ $m == refusal_h ]]; then
 grep -Eq '^NETRESULT: 1 ok, 0 echec' "$dir/guest1" || exit 1
fi
[[ $h -eq 0 && $b -eq 0 ]] && [[ ( $m == host && $a -eq 137 ) || ( $m != host && $a -eq 0 ) ]]
