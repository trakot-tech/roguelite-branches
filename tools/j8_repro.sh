#!/usr/bin/env bash
# Reproductibilite J8 : deux processus separes doivent produire exactement les memes secteurs.
# Usage : bash tools/j8_repro.sh [nombre de graines] [premiere graine]
GODOT="${GODOT:-godot}"
N="${1:-120}"; FROM="${2:-1000}"
A="$(mktemp)"; B="$(mktemp)"
"$GODOT" --headless --path . --script res://tests/j8_repro.gd -- --n="$N" --from="$FROM" 2>/dev/null | grep REPRO > "$A" &
"$GODOT" --headless --path . --script res://tests/j8_repro.gd -- --n="$N" --from="$FROM" 2>/dev/null | grep REPRO > "$B"
wait
tail -n 1 "$A"
if diff -q "$A" "$B" > /dev/null; then echo "IDENTIQUES : $(grep -c ' t[0-9]' "$A") secteurs dans deux processus"; else echo "DIFFERENCES"; diff "$A" "$B" | head; exit 1; fi
