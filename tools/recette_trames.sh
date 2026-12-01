#!/usr/bin/env bash
# À lancer sous Xvfb dans GitHub Actions, depuis la racine.
set -euo pipefail
out=${1:-out/trames}
mkdir -p "$out"
export LIBGL_ALWAYS_SOFTWARE=1
common=(--display-driver x11 --audio-driver Dummy --resolution 640x360 --path . res://scenes/ui/main_menu.tscn -- --port=24650 --generated --recette-trames)
XDG_DATA_HOME="$out/data-hote" timeout -k 5 390 godot "${common[@]}" --host --bind=127.0.0.1 --hero=sabreur --net-test=chiefs > "$out/hote.log" 2>&1 &
host=$!
guest=
cleanup() {
  kill "$host" ${guest:+"$guest"} 2>/dev/null || true
}
trap cleanup EXIT
trap 'exit 130' INT
trap 'exit 143' TERM
sleep 2
XDG_DATA_HOME="$out/data-invite" timeout -k 5 390 godot "${common[@]}" --join=127.0.0.1 --hero=mage --token=jeton-recette --net-test=relay_client > "$out/invite.log" 2>&1 &
guest=$!
status=0
# Les scénarios de jeu sont vérifiés par la suite réseau ; ici, une instance lente peut échouer sa prédiction.
wait "$host" || echo "Instance hôte : code non nul (sans effet sur la mesure)"
wait "$guest" || echo "Instance invitée : code non nul (sans effet sur la mesure)"
for log in "$out/hote.log" "$out/invite.log"; do
  for chief in chef_puits chef_cretes; do
    # Mesure INFORMATIVE : les runners GitHub dessinent sans carte graphique (llvmpipe), deux instances à la fois ;
    # les seuils p95/p99 ne valent que sur une machine cible, à fixer par le joueur (T-20). On exige seulement la mesure.
    if ! grep '^RECETTE_TRAMES ' "$log" | grep "\"chef\":\"$chief\""; then
      echo "Mesure manquante : $chief dans $log"
      status=1
    fi
  done
done
exit "$status"
