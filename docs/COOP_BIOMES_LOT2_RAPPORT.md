# Biomes en coop — Lot 2

Dans l’essai `--coop-biomes-trial`, l’hôte attend les deux héros debout dans la même ouverture pendant 0,6 s. L’invité doit avoir confirmé la carte de départ. Le franchissement vérifie le seuil d’arrivée, remet à zéro le maintien et ouvre une nouvelle visite. Les commandes de l’ancienne visite sont écartées. Le solo et le duo public gardent leurs parcours.

Les deux héros arrivent au point vérifié du plan et gardent leurs PV, leur kit et leur progression d’expédition. Les salles retrouvent leurs états de portes, d’occupants et de récompenses. Une offre non prise garde sa place, son identifiant et sa position. Le champ de place est facultatif et les anciennes offres gardent leur attribution à J1. Le protocole actif reste 11.

- Scénario ENet 48 à 80 ms par sens et 2 % de pertes. Deux robots traversent la galerie de la Forêt dans les deux sens et comparent les visites, les seuils, les portes, les PV, les ultimes, la corruption et deux offres de test.
- Scénario ENet 49 à 150 ms par sens et 5 % de pertes. Un héros attend seul, puis les deux visent des portes distinctes. Le regroupement avec un héros à terre bloque le départ jusqu’au relevé par l’invité avec la commande ordinaire.
- La suite hors ligne couvre une confirmation périmée, une arrivée invalide et une tentative avec l’ancienne porte. Les scénarios historiques sous latence restent dans le lanceur. La graine de simulation réseau existante est 12345.

Le lanceur passe `bash -n` et le diff passe `git diff --check`. Les suites Godot attendent leur exécution sur GitHub Actions.
