#!/usr/bin/env bash
# À lancer sous Xvfb dans GitHub Actions, depuis la racine.
set -euo pipefail
out=${1:-out/trames}
mkdir -p "$out"
export LIBGL_ALWAYS_SOFTWARE=1
common=(--display-driver x11 --audio-driver Dummy --resolution 640x360 --path . res://scenes/ui/main_menu.tscn -- --port=24650 --generated --recette-trames)
XDG_DATA_HOME="$out/data-hote" timeout -k 5 390 godot "${common[@]}" --host --bind=127.0.0.1 --hero=sabreur --net-test=chiefs --net-test-legacy-coop > "$out/hote.log" 2>&1 &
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
# Les scénarios de jeu sont vérifiés par la suite réseau ; ici, une instance lente peut échouer sa prédiction.
wait "$host" || echo "Instance hôte : code non nul, vérification des mesures"
wait "$guest" || echo "Instance invitée : code non nul, vérification des mesures"
python3 - "$out" <<'PY'
import json
import sys
from pathlib import Path

prefix = "RECETTE_TRAMES "
expected = {"chef_puits", "chef_cretes"}
passed = True
for filename, role in (("hote.log", "hôte"), ("invite.log", "invité")):
    chefs = set()
    with (Path(sys.argv[1]) / filename).open(encoding="utf-8", errors="replace") as log:
        for line in log:
            if not line.startswith(prefix):
                continue
            print(line.rstrip())
            try:
                result = json.loads(line.removeprefix(prefix))
                chef = result["chef"]
                if chef not in expected or chef in chefs or result["role"] != role:
                    raise ValueError("chef ou rôle inattendu, ou série en double")
                chefs.add(chef)
                if result["ok"] is not True:
                    print(f"{filename} / {chef} : échantillon insuffisant ou seuil dépassé.")
                    passed = False
            except (KeyError, TypeError, ValueError) as error:
                print(f"{filename} : série invalide ({error}).")
                passed = False
    for chef in sorted(expected - chefs):
        print(f"{filename} : série manquante pour {chef}.")
        passed = False
sys.exit(0 if passed else 1)
PY
