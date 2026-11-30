# J8-b, unité 6b : réservoir de cartes prévalidées (branche j8b-u6b, 29/11/2026)

`generated_routes` reste `false` par défaut (menu non basculé, unité 12). Aucune valeur de gameplay changée.
Décision de départ : journal [D] du 29/11 (réservoir embarqué, 48 cartes par route, identité {secteur, version, index, empreinte}).

## Ce qui a été fait
- **Codec** (`scripts/terrain/map_pool.gd`, `MapPool`) : un enregistrement par carte = schéma, plan, graine et tentative d'origine, version du
  générateur, grille (cellules, fond, matière, appuis), origine, repères/rencontres/portes (`spawns`), tracés du phénomène
  (`intro`/`alt` : zone, planches de l'empreinte, planches du présent qui s'effacent, trace). Format `[taille u32][Zstd(var_to_bytes)]`.
  Les rectangles de collision, portes et bornes sont DÉRIVÉS de la grille par `SectorBuilder.finish` (déterministe, ~ms).
- **Fichiers** : `data/map_pool/manifest.res` (`MapPoolManifest` : version du catalogue 1, version du schéma 1, version du générateur 9,
  par route la liste ordonnée `{index, seed (origine), gseed, attempt, fp}`) + `data/map_pool/<plan>_<NN>.res` (`MapPoolCard`, un
  `PackedByteArray` Zstd par carte ; enveloppe `.res` pour que l'export PC/Web l'embarque sans filtre).
  `fp` = SHA-256 de l'enregistrement complet (vérifié à CHAQUE chargement ; une carte altérée est refusée).
- **Navigation des bots** (graphe `ReachSim` : appuis, arêtes, bandes, liaisons ; plan principal) : trop lourde pour le jeu (~65 Ko/carte)
  et inutile aux joueurs : `tests/map_pool_nav/<plan>_<NN>.bin`, hors export (`tests/*` exclu). Lue à la demande par `TestArena.nav_sim()`
  (bots/outils) ; absente, elle est recalculée comme avant. Elle n'est jamais lue sur le chemin normal.
- **Sélection** (`MapPool.pick(graine du monde, n° d'expédition, plan)`) : cycles de 48, permutation de Fisher-Yates par cycle (arithmétique
  explicite, indépendante de `hash()`), chaque carte une fois par cycle ; **garde à la jonction** : si la 1re carte du cycle suivant est la
  dernière du précédent, elle est échangée avec la 2e (la dernière d'un cycle ne dépend d'aucune garde : pas de récursion).
- **Chargement** (`TestArena._generated_def`) : `generated_routes` vrai et `use_pool` vrai (défaut) -> carte du réservoir ; cache `pool|secteur|version|index`.
  Sans réservoir livré, ou `use_pool = false` (option PC/outils), le générateur sert comme avant. Une carte du réservoir illisible -> J7 explicite
  (avertissement), jamais une génération qui changerait la carte. Une définition injectée dans `_gen_cache` à l'ancienne clé est servie en premier (outils).
  Anticipation au refuge conservée : décodage immédiat (quelques ms) + habillage préparé par tranches de 8 ms (`GenerationJob.for_def`).
- **Compteurs** `SectorGenerator.attempts_made`, `SectorValidator.started`, `ReachSim.builds` (statiques, tests seulement).
- **Identité** : `MapPool.identity(def)`, `MapPool.load_identity(ident)`, `TestArena.map_identity()` = `{sector, version, index, fp}` ; elle est
  dans `current_gen["pool"]`, donc déjà écrite dans le point de reprise (`gen`).
  Reprise : identité de réservoir -> même carte (version + empreinte vérifiées) ; **sans identité (ancienne reprise) -> J7 pour le secteur repris** ;
  identité périmée -> J7 explicite. L'ancienne reconstruction par tentative (`gen` v9 sans `pool`) est conservée telle quelle.
  Coop (unité 5) : l'invité reconstruit toujours par `rebuild` (inchangé, les cartes du réservoir sont des tentatives du générateur) ; `load_identity` est prêt.
- **Outils** : `tools/map_pool_build.tscn` (candidats puis sélection, reprenables) ; `tests/j8_pool_check.tscn` (désérialisée = générée) ;
  `tests/j8_chain_check.tscn --pool=a1:0-47` (preuve physique + phénomène sur cartes désérialisées, `--control` = contrôle négatif) ; `tests/j8_pool_timing.tscn`.
