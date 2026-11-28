# J8-a v2 — reprise du générateur (2026-11-24)

Périmètre : J8-a seulement. Géométrie J7 par défaut, build Windows J7 non touchée, générateur isolé.
Boss, réseau, reliques et équilibrage non modifiés. J8-b non commencé.

## Ce qui a changé
- **Méthode** : plus de cases ni de modules. On part d'une masse de roche et on y creuse des volumes à
  positions et tailles libres (`terrain_sculptor.gd`). Les cavités se rejoignent là où elles se touchent.
- **Route A** (`sculpt_escarpement.gd`) : une montagne (terrasses, à-pics, éboulis, grottes, sommet).
  Trois liaisons centrales : grand puits (au bord ou au milieu), faille oblique, salle d'éboulement.
  Trois natures de puits, jamais deux fois la même à la suite. Boucles basse et moyenne selon la graine.
- **Route B** (`sculpt_basses_terres.gd`) : un pays continu. Formes tirées parmi colline, gorge, ravin,
  marais, gradins, éperon ; village sur caves et vallée de l'aqueduc toujours présents, à des places variables.
- **Validateur** : marges humaines sur le chemin principal et chaque chemin secondaire, aucun piège, zone de
  combat d'au moins 24 cellules contiguës sous 10 rangées libres.

## Captures
- Avant : `docs/media_j8_v1/` (v1), et secteurs J7 en tête des comparaisons.
- Après : `docs/media_j8_v2/` (6 graines par route : `a1_planche_6_graines.png`, `b1_comparaison.png`, vues à
  l'échelle du jeu `*_vueN.png`).

## Mesures (exécutées le 24/11 sur la version finale)
| Vérification | Résultat |
|---|---|
| Génération, graines 1000-1059 | A 60/60, B 60/60 ; 1,5 et 1,4 tentative en moyenne |
| Temps (PC, validation comprise) | A : moyenne 2,1 s, pire 3,9 s ; B : moyenne 3,3 s, **pire 9,7 s** |
| Bots seuls (25 expéditions × 2 routes × 2 héros) | **100/100**, 0 blocage ; 21 mouvements ratés puis repris |
| Grilles ayant bloqué (5 de la v1, 1 de la v2) | 6/6 traversées par les deux héros |
| Physique réelle, départs décalés de -4/0/+4 px | 3 440 rejeux ; 44 écarts (16 sur le chemin principal), tous repris : le but reste à portée par mouvements tolérants |
| Tests historiques | 578 ok, 0 échec |
| Scénarios réseau | **non relancés depuis J7** |
| Test humain | **aucun** |

Reproductibilité entre processus : 240/240 grilles identiques, vérifiée par la revue technique sur l'état
juste avant les dernières corrections (non rejouée depuis).

Espaces de combat (10 graines) : ligne de tir d'au moins 240 px pour 64 % (A) et 71 % (B) des appuis ; mêlée
imposée (< 96 px) 10 % et 7 % ; plafond bas 5 % et 7 %. Les longues lignes dominent : le Mage n'est pas
désavantagé, le Sabreur garde des galeries. Comparaison chiffrée avec J7 : non faite. Équité ressentie : non prouvée.

## Blocages : classement
| Cas | Nature | Correction |
|---|---|---|
| 5 graines v1 (2085228705 bloquait encore la dernière v1) | **Bot/graphe** : une seule suite d'entrées par destination, préférence aux grands sauts. Les 5 grilles, inchangées, sont traversées | graphe à variantes tolérantes, bot par étapes |
| Les mêmes grilles | **Niveau** : 4 sur 5 avaient une trouvaille exigeant un saut fin ; aucune arène de plus de 14 cellules | validateur durci |
| b1 graine 2022961138 | **Bot** : marge anti-ronces contraire à la position d'élan | zone de contact réelle (figée en régression) |
| b1 expéditions 14 et 15 | **Niveau** : fosse affleurant le sol voisin quand la rive d'en face est plus basse | fosse creusée sous le plus bas des deux bords |
| a1 expédition 14 | **Bot** (saut coupé en frôlant la porte) + **niveau** (bosse au pied de la porte) + **validateur** (petit saut trop fin accepté) | les trois corrigés |
| a1, 33 graines sur 60 (revue) | **Niveau** : plafond invisible au sommet | 12 rangées de ciel en plus |

Les expéditions 14 et 15 restent dans la suite de traversées ; leurs grilles fautives ne sont pas figées
(elles ont changé avec la correction).

## Revues
**Technique** : aucun constat critique. Corrigés : plafond au sommet, cadre absent du test physique, critères de
succès trop laxistes, régression B qui ne pouvait pas échouer, mort comptée comme traversée (c'est ce qui a
révélé les expéditions 14 et 15), arène non contiguë, débord des ronces, comportement hors J8 de la sortie de ronces.
**Non corrigés** : génération synchrone (gel au chargement ; à traiter à l'intégration, surtout Android), boucles
non exigées par le validateur, `place_grunts` peut en poser moins que prévu sans erreur, bots jamais envoyés
vers les emplacements secondaires (vérifiés par simulation et rejeu seulement).

**Level design**, sur l'état précédent : A 6,5/10, B 5/10. Corrigés ensuite, **sans nouvelle notation** : puits
identiques, squelette A unique, combats hors des nefs, lanceurs groupés, plats de B, bouches de grotte droites,
fentes au sol, tablier d'aqueduc sans variante.
**Non corrigés** : peu d'ennemis en B (1 fantassin, 2 lanceurs : équilibrage, à décider par vous), trouvaille de A
toujours en bas, village et tour peu variés, éboulis réguliers, maisons en ruine peu convaincantes.

## Mon évaluation
**Ressemblent-ils à des lieux construits dans la masse du terrain ?** Oui pour A : montagne creusée, lisible,
structures réellement différentes, meilleure avec la faille et la salle d'éboulement. Oui pour B dans le profil ;
moins dans le sous-sol.

Faiblesses restantes :
1. **A** : 37 graines sur 60 n'ont aucune zone contournable sur le trajet principal ; l'ensemble reste une suite de niveaux superposés.
2. **Marches visibles** : pentes en escalier de 8 px ; un habillage en pente les adoucirait, pas la géométrie.
3. **B** : longue (environ 4 400 à 5 100 px) et peu peuplée ; voies basses encore peu récompensées.
4. **Temps** : pire cas de 9,7 s trop long sans génération en arrière-plan.
