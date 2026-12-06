# Biomes coop — lot 7

Une nouvelle session hébergée ouvre les Puits, les Crêtes et la Forêt au Refuge. Les joueurs doivent être connectés, debout et réunis au même seuil ou repère de voyage. Pendant une coupure, l’hôte peut poursuivre le combat et les gains du partenaire restent liés à sa place. Une reprise des communautés conserve son carrefour et son chef jusqu’au retour au Refuge. Le départ suivant ouvre les biomes.

Le protocole 11 annonce la capacité V4 par un champ facultatif du registre de clans de l’invité. Après un parcours historique, un invité sans cette capacité reçoit une demande de mise à jour et peut retrouver sa place avec son jeton. Les parties publiques utilisent les sauvegardes et profils ordinaires. L’argument d’essai conserve ses dossiers dédiés.

La suite hors ligne couvre les trois sorties, le blocage d’un départ sans partenaire et la reprise publique au même seuil avec la place de l’invité réservée. Le lanceur ENet ajoute les scénarios suivants.

- À 80 ms par sens et 2 % de pertes, chaque départ mène jusqu’à une victoire contre son boss et au retour au Refuge. Le Mage héberge le trajet des Crêtes et rejoint les deux autres.
- À 150 ms par sens et 5 % de pertes, le duo atteint la clairière du marais. L’hôte poursuit le combat pendant la coupure et le duo prend le passage des racines après reconnexion avec le même jeton.
- À 80 ms par sens et 2 % de pertes, le jeu produit un seuil de la route B au format historique. Une relance publique le reprend, termine le conflit et le repaire, puis vérifie la bascule au Refuge. Les scénarios historiques A et B et les suites solo visibles restent dans la recette.

Les contrôles locaux couvrent la syntaxe shell et les espaces du diff. La compilation GDScript et les scénarios ENet restent à vérifier sur GitHub Actions.

## Corrections après relecture

- Si l’écriture de `.gains` échoue, chaque seuil reporte les lots encore en attente. Au Refuge, la reprise de clôture reste disponible jusqu’à l’écriture de la file. Un redémarrage recharge cette file depuis la reprise.
- L’hôte contrôle la Faucheuse de chaque place selon son propre déblocage. Le champ facultatif suit l’annonce de connexion et la reprise. Une ancienne reprise où l’invité joue déjà la Faucheuse conserve ce héros.
- Le protocole 11 transmet toujours le tableau de techniques dans la demande historique. Un ancien hôte peut le filtrer normalement.
- L’instantané transmet les reliques à bonus de l’invité. Cabre affiche « Déjà équipée » ou « Inventaire plein » selon l’équipement confirmé par l’hôte.
- La halte des Puits attribue une offre d’arme par place en duo. L’hôte arbitre la prise et réécrit le seuil du lieu avec l’arme prise et l’offre restante. Les reprises antérieures gardent la première offre de l’hôte ou sa prise acquise, puis ajoutent l’offre du partenaire.

La suite `suite_coop_biomes_relecture.gd` couvre les cinq corrections, dont la panne réelle d’écriture et le redémarrage au Refuge. Elle est enregistrée en fin de lanceur. Exécution Godot et ENet à vérifier en CI.

## Correctifs des scénarios réseau 51 à 55

