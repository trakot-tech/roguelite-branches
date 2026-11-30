# J8-b, unités 8 à 10 : sites fixes creusés (branche j8b-u8, 29/11/2026)

`generated_routes` reste `false` par défaut ; J7 est inchangé ; aucune valeur de gameplay (vitesse, saut, dégâts, chefs) n'est modifiée.
Décisions [V] appliquées : montagne creusée « à la Dead Cells / Nine Sols » ; aucune plateforme flottante.

## Résultat par lieu

| Lieu | État | Commit |
|---|---|---|
| Refuge (u8) | FAIT | a6bbb11 |
| Carrefour (u9) | FAIT | a05a32a |
| Repaire (u10) | FAIT (branche `j8b-u10`) après arrêt puis décision [D] du directeur (deux gradins, plateforme centrale supprimée) | voir `git log j8b-u10` |

## Mécanisme commun : `SiteDug` (`scripts/terrain/site_dug.gd`)
- Grilles d'AUTEUR déterministes : on part d'un massif plein, on creuse (halls à profil de voûte, gradins pleins). Aucun hasard.
- `SiteDug.def(id)` rend une définition de secteur (mêmes clés que `SectorDefs`) dont `solid` vient de `TerrainGrid.merged_rects` (cadre invisible
  de 64 px compris, comme les cartes générées), `platforms` est vide, `terrain` porte la grille (habillage `TerrainSkin`, navigation `ReachSim` des bots).
- Utilisé quand les routes générées sont actives : le refuge suit `generated_routes` (c'est lui qui épingle `run.map_mode`), les autres sites suivent
  `map_mode_j8()` (mode épinglé de l'expédition). Réglage de repli `dug_sites_enabled` (vrai par défaut) : faux = rectangles J7 (puis habillage visuel
  de l'unité 7 si `site_skin_enabled`). `SectorDefs.SECTORS` n'est jamais modifié (test).
- Carte FIXE, une seule version. Identité `{p: "site:<id>", c: empreinte, v: 1}` dans `current_gen`. L'empreinte couvre la grille (cellules, fond, matière,
  supports), l'origine, les entrées, les sorties, les placements fragiles/boss/sources.
- Coop : l'hôte annonce l'identité dans l'instantané (flux existant) ; l'invité reconstruit la grille localement (`_client_site_def`) et compare
  l'empreinte ; sinon chargement en ERREUR claire (aucun terrain jouable, héros figé, « Carte de ce lieu différente de celle de l'hôte »), sans passage
  par J7. Aucune grille n'est demandée pour un site fixe (l'hôte refuse `_rpc_request_grid` d'un site). L'hôte attend la confirmation de carte de l'invité
  comme pour les cartes générées (`_guest_gated`).
