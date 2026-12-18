# Organica, lot 4a — chargement du bloc par zones (candidat, non publié)

Base de travail : v2 `c47520f3dc5b3a1717f91440faa7cfedf75b66a4`. Patch 4a seulement. Par défaut, ni le jeu, ni l’essai Organica ordinaire ne montent le bloc.

## Essayer la préparation 4a en solo

- Natif : lancer le projet avec `-- --organica-bloc`. Le jeu démarre dans la salle d’attente d’un essai séparé.
- Web privé : `?organica-bloc=1`, puis le bouton « Essayer Organica ». Pas de démarrage automatique Web. L’essai utilise `user://organica_bloc`, distinct de l’essai Web ordinaire et du jeu. Quitter garde le seuil d’attente historique ; le format de stockage et la reprise « salle + position » ne font pas partie de ce lot.
- Dans 4a les salles sont encore closes et leurs anciennes portes au bouton servent à éprouver le montage et le démontage. Ce n’est pas encore le parcours continu.

## Montage

Chaque cellule du placeur occupe 512 × 208 px, coordonnées signées. Seuls la salle active et les voisins reliés par un tronçon physique ont des nœuds de terrain, corps de collision et acteurs montés ; le modèle logique et sa mémoire restent disponibles. Les portails ne préchargent pas leur destination. Les acteurs des zones préchargées attendent le focus. Les nœuds d’une zone conservée ne sont pas reconstruits sauf si son terrain a changé. Monstres tués et cœurs détruits utilisent le registre Organica existant ; les PV actuels d’un cœur retiré sont gardés en mémoire pour la durée de l'essai. Pas de nouveau gain ou objet ajouté dans 4a.

## Recette et suite

`tests/suite_organica_block_stream.gd` : adressage négatif, zones et couloirs, pas de précharge par portail, mémoire/enveloppes et graines.
`tests/suite_organica_block_mount.gd` : vrais corps Godot, éviction et conservation de nœuds, monstre non réapparu, lancement du menu et déplacements par les portes temporaires.

4b ouvrira et validera les bords réels à pied, traitera les passages, le focus et la carte sans changement de secteur à pied. 4c vérifiera les deux clients, la limite de zone et la reconnexion. Aucun changement de protocole réseau en 4a.

**Non vérifié** : navigateur/rendu, performance et ressenti, aucune continuité des bords ni coop sur le bloc à ce stade. Pas de mesure de la mémoire totale du modèle, ni de publication.

## 4b — bords physiques et parcours solo

Le patch 4b ajoute une grille locale par cellule résidente et ouvre les seuls tronçons explicites du lot 3, plus la jonction interne d’une salle à deux cellules. Un bord horizontal se marche, un puits vertical se franchit sur des plateformes traversables avec le saut de base et bas+saut. Les raccourcis, valves et sortie gardent le bouton. Les doubles cases et les couloirs corrigent la parité du plan, sans nouveau butin ni rencontre. La caméra, le héros et l’époque du secteur restent en place lors d’un changement de focus à pied. La mémoire et la mini-carte découvrent la salle quand les pieds y entrent ; un couloir traversé est affiché localement, jamais seulement parce qu’il est voisin.

En cas de contraction en attente, l’ancien déclenchement reste un passage au bouton ; aucun changement de terrain n’est fait sous un héros pendant un passage continu. Les fermetures, les cœurs et les ouvertures sont spécifiques à l’essai OFF par défaut. La recette de terrain vérifie 32 placements, les bords non liés qui restent fermés et les trois héros de base sur des colliders natifs. La scène de jeu vérifie aussi un passage piéton sans recharger le secteur. La coop du bloc, la reprise exacte, la traversée humaine de toute une run et le navigateur restent non vérifiés ; aucune publication.

## 4c — candidat duo natif

Hôte : `-- --host --organica-bloc`. Invité : `-- --join=ADRESSE --organica-bloc`. L'essai duo prépare des dossiers distincts ; les anciens paramètres restent valables hors de l’essai. Un invité sans la capacité facultative versionnée peut rester dans la coop ordinaire, mais n’entre pas dans le bloc. Split et mirror sont éteints pour ce mode. Le protocole 12 ne change pas. L’hôte reste l’autorité du centre, des monstres et des portes. Pour un passage à pied, la visite réseau ne change pas ; une preuve de terrain (graine, variantes dans la zone, empreinte) et une révision accompagnent la vue. L’invité monte les vrais corps de collision avant d’appliquer la nouvelle révision et confirme via le canal existant. Avant l’accord, le terrain hors zone n’est pas accessible. Un bord qui ferait retirer le terrain de J2 reste fermé ; le regroupement le rouvre.

Recette : `python3 tools/run_cb35c_organica_duo.py --case both`. Deux vrais Godot/ENet avec 80 ms par sens et 2 % de perte simulée. La préparation place les deux joueurs dans une salle de test, puis les deux passent à pied : pas de téléportation après la mise en place. On compare positions, corps, collisions et visites après convergence. Le témoin OFF utilise le Refuge et ne monte aucun bloc. `suite_organica_block_wire.gd` éprouve notamment l’empreinte erronée et le verrou de branche. Pas d’écriture de nouveau format ni de publication.

**Non vérifié dans ce candidat** : parcours duo complet depuis la Retenue, portails duo en chaîne, franchissement vertical sous latence, coupure/reconnexion au milieu d’un changement de zone, cas réseau ON/OFF et ancien client réellement lancé, temps de chargement dans le Web ou Windows. La reprise salle + position reste lot 5.
