# Recette candidate

| Gravité | Constat et recommandation |
| --- | --- |
| Majeure · preuves à collecter | Le relevé initialise les 43 cas T/R depuis le cahier. Il attribue les assertions, captures et mesures aux artefacts portant le SHA de HEAD. Les données absentes sont visibles et les assertions restent des preuves partielles. Exécuter les suites et les parcours Web creusés A et B au même SHA. `tools/recette_candidate.py:52`, `tools/recette_candidate.py:127`, `scripts/ai/parcours_web.gd:166`. |
| Majeure · T-20 à mesurer | Le job lance deux instances ENet dans le Repaire creusé sous Xvfb et Mesa logiciel. Chaque processus mesure le temps réel entre deux appels de rendu logique (`_process`), pendant que le chef vit. Le sous-échantillon « effets » couvre ses phases de préparation et d’attaque ainsi que les projectiles et dangers actifs. Les bornes provisoires sont p95 ≤ 25 ms et p99 ≤ 50 ms, sur l'ensemble des trames et pendant les effets, pour chaque chef et chaque rôle. Il faut au moins 120 trames, dont 30 avec effets, par série. Contrôler la lisibilité des silhouettes, PV, esquives et télégraphes en duo sur le matériel cible à définir. `tests/net_test_driver.gd:164`, `tests/net_test_driver.gd:973`, `tests/recette_trames.gd:3`, `.github/workflows/tests.yml:73`. |
| Majeure · R-23 à examiner | L’inventaire contient 245 entrées sous `art/`, dont les sources, les archives et les métadonnées. Les visuels et la police Taille d’Eau sont sous CC BY 4.0, crédit Roguelite Branches. Confirmer l’origine initiale des planches de décors, de l’ambre et des accessoires du guide signalés dans l’inventaire. Examiner aussi les noms, cartes et interfaces avec la référence d’origine du studio. `tools/gen_provenance_visuels.py:11`, `docs/PROVENANCE_VISUELS.md:1`. |

Le protocole reste en version 5. Les nouvelles données circulent dans des journaux de test et dans la télémétrie facultative du navigateur. Les formats de sauvegarde et de jeu en réseau conservent leurs champs existants. Les seuils de CI et le plafond de 60 images/s du banc de mesure sont propres à la recette. Les valeurs d’équilibrage restent identiques.

## Vérification sur GitHub Actions

1. Sur le même commit, exécuter **Tests (hors ligne + réseau)**, avec le job **trames**, et lancer **Parcours web complet (navigateur)** pour A puis B. Récupérer `journaux-tests`, `trames-coop` et les artefacts navigateur. Le job de trames conserve les deux journaux et le descriptif CPU.
2. Extraire les artefacts dans un dossier commun avec un sous-dossier par artefact, puis exécuter `python3 tools/recette_candidate.py artefacts` depuis le checkout au même SHA. La commande écrit `docs/RECETTE_CANDIDATE.md`. Le relevé livré ici est initialisé sans preuve.
3. Vérifier la fraîcheur de l’inventaire avec `python3 tools/gen_provenance_visuels.py --check`. Au besoin, cibler `-- --only=res://tests/suite_recette.gd` sur le runner Godot pour les échantillons nominaux, vides, hors seuil et reproductibles par seed. `tests/test_runner.gd:121`, `tests/suite_recette.gd:6`.
4. Compléter le relevé par les essais humains. Priorité à la lisibilité sous effets dans les deux combats, à la parité solo par héros et chef, à la coop Internet et aux exports PC. R-21 et R-22 relèvent des futurs paliers.

Contrôle local limité à la lecture des diff et à la génération des deux documents. Godot, les suites, Chromium et le job de mesure restent à exécuter en CI.

**01/12 (Claude) — T-20 rendu informatif en CI.** Premier relevé sur GitHub (llvmpipe, deux instances) : p95 44-52 ms, p99 50-69 ms, donc au-dessus des bornes provisoires. Ces chiffres mesurent le runner sans carte graphique, pas une machine de joueur : l'étape exige désormais seulement que les quatre séries soient mesurées, et les bornes ne s'appliqueront qu'une fois la machine cible fixée par le joueur.
