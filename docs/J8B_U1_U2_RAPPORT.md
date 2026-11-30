# J8-b, unités 1 et 2 : références, mesures, écarts physiques (branche j8b-u1, 29/11/2026)

Générateur : **version 8, inchangée** (aucune carte ne change pour aucune graine). Aucun fichier de jeu modifié ;
seuls des outils de test ont été ajoutés. `generated_routes` reste `false` par défaut ; sauvegardes et réseau non touchés.

## Unité 1 : références

Graines de référence : **1000-1059 et 50000-50059**, routes `a1` et `b1` (240 cartes), Sabreur et Mage.
Rejeu : `tests/j8_physics_check.tscn -- --seeds=… --sample=0` (vrai `Hero`, collisions du jeu, départs décalés de -4/0/+4 px).

| Jeu de graines | Mouvements principaux rejoués | Écarts principaux | Écarts secondaires |
|---|---|---|---|
| 1000-1059 | 21 798 | 126 | 166 |
| 50000-50059 | 21 864 | 108 | 195 |

(La v3.1 annonçait 13 écarts principaux sur un échantillon bien plus petit ; même taux, environ 0,5 % des rejeux.)
Tous sont de la classe « but repris sans danger » : atterrissage hors de l'appui prévu, mais la sortie reste à portée
et le but prévu reste atteignable par un plan tolérant. Aucun « NON CONFIRMÉ », aucun écart dangereux.

Nature, sur les 284 cas principaux rejoués par la chaîne (103 mouvements distincts, 78 couples route/graine : 72 sur `a1`, 31 sur `b1`) :
tous des **sauts**. Le héros réel atterrit sur la corniche voisine (a1 : 129 plus bas, 97 plus haut ; b1 : 16 plus bas, 42 plus haut)
au lieu de l'appui prévu, typiquement 8 à 24 px plus haut ou plus bas et 6 à 30 px en x. Exemples : a1/1002
(1671,-224) vers (1628,-256), réel (1638,-248) ; a1/1006 (724,48) vers (772,72), réel (766,48) ; b1/1000 (2068,256)
vers (2113,232), réel (2140,208) ; b1/50024 (316,320) vers (380,296), réel (386,280). Journaux complets :
scratchpad `phys_base_a.txt`, `phys_base_b.txt` (lignes `DÉTAIL … principal`).

### Temps de génération et de chargement (à froid, 1 vCPU, VM sans GPU)
Outil : `tests/j8_load_timing.tscn -- --n=60`. Graines du jeu (monde 0, expéditions 1 à 60), cache de génération vidé avant chaque mesure.
« Génération » = `SectorBuilder.build` (génération validée + tracés du phénomène). « Chargement » = `TestArena.load_sector` complet
(génération + `TerrainSkin` + collisions + apparitions). « Hors génération » = même chargement avec la génération déjà en cache.

| Route | Mesure | min | médiane | p90 | pire |
|---|---|---|---|---|---|
| a1 | génération | 868 ms | 1 211 ms | 2 704 ms | 5 411 ms |
| a1 | chargement complet | 1 277 | 1 655 | 2 931 | 5 967 |
| a1 | hors génération | 373 | 488 | 618 | 772 |
| b1 | génération | 1 254 | 1 710 | 2 965 | 8 980 |
| b1 | chargement complet | 1 795 | 2 617 | 3 799 | 8 020 |
| b1 | hors génération | 578 | 690 | 839 | 1 243 |

Tentatives : médiane 1 ; pire 12 (a1), 5 (b1). Aucun repli J7. Une première passe (sans la colonne « hors génération ») donnait
a1 pire 5 198 ms / médiane 1 120 ms et b1 pire 7 841 / médiane 1 692 : le pire varie de ±15 % d'une passe à l'autre (la même graine ne coûte pas
toujours le même temps sur 1 vCPU partagé ; le nombre de tentatives, lui, est déterministe).
**Constats** : le pire dépasse largement les 1,7 s annoncés par la v3.1 et la cible de 2 s du plan (unité 6) ; la médiane de b1 chargée est 2,6 s.
Le Web (sans threads, WASM) sera plus lent, en général de 2 à 4 fois sur ce genre de calcul GDScript : **non mesuré**, à estimer, pas une mesure.
Le « délai jusqu'au contrôle » dans un navigateur n'a pas pu être mesuré ici (pas d'export Web testé en navigateur sur cette VM).

## Unité 2 : correction ou preuve

Les écarts sont des divergences de marge entre `ReachSim` et le moteur (atterrissage voisin à quelques pixels près), pas des
passages infranchissables. Décision : **aucun changement du générateur ni du validateur**, car durcir les marges changerait des
cartes (version à incrémenter) pour un risque nul prouvé ci-dessous, et le plan interdit les changements de valeurs de gameplay.

Preuve (outil `tests/j8_chain_check.tscn`) : pour chaque mouvement principal dont le rejeu réel n'atterrit pas sur l'appui prévu,
le héros est posé dans la **vraie arène** (collisions du jeu, ronces actives), le mouvement est rejoué, puis le bot de navigation
reprend depuis la position réelle d'atterrissage et doit atteindre la porte de sortie sans blessure ni blocage (8 s d'immobilité) :

| Jeu de graines | Mouvements rejoués | Écarts | Suites franchissables sans dégât | Échecs |
|---|---|---|---|---|
| 1000-1059 | 21 798 | 150 | 150 | 0 |
| 50000-50059 | 21 864 | 134 | 134 | 0 (1 « délai dépassé » à 60 s : b1/50024, parcours long du bot, réussi avec 240 s ; le délai de l'outil est maintenant de 240 s) |

Résultat : 284 écarts principaux, 284 sans effet en physique réelle ; aucun nouvel écart (rien n'a changé dans les cartes).
Les décomptes diffèrent légèrement de l'unité 1 (150 contre 126) car la chaîne laisse le héros se poser 3 images avant de classer l'atterrissage.

## Vérifications
- Non-régression : `test_runner.tscn` « RESULTAT : 875 ok, 0 echec(s) » (user:// isolé).
- Suite réseau : non lancée, rien de J7 ni de réseau n'a été touché (outils de test seuls).

## Non vérifié / points ouverts
- Temps Web (WASM sans threads) et délai jusqu'au contrôle en navigateur : non mesurés.
- Budget 2 s au pire du plan (unité 6) : **non tenu** aujourd'hui (pire 5,4 s a1, 9,0 s b1 sur cette VM).
- La preuve de chaîne couvre le chemin principal, pas les chemins secondaires (166 + 195 écarts « sans danger » en rejeu isolé).
- Le bot reprend avec un replanning ; un joueur humain peut se tromper d'une autre façon (test humain nécessaire).