- **Bug trouvé et corrigé** : `PackedByteArray.decompress_dynamic` ne gère PAS Zstd (« only supported with gzip, DEFLATE, and Brotli »). Le repli coop
  `SectorBuilder.from_grid_bytes` (grille envoyée à l'invité) ne pouvait donc jamais décoder ; il utilise maintenant `MapPool.pack/unpack` (taille connue).
  Le format sur le réseau change pour ce seul repli (jamais fonctionnel avant).

## Sélection des 48 cartes par route
Candidats : 160 par route (graines 300000-300159, générateur v9, validation complète, 0 invalide), 160 grilles distinctes sur 160.
Forme (vecteur) : occupation roche / planches+ronces sur 16x16 cases de grille, tracé du chemin principal échantillonné (16 points), repères
et rencontres, longueur du chemin, boucles, surface atteignable, nombre de rectangles. Départ au médoïde, puis farthest-point (max du min des distances).
| Route | Plus proche voisin : min / médiane | Médiane de toutes les paires |
|---|---|---|
| a1 | 2,65 / 2,80 | 4,12 |
| b1 | 2,29 / 2,37 | 3,21 |
Aucune paire de cartes ne descend sous 64 % (a1) / 71 % (b1) de la distance médiane entre deux cartes : pas de quasi-doublon. (Variété PERÇUE non jugée : aucun humain.)

## Poids
- **Livré dans le jeu : 224 578 octets (219 Kio)** pour `data/map_pool/` (96 cartes de ~2,2 Ko chacune + manifeste) : très en dessous de « quelques Mo ».
- Hors export (tests/outils) : 6 256 369 octets (6,0 Mo) de graphes de navigation, dans le dépôt Git uniquement.

## Preuves (VM 1 vCPU)
- **Désérialisée = générée** : `j8_pool_check`, 96/96 : empreinte d'enregistrement = manifeste, définition dérivée complète (grille, origine, repères,
  phénomène, rectangles solides/planches/ronces, portes) identique à `SectorBuilder.build(graine d'origine)` ; graphe de navigation relu = généré
  (appuis, arêtes, bandes, liaisons, ronces). 0 échec.
- **Chaîne physique** : `j8_chain_check --pool=a1:0-47 --pool=b1:0-47`, chargement normal du jeu, 2 héros : **17 694 mouvements principaux rejoués,
  17 567 identiques, 127 écarts, 127 suites franchissables sans dégât, 0 échec** (aucune carte écartée ni remplacée).
- **Phénomène** (physique réelle, tracé de la carte désérialisée, `Imprint.setup_custom`) : 96/96 cartes, 384 planches d'empreinte rejouées (émergée : on s'y
  tient ; effacée : on retombe sur un appui sans dommage). Contrôle négatif (`--control`, planches décalées) : échoue comme attendu. **Limite : 0 planche du
  présent « qui s'efface » dans les 96 cartes** (le générateur n'en place aucune sur ces cartes) : cette moitié de la preuve n'a rien eu à rejouer. Le cheminement
  complet jusqu'à la trace (escalier) n'est prouvé que par la simulation du planificateur (déjà vérifiée à la génération), pas rejoué physiquement.
- Premier essai du phénomène : 3 échecs dus à MON placement du héros (30 px au-dessus d'une planche, tête dans la roche) ; corrigé (4 px), puis 96/96.

## Mesures de chargement (headless, VM 1 vCPU, 48 expéditions = chaque carte une fois par route)
| Mode | Route | min / médiane / p90 / pire (ms) |
|---|---|---|
| départ immédiat (décodage + habillage dans le chargement) | a1 | 308 / 396 / 480 / **666** |
| départ immédiat | b1 | 532 / 646 / 780 / **1 124** |
| préparé au refuge | a1 | 3 / 4 / 5 / **6** |
| préparé au refuge | b1 | 5 / 6 / 9 / **15** |
- Décodage seul (lecture `.res`, Zstd, empreinte, définition dérivée) : médiane 14,5 ms, pire 33 ms (96 cartes). Le reste du départ immédiat est l'habillage `TerrainSkin`.
- Préparation au refuge (a1 + b1, tranches de 8 ms) : durée murale médiane 1,07 s, pire 1,81 s. **Plus longue image pendant la préparation : médiane 40 ms, pire 80 ms**
  (contre 376-610 ms avec le générateur). Aucun appel au générateur, au validateur ni à `ReachSim` pendant ces mesures (compteur = 0).
- Ancien chemin (unité 6) pour mémoire : 3,7-6,2 s au pire sans préparation. Le Web sera plus lent (estimation 2-4x) ; non mesuré (pas de navigateur).

## Tests ajoutés (`tests/suite_j8b_pool.gd`, dans `test_runner`)
Manifeste (48 par route, empreintes/graines/grilles distinctes, décodage conforme) ; sélection (déterministe, aucun doublon immédiat sur 576 expéditions
par route et par graine de monde (4 graines), chaque carte une fois par cycle, graine du monde change l'ordre, garde de jonction avec un cas réel trouvé) ;
chargement sans générateur/validateur/ReachSim (compteurs), identité exposée, anticipation, option générateur ; désérialisée = générée (1 carte par route)
et altération détectée ; reprise sans identité = J7, avec identité = même carte et identité conservée, identité périmée = J7, sans J8 = J7.

## Non vérifié / points ouverts
- Navigateur : aucun export Web testé (poids livré, mémoire, pire image réelle avec rendu). Le décodage et l'habillage ne sont mesurés qu'en headless.
- Compat d'un vrai `monde.sav` ancien : le schéma de `monde.sav` n'est pas touché ; la reprise sans identité est testée sur un instantané synthétique, pas sur un fichier réel.
- Coop (unité 5) : non traitée (invité inchangé : reconstruction par tentative). Reprise (unité 4) : seulement ce qui était simple (identité enregistrée et relue).
- Aucun lecteur historique v8/v9 (demandé : inutile).
- La permutation dépend de `world_seed` et du n° d'expédition : deux joueurs avec des mondes différents n'ont pas la même suite (voulu).
- Changer la liste de cartes = nouvelle `pool_version` ; les reprises de l'ancienne version retombent en J7 explicite (aucune ancienne version conservée pour l'instant).
