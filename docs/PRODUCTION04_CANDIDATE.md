# Plan d’allumage Production 04 · CB-20261213-08

Base privée `7c30f5c01a59e5a499aa1b2491a1665afb5352bc`. Proposition au Conseil, **pas** un feu vert de publication et **pas** une modification des décisions [V] de Timothy. Point de départ : [matrice CB‑12](https://github.com/trakot-tech/roguelite-branches-dev/blob/1b7b1c00fa09e9b3e1e8760af9d52fda358539c6/coordination/collaboration/MATRICE_SORTIE_P04.md), actualisée avec les preuves CB‑02 à CB‑07 et les sources de ce SHA. Le [run intégré exact](https://github.com/trakot-tech/roguelite-branches-dev/actions/runs/49080743521) a échoué sans étape visible dans les deux jobs : cause inconnue, pas de vert global.

## Décision proposée

| À allumer dans le pilote Web isolé | À laisser coupé | À décider par Timothy avant de l’allumer |
|---|---|---|
| Les 10 réglages déjà actifs dans l’essai combat Web : combos et finisseurs des trois héros, B05/M06, M02/M03/M05. Les réutiliser sans changer leurs effets ni les ouvrir sur PC/ENet. | Préparation légère ; mémorisation/poulie G02/G05 ; G04 natif et ses contournements Web ; secours et protocoles Organica ; tests de performance portes ; climat et carnet G07 ; tout lot sans preuve adaptée. | G01 fait repartir un autre membre vivant après une victoire, alors que le choix [V] du 30/11 prévoit le même membre jusqu’à la défaite. Ne pas l’activer implicitement. |
| G10 réduit au correctif déjà audité : supprimer un doublon de nom de boss et rendre visible la confirmation définitive d’une relique dans un HUD surchargé. Il reste expérimental sur le Web et ne change ni l’acte ni la police. | G08 pilotes pas intégrés à ce SHA ; G09 migre au chargement de la candidate, sans usage gameplay et avec la recette navigateur encore à faire ; pas de préparation du coup léger, d’extensions B04/GF non intégrées ni de rééquilibrage global. | Les changements de présentation définitifs ou de règles de jeu qui dépassent ce périmètre : maquettes du Refuge, compromis confort/spectacle qui changent la lisibilité, choix de finisseurs et de progression non validés. |
| Les états natifs sans interrupteur restent comme ils sont ; cela ne signifie pas que leurs lots sont complets. | PC, ENet et l’essai Organica ne sont pas inclus dans le point d’allumage. | Le nom et le périmètre de la sortie si du contenu est différé. Cette tranche ne devrait pas être publiée sous « Production 04 complète ». |

## Inventaire effectif

| Interrupteur / entrée réelle | Lot | Effet joueur et état à la base |
|---|---|---|
| `SabreurKit.pilot_p04`, `MageKit.pilot_p04`, `FaucheuseKit.pilot_p04` | B02/B03 | Enchaînements d’essai, rapides/lourdes et branches prises en compte par chaque kit. **ON Web** par CombatPreview, défaut natif OFF. |
| `SabreurKit.pilot_b04`, `MageKit.pilot_b04`, `FaucheuseKit.pilot_b04` | B04 | Finisseur de voie après le préfixe requis, sans forcer une voie non déverrouillée. **ON Web**, OFF natif. |
| `SabreurKit.pilot_m02` | M02 | Lourde mise en mémoire en fin d’action et ordre C/T mieux respecté. **ON Web**. |
| `SabreurKit.pilot_m03` | M03 | Petit déplacement au sol sur des coups sélectionnés, borné par terrain. **ON Web**. |
| `FaucheuseKit.pilot_m05` | M05 | Petit pas sur Guillotine non chargée ; chargée et Mage inchangés. **ON Web**. |
| `EnemyTactics.pressure_pilot` | B05/M06, pas GF visuel | Les trois bêtes s’alternent et cherchent les côtés opposés ; ce n’est ni tout le bestiaire ni les boss. **ON Web**. |
| `SabreurKit.pilot_windup` | B02/GF | Préparation de la frappe légère, pouvant changer sa réponse. **OFF partout par défaut**, pas allumé par CombatPreview. |
| `TestArena.p04_fresh_rotation` | G01 | Relève des héros vivants à la fin de certains résultats. **OFF**, pas de branchement public. |
| `TestArena.p04_world_memory` | G02/G05 | Mémoire/reçu de poulie et poste des Crêtes. **OFF**, pas de branchement public. |
| `--p04-g04-puits`, champ épinglé `p04_g04_descente` | G04 | Variante Descente Puits, profil isolé, même géométrie des deux côtés et reprise au seuil. **OFF**, natif volontaire uniquement, donc pas allumé ici. |
| `TestArena.p04_climate`, `TestArena.p04_landmarks` | G07 | Climat léger, repères et carnet personnel. **OFF**, pilotes de test. L’état météo n’est pas prouvé synchronisé pour l’invité ni à jour après tous les changements de réglage. |
| `--p04-g09` | G09 | Migration contrôlée d’un profil au chargement (outil de copie toujours disponible), extension versionnée. **OFF** par défaut ; CLI natif ou bouton Web de la candidate. |
| `--p04-g10-hud` → `Hud.p04_readability_trial` | G10 | De-duplication du boss et lisibilité de l’offre irréversible. **OFF**, natif seulement sur la base ; exposé ici uniquement dans la candidate Web. |
| `--gate-visual-dirty` | Hors P04, CB‑07 | Redessin par changement visuel, résultats de seuil identiques ; appariement de captures. **OFF**, natif ; ne pas compter comme allumage P04. |
| `--coop-rescue-trial`, `--coop-biomes-trial`, `--organica-trial`, `--organica-split-trial`, `--organica-mirror-trial` et bouton Web Organica | Cibles/essais distincts | Drapeaux de transport/essais et bouton Web déjà dans sa propre voie. Aucun n’est pris comme interrupteur P04 à ouvrir. |
| B00, B01, B06, G00, G03, G06, G08, M01, M04, GF00–07 | Pas d’interrupteur de sortie dédié vérifié | Certains contrôlent, documentent ou testent ; d’autres sont incomplets. Ne pas confondre un pilote mécanique sous B/M avec l’intégralité des effets GF. |

## Bouton, repli et recette

Dans l’export local, `?production04=1` expose **Essayer Production 04 (candidats solo)**. Ce bouton est séparé du jeu normal et de l’essai Organica. Une seule classe `Production04Preview` contient la sélection et la coupure globale : enlever la requête, passer à `production04=0` ou mettre `ENABLED=false` retire la candidate. L’essai combat Web existant conserve ses réglages de référence. Les parties manuelles candidates vivent dans `user://production04_web_candidate` ; la fumée utilise un monde temporaire séparé. Aucun dossier ordinaire ni Organica n’est remplacé.

```bash
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_production04_preview.gd
out=$(mktemp -d)
godot --headless --path . --export-release "Web" "$out/index.html"
preuve=$(mktemp -d)
python3 tools/recette_production04_web.py "$out" "$preuve" --live
# Témoin séparé, uniquement après la recette ON :
python3 tools/recette_production04_web.py "$out" "$(mktemp -d)" --off-baseline --live
```

La fumée démarre dans la scène réelle depuis le menu, emploie les intentions d’un bot et les vraies portes. Attendus : les 11 drapeaux constatés dans le moteur, `Refuge → Entrée → Cachot → Descente → Antre → Sortie → Refuge`, Geôlier vaincu, bilan `fin_contenu`. Pas d’affirmation de jeu humain ni d’expédition complète jusqu’au Veilleur. Ne pas utiliser `historique=1` qui ramène à d’autres routes. Chromium et Playwright requis ; le script sert seulement les dossiers locaux sur loopback.

À rejouer par Claude sur **un même SHA**, OFF natif témoin puis drapeaux ON dans un **harnais ENet jetable explicite** (aucun allumage réseau livré ici) :

- Combats, #64 Mage F4 (latence 100/150 ms + pertes, sans contourner l’horloge de charge), Sabreur C/T/charge/riposte, Faucheuse CTT/charge ; comparer ordre/rejeu et coups réellement émis, pas juste une pose.
- V4 #48/#49/#60 : passages, secours ordinaire, hôte/invité, Puits/Crêtes/Forêt et premier boss ; B05/M06 : cas de vraie tenaille sur compositions et terrain distincts.
- Stabilité #36/#65 PNJ, #57–59 coupure/reprise/reçu, #76 secours. Si un jour G04 est dans la cible : profil/jeton correct, refus avant seuil, vraie relance en salle, et duo 20/20 des baselines 80 et 100 ms. Les scénarios Organica servent à prouver l’isolement, pas à l’allumer.
- Bloquer sur le vrai code de sortie de toutes les suites, conserver traces, SHA, tentative CI, mode et configuration ensemble. Manette physique et session humaine distinctes.

## Reste avant « complète », par lot

| Lot | Ce qui manque sur la cible annoncée |
|---|---|
| B00 | Comparaison avant/après sur chaque cible, latence, appuis et pose réelle ; pas seulement mannequin. |
| B01 | Rendre preuve du contrat bloquante, identité des actions, rejeu, ordre, transport à RTT/perte. |
| B02 | Sabreur : charge/riposte/angles/mur/air et entrées à l’impact en réel à deux ; windup à arbitrer séparément. |
| B03 | Mage et Faucheuse : visée, C puis T invité, maintien C, Guillotine et parité des crédits/defenses sur le candidat. |
| B04 | Branches et contacts réellement animés : on n’a ni les 12 styles ni les 81 repères en jeu attestés. |
| B05 | Tenaille sur trois compositions distinctes, murs/corniches et deux héros ; pas de preuve tous ennemis. |
| B06 | Une seule matrice verte au SHA de publication, reprise/profil, solo/coop, réseau, confort et règle de retour OFF. La fumée courte n’est qu’une étape. |
| G00 | Figer SHA, manifestes, ressources nécessaires et contrat de staging. |
| G01 | Arbitrage [V] relève des vivants, ensuite survivant/chute/panne sur anciens profils, sans double relève. |
| G02 | IndexedDB : attente, remplacement durable et reprise, écriture avortée/ancienne rejetée, absence de double reçu. |
| G03 | Deux trajets réels au marchand, stock et gains de deux profils, revisite sans crédit double ; ne pas changer les prix sur une hypothèse. |
| G04 | Le pilote natif et l’accord invité ont des preuves ciblées. Il manque sa portée Web, ses autres tronçons et leurs reprises réelles ; la niche seule n’est pas tout le lot. |
| G05 | Vraie rencontre de poulie en Crêtes avec hôte/invité, appui/refus, repli, durabilité puis reprise ; autres puzzles non livrés. |
| G06 | #36/#65/#76 et déconnexion pendant secours/choix, sur le même SHA intégré et profils séparés. |
| G07 | Deux repères ne font pas un carnet complet. Raccords, Présence, séparation de profils, réglage climat live et commandes réelles. |
| G08 | Faune/Refuge/PNJ raccordés et bornés, pas de conflits réactivés, preuves de non-duplication et de reprise. |
| G09 | Migration locale des anciens profils au chargement de la candidate, sauvegarde exacte vérifiée, une seule fois ; aucune formule de jeu ajoutée. Validation Windows et navigateur réel à faire. |
| G10 | Correctif ponctuel et mesures natives, pas une recette Web générale. Pause, focus/commandes, vrais appareils et largeurs, décision esthétique globale du Refuge. |
| M01 | Identité d’événement et rejeu stables sur ENet, avant toute nouvelle refonte. |
| M02 | Ordre C/T et alternatives chez les trois héros, cancel/défenses et réseau ; le seul Sabreur Web ne suffit pas. |
| M03 | Pas Sabreur contre mur/air et parité contrôles, latence et animation sur vrai parcours. |
| M04 | Prouver d’abord une fuite ou un défaut d’invulnérabilité, puis vérifier [V] confort/danger ; pas de correctif préventif. |
| M05 | Guillotine sous charge, interaction au mur et latence ; pas de déplacement ajouté au Mage sans raison. |
| M06 | Tenaille in-game observée par composition et par vue, avec contrôles négatifs et lisibilité. |
| GF00 | Baseline sensorielle A/B et provenance exacte, pas seulement traces mécaniques. |
| GF01 | Identité/déduplication des effets confirmés entre pairs, ne pas refaire les effets sur prédiction. |
| GF02 | Locomotion et défense avec vraie manette, A/B des trois héros, traces de non-régression. |
| GF03 | Clips réels, transitions et 12 identités raccordés au gameplay, coût de production clarifié. |
| GF04 | Mix/sons/effets confort sous charge ; 54 WAV en dossier ne prouvent pas leur intégration ni les réglages. |
| GF05 | Lisibilité des réactions visuelles sur même IA/graine, conserver avertissements dans une tenaille réelle. |
| GF06 | Recette avant/après avec effets OFF/ON, crédits, délai, réseau et classes. |
| GF07 | Feu vert d’activation explicite après retours humains et gates précédentes ; une transmission de pack n’est pas un feu vert. |
