# Geôlier — réglage après la mesure V2

Sur les graines 1 à 3 en solo, le Sabreur gagne une fois (55 s), le Mage et la Faucheuse aucune. Le Mage reçoit sept coups en moyenne et finit à 0 PV, la Faucheuse en reçoit six. L’ancien chef donnait respectivement 3/3, 2/3 et 3/3 sur le même montage.

## Diagnostic

- **Défense des robots.** Après 0,25 s de réaction, la défense générique des attaques `melee` et `slam` s’écarte à l’opposé de la source, ou esquive de ce côté si le temps de marche estimé manque. Elle ne recherche ni l’autre bord praticable, ni le saut au-dessus de la traîne. Le Geôlier vérifie pourtant les deux côtés avec les collisions, et accepte un saut tenu comme issue des bandes basses. Le robot peut aussi revenir dans le contour en reprenant l’attaque dès que son corps sort de la marge perçue. Une annonce plus longue peut donc laisser davantage de temps à cet aller-retour.
- **Mage.** Il cherche 70 à 160 px du bord du boss, tire surtout à l’horizontale et ne maintient le tir en défense que s’il regarde déjà sa cible. Une grille fixe peut l’obliger à se détourner ou à reculer contre le relief. Hors ouverture, un Trait de 6 tombe à 2 avec l’arrondi de la garde. Cette attrition prolonge son exposition, même quand il trouve une ligne de tir.
- **Faucheuse.** Le robot de mesure reprend l’approche du Sabreur à 24 px du bord, avec attaque et zone à portée. Il recule devant les marques puis doit se rapprocher avant de toucher. La double chute ne laissait que 0,90 s pour ce retour et la riposte. Avec 90 PV, cinq impacts de 18 dégâts suffisaient à la mettre à terre.
- **Conclusion.** Le code explique des erreurs de placement plausibles que les totaux de mesure ne permettent pas d’attribuer à un coup particulier. Les dégâts par impact et la durée d’exposition sont les leviers communs. Les annonces et les zones restent aux dimensions testées, avec les mêmes enchaînements et pauses entre attaques.

## Valeurs retenues [D]

| Paramètre | Avant | Après |
| --- | ---: | ---: |
| PV solo / duo | 1 200 / 1 680 | 1 120 / 1 568 |
| Dégâts encaissés en garde, Trait et éclats du Mage | 40 % | 60 % |
| Dégâts encaissés en garde, autres coups | 40 % | 40 % |
| Verrou, dégâts / ouverture | 16 / 1,10 s | 10 / 1,35 s |
| Chute de grille, dégâts / ouverture | 18 / 1,10 s | 12 / 1,35 s |
| Grille retardée, dégâts / ouverture | 12 / 1,65 s | 8 / 1,65 s |
| Double chute, dégâts / ouverture | 18 / 0,90 s | 12 / 1,25 s |
| Traîne, dégâts / ouverture | 20 / 1,60 s | 14 / 1,85 s |

Sept impacts à 12 dégâts laissent 16 PV au Mage, et six impacts à 14 laissent 6 PV à la Faucheuse. Ce calcul donne un ordre de grandeur à nombre de coups comparable. Les ouvertures prolongées donnent 0,25 à 0,35 s supplémentaires pour se replacer sur quatre coups. La grille retardée garde sa fenêtre de 1,65 s et la traîne offre la plus longue. Le Trait passe de 2 à 4 dégâts en garde et conserve ses 6 dégâts en ouverture. La baisse de PV de 6,7 % reste modeste pour préserver la durée du combat du Sabreur.

## Prochaine mesure

Sur GitHub, la scène `tests/mesure_geolier.tscn` reprend les trois graines, en solo et avec l’équipement de départ. Cible attendue de 2/3 victoires ou plus pour chaque héros, entre 45 et 120 s par victoire. Comparer les résultats graine par graine, les coups reçus, les PV perdus et les PV restants du boss en cas de défaite ou de délai. Une baisse des pertes à nombre de coups proche indiquerait l’effet recherché sur la marge d’erreur. Le Sabreur à 55 s avant réglage est le point à surveiller pour la borne basse.

Les suites vérifient les nouvelles valeurs, les bords des impacts, les enchaînements, les PV solo et duo et les dégâts en garde et en ouverture. Godot et la mesure restent à exécuter sur GitHub.
