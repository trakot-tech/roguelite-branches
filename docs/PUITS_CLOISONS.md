# Puits « Cloisons » — intégration É1+É2

Source : prototype autonome de GPT de Bobby (handoff 2026-12-17), repris sans son contrôleur ni son acteur.

- Données : `data/puits_cloisons/coupe.json` (segments `[a, b, normale vers l'air]` + polygones d'air `tunnels`),
  décalées de (+96, +108) par rapport au prototype. Chargeur : `scripts/run/puits_cloisons.gd` (`PuitsCloisons`).
- Visuels : `art/decor/puits_cloisons/` (roche 2512×1256 en (0,0), accessoires). Dessin : `scripts/visual/puits_cloisons_decor.gd`.
- Branchement : `TestArena.load_sector(&"puits_cloisons", "chute"|"retour")` (par code/tests ; pas encore relié au Refuge ni à la Forêt).
  Un seul `StaticBody2D` (couche `Combat.WORLD_MASK`), un `SegmentShape2D` par face. Caméra limitée à la carte.
- Tests : `tests/suite_puits_cloisons.gd`.

## Retouches de géométrie (coordonnées prototype)
Les vrais héros ont `floor_max_angle` 60° : toute face montante entre 0,5° et 62° serait un sol glissant.
- (882,703)→(875,691) 57,4° ; (1356,692)→(1347,677) 59,2° ; (99,797)→(83,768) 61,4° ; (1273,429)→(1282,445) 61,3° :
  un point déplacé de 3 px au plus (≈ 2,7 px × 1,3 px), les faces voisines suivent (≥ 66°).
- (214,467)→(180,512) 52,9° : un déplacement de 3 px ne suffit pas (56° au mieux). Remplacée par un escalier de six faces
  (marches verticales de 15 px et paliers plats de 11 px, taillés dans la roche, écart maximal ≈ 7 px) : 674 → 679 segments.
- La normale des faces déplacées est recalculée ; les polygones `tunnels` (connexité seulement) ne sont pas retouchés.

## Non fait
- Eau (y 529, x 322–495) : décor animé seulement ; pas de ralentissement ni d'éclaboussure liée aux héros (`PuitsCloisons.WATER` et
  `PuitsCloisonsDecor.splash` sont prêts pour un branchement).
- Corde (x 2231) : dessinée seulement, aucune mécanique d'escalade.
- Pas de PNJ, ennemis ni butin ; fiches `.import` des images non générées (Godot non lancé sur la VM).

## Parcours réel (17/12) : Refuge -> Cloisons -> Forêt
- Entrée : porte `exit_a` du Refuge (provisoire) -> `TestArena._enter_puits_by_fall()` (fonction unique, que le futur trou du Refuge appellera), entrée « chute » (haut du conduit, vitesse de chute non conservée), run["biome"] = Puits, `run["cloisons_version"] = 7`.
- Sortie : seuil physique `PuitsCloisons.THRESHOLD_FORET` au bout de la margelle est (le mur de roche ferme la margelle à x 2380 : le seuil est à x 2356–2378). Toute l'équipe présente doit y être ; aucune touche. Les Puits sont alors marqués « traversés » (`completed_biomes`), arrivée dans `foret_entree` (entrée « arrival »).
- Graphe : plus de Puits -> Retenue ; `WorldGraph.BOSSLESS` = Puits : le Geôlier n'est exigé ni pour sortir ni pour la Retenue (celle-ci demande Crêtes + Forêt). Retirer les Puits de `BOSSLESS` quand un boss existera. Un biome sans boss n'est jamais proposé s'il ne mène nulle part (`_leads_somewhere`).
- Anciennes sauvegardes : sans `cloisons_version`, l'expédition reste dans l'ancien plan des Puits (inchangé, versions 1–6) : aucune migration. Reprise Cloisons : épingle version 7 + empreinte, arrivée « eau » (sol), refusée sinon.
- Plan historique : `WorldGraph.room_start` et `TestArena.cloisons_route` (ROUTE_HISTORIQUE, `historical_puits_default`, essais `net_test`, fumée d'export) le conservent pour tests et robots.
- Non fait : robots (`fumee_export`, puits_publics) sur Cloisons ; carte du monde coop vers les Puits refusée.

## Cloisons trop fines pour être vues (18/12)
Trois cloisons de roche de 2 à 3 px séparent deux galeries sans que la roche peinte les montre (le héros marchait en plein vide) :
x 886–926 et x 1023–1096 (sol y 822, plafond y 824), x 1538–1609 (sol y 821, plafond y 824). Collision inchangée (parcours intact) ;
`PuitsCloisonsDecor.THIN_LEDGES` dessine une dalle de roche provisoire dessus. À repeindre dans le fond peint à terme.
