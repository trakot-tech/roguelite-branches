# CB-20261213-07 · Vérifications après les fiches Floz

Base de travail : `fec26e4f876301ea44cd24fff899779eb8c72b57`. Aucun changement du circuit de publication.

## G04 : mode de l’hôte, abandon et seuil

1. **Reproduit** sur la base : le menu invité G04 préparait un profil d’essai et un jeton avant la connexion. Le test redonnait le mauvais dossier dans son témoin natif. Avec le correctif, un invité qui demande le pilote envoie d’abord une demande de mode sans transmettre son jeton ni son catalogue. L’hôte répond sur l’enveloppe fiable existante avant le raccord. Le client charge seulement l’identité correspondante. Sans réponse d’un hôte ancien, l’invité revient à la connexion native après une courte fenêtre de négociation. Un ancien hôte expérimental qui n’annonce pas le mode doit être mis à jour pour accepter le pilote ; pas de mélange entre identités. L’invité sans flag n’envoie pas la demande.
2. **Reproduit** : l’hôte et le solo convertissaient `abandon` en `resume`. Reprise par défaut conservée, abandon explicite respecté. La recette crée une vraie reprise de la Descente dans un profil temporaire puis vérifie la clôture de l’expédition, la disparition du seuil et le retour réel au Refuge.
3. **Lacune confirmée** : l’ancien test coupe après une visite déjà chargée et ne peut pas savoir si l’accord a été attendu. Le nouveau banc ENet retient la réponse dans le client, observe l’attente puis l’annulation, et vérifie que visite, terrain et octets du seuil n’ont pas changé. La vraie coupure après retour continue d’être testée séparément.

```bash
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_p04_g04_launch.gd
bash tools/run_p04_g04_coord_checks.sh native 29115
bash tools/run_p04_g04_coord_checks.sh pilot  29116
bash tools/run_p04_g04_coord_checks.sh legacy 29117  # hôte natif silencieux à la demande
bash tools/run_p04_g04_coord_checks.sh gate   29118
bash tools/run_p04_g04_coord_checks.sh refuse 29119
```

Le test du jeton part d’une place réservée et de deux profils jetables réellement écrits. Il contrôle l’identité retenue et l’empreinte inchangée de l’autre profil. Les échanges sont ENet, entre deux processus avec 100 ms/sens et 3 % de perte simulée ; pas de test WAN. Après la négociation, le protocole de jeu et le refus d’un invité incompatible restent les mêmes.

## Portes : redessin natif opt-in

Toutes les demandes explicites de la boucle historique passent désormais par l’API visuelle de la porte. Avec `--gate-visual-dirty`, elle réagit aux changements d’ouverture, de jauge, de visibilité, ou au remplacement de sa définition. Le style ouvert/fermé est partagé et la largeur d’un libellé déjà rendu est mémorisée : aucune modification des seuils, du temps de maintien ni de la simulation. Sans le flag, les demandes habituelles restent actives. Pas d’activation Web.

Sur 24 portes et 120 images réellement rendues, au repos : **2 880→0 dessins, 2 880→0 styles reconstruits**. Pendant la progression d’une seule porte : **2 880→120 dessins, 2 880→0 styles reconstruits**. Deux styles sont créés au démarrage de l’essai. Les empreintes des six états (initial, ouvert, jauge, caché, réapparu, remplacé) sont identiques. Une mesure de temps sous rendu logiciel est indicative et ne constitue pas un résultat FPS in-game.

```bash
# Exécuter avec un affichage réel ou virtuel, pas avec --headless
godot --path . --script res://tests/bench_gate_visual.gd -- --bench-gate-visual
godot --path . --script res://tests/bench_gate_visual.gd -- --bench-gate-visual --gate-visual-dirty
```

## Organica Web : recette navigateur sans changement du jeu

La suite Godot hors navigateur vérifie la reprise et la non-mutation en mode natif, mais ne couvre pas le stockage Web. La nouvelle recette ouvre l’export réel dans un Chromium isolé, après avoir écrit des fixtures synthétiques par le moteur. Elle compare deux cas : seuil incompatible (le reçu est préservé) et défaite valide (clôture unique, seuil de remplacement au hall, octets confirmés et retrait du reçu). Après un rechargement du navigateur et un nouveau clic, le seuil est le même octet pour octet. Le test négatif exécute, dans Chromium, la comparaison d’une vue d’octets signés accentués avec et sans normalisation ; il ne modifie pas les fichiers du jeu. Option `--hall-ocr` : lecture du libellé du hall sur une capture du rendu, dépend de Pillow et Tesseract.

```bash
# Le répertoire de fixtures ne doit pas déjà exister. Exporter le preset Web normal (release).
run=$(mktemp -d)
env XDG_DATA_HOME="$run/data" godot --headless --path . res://tests/recette_organica_utf8_web.tscn -- "$run/fixtures"
godot --headless --path . --export-release "Web" "$run/index.html"
python3 tools/recette_organica_utf8_web.py --export "$run" --fixtures "$run/fixtures" \
  --artifacts "$run/preuves" --source scripts/core/save_store.gd --hall-ocr
```

Dépendances du dernier appel : Playwright et Chromium (ou transmettre son binaire de recette par `--chromium`), Pillow et Tesseract pour l’OCR. L’export servi est local et les données de test restent synthétiques. Ne pas exécuter contre un site public ni une sauvegarde réelle. Le dossier de preuves contient les captures et un rapport JSON ; la recette ne change pas le comportement publié ni son workflow de déploiement.
