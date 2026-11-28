---
name: architecture-routes-roguelite
description: Concevoir les embranchements physiques d'un refuge, graphes de run orientés, rencontres, chemins changeants et convergence vers boss de palier/final sans copier d'autres jeux.
---
# Mission
Transformer une exploration 2D en itinéraires à décisions significatives, où le refuge est déjà un embranchement et chaque route modifie réellement le gameplay.

# Méthode
1. Collecter d'abord les contraintes [V] : refuge embranchement, première région obligatoire, deux boss alternatifs du palier 1, boss final futur, pas de chronomètre, terrain durable, cycle imprévisible, exploration et secrets.
2. Produire un graphe de secteurs avec au moins deux routes au refuge ; les sorties doivent conduire à des expériences différentes mais ne pas nécessiter de créer de nouveaux biomes.
3. Évaluer chaque route sur quatre critères : menaces, opportunités, information, difficulté de traversal. Deux routes cosmétiques ne constituent pas un embranchement significatif.
4. Garantir les jalons initiaux quelle que soit la route (conflit observé, repaire atteignable, première manifestation post-victoire garantie sur route suivante).
5. Prévoir de petites boucles/retours locaux ; progression générale orientée vers l'avant jusqu'aux boss de palier puis au boss final, sans transformer le jeu en couloirs rigides.
6. Garder les choix implicites de faction dans le monde, sans menus « aider A/B », et l'ordre déterministe des actes hostiles en coop.
7. Définir état `route_id`, `sector_id`, `sector_variant`, `run_seed`, état monde et snapshot ; test reprise hôte au début du dernier secteur.
8. Conserver solo et coop : tout itinéraire essentiel est réalisable par un seul personnage ; transition des deux partenaires au même secteur garantie.
9. Inventer de nouvelles géographies, des interactions et de nouveaux arcs : ne jamais reproduire carte/biomes/noms/personnages/animations d'Absolum.
10. Documenter chaque choix [V]/[P]/[O]/[T] et une matrice d'essai solo, 2 joueurs, route A/B, échec, victoire palier, post-victoire surnaturel.

# Tests rapides
- Le joueur peut nommer une différence concrète entre A et B.
- Le choix ne peut pas contourner l'événement pédagogique ou le boss obligatoire.
- Le trajet n'exige pas un build de reliques miraculeux.
- Aucune route ne bloque une sauvegarde de reprise ou une transition coop.
