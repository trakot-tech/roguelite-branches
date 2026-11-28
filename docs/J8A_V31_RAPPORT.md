# J8-a v3.1 : passe légère après examen visuel (2026-11-26)

Statut : **livrée, en attente de votre examen.** J8-b n'est pas commencé et reste désactivé par défaut ; la géométrie J7 reste
utilisée par défaut. Copie de l'état examiné (v3, version 7) : `../roguelite-branches_sauvegarde_J8a_v3_2026-11-26/`.
Générateur version 8. Fichiers touchés : `scripts/terrain/` (escarpement, basses terres, outils de sculpture, habillage,
validateur, proposition de rencontres, grille) et docs. Aucune refonte, aucun autre système modifié.

## A : variété et modelé
- Rugosité des à-pics tirée par graine : parois lisses à très déchiquetées.
- Crêtes lointaines (aiguilles, mesas, dents) sur les terrasses et le sommet, en teinte d'horizon. Sans collision.
- Talus d'arrière-plan sous les escaliers extérieurs : la silhouette se lit comme une pente, les marches gardent leur arête au
  premier plan. Purement visuel, au plus 3 rangées, derrière le héros.
- Seconde boucle plus fréquente ; puits jumeaux espacés.
- Quasi-doublons sur 120 graines : 10 en version 6, 4 en version 7, au plus 1 en version 8.

## B : relief, sous-sol, répétition
- Les plaines entre deux formes ondulent : plus de longs plats tirés à la règle.
- Crêtes et mesas lointaines, deux à cinq par pays. Rugosité des à-pics variable.
- Aqueduc : portée des arches variable (9 à 15) ; piles parfois ruinées, réduites à un moignon.
- Piédroits de fond au bord des ouvertures.
- Sous-sols : les cinq natures existantes sont conservées, aucune nouvelle.

## Rencontres B : 7 ennemis, proposition inactive
Toujours 7 : 5 fantassins et 2 lanceurs, en 4 rencontres (patrouille, couverture, patrouille ou duo, point fort).
Aucune garde de voie secondaire en B. Un plafond retire d'abord les fantassins isolés les plus proches d'un autre groupe.
Statistiques de combat inchangées.

| B, 8 graines, bots | Actuel (3) | Proposé (7) |
|---|---|---|
| Sabreur : sorties / PV perdus | 6/8, 15 % | 8/8, 6 % |
| Mage : sorties / PV perdus | 5/8, 14 % | 4/8, 7 % |
| Morts | 0 | 0 |
| Plus long tronçon vide | 2 110 px | 1 500 px |

Les non-sorties du Mage viennent de son comportement de bot (esquives sans fin), avec ou sans la proposition. Test humain nécessaire.

## Tests (code final, figé pendant la batterie)
| Vérification | Résultat |
|---|---|
| Génération 1000-1059 et 50000-50059 | 240/240, aucun effectif incomplet ; pire temps A 1,7 s, B 1,7 s (machine chargée) |
| Reproductibilité, deux processus | 240/240 identiques |
| Bots, 25 expéditions × 2 routes × 2 héros, boucles comprises | 100 traversées + 164 boucles, 0 échec, 0 blessure |
| Graines problématiques régénérées | 20 traversées + 34 boucles, 0 échec |
| Grilles figées (dont les cas de ronces de B) | 18/18 |
| Physique réelle | 3 216 rejeux, 46 écarts (13 sur le chemin principal), critère réussi |
| Tests historiques | 578 ok, 0 échec |
| Réseau | non relancé (géométrie J7, non concernée ; 19/19 en version 6) |
| Revue spécialisée | non refaite sur cette passe |
| Test humain | aucun |

## Captures : `docs/media_j8_v31/`
- `comparaison_A_avant_rouge_apres_vert.png` et `comparaison_B_...` : mêmes numéros de graine, mais le générateur a changé
  (version 7 vers 8), donc les cartes diffèrent. Comparer le style, pas la carte.
- Graines A 1001, 1005, 1020, 1004 ; B 1003, 1004, 1012, 1000 : vues d'ensemble, plans, zones de combat et embranchements.
- `b1_graine_*_rencontres_proposees.png` et `*_24_graines_plan.png`.

## Limites
- Les marches restent visibles de près ; seule leur silhouette est adoucie.
- A n'a encore qu'une boucle dans la plupart des graines.
- B garde son squelette village / aqueduc / sortie : leur aspect varie, leur présence non.
