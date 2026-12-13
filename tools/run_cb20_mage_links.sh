#!/usr/bin/env bash
# L'historique est l'arbre de jeu antérieur à la séparation H3/F4 (ex. 27704c4).
# Importer les ressources dans chacun des deux arbres avant la recette.
set -euo pipefail
new=$(cd "$(dirname "$0")/.." && pwd)
old=$(cd "${1:?Indiquer le chemin du projet natif importé avant séparation H3/F4}" && pwd)
probe="$new/tests/cb20_mage_links_probe.gd"
out=$(mktemp -d "${TMPDIR:-/tmp}/cb20-mage-links.XXXXXXXX")
echo "CB20 traces $out"
run() {
	local name=$1 dir=$2 code=0
	shift 2
	env XDG_DATA_HOME="$out/$name-data" XDG_CONFIG_HOME="$out/$name-config" 		timeout 65 "${GODOT:-godot}" --headless --path "$dir" --fixed-fps 60 --script "$probe" -- "$@" 		>"$out/$name.log" 2>&1 || code=$?
	echo "CB20 $name exit=$code"
	cat "$out/$name.log"
	test "$code" = 0 && ! grep -Eq '^SCRIPT ERROR|Parse Error|CB20P5 ECHEC' "$out/$name.log"
}
run moderne_ecrit "$new" --probe=write --fixture="$out/moderne.variant"
run ancien_lit "$old" --probe=read --legacy --fixture="$out/moderne.variant"
run ancien_ecrit "$old" --probe=write --legacy --fixture="$out/ancien.variant"
run moderne_lit "$new" --probe=read --fixture="$out/ancien.variant"
run moderne_file "$new" --probe=queue