- Reprise : `_forced_gen` n'est consommé pour un site que s'il porte l'identité de ce site (empreinte et version vérifiées) ; sinon alerte et site J7 ;
  une ancienne reprise sans identité de site reste J7. (Le refuge n'est jamais repris : comportement existant.)
- `ConflictDirector.start(state, actors, layout)` : paramètre optionnel `{lookout, escape_x}` ; vide = constantes J7 (J7 identique).

## u8 — Refuge
- Alcôve habitée : nef 960 x 360 (120 x 45 cellules) creusée dans la montagne, voûte haute au centre qui se resserre vers la sortie B ; tout l'air de la
  nef a le fond CIEL, donc le fond peint du refuge (cabane, grand arbre, campement) est visible dans l'alcôve, cadré par la voûte et les gradins.
- Sortie A en corniche : dessus à y 152 (x 0 à 176), atteinte par trois gradins pleins de 56 px collés à la paroi (y 264, 208, 152), comme les trois
  plateformes de J7 (même pas de 56 px). Sortie B au sol, y 320, dans le couloir qui se resserre à droite.
- Mêmes coordonnées : point de retour `home` (480, 320), sorties A (30, 92, 40, 60) et B (905, 260, 40, 60), cadre 960 x 360, bornes de caméra. Aucun
  autre point d'interaction n'est posé par le refuge dans le code (changement de héros : touche Tab, sans zone ; pas de piédestal ni de réserve au refuge).
- Contrôle : `audit_masses` à zéro défaut ; aucune cellule `ONE_WAY`.

## u9 — Carrefour
- Grande nef 1104 x 720 (138 x 90 cellules ; 1104 au lieu de 1100 car la grille est en cellules de 8 px), haut y -360, voûte, pendentifs rattachés à la
  voûte, fond sombre (paroi de grotte) derrière le combat. Le sol de bataille (x 240 à 1056, y 192 à 320) est entièrement dégagé (test : 0 cellule
  occupée), plus libre qu'en J7 où des planches flottaient à 56 px au-dessus.
- Ouvrages ancrés (maçonnerie) : cinq gradins de 56 px collés à la paroi ouest (y 264, 208, 152, 96, 40). Arrivée A inchangée à (170, 208) sur le
  deuxième gradin, avec vue sur la bataille (test de lignes de vue sur les têtes des combattants, x 400 à 1040, et sol de bataille dans le cadre de la caméra).
- Arrivée B au sol : (1024, 320), au lieu de (1040, 320) : reculée de 16 px pour que le second héros (+24 px) ne naisse pas dans le gradin est.
- Accès au Repaire depuis les deux entrées : la porte du Repaire passe de (530, -20) à (4, -20, 40, 60), au sommet du gradin ouest. JUSTIFICATION : la
  « structure centrale » de J7 (empilement de planches de x 480 à 660) est au milieu du champ de bataille ; une masse ancrée à cet endroit couperait
  le sol sur lequel marchent les assaillants (x 470) et les porteurs (x 640 et au-delà). Le gradin ouest est à gauche de la réserve (x 300) et des
  défenseurs (x 254). Depuis B, l'équipe traverse le sol de bataille comme en J7 (la structure centrale de J7 était déjà atteinte depuis le sol).
- Guetteur : sa passerelle flottante (820 à 960, y 264) devient un gradin collé à la paroi est (x 1064 à 1104, dessus à y 264) ; poste (1084, 264) ;
  les porteurs s'échappent à son pied (`escape_x` 1048 au lieu de 1084). Il reste atteignable depuis l'arrivée B sans quitter le sol de bataille (test ReachSim).
- Bataille des factions : `conflict_director` et `faction_unit` inchangés ; seuls le poste du guetteur et le point d'évasion sont lus dans la définition.
  Mesuré : mêmes 10 unités placées aux mêmes endroits, même vainqueur, mêmes pertes (1 assaillant, 2 défenseurs) et même durée (17 s) en J7 et en J8,
  toutes les unités sur le sol y 320, guetteur sur son gradin y 264.
- Coop : scénarios 33 et 34 de `tools/run_net_tests.sh` (voir plus bas).

## u10 — Repaire (et `chef_puits`, `chef_cretes`)
Premier passage (branche `j8b-u8`) : arrêt, car la plateforme centrale (x 200 à 440, y 214) ne pouvait être de la roche rattachée qu'en formant un toit sur
le sol de combat (volée du Puits : apex y 239 contre le sol, y 186 contre une plateforme ; saut 66 px + corps 28 px ; dalle ou pont : 56 à 80 px de
dégagement) ou en coupant le sol. Décision [D] du directeur : supprimer la plateforme centrale, poser deux gradins pleins aux parois. Appliqué :
- Chambre basaltique 640 x 360 (80 x 45 cellules), voûte à y 40 au centre et 80 sur les bords. Gradin ouest (dessus y 264 sur x 0 à 96, puis 216 sur x 0 à 48),
  gradin est (dessus y 264 sur x 520 à 584, puis 216 sur x 584 à 640). Aucune planche, `audit_masses` à zéro défaut.
- Apparition (60, 264) sur le gradin ouest (au lieu de (60, 320)), pour le Repaire (`from_carrefour`) et les deux rencontres de test (`home`). Le second héros
  apparaît 24 px plus loin, encore sur le gradin.
- Porte de retour : (590, 156, 40, 60), sur le gradin est (y 216), au lieu de (590, 260, 40, 60) ; fermée jusqu'à la victoire (`requires_clear`).
- Inchangés : chef (470, 320), `tier_boss`, chef imposé des deux rencontres, trois obstacles destructibles (piliers x 214 et 412 de résistance 3, caisse x 312 de
  résistance 1) aux mêmes rectangles. Sol de combat libre de x 96 à 520 (J7 : 0 à 640) ; l'aire du chef et ses couverts sont les mêmes.
- Les obstacles destructibles sont des acteurs, hors grille de collision. Pour la navigation des bots (ReachSim), `def["nav_terrain"]` ajoute leurs cellules comme
  roche ; sans cela les bots navigants (boucles complètes) restaient bloqués contre les piliers (constaté : 16 échecs de boucle avant ce correctif). La physique
  n'est pas touchée.
- Volée et charge du Puits : aucun plafond. Projectile le plus haut mesuré sur 18 combats : y 213 (voûte à y 80 au plus bas ; test : aucun projectile sous y 100).

### Les deux chefs, J7 contre J8 (bots Sabreur, Mage, équipe ; graines 1 à 6 ; même méthode que `chief_report` : sans navigation, réflexe 0,25 s)
| Chef | Config | Victoires J7 / J8 | Durée moy. J7 / J8 (s) | PV perdus moy. J7 / J8 |
|---|---|---|---|---|
| Puits | Sabreur seul | 6/6 / 6/6 | 44 / 42 | 40 / 38 |
| Puits | Mage seul | 6/6 / 5/6 | 47 / 48 | 15 / 41 |
| Puits | équipe | 6/6 / 6/6 | 34 / 30 | 51 / 51 |
| Crêtes | Sabreur seul | 6/6 / 5/6 | 26 / 29 | 36 / 80 |
| Crêtes | Mage seul | 6/6 / 6/6 | 38 / 33 | 39 / 82 |
| Crêtes | équipe | 6/6 / 6/6 | 22 / 21 | 42 / 73 |
Critère [P] de `chief_report` (≥ 4 victoires sur 6) tenu partout. Durées comparables. En revanche les PV perdus contre les Crêtes sont environ DEUX FOIS plus élevés en
J8 (les dégâts viennent surtout du sol brûlant « feu » et de la lance) : sol de combat réduit de 640 à 424 px et plus de perchoir central pour s'écarter ; contre le
Puits, le Mage perd plus de PV (15 contre 41). Ce n'est pas un blocage, mais c'est un changement d'équilibre réel : à examiner (par exemple un gradin plus étroit
à l'est, ou une niche). Les bots ne sont pas des joueurs humains.
Après victoire : porte de retour ouverte (31 s), franchie par l'équipe Sabreur + Mage en physique réelle (bots navigants), retour au refuge.

## Tests ajoutés (`tests/suite_j8b_u8_u10.gd`, 125 contrôles ; outil `tests/j8b_sites_dump.tscn`)
- Refuge (31) : audit à zéro défaut, aucune ONE_WAY, cadre et coordonnées conservés, sol, ReachSim (Sabreur et Mage, aller-retour, sorties A et B), J7 inchangé
  (6 corps de collision), collisions J8 = rectangles de la grille (31, cadre compris), repli `dug_sites_enabled`, traversée en physique réelle par des bots
  (Sabreur seul, Mage seul, équipe, sorties A et B : 6 cas).
- Carrefour (44) : audit, entrées, porte, vue depuis A, aire de combat dégagée, ReachSim (8 contrôles), guetteur atteignable depuis B, J7 inchangé, unités placées
  comme en J7, conflit J7 contre J8 (deux graines : résolu, même vainqueur, durée et pertes comparables, unités au sol), montée au Repaire en physique réelle
  depuis A et depuis B (Sabreur, Mage, équipe : 6 cas, bataille en cours).
- Repaire (50) : audit et cadre pour les trois lieux, apparition, porte, sol dégagé et voûte, ReachSim (6 contrôles), navigation avec obstacles, J7 inchangé, chargement J8
  (chef, 3 obstacles), 18 séries de combats J7/J8 de 6 graines (victoires, plafond), porte de retour avant/après victoire et franchie, seuils des obstacles destructibles.
- Réseau (`tests/net_test_driver.gd`, scénario `j8site`) : 33 = refuge puis carrefour puis refuge, même définition complète, mêmes collisions, mêmes portes,
  mêmes acteurs, 0 grille demandée ; 34 = invité d'une autre version (`--site-shift`) : erreur claire, 0 collision, héros figé, 0 grille demandée.
- `tests/suite_j8b_u7.gd` : le chemin visuel de l'unité 7 (rectangles J7 + grille visuelle) est testé avec `dug_sites_enabled = false`.
- `tests/loop_report.gd` : le poste du guetteur visé depuis B vient de la définition (`conflict_layout`) quand elle en a un.

## Vérifications
Branche `j8b-u10` (repaire), état final :
- Suite hors ligne complète : `RESULTAT : 1197 ok, 0 echec(s)` (1147 + 50 contrôles du repaire).
- Suite réseau : `RÉSULTAT RÉSEAU : TOUT PASSE` (34 scénarios, 88 verdicts de processus ok, 373 contrôles `NET ok`, 0 ECHEC). Les scénarios 33 et 34 ne couvrent que
  le refuge et le carrefour ; le repaire partage le même code d'identité de site mais n'a pas de scénario réseau propre.
- Boucles `tests/loop_report.tscn -- --quick` : 0 échec en J7 et 0 échec en `--generated` (3 boucles : Sabreur seul, Mage seul, coop ; route A puis B ; les trois sites creusés
  traversés avec bataille, chef et retour). Un premier passage `--generated` avait 16 échecs (bots bloqués contre les piliers) : corrigé par `nav_terrain`.
- Rappel des commits précédents : refuge 1103 ok (a6bbb11), carrefour 1147 ok (a05a32a), réseau TOUT PASSE à chaque fois.

## Captures (en jeu, `tests/j8b_sites_shots.tscn`, options `--site`, `--prefix`, `--modes`)
- `docs/media_j8b/u8_refuge_avant.png`, `docs/media_j8b/u8_refuge_apres.png`
- `docs/media_j8b/u9_carrefour_avant.png`, `docs/media_j8b/u9_carrefour_apres.png`
- `docs/media_j8b/u10_repaire_avant.png`, `docs/media_j8b/u10_repaire_apres.png` (chef du Puits ; les petites jarres du décor du repaire, posées à y 320, sont masquées en partie par le gradin est)
Remarque d'art : le carrefour creusé perd le décor peint de bataille (château et palissade) de J7, voulu par la consigne (« fond sombre derrière le combat ») ;
le refuge garde son décor peint, visible dans l'alcôve.

## Non vérifié
- Aucun test humain ; pas d'export Web ; pas de profilage du chargement (les deux grilles sont construites par boucles de cellules, 120 x 45 et 138 x 90, mises en
  cache par forme).
