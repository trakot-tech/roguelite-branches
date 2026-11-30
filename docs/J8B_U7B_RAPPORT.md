# J8-b, unité 7b : « montagne creusée », aucune plateforme flottante (branche j8b-u7b, 29/11/2026)

`generated_routes` reste `false` par défaut ; J7 est inchangé ; aucune valeur de gameplay (vitesse, saut, dégâts) n'est modifiée.
Décisions du joueur appliquées (transmises par le directeur, à reporter dans `JOURNAL_DECISIONS.md` par lui) :
1. cartes « à la Dead Cells / Nine Sols » : montagnes creusées, b1 nettement plus vertical ;
2. « on est encore en mode plateforme, ça c'est à bannir » : AUCUNE plateforme flottante, sur a1 ET b1 (la contrainte « ne touche pas à a1 » est levée).

## 1. La règle, et son contrôle automatique
`SectorValidator.audit_masses(grille)` (statique, `scripts/terrain/sector_validator.gd`) refuse :
- toute cellule `ONE_WAY` dans la grille de base (les planches du PHÉNOMÈNE ne sont pas dans la grille : elles restent des tracés `phenomena`, hors règle) ;
- tout bloc de roche non relié au massif (cellules 4-connexes, bords de la grille = massif) de moins de **100 cases ou de moins de 6 rangées** (au-dessus : « masse entre galeries »,
  pilier d'une boucle de galeries, tolérée et comptée à part) ;
- tout dessus praticable (roche, deux cases libres au-dessus) dont l'épaisseur de roche sous les pieds est < 6 et qui forme : un rebord de moins de **2 cases**, un pont rattaché aux deux bouts de moins de **3 cases**,
  ou un rebord collé à une paroi par un seul bout et plus long que max(12, 3,5 × épaisseur à la racine) (6 plafonné), ou collé à rien.
Le validateur l'applique aux cartes sculptées (`solid_masses_only`, activé par le générateur, `generation_job` et `SectorBuilder.complete`) : une carte fautive est rejetée comme toute carte invalide.
Test : `tests/suite_j8b_u7b.gd` (cas fautifs refusés / cas valides acceptés / MassRules / 96 cartes du réservoir à zéro défaut / b1 profond / versions). Outil : `tests/j8_mass_audit.tscn`.

**Résultat sur le réservoir final : 96 cartes auditées, 0 défaut.** 788 « masses entre galeries » tolérées (≈ 8 par carte : les piliers de roche entre étages ; elles ne sont pas des plateformes mais une masse de ≥ 100 cases sur ≥ 6 rangées).
Mesure de départ (ancien réservoir v2, même contrôle) : 96/96 cartes fautives (a1 : 223 blocs détachés, 1 071 rebords trop minces ; b1 : ~9 blocs, ~16 rebords trop minces, ~3 rebords libres trop longs par carte).

## 2. Ce qui a changé dans le générateur (v10, ex v9)
- **`MassRules`** (`scripts/terrain/mass_rules.gd`, appelé dans `SectorGenerator._sculpt` à la place de `_drop_floating` pour a1/b1) : supprime les petits blocs détachés, épaissit les rebords/dalles minces (vers le haut si la hauteur libre le permet : le dessous, souvent une galerie, reste intact),
  raccourcit les rebords libres trop longs, puis ramène chaque repère (départ, sortie, ennemis, trouvailles, sources) au sol praticable le plus proche (`resnap_spawns`). Déterministe, sans hasard.
- **Corniches de puits** (`TerrainSculptor.ledge`, partagé a1/b1) : bout épais de 2 cases au lieu de 1 (`tip_thick`), écart entre corniches 6,0 rangées au lieu de 5,5 (`ledge_gap`). Mesuré : 2 cases sans changer l'écart = rendement 4-5/8 graines (le dessous du bout épaissi
  mord sur la hauteur libre du saut) ; écart 5,0 ou 4,5 = 0/8 ; écart 6,0 ou 6,5 = 8/8 (6,0 retenu). Aucune valeur de physique touchée : seule la géométrie des puits change.
