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
