# J8 — Refonte de la génération et du level design : audit, outils, conception

Date : 2026-11-22. Sauvegarde : `../roguelite-branches_sauvegarde_avant_J8_2026-11-22/`.
Version de référence fonctionnelle conservée : `../roguelite-branches_build_PC_J7_reference_2026-11-22/`.

## 1. Audit de l'existant (J7)

| Domaine | Constat | Conséquence pour J8 |
|---|---|---|
| Secteurs (`scripts/run/sector_defs.gd`) | Dictionnaires écrits à la main : un sol plat (`solid`) + des **plateformes flottantes** (`platforms`, planches de 8 px). | C'est exactement le modèle à abandonner (« salles rectangulaires + plateformes flottantes »). |
| Collisions (`test_arena.gd` `_add_block`) | Un `StaticBody2D` + `RectangleShape2D` par rectangle ; planches en `one_way_collision`. | Réutilisable tel quel : le nouveau terrain fournit des rectangles **fusionnés** (sols d'un seul tenant, pas de jointure sous les pieds). |
| Validateur (`run_graph.gd`) | Graphe de surfaces + portée théorique des sauts ; **ignore murs et plafonds** (valable seulement pour des planches dans le vide). | Inadapté à une architecture de murs/plafonds : remplacé, pour les secteurs générés, par une **simulation du déplacement réel**. Le niveau « graphe » (deux sorties, convergence, géographie) reste valable. |
| Bots de test (`hero_bot.gd`) | Naviguent sur le graphe de surfaces de `RunGraph`. | À brancher sur le graphe du nouveau validateur (mouvements rejouables). |
| Phénomène (`imprint.gd`, `phenomena_defs.gd`) | Efface/ajoute des planches repérées par leur **rectangle** exact. | Nouveaux tracés liés aux modules ; validation des deux états avec le nouveau validateur. |
| Conflit (`conflict_director.gd`) | Positions écrites en dur au carrefour (sol à y = 320, guetteur (890, 264)). | Le carrefour reste un **site fixe** : on l'habille en terrain en conservant ses surfaces de bataille. |
| Ennemis | Grunt : rayon « sol devant » + `is_on_wall` (compatible murs/bords) ; lanceur : ligne de vue par rayon (les murs bloquent). | Compatibles ; points d'apparition choisis parmi des marqueurs de modules. Risque : attaque au corps à corps à travers un mur mince → murs ≥ 2 cellules (16 px). |
| Réseau (`net_sync.gd`) | L'invité reconstruit la géométrie depuis la définition **statique** du secteur. | Un secteur généré doit transmettre sa **graine** (et le n° de tentative + une empreinte) ; l'invité reconstruit la même grille, y compris après reconnexion. |
| Sauvegarde (`save_store.gd`, point de reprise) | Stocke l'identifiant du secteur et l'entrée. | Ajouter l'identité de génération (graine, tentative, empreinte) ; la graine dérive du monde et du n° d'expédition. |

## 2. Outils de Godot 4.7.2 étudiés

- **TileMapLayer / TileSet** (vérifié par l'API de la 4.7.2) : `rendering_quadrant_size`, `physics_quadrant_size`, polygones de collision par tuile, couches de données personnalisées, **terrains** (`set_cells_terrain_connect`), **motifs** (`TileMapPattern`).
- Choix retenus :
  - **Habillage** = `TileMapLayer` (rendu par quadrants, mise à jour localisée possible) avec un `TileSet` d'atlas 8 px **généré par le code** (provisoire). Les décors définitifs fourniront un vrai atlas (idéalement un jeu de terrain « 47 tuiles » ou un découpage par quarts) sans toucher aux données.
  - **Collisions** = rectangles fusionnés construits depuis la grille logique, **pas** les collisions par tuile : des carrés de 8 px côte à côte créent des jointures où un `CharacterBody2D` peut accrocher, et le validateur doit simuler exactement la même géométrie.
  - **Terrains Godot** : réservés au futur atlas définitif (règles de raccord) ; aujourd'hui le choix de tuile est calculé (4 voisins + profondeur), déterministe et rapide.
  - **Motifs** : piste pour éditer plus tard les modules dans l'éditeur ; le format ASCII actuel reste lisible, comparable et versionnable.

## 3. Génération hybride

1. **Données logiques séparées de l'habillage** : `TerrainGrid` (cellules de 8 px : roche, vide, planche traversable, ronce ; matière roche/maçonnerie ; appuis visuels ; fond ciel/grotte). Tout en dérive : collisions, validation, habillage.
2. **Modules conçus à la main** (ASCII) avec des **prises** normalisées sur leurs bords (latérales bas/mi/haut ou sol/tunnel, verticales larges). Bords réécrits à l'assemblage (roche sauf prises utilisées).
3. **Plans** (`sector_plans.gd`) : taille, entrée, sortie, **repères à place fixe** (géographie reconnaissable : pied de la paroi, grotte de la source, sommet ; falaise d'entrée, aqueduc, tour), nombres d'ennemis/trouvailles/soins identiques à J7.
4. **Assemblage selon une graine** : chemin principal, boucles (itinéraires alternatifs), détours ; choix de modules compatibles (types de prises cohérents entre voisins, pas de répétition immédiate) ; variations locales (`?`, `!`), érosion **hors de l'enveloppe de déplacement**, nettoyage des miettes de roche.
5. **Validation** par simulation du déplacement réel ; sinon tentative suivante (déterministe). Les modules eux-mêmes passent un **banc d'essai** (tous sous-ensembles de prises, tous types, marqueurs atteignables).

### Règles de conception (vérifiées)
Bords de 2 cellules ; marches ≤ 5 rangées, écarts ≤ 5 colonnes ; 4 rangées libres au-dessus de tout appui ; rien au-dessus d'un appui qu'on doit quitter en sautant ; pas d'obstacle à l'embouchure d'un couloir (plafond de 48 px) ; 2 colonnes libres au pied d'un couloir ; appui de départ au milieu sous une prise haute, corniches d'arrivée sur les côtés sous une prise basse ; planches ancrées à un mur ou portées par un appui visible ; vue de côté : tout obstacle posé au sol reste franchissable d'un saut.

## 4. Validateur (`reach_sim.gd`, `sector_validator.gd`)

- Simulation image par image (60 Hz) des règles de `Hero._process_move` : accélérations sol/air, gravité ×1,5 en chute, ×2,2 au relâchement du saut, chute max, corps 12 × 28 px, planches traversables par-dessus, descente à travers une planche. Paramètres lus dans `HeroData`.
- Graphe d'appuis : marche, chutes, descentes, sauts (élan ou arrêt, maintien long/court, contrôle aérien différé).
- Contrôles :
  - chemin sans ronces et **robuste** (rejoué à 120 et 135 px/s) ;
  - aucune poche (depuis tout appui atteignable, la sortie l'est) ;
  - ennemis, perchoirs et trouvailles atteignables ; soin atteignable sans ronces ;
  - planches ancrées ; pas de roche flottante ;
  - mesures : hauteur libre minimale, cases contournables, voie parallèle.
- **Fidélité mesurée** (`tests/j8_physics_check.gd`) : un vrai `Hero` rejoue les mouvements simulés avec les collisions du jeu.

## 5. Intégration prévue (J8-b)

- `SectorBuilder` : produit, pour un secteur généré, une définition **compatible** avec le reste du jeu (rectangles fusionnés, planches, ronces, entrées, sorties, emplacements), plus la grille pour l'habillage.
- Graine = f(graine du monde, n° d'expédition, secteur). Génération **au chargement**, ou en tâche de fond pendant le refuge (données pures, sans nœuds). Aucune génération par image ; une modification de terrain (phénomène) ne met à jour que les cellules concernées.
- Coop : l'hôte envoie {plan, graine, tentative, empreinte} dans les méta-données du secteur ; l'invité reconstruit sans revalider et compare l'empreinte (repli : envoi de la grille).
- Sites fixes (refuge, carrefour, repaire) : habillés en terrain **en conservant leurs surfaces de jeu** (conflit et chefs calibrés) ; les plateformes restantes y deviennent des corniches ancrées ou des passerelles suspendues visibles.