- **b1 (`SculptBassesTerres`)** :
  - grille 108 rangées (120 pendant la mise au point), largeur de travail 1 400 (carte ≈ 850-1 000 cases) ;
  - **deux massifs « profondeurs »** (début et fin du pays, un relief de surface aléatoire en moins pour garder la taille) : plateau en haut (puits), **galerie de pied traversante (le chemin)**, puis **deux étages** de salles longues et planes,
    chacun relié à celui du dessus par DEUX puits (deux façons de monter/descendre = boucles), lanceurs en embuscade à l'étage 1 et 2. Soit 4 niveaux de sol (plateau, pied, étage 1, étage 2), ≥ 50 rangées de profondeur ;
  - ruines posées au sol : maisons et tours éventrées en murs maçonnés bâtis depuis le sol (marches), linteaux en simples silhouettes d'arrière-plan ; **l'arche effondrée est retirée** du tirage ; tablier de l'aqueduc : entier (pont de 3 cases au moins rattaché aux deux massifs)
    ou effondré (deux moignons collés aux massifs), massifs de l'aqueduc plus hauts (20-22) et collines pleines (19-25) pour que leurs voûtes soient de vraies masses ; enceinte : porte plus large pour rester une masse.
- `sector_plans.gd` : b1 `rows` 1 -> 2 (étiquette ; le sculpteur ignore cols/rows).
- Versions : générateur **v10**, réservoir **v3** (`manifest.res`), graines de repli regénérées (`SectorFallbacks`, a1 7770003-06, b1 7770000/02/04/06 : 4/4 valides dès l'essai 0).
  Les reprises « gen v9 » ne sont plus reconstruites (`SectorBuilder.rebuild` refuse une autre version) ; les reprises d'ancienne identité de réservoir (v2) retombent sur J7 comme prévu en 6b.
- Limite réseau `MapPool.NET_MAX_W` 1024 -> **1280** (des cartes b1 font jusqu'à ≈ 1 000 cases : 6 cartes sur 96 étaient refusées par le schéma de réception coop). À relire en revue croisée (netcode).

## 3. Rendement et réservoir
- Candidats : 160 par route (graines 300000-300159), **0 invalide sur 320** ; 160 grilles distinctes par route.
- Rendement du générateur (validation complète, 8 graines) : a1 8/8, 1,6 essai en moyenne (= avant) ; b1 8/8 en 1,2 essai (configuration intermédiaire) ; configuration finale b1 : 7 graines sur 12 valides dès l'essai 0.
- Sélection de 48 par route (farthest-point, comme en 6b) avec exclusion des cartes que le bot ne traverse pas : a1 `300103` et `300054`, b1 `300148` et `300050` (voir 4). Plus proche voisin min / médiane : a1 2,66 / 2,72 ; b1 2,54 / 2,66.
- Poids livré : `data/map_pool/` = **296 526 octets (290 Kio)** (v2 : 224 578). Hors export : `tests/map_pool_nav/` 9 928 661 octets (v2 : 6,26 Mo), dépôt Git seulement.
- `j8_pool_check` : **96/96** désérialisée = générée.

## 4. Les bots (aucune carte écartée sans trace)
`tests/j8_route_bot.tscn -- --plan=<p> --hero=<h> --cards=0-47`, réservoir final : **a1 sabreur 48/48, a1 mage 48/48, b1 sabreur 48/48, b1 mage 48/48.**
Premier jet : a1 sabreur 47/48 (carte 6 : équipe vaincue au combat à 40 s), a1 mage 47/48 (carte 0 : coincé devant un ennemi, vaincu), b1 sabreur 47/48 (carte 23 : vaincu), b1 mage 47/48 (carte 45 : coincé vers x = 760 avec 3 ennemis vivants).
Chaque carte a été écartée (`--exclude`, procédure de 6b) puis le réservoir resélectionné ; les 4 matrices ont été rejouées en entier sur le réservoir final.
**Non analysé** : pourquoi ces 4 cartes précises mettent les bots en difficulté (combat ou mouvement physique) : je n'ai pas trouvé de cause unique (2/96 par héros, soit ~2 %). Le rejeu physique complet du chemin
(`j8_chain_check`) n'a PAS été relancé sur le réservoir v3.

## 5. Boucles, chargement, suites
- `tests/loop_report.tscn -- --quick` (3 boucles sur 12 : Sabreur seul, Mage seul, coop ; chacune joue a1 puis b1, introduction surnaturelle, chef, sauvegarde relue) : **36 « ok », 0 échec, code de sortie 0** (rejoué sur le réservoir final).
- Chargement (`tests/j8_pool_timing`, 48 cartes par route, VM 1 vCPU, headless ; budget du plan : 2 s au pire) :
  | Mode | Route | médiane | p90 | pire |
  |---|---|---|---|---|
  | immédiat (décodage + habillage au chargement) | a1 | 451 ms | 590 ms | 970 ms |
  | immédiat | b1 | 1 237 ms | 1 516 ms | **2 489 ms** (2e mesure sur le même réservoir : médiane 1 270, p90 1 673, pire 1 888 ms) |
  | préparé au refuge | a1 / b1 | 11 / 22 ms | 13 / 29 ms | 23 / 47 ms |
  Préparation au refuge (3 mesures) : plus longue image médiane 46-52 ms, pire 74-153 ms (u6b : 80 ms). Aucun appel générateur / validateur / ReachSim pendant les mesures.
  **Le pire cas du mode « immédiat » de b1 oscille autour de 2 s (1,8 à 2,5 s selon la mesure : budget tenu en médiane et p90, pas toujours au pire)** (u6b : 1,12 s) : le coût d'habillage (`TerrainSkin`, hors de mon périmètre) croît avec l'air creusé ; j'ai ramené la grille de 120 à 108 rangées et retiré un relief de surface pour limiter la taille.
  Le chemin normal (préparation au refuge) reste à 47 ms. Web non mesuré (pas de navigateur) : estimation 2-4 fois plus lent.
- Suite hors ligne : **RESULTAT : 1072 ok, 0 echec(s)** (cible ≥ 1054 ; 18 contrôles ajoutés par `suite_j8b_u7b`). Premier passage : 4 échecs (graines de repli périmées ×2, schéma réseau 90/96 et transfert de grille coop b1 : même cause, la largeur) corrigés.
- Suite réseau : **RÉSULTAT RÉSEAU : TOUT PASSE**.

## 6. Captures (7 PNG, `docs/media_j8b/`)
- `u7b_b1_avant_plan.png` / `u7b_b1_apres_plan.png` : grille de la carte 0 de b1 avant (rose = ce que la règle refuse : arches, voûtes minces, planches) et après (deux massifs creusés sur 3 niveaux).
- `u7b_a1_avant_plan.png` / `u7b_a1_apres_plan.png` : idem pour a1.
- `u7b_b1_apres_01_entree.png`, `u7b_b1_apres_03_trouvaille.png`, `u7b_a1_apres_03_ennemis.png` : en jeu (habillage actuel, `tests/j8_dressed_shots`). Les « avant » en jeu sont ceux de l'unité 7 (`u7_j8_*`).
Outil de dessin de grille : `tests/j8_map_png.tscn` (`--route --pool|--seeds --crop --scale --raw --diff`).

## 7. Ce qui n'a PAS été vérifié / limites
- **Variété perçue et « lisibilité » des zones de combat : aucun humain n'a joué.** Les chiffres (profondeur, boucles, chemin de 550-700 cases) ne remplacent pas un avis du joueur.
- b1 reste plat entre ses deux massifs (plaine, village, aqueduc, tour) : « nettement plus vertical » est tenu par les deux massifs de 4 niveaux, pas par toute la carte.
- Les piliers de roche entre étages (788 « masses entre galeries » ≥ 100 cases) sont tolérés : le seuil (100 cases, 6 rangées) est MON choix, à valider.
- Le rejeu physique complet (`j8_chain_check`), la preuve physique du phénomène (6b) et les 12 boucles complètes (seulement 3 en `--quick`) n'ont pas été relancés sur v3.
- Les planches du phénomène (empreinte) restent des planches ONE_WAY temporaires hors grille de base : jugées hors de la règle (intro surnaturelle imposée) ; à confirmer par le joueur.
- Le Web (export, coop invité) n'a pas été testé ; seules la suite hors ligne et la suite réseau l'ont été.
- Rendement : en configuration finale ~58 % des tentatives b1 passent dès l'essai 0 (échantillon de 12) ; les causes de rejet restantes (poche, piège exigeant, lanceur sans appui) n'ont pas été étudiées une par une.

## 8. Fichiers
Modifiés : `scripts/terrain/{sector_validator,sector_generator,generation_job,sector_builder,sector_plans,sector_fallbacks,terrain_sculptor,sculpt_basses_terres,map_pool}.gd`, `data/map_pool/*` (manifest v3 + 96 cartes), `tests/map_pool_nav/*`,
`tests/{test_runner,suite_j8b_resume,j8_gen_report,j8_find_fallbacks}.gd`. Nouveaux : `scripts/terrain/mass_rules.gd`, `tests/suite_j8b_u7b.gd`, `tests/j8_mass_audit.*`, `tests/j8_map_png.*`, `tests/j8_try.*`, 7 captures.
Pas de `class_name` ajouté (le cache de classes n'est pas régénérable ici : `godot --import` ne se termine pas sur cette VM) : `MassRules` est un `preload`.