- **51 et 52.** Dans `_coop_station_round_trip`, l’expression conditionnelle produisait un `Array` non typé que le pilote affectait directement à un `Array[StringName]). Le pilote remplit désormais le tableau typé avec `.assign()`. La revue des chemins de voyage, de reprise et des tableaux d’identifiants réseau n’a pas relevé la même affectation dans le jeu.
- **53.** Sans `--bestiaire`, `Bestiary.active()` est faux sous `--net-test`, si bien que le Cachot charge son fantassin de base et ignore la composition épinglée, quelle que soit la graine.
- **54.** Le même argument manquant empêche le chargement du duo cible corrompue et fantassin nécessaire pour distinguer l’âme du dernier coup de l’XP de participation.
- **55, premier invité.** L’échec au chargement du combat fait sortir le premier invité avec le code 1 transmis par l’hôte, avant le scénario de sauvegarde puis coupure forcée.
- **55, second invité.** Le lanceur redémarrait l’invité malgré le code 1, alors que l’hôte avait déjà terminé, ce qui conduit au délai shell de code 124.
- **Lot 6.** Les trois scénarios réutilisent la composition épinglée du Cachot et omettaient aussi `--bestiaire`, y compris au redémarrage depuis la sauvegarde.
- **Lot 7.** Les départs publics et le détour n’exigent aucune cible épinglée, mais `--net-test` y supprimait également la faune des parcours publics.

Le lanceur active le bestiaire pour 53 à 55, 57 à 59 et les parcours publics 60 et 61. La variante sans cible du 53 conserve sa vérification à corruption initiale nulle. Le scénario 55 relance l’invité après la coupure attendue et sa détection par l’hôte. Le scénario 57 attend toujours le marqueur du combat en l’absence du partenaire et termine en échec s’il manque.

La suite `suite_coop_biomes_ci.gd` vérifie les acteurs réellement chargés au Cachot avec la composition du pilote, dans les deux états du bestiaire. Syntaxe Bash, espaces du diff et relance du scénario 55 avec des processus simulés vérifiés localement. Compilation GDScript et exécution ENet à vérifier en CI.

## Quatre échecs hors ligne après l’ouverture

- **Correctifs Puits — attente obsolète.** La clôture d’une expédition solo suivie d’un hébergement ouvre une nouvelle expédition V4 au Refuge. Le test exige les trois portes publiques en mode hôte, garde le parcours historique pour la variante solo explicitement demandée et vérifie toujours l’abandon unique, les gains et l’effacement du seuil.
- **Départ rapide — scénario hôte incomplet.** L’hôte arrive bien au Refuge. Seul à la porte, il ne pouvait plus sortir. L’affichage de `-1 / 60` donnait `-0.0 s`. Le test place un invité simulé déjà prêt à la porte B, puis chronomètre la marche réelle de l’hôte et le maintien de la porte jusqu’à l’entrée des Crêtes. La limite de cinq secondes et la fin du guide restent vérifiées.
- **Halte — défaut du jeu.** Le seuil contenait les améliorations, mais la lecture des inventaires en mode hôte ignorait leur champ réservé au solo. La reprise le relit maintenant pour les deux places en V4. Le test de la halte exige toujours le seul retour de l’offre hôte et vérifie l’amélioration de l’invité absent. Une suite en fin de lanceur relit un seuil depuis un nouvel hôte avec une amélioration différente par place.
- **Présentation — attente obsolète.** Le descriptif du lot 7 présente les trois biomes en solo et à deux. Le test vérifie ce périmètre et conserve les mentions sur les visuels provisoires, le boss final à venir et le jeu par Internet encore non vérifié.

Le balayage de `tests/` et `scripts/` ne relève plus de continuation de condition commençant par `and` ou `or` dans une fonction anonyme. Les conditions retravaillées gardent leurs opérandes. Les quatre cas et les scénarios réseau restent à rejouer en CI.

## Échecs réseau après les 9 130 tests hors ligne

- **54 et 55, deux Faucheuses — scénario.** Le profil isolé de l’invité omettait la quête terminée, donc l’hôte lui attribuait le Mage conformément au déblocage individuel.
- **54 et 55, frappe non létale de J2 — scénario.** La frappe de faux attendue était confiée au Mage et la chauve-souris était immobilisée à sa position de vol courante, deux conditions que le pilote corrige en préparant le kit demandé et en replaçant la cible à son poste avant le premier coup.
- **57, carte et offres après reconnexion — scénario.** Le rapport de l’invité lisait l’identité du réservoir, vide pour une salle coop V4, ce qui faisait expirer l’attente avant la comparaison des offres.
- **58 et 59, héros et PV après reprise — scénario.** La même comparaison d’identités incompatibles renvoyait un rapport vide avant que les assertions puissent lire les héros et leurs PV.
- **60, passage de la Descente à l’Antre — pilotage de la recette.** Le pilote de porte de l’invité se fondait sur ses appuis prédits pendant les réconciliations de la Descente, alors que le maintien de la porte dépend des positions autoritaires des deux héros.
- **60, erreur dans `HeroBot._exec_edge` — robot.** Un mouvement encore mémorisé référençait un appui absent du graphe courant, et la lecture directe de sa bande levait une erreur.

Le pilote compare maintenant l’identité V4 et l’empreinte de la géométrie reconstruite pour la visite attendue. Il compare toujours les offres et les héros avec leurs PV. Dans la Descente, le robot invité lit les appuis de l’hôte et ses intentions transitent par l’invité comme pendant le combat. Le test exige toujours une seule transition par la porte et la confirmation du seuil par l’invité. Le diagnostic du passage reste à confirmer en CI.

Le robot invalide les étapes dont le graphe a changé et lit les bandes avec une valeur par défaut. Les mouvements valides conservent leurs règles. La suite ajoutée couvre le profil préparé, la comparaison des cartes et les deux cas de navigation, avec ou sans appui valide. `git diff --check` et la syntaxe Bash du lanceur passent. Godot et ENet restent à vérifier en CI.

## Quatrième CI réseau

- **54 et 55 — scénario.** À la première frappe sur le fantassin, le pilote déplaçait son corps depuis le pilier et lançait la requête physique de la faux dans le même pas, sans laisser la nouvelle position être prise en compte.
- **60 — robot.** La porte de l’Antre était ouverte après la victoire, mais le robot de l’invité pouvait déclarer un saut raté après quatre pas alors que l’entrée relayée mettait environ 160 ms à revenir chez l’hôte.

Le fantassin reste à un poste distinct pendant les quatre frappes. Le robot attend l’application des commandes relayées avant d’évaluer l’atterrissage et ralentit à l’approche d’un appui précis. La recette vérifie toujours les auteurs des coups, les âmes et l’XP, le maintien normal de la porte et la confirmation de la visite par l’invité. Les journaux ne donnaient ni les PV lors du coup raté ni les positions au seuil, désormais journalisés si l’échec revient. La suite hors ligne couvre le saut en transit et l’échec après le délai. Exécution Godot et ENet à confirmer en CI.

## Cinquième CI réseau

- **60 — Descente.** Les deux robots n’ont pas atteint la porte ouverte de l’Antre avant le délai, l’invité relayé restant bien en contrebas.
