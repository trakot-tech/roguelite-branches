# Biomes coop — lot 6

L’essai `--coop-biomes-trial` conserve le monde de l’hôte, son point de reprise et les profils dans ses dossiers dédiés. L’invité garde son jeton entre deux lancements. Après une coupure, la place reste réservée jusqu’au Refuge. L’hôte poursuit le combat et crédite les deux parts du nettoyage. Les portes et les voyages attendent le regroupement des deux héros après vérification de la carte. Les offres restent liées à leur place.

Après une panne, l’hôte peut choisir la reprise technique au menu ou relancer avec `--resume`. Le seuil enregistre les deux héros, le jeton, l’identité du plan et du terrain, les offres acquises au seuil et les reçus. Les gains de profil du seuil peuvent être renvoyés après relance grâce aux reçus du lot 5. Les deux copies reçoivent ensemble le solde d’or, le reçu et le prochain bénéficiaire des trois pièces. La reprise vérifie ces données et signale le recours au secours ou l’absence de seuil utilisable. L’abandon volontaire suit la clôture habituelle.

La suite hors ligne couvre un ancien fichier sans champs duo, le contrôle du plan et la lecture du secours avec conservation de l’alternance. Le lanceur ENet ajoute la coupure de l’invité au seuil à 80 ms et 2 % de pertes, puis deux pannes de l’hôte à 150 ms et 5 % de pertes, dont une avec le principal corrompu. Les robots franchissent les portes du premier trajet. Les rencontres épinglées et les dégâts sans participant isolent les cinq pièces de corruption. Le scénario de route A historique sous latence reste dans le lanceur.

`bash -n tools/run_net_tests.sh` et `git diff --check` passent. La compilation GDScript et les scénarios Godot restent à exécuter sur GitHub Actions.
