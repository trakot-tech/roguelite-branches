# Génération V4 · Lot 16 · Trois départs au Refuge

En solo avec `--biome-rooms`, les trois portes existantes ouvrent dès la première expédition. Les Puits mènent au Geôlier, les Crêtes au Souverain et la Forêt à l’Esprit. Le Souverain utilise le combat du chef des Crêtes et l’Esprit celui du boss d’essai, avec leurs réglages existants. La victoire ouvre la dernière salle, puis une porte ramène au Refuge et enregistre la fin provisoire du contenu.

La reprise des Crêtes et de la Forêt vérifie l’identité du biome, du plan, de la salle et de son terrain ainsi que l’arrivée. Le point d’entrée suivant conserve la victoire, les visites, les offres restantes et l’état du héros. L’essai continue d’utiliser le dossier `_salles`. Les Crêtes et la Forêt restent « à venir » dans l’essai publié, où la porte des Puits mène toujours à `a1`.

La suite `suite_gen_departs.gd` couvre les seuils publiés, les trois trajets sur profil neuf, les boss et leurs verrous, la reprise après victoire et le retour au Refuge. Elle vérifie aussi le rejet d’une identité de terrain mal typée. `git diff --check` passé. Exécution Godot réservée à GitHub Actions.
