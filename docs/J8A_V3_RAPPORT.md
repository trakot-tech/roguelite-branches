# J8-a v3 — phase ciblée avant J8-b (2026-11-24)

Statut : **livré, en attente de l'examen visuel du joueur.** J8-b non commencé, désactivé par défaut (`--generated`).
Géométrie J7 inchangée et utilisée par défaut ; build Windows J7 non touchée. Aucun fichier modifié hors de
`scripts/terrain/`, `tests/`, `tools/` et `docs/`. Copie d'avant : `../roguelite-branches_sauvegarde_J8a_v2_2026-11-24/`.

## 1. Route A : boucles
Le validateur **exige** au moins une boucle véritable (`min_loops`, aussi en B) : second parcours d'au moins 24 appuis propres,
à 8 cellules ou plus du premier, par mouvements tolérants aux vitesses des deux héros ; pas de poche, pas de piège.
Cinq sortes : deux puits bas, puits à ciel ouvert de la terrasse, deux puits moyens, cheminée de façade, double accès à la
terrasse haute. Cause corrigée : des puits secondaires se descendaient mais ne se remontaient pas (banc `j8_shaft_bench`).

## 2. Route B : sous-sol, silhouettes, temps
Cinq sous-sols (caves, citerne, deux étages, mine, souterrain débouchant dans une gorge ou un ravin), quatre natures de salle,
deux reliefs nouveaux (arche, pitons), deux sorties (poterne, enceinte), ruines variées.

| Temps par graine, seul (validation comprise) | v2 (60 graines) | v3 (120 graines) |
|---|---|---|
| A moyenne / pire | 1,9 s / 3,9 s (rapport v2) | 0,56 s / 1,8 s |
| B moyenne / pire | 3,2 s / 9,3 s | 0,57 s / **1,0 s** |

Sur machine chargée, les relecteurs ont mesuré jusqu'à 2,1 s en B. La génération reste synchrone. Android non mesuré.

## 3. Relief
Pentes irrégulières (marches, rebords, blocs, replats inégaux) ; habillage arrondi, purement visuel. **Aucune collision
nouvelle** ni pente physique. Les éboulis restent en marches de près.

## 4. Rencontres (proposition, rien n'est activé)
`encounter_planner.gd` n'est appelé par aucun code de jeu ; statistiques inchangées.

| Moyenne, 8 graines | A actuel | A proposé | B actuel | B proposé |
|---|---|---|---|---|
| Ennemis | 4 | 7,8 | 3 | 10,4 |
| Plus long vide | 1 480 px | 530 px | 2 490 px | 780 px |
| Sabreur (bot) : sorties / PV perdus | 8/8, 1 % | 7/8, 3 % | 7/8, 6 % | 7/8, 5 % |
| Mage (bot) : sorties / PV perdus | 7/8, 0 % | 4/8, 4 % | 6/8, 5 % | **3/8, 36 %, 2 morts** |

Oui, trois ennemis en B sont trop peu : jusqu'à 4 150 px sans personne. Mais **ne pas activer la proposition telle quelle** :
le bot Mage y échoue souvent. Cause démontrée sur une seule graine (il esquive sans fin un lanceur lointain) ; les morts ne sont
pas expliquées. Proposition : commencer à 6 ou 7 ennemis en B, puis test humain.

## 5. Tests (code final figé, sauf mention)
| Vérification | Résultat |
|---|---|
| Génération, graines 1000-1059 et 50000-50059 | A 120/120, B 120/120, aucun effectif incomplet |
| Reproductibilité, deux processus + reconstruction | **240/240 identiques** |
| Bots, 25 expéditions × 2 routes × 2 héros | 100/100 ; plus **168 boucles parcourues** ; 0 blocage, 0 blessure ; 60 mouvements ratés, repris |
| Graines problématiques régénérées (6 A, 4 B), 2 héros | 20/20 traversées, 32 boucles, 0 échec |
| Grilles figées (9, dont les 3 cas de ronces de B) | 18/18, 0 blessure |
| Physique réelle | 2 642 rejeux ; 25 écarts (7 sur le chemin principal) ; critère réussi |
| Tests historiques | 578 ok, 0 échec |
| Réseau | 19 scénarios sur 19, **avant les toutes dernières corrections de terrain** (ils utilisent la géométrie J7) |
| Test humain | **aucun** |