- Pas de capture en mouvement. Le refuge « habité » repose sur le décor peint existant : aucun nouvel élément (feu, lanterne) n'a été ajouté.
- Les boucles complètes ont été lancées en `--quick` (3 boucles sur route A en mode `--generated`, 3 en J7) ; la route B des sites creusés est couverte par
  la 2e expédition de ces boucles, les camps « assaillants » et la route B en 1re expédition ne le sont pas.
- La résolution de la bataille a été mesurée sans intervention des joueurs (mêmes unités qu'en J7) ; le premier coup d'un héros sur un camp n'est pas rejoué ici
  (il l'est par les boucles complètes, camp défenseurs).
- Reprise après panne (`restore_recovery`) d'un site creusé : logique écrite et relue, pas de test dédié.
- Combats des chefs : bots seulement, 6 graines ; PV perdus Crêtes x2 en J8 non expliqué plus avant que par la géométrie. Les jarres du décor du repaire (`lair_decor.gd`) ne sont pas déplacées.

## Fichiers
`scripts/terrain/site_dug.gd` (nouveau), `scripts/arena/test_arena.gd`, `scripts/world/conflict_director.gd`, `scripts/net/net_sync.gd`,
`tests/suite_j8b_u8_u10.gd` (nouveau), `tests/j8b_sites_dump.gd/.tscn` (nouveau), `tests/j8b_sites_shots.gd`, `tests/suite_j8b_u7.gd`, `tests/loop_report.gd`,
`tests/net_test_driver.gd`, `tests/test_runner.gd`, `docs/media_j8b/u10_*`, `tools/run_net_tests.sh`, `docs/media_j8b/u8_*`, `docs/media_j8b/u9_*`.
