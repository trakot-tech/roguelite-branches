# Génération V4 — Définitions chargeables des Puits

Le cachot reprend la géométrie et les obstacles du repaire creusé. La descente reprend la géométrie et les postes ennemis de la carte `a1` d’indice 0 du réservoir. Chaque salle possède son propre identifiant et réemploie un point d’arrivée du terrain source.

Le chargement direct passe par `TestArena.load_sector` pendant l’essai des biomes en solo avec `biome_rooms_enabled` activé sur l’instance. Les salles sont hors du trajet et du système de reprise à ce stade. L’essai des Puits emprunte toujours `a1` puis le repaire. Le trajet historique conserve le Carrefour.

La suite `suite_gen_chargement.gd` vérifie les terrains, l’appui et la position du héros à l’arrivée, le remplacement des acteurs et du décor, le refus du chargement par défaut et les destinations des portes existantes. Elle est enregistrée en fin de lanceur. Vérification statique locale avec `git diff --check`. Exécution Godot réservée à GitHub Actions.