Ronces : 2022961138 et les expéditions 14 et 15 sont figées. Les grilles fautives de 14 et 15 n'existaient plus : le test
reconstruit leur défaut, et la nouvelle règle « ronces au fond d'une fosse » le refuse.
Ce test a servi : il a détecté un de mes critères trop strict, corrigé avant la batterie finale.

## 6. Captures (`docs/media_j8_v3/`)
A : 1015, 1019, 1008, 1011. B : 1003, 1017, 1006, 1002. Pour chacune : `_ensemble`, `_plan_parcours` (jaune principal, cyan
boucle), `_combat1`, `_combat2` (1280 × 720 px), `_embranchement`. Aussi `a1_planche`, `b1_planche`, `*_24_graines_plan`,
`*_rencontres_proposees` et `a1_quasi_doublons_1039_1049` (montré volontairement).

## 7. Revues
| | Avant | 1re note v3 | Note finale |
|---|---|---|---|
| Level design | A 6,5 / B 5 | A 7,5 / B 6,5 | **A 7,5 / B 7** |
| Génération procédurale | (aucune note distincte) | A 7 / B 7,5 | **A 7 / B 7,5** |

Les deux : prêt pour votre validation visuelle. Le level design n'a pas vu les planches `24_graines` et `quasi_doublons`, régénérées après.

## Faiblesses restantes
1. **A** : 112 graines sur 120 n'ont qu'une boucle distincte ; seules 42 ont une boucle au-dessus du niveau bas. En 1008 les deux
   puits sont proches et l'abri visible est vide ; en 1019 le chemin extérieur court rend le souterrain facultatif.
2. **A** : dix paires de graines très ressemblantes (plus de 92 %) ; puits en Z reconnaissables partout.
3. **B** : village, aqueduc et sortie toujours présents ; piles et buttes d'aqueduc répétées ; quelques lambeaux noirs ; maçonnerie
   coupée au carré ; surface du village pauvre.
4. **Bots** : mouvements ratés encore fréquents en B, tous repris.
5. **Mineurs non corrigés** : `_same_loop` dépend de l'ordre des zones ; `human_plan` peut manquer un détour (prudent) ; arrondis
   x86/ARM non testés ; le simulateur s'arrête à 0,01 px des murs contre 0,07 en jeu.

---

## Complément du 2026-11-26 (générateur version 7)
Ce complément remplace les chiffres ci-dessus. Les notes des relecteurs (§7) portent sur la version 6.
Les graines n'ont plus les mêmes formes ; captures refaites sur A 1001, 1005, 1020, 1004 et B 1003, 1004, 1012, 1000.

- **A** : seconde boucle basse plus fréquente quand une boucle haute existe ; puits jumeaux espacés (cas 1008) ; quasi-doublons
  10 → 4 sur 120 graines. Graines à deux boucles : 17 sur 120 (8 auparavant). Une tentative de boucle haute supplémentaire,
  peu rentable, a été annulée.
- **B** : piédroits posés au bord des ouvertures (lambeaux sombres).
- **Validateur** : la détection des boucles en double ne dépend plus de l'ordre des zones.
- **Proposition de rencontres B** : rythme aéré, 8,75 ennemis en moyenne (garde de la trouvaille comprise).

| Proposition B, 8 graines, bots | Actuel (3 ennemis) | Proposé (8,75) |
|---|---|---|
| Sabreur : sorties / PV perdus | 7/8, 5 % | 8/8, 4 % |
| Mage : sorties / PV perdus / morts | 4/8, 5 %, 0 | 6/8, 5 %, 0 |
| Plus long vide | 2 580 px | 1 165 px |

A (proposé 7,25) : Sabreur 7/8, Mage 7/8, aucune mort. Les bots Mage restent parfois coincés, avec ou sans la proposition :
c'est une limite du bot, pas une preuve d'équité.

| Vérification (v7) | Résultat |
|---|---|
| Génération 1000-1059 et 50000-50059 | 240/240 ; pire temps A 1,3 s, B 2,1 s (machine chargée par d'autres tests) |
| Reproductibilité, deux processus | 240/240 identiques |
| Bots : 100 traversées + 160 boucles ; graines problématiques 20 traversées + 28 boucles | 0 échec, 0 blessure |
| Grilles figées | 18/18 |
| Physique réelle | 2 994 rejeux, 45 écarts (7 sur le chemin principal), critère réussi |
| Tests historiques | 578 ok, 0 échec |
| Réseau | non relancé depuis la version 6 (19/19 ; géométrie J7, non concernée) |
