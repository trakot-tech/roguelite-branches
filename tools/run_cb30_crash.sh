#!/usr/bin/env bash
# Recette ciblée : scénario 4 canonique, vrai SIGKILL et reconnexion.
set -u
cd "$(dirname "$0")/.." || exit 1
out=${OUT:-$(mktemp -d)}
mkdir -p "$out" || exit 1
out=$(cd "$out" && pwd)
export XDG_DATA_HOME="$out/data"
mkdir -p "$XDG_DATA_HOME"
port=${CB30_PORT:-24576}
run() {
	timeout -k 5 55 "${GODOT:-godot}" --headless --path . res://scenes/ui/main_menu.tscn -- \
		--net-test-legacy-coop --port="$port" "$@"
}
clean() { if [ -n "${host:-}" ]; then kill "$host" 2>/dev/null || true; fi; }
trap clean EXIT
run --host --bind=127.0.0.1 --hero=sabreur --encounter=training --net-test=crash > "$out/host.log" 2>&1 & host=$!
sleep 1.5
run --join=127.0.0.1 --hero=mage --token=jetonD-coop4 --net-test=client > "$out/guest_killed.log" 2>&1
killed=$?
run --join=127.0.0.1 --hero=mage --token=jetonD-coop4 --net-test=client > "$out/guest_return.log" 2>&1
guest=$?
wait "$host"; result=$?; host=""
grep -E '^NET (ok|ECHEC)|^NETRESULT' "$out/host.log" || true
[ "$killed" -eq 137 ] && grep -q '^NET invite : plantage simule' "$out/guest_killed.log" &&
	[ "$guest" -eq 0 ] && [ "$result" -eq 0 ] && grep -q '^NETRESULT: [0-9][0-9]* ok, 0 echec(s)' "$out/host.log"
