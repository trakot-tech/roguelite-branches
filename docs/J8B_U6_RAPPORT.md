# J8-b, unité 6 : budget d'attente Web (branche j8b-u6, 29/11/2026)

`generated_routes` reste `false` par défaut (menu non basculé). Sauvegardes et réseau : aucun format touché.
Le chargement de secteur est touché (insertion d'un habillage préparé, génération anticipée), d'où la suite réseau.

## Résumé
- **Cartes strictement inchangées** : empreinte complète (grille, placements, phénomène, rectangles de collision, portes,
  graphe de navigation et liaisons) identique à la v8 sur les **240 cartes** (1000-1059 et 50000-50059 × a1, b1),
  en génération synchrone ET par tranches (`tests/j8_fingerprint.tscn`, comparaison par `diff`, 0 écart).
- **Attente au changement de secteur, génération anticipée terminée** : pire **7 ms (a1) / 5 ms (b1)**, médiane 4 / 3 ms (chargement seul :
  l'habillage et la génération sont déjà prêts). Mesuré en headless sur 40 cartes de chaque route : le rendu réel
  (création des quadrants du TileMapLayer à l'insertion dans l'arbre) n'est pas mesurable sans GPU.
- **Arrivée avant la fin (repli synchrone)** : pas d'amélioration, c'est le même calcul : pire 3,7 s (a1) / 6,2 s (b1), médiane 1,7 / 2,5 s
  (120 cartes). Le critère « ≤ 1 s au pire » n'est donc tenu que si la préparation a le temps de se terminer au refuge.

## Profil avant (VM 1 vCPU, graines 1000-1011, `tests/j8_gen_profile.tscn`, ms cumulées)
| Route | Sculpture+scellement | Contrôles de structure | Validateur complet | dont ReachSim.build (mesuré à part) | Phénomène |
|---|---|---|---|---|---|
| a1 (18 essais) | 2 718 | 1 169 | 14 487 | ~10 387 (~70 %) | 1 383 |
| b1 (17 essais) | 4 091 | 1 587 | 16 950 | ~12 786 (~75 %) | 2 515 |
Chargement hors génération (`tests/j8_load_timing`) : habillage ≈ 90 % (relief 120-190 ms + remplissage 240-490 ms sur 33-63 k cellules), collisions 1-6 ms.
Un essai coûte 0,6-0,9 s à valider (accepté ou rejeté, même ordre) ; la médiane d'une génération est donc déjà ~1 essai ≈ 1,2-1,7 s.
Répartition sur les 240 cartes : essais a1 1/2/3/4/5 = 72/26/16/4/2 ; b1 1/2/3 = 103/12/5. Rejets : poches (« appuis d'où la sortie… »), absence de boucle, piège, ronces/mouvements exigeants.
**Conclusion** : le coût est la simulation de mouvement (`ReachSim`, déjà optimisée : grille bordée, sans allocation). Je n'ai pas trouvé d'optimisation exacte qui la divise par 5 ;
la piste 1 seule ne peut pas tenir 1 s. Optimisations exactes faites (résultat identique prouvé) : Dijkstra de `human_plan` à tas binaire (même départage, test contre l'ancienne version : 120/120 chemins identiques),
distance au chemin principal par transformée exacte (au lieu d'une double boucle), remplissage de l'habillage sans effacements inutiles, atlas partagé par style. Gain total mesuré faible sur le temps de génération (±5 %, bruit de la VM) : le bénéfice vient du découpage.

## Ce qui a été fait
1. **Génération par tranches** (`scripts/terrain/generation_job.gd`, `SectorBuilder.job`) : la même recherche que `SectorBuilder.build`, découpée en étapes
   (sculpture d'un essai ; contrôles ; `ReachSim` appui par appui ; liaisons ; chemin ; zones de boucle une par une ; phénomène un candidat à la fois ; habillage).
   Données pures, sans fil ni `await` (valable Web sans threads). `SectorValidator.run()` = les mêmes étapes enchaînées (`run_begin/run_step`), `ReachSim.build_begin/step/finish`, `links_begin/step`.
2. **Anticipation** (`TestArena.prefetch_routes`, appelée à l'arrivée au refuge, solo/hôte, seulement si `generated_routes`) : jobs a1 puis b1 avancés de 8 ms par image dans `_process`,
   cache `_gen_cache` identique ; l'habillage `TerrainSkin` est aussi préparé hors de l'arbre (`with_skin`) et simplement inséré au chargement. Si l'équipe part avant la fin,
   `_generated_def` termine le job restant d'un coup (même carte). Anciennes cartes purgées de la mémoire au refuge suivant (> 4 entrées).
3. **Plafond déterministe + repli** : `MAX_ATTEMPTS` 24 → **6** ; après 6 essais, suite de **graines de repli prévalidées** (`SectorFallbacks`, 4 par route, validées à l'essai 0 par un test), choisies par `graine % n` ;
   `try_count/try_at` définissent la suite (pur calcul, identique PC/Web/hôte/invité). Reste le repli J7 en dernier recours (jamais observé). Le temps ne choisit jamais la carte.
   **Version du générateur 8 → 9** : seule la suite d'essais change (graines qui demandaient plus de 6 essais ; aucune des 240 cartes de référence). Le sel de la graine d'essai est figé à 8 (`SEED_SALT`) pour que toutes les autres cartes restent identiques ; l'identité enregistrée porte `v = 9`.
4. Tests : `tests/suite_j8b_gen.gd` (dans `test_runner`, +25) : tranches de 1 ms = synchrone sur 4 cartes (a1/1000, a1/1002, b1/1000, b1/50003) et reconstruction invité, suite d'essais déterministe/plafonnée, 8 graines de repli valides, tas = référence.
   Outils : `j8_fingerprint`, `j8_gen_profile`, `j8_reasons`, `j8_slices`, `j8_wait_timing`, `j8_find_fallbacks`, `j8b_gen_check`.

## Mesures finales (VM 1 vCPU headless, `tests/j8_wait_timing.tscn`, graines 1000-1059 + 50000-50059)
| Mode | Route | Cartes | Chargement min / médiane / p90 / pire (ms) |
|---|---|---|---|
| anticipé terminé | a1 | 40 | 3 / 4 / 5 / **7** |
| anticipé terminé | b1 | 40 | 3 / 3 / 4 / **5** |
| arrivée immédiate | a1 | 120 | 1 185 / 1 684 / 2 795 / 3 745 |
| arrivée immédiate | b1 | 120 | 1 782 / 2 475 / 3 596 / 6 196 |
| synchrone (référence) | a1 | 120 | 1 331 / 1 709 / 2 716 / 3 519 |
| synchrone (référence) | b1 | 120 | 1 936 / 2 469 / 3 780 / 6 222 |
Préparation au refuge (les deux routes) : médiane 4,5 s / pire 6,9 s de calcul sur la VM (a1+b1), répartie sur les images.
Plus longue étape insécable (donc à-coup d'image) : sculpture d'un essai 190 ms (a1) / 267 ms (b1) ; phénomène ≤ 102 ms ; reste ≤ 70 ms (`j8_slices`). Image la plus longue observée pendant la préparation : médiane 220-231 ms, pire 376 (a1) / 610 ms (b1) sur la VM.

## Non vérifié / points ouverts
- **Navigateur** : aucun export Web testé (pas de navigateur ici). Le Web sera 2 à 4 fois plus lent (estimation) : la préparation au refuge durerait ~15-25 s de calcul répartis (à 8 ms/image ≈ 50 % de l'image), et un à-coup de ~0,5-1 s par essai (sculpture, insécable). Au Web, une arrivée avant la fin donne une attente de l'ordre de 4-12 s dans le pire cas.
- **Critère « ≤ 1 s au pire »** : tenu seulement avec anticipation terminée (7 ms mesurés). Sinon la meilleure valeur reste 3,7 s / 6,2 s : le coût est dans la validation, qu'aucune optimisation exacte trouvée ne divise assez. Pistes si besoin : découper la sculpture (à-coups), valider moins d'essais (changer des valeurs de gameplay : refusé ici), prégénérer aussi pendant l'écran d'accueil, ou précalculer et embarquer des cartes validées (autre décision).
- Seule la route choisie au refuge est utilisée : les deux sont préparées (travail de l'autre perdu).
- Plafond 6 : sur les graines du jeu (expéditions 1-60), le pire était 12 essais en v8 : ces cartes-là changent (repli) ; non rejouées (`j8_chain_check` non relancé : aucune carte de référence ne change).
- Anticipation non testée en solo complet au clavier ni en coop (l'invité ne génère jamais ; hôte : suite réseau passée, mais sans `generated_routes`).
- Mémoire : deux cartes préparées + habillages hors arbre ; non mesurée sur le Web.

## Vérifications
- `test_runner` : « RESULTAT : 900 ok, 0 echec(s) » (875 + 25).
- Suite réseau : « RÉSULTAT RÉSEAU : TOUT PASSE ».
- Empreintes : 240/240 identiques à la v8 (synchrone et tranches).
