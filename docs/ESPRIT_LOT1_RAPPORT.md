# Esprit 1 — combat

L’Esprit garde le pied du grand arbre avec 800 PV en solo et 1 120 en duo. Au tronc, il annonce un balayage bas pendant 1 s, pour 12 dégâts. Au loin, deux pousses fixes laissent 56 px de passage et frappent après 1,15 s, pour 10 dégâts. Chaque annonce suit le relief. Le dessin, les touches et les menaces des robots partagent les mêmes zones.

À mi-vie, l’Esprit termine le coup engagé et retire ses racines pendant 0,8 s. Il peut ensuite annoncer un balayage après les pousses si un héros se trouve dans la bande et si chacun garde une issue. Le cœur reste exposé 1,6 s en fin de série. Les poses sont dessinées avec des formes provisoires.

La Racine de l’Esprit, l’offre et les gains de victoire suivent le circuit existant. Avant le seuil de sortie, la reprise retourne au seuil d’entrée avec le combat à rejouer. Après le seuil de sortie, la victoire est conservée et une revisite laisse la salle dégagée. Le parcours historique garde BossDraft. Le protocole reste à 11. Le duo V4 annonce la prise en charge du nouveau boss lors de la connexion.

La suite couvre les annonces, le relief, les touches uniques, le refuge de l’invité, la transition, les instantanés, l’offre et la reprise. La régression du lot 4 vise le nouveau boss. Les suites Godot et le passage des trois héros restent à vérifier sur GitHub Actions.

Le test du gradin compare avec la tolérance flottante de Godot les deux rectangles de 16 px produits par les rayons de `_zones_for`, dont l’ordonnée peut varier à l’arrondi près.
