#!/usr/bin/env bash
# Recette entre vrais arbres natifs : ne change ni les sources ni le protocole de l'ancien.
set -euo pipefail
new=$(cd "$(dirname "$0")/.." && pwd)
old=$(cd "${1:?Indiquer le chemin du projet natif protocole 11, importé}" && pwd)
port=${2:-29620}
godot=${GODOT:-godot}
out=$(mktemp -d "${TMPDIR:-/tmp}/cb16-versions.XXXXXXXX")
probe="$new/tests/cb16_protocol_probe.gd"
pid=
trap 'if [[ -n ${pid:-} ]]; then kill "$pid" 2>/dev/null || true; fi' EXIT
echo "CB16 JOURNAUX $out"
run_pair() {
	local name=$1 host=$2 guest=$3 hx=$4 gx=$5 p=$6
	local d="$out/$name"
	mkdir -p "$d"/{hd,hc,gd,gc}
	env XDG_DATA_HOME="$d/hd" XDG_CONFIG_HOME="$d/hc" timeout 28 "$godot" --headless --path "$host" --script "$probe" -- \
		--host --bind=127.0.0.1 --port="$p" --no-guide --no-journal --hero=sabreur \
		--cb16-role=host --cb16-expect="$hx" --cb16-ready="$d/ready" >"$d/host.log" 2>&1 &
	pid=$!
	for _ in $(seq 1 200); do
		[[ -s $d/ready ]] && break
		kill -0 "$pid" 2>/dev/null || break
		sleep 0.1
	done
	local h=0 g=0
	if [[ -s $d/ready ]]; then
		env XDG_DATA_HOME="$d/gd" XDG_CONFIG_HOME="$d/gc" timeout 25 "$godot" --headless --path "$guest" --script "$probe" -- \
			--join=127.0.0.1 --port="$p" --no-guide --no-journal --hero=mage --token=cb16-recette-locale \
			--cb16-role=guest --cb16-expect="$gx" >"$d/guest.log" 2>&1 || g=$?
	else
		g=1
	fi
	wait "$pid" || h=$?
	pid=
	printf 'CB16 %s hôte=%s invité=%s\n' "$name" "$h" "$g"
	grep -hE 'CB16 (SOURCE|OK|ECHEC)|SCRIPT ERROR|checksum|Parse Error' "$d"/{host,guest}.log || true
	test "$h" = 0 && test "$g" = 0
	! grep -hiE '^SCRIPT ERROR|checksum|Parse Error' "$d"/{host,guest}.log
}
run_pair 11-vers-12 "$old" "$new" legacy notice "$port"
run_pair 12-vers-11 "$new" "$old" notice legacy "$((port + 1))"
run_pair 12-vers-12 "$new" "$new" accepted accepted "$((port + 2))"
