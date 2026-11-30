# Contre-expertise du HUD de combat

| Constat et correction | Gravité | Recommandation de vérification |
|---|---|---|
| Le partenaire avait ses PV en texte seul et aucun délai affiché. Le HUD présente désormais deux jauges de PV, des délais Zone et Esquive distincts et les états à terre ou déconnecté. Les colonnes du HUD se repositionnent selon la hauteur du texte. Le bloc du partenaire est masqué en solo. `scripts/ui/hud.gd:57`, `scripts/ui/hud.gd:263`, `scripts/ui/hud.gd:278`. | Moyenne | Vérifier la lisibilité en solo et des deux côtés d'une session coop, aux deux tailles de texte. Tester la superposition avec un boss, le butin et les messages de relève. |
| Les délais sont déjà envoyés par l'hôte dans `zcd` et `dcd` et appliqués aux héros distants. Le HUD les lit dans ces compteurs. Le protocole reste en version 4. `scripts/heroes/hero.gd:432`, `scripts/heroes/hero.gd:469`, `scripts/net/net_sync.gd:34`. | Moyenne | Déclencher Zone et Esquive avec chaque joueur et observer les deux écrans jusqu'à la fin de la recharge. |
| Avant destruction, la relique sélectionnée présente désormais son nom et le résumé du catalogue sur deux lignes, comme l'offre. Le changement de sélection actualise l'aperçu. Les commandes haut/bas et la confirmation par maintien passent par le piédestal existant. `scripts/ui/hud.gd:371`, `scripts/progression/relic_defs.gd:46`, `scripts/world/reward_pedestal.gd:75`, `scripts/world/reward_pedestal.gd:122`. | Moyenne | Remplir cinq emplacements, comparer une offre et deux reliques sélectionnées au clavier puis à la manette, et confirmer en texte agrandi. |
| Le flash des factions et l'éclaircissement de déséquilibre suivent l'intensité commune. Le même réglage s'applique aux éclaircissements repérés sur les héros et au déséquilibre des autres ennemis. Les poses, les marqueurs et la teinte fixe des télégraphes restent visibles. `scripts/world/faction_unit.gd:524`, `scripts/visual/hero_art.gd:24`, `scripts/heroes/hero.gd:668`, `scripts/enemies/enemy.gd:422`, `scripts/enemies/enemy.gd:478`. | Moyenne | Comparer les modes normal, réduit et désactivé lors d'un coup direct, d'un déséquilibre et d'une préparation d'attaque. |
| Le placement `fond` réserve la paroi aux motifs plats autorisés. Les coudes, vannes, fanions, éléments de chaîne, anneaux, cadenas et sceaux physiques sont écartés de ce placement. Les motifs retenus reçoivent une teinte RVB de 0,46 et un alpha de 0,60. `scripts/world/decor_dresser.gd:18`, `scripts/world/decor_dresser.gd:86`, `scripts/world/decor_dresser.gd:137`. | Faible | Inspecter les parois peintes en J8 et contrôler la variété des placements de l'Escarpement avec la suite Décor existante. |

## Vérification

La relecture a porté sur les types GDScript, les classes du projet et les chemins d'affichage et de réplication. `git diff --check` est passé. Godot et les suites n'ont pas été lancés. La compilation sous Godot 4.7.2, le rendu à l'écran, la densité réelle des décors, la navigation à la manette et le comportement d'une vraie session réseau restent à vérifier.

La suite `tests/suite_hud_combat.gd` est branchée en dernier dans `tests/test_runner.gd:102`. Elle contrôle le bloc coop en s'appuyant sur un aller-retour de l'état du héros, son masquage en solo, les tailles et l'espacement, le contenu du remplacement, l'intensité du flash de faction et les motifs effectivement placés en fond sur les sites creusés.

Sur GitHub Actions, exécuter la suite complète. Pour isoler ces contrôles, ajouter le filtre du runner.

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_hud_combat.gd
```
