# Geôlier — correctifs de la CI après activation

Dans les scénarios réseau 41, 42 et 43, le Geôlier est encore à **1 568 / 1 568 PV** vers **302 s**. Le Sabreur est à x = 208 devant le pilier qui commence à x = 214. Le boss reste à x = 470. Dans le scénario 41, la situation est visible dès 67 s et persiste malgré les regroupements du Mage. Le combat ne démarre pas. Les anciens chefs pouvaient se rapprocher ou détruire un pilier. Devant le Geôlier, le repli du robot vers l’attaque quand la porte est fermée donnait un ordre de marche horizontal, sans franchissement des blocs fragiles. Le graphe du terrain creusé omet ces corps destructibles. Le Mage pouvait également tirer à la bonne distance avec le pilier sur la trajectoire.

Le robot d’essai saute les obstacles selon les collisions. Le Mage cherche une ligne de tir et utilise la commande de visée existante. Les robots choisissent un bord praticable des marques fixes et attendent hors des zones si leur approche les y ferait rentrer. La suite ajoutée au lanceur vérifie une première touche depuis l’entrée du vrai repaire avec chacun des deux héros sur les deux terrains. Les suites de parcours et u10 exigent toujours la victoire et le franchissement réel.

| Échecs | Cause et correctif |
| --- | --- |
| J3 solo A Sabreur, A Mage, B Sabreur, B Mage (4 parcours) | Les traces s’arrêtent au repaire à 200 s. Le pilotage franchit les obstacles et tient compte des zones fixes. Les jalons et PV restants permettront de distinguer approche, combat et sortie. |
| J3 solo A Sabreur, A Mage, B Sabreur, B Mage (4 bannières) | Sans victoire au repaire, la bannière attendue ne pouvait pas apparaître. Les assertions de franchissement de palier et d’absence d’annonce de réussite finale restent en place. |
| J3 coop locale A et B (2 parcours) | Même arrêt au repaire à 200 s. Les robots franchissent les obstacles et le test exige explicitement la victoire en plus du retour des deux héros. |
| u10 victoire et porte ouverte, puis retour avec les gradins (2 échecs) | Toujours au repaire après la fenêtre de combat de 240 s et la fenêtre de retour de 90 s. Le pilotage traite les obstacles sur le chemin du boss et de la porte. L’assertion de victoire affiche les PV restants. |
| Réseau 5 (A) et 6 (B avec latence/perte), hôtes et invités, code 124 | Le garde-fou shell de 120 s terminait les processus avant que le pilote puisse donner son verdict. Le parcours garde un budget de 120 s dans le pilote, avec un garde-fou shell de 150 s pour la connexion, le diagnostic final et l’arrêt de l’invité. Le pilotage profite du même franchissement physique. |
| Réseau 41 A coupure/reprise à 150 ms, 42 B coupure/reprise à 80 ms, 43 B bestiaire, hôtes code 1 | Le premier pilier bloque l’approche et le boss garde tous ses PV. Les assertions de coupure, reprise, synchronisation, débit et progression passent dans les journaux fournis. Le pilotage corrige l’approche. La comparaison des entités inclut le Geôlier. |

Le scénario 40 termine la route A avec coupure et reprise à 80 ms. En salle d’essai, le duo de robots gagne en **31 s et 32 s réelles** (12b et 12c, 1 568 PV retirés, deux héros debout). Les essais d’attaques primaires au placement contrôlé donnent **46,42 s Sabreur, 53,53 s Mage et 41,40 s Faucheuse** en temps simulé. Ces valeurs mesurent le combat une fois à portée. Les scénarios 11 et 12 et la suite d’activation valident la victoire déclenchée, la Clef personnelle, la progression, l’ouverture et le retour. Les journaux ne justifient aucun allongement des limites de 200 s et 240 s hors ligne ni des parcours réseau longs de 300 s. Les nouveaux jalons permettront de mesurer la durée complète après correction.

## Bilans, protocole et identité

| Échec | Cause et correctif |
| --- | --- |
| Bilan victoire, texte normal et agrandi (2 échecs) | Le panneau affiche « Geôlier vaincu » depuis l’activation. Les deux modes vérifient ce libellé et conservent les assertions de palier franchi, expédition inachevée et absence de victoire finale. |
| Réseau PNJ | L’assertion attendait 9. Elle fixe 10, version choisie à l’activation. Les vérifications de dialogue, de profil et de compatibilité restent en place, dont le refus effectif d’un invité en version 9. |
| Coop guide | Le test mêlait le numéro historique et le décodage du bit. Il vérifie la transmission du bit seul et avec les autres champs d’intention. Le contrôle du numéro de protocole reste dans la suite PNJ. |
| Départs biome_puits | Le titre du Geôlier comporte un sous-titre qui évolue avec son état. Le test vérifie l’instance Geolier dans l’antre. Les deux autres boss conservent leurs vérifications de titre. |

## Six échecs de séquence

Les tests déplaçaient une sonde pendant l’annonce puis appelaient immédiatement les deux pas manuels du boss. Le rectangle d’impact interroge le serveur physique, tandis que le placement lu par le script est déjà à jour. Les sondes attendent désormais deux trames physiques pendant que le boss reste en pas manuel. Cela vérifie le dégagement réel à l’impact et évite qu’une touche au placement précédent fasse échouer les assertions ultérieures sur la même sonde.

| Échec | Attendu vérifié |
| --- | --- |
| Sortie du verrou | Aucun dégât, aucune menace en récupération, titre d’ouverture et durée de 1,35 s. |
| Verrou puis grille retardée | Après la pause de 0,50 s, marque de 36 px centrée sur la nouvelle position à x = 275, identique sur la réplique. |
| Double chute puis traîne | Après le dégagement de la double marque et le repos de 1,25 s, annonce distincte de la bande basse de 120 px. |
| Longue ouverture de la traîne | Après le second dégagement, 1,85 s d’ouverture, sans menace ni dégât reçu. |
| Grille étroite de repli | À x = 390, marque de x = 330 à 366, soit 24 px d’espace depuis le repère du héros. L’annonce dure 1,65 s. |
| Dégâts entiers en ouverture | Le même coup de 20 inflige 8 en garde et 20 en ouverture, sans mutation du coup ni impact reçu par la sonde. |

## Vérification

Les contrôles git diff --check et bash -n tools/run_net_tests.sh passent. La machine interdit Godot et l’accès à GitHub Actions est indisponible depuis cette session. Les durées ci-dessus proviennent des journaux fournis. L’exécution des correctifs et les durées des parcours complets restent à confirmer en CI.
