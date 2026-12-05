# Génération V4 · Lot 14 · Plan des Crêtes

Le plan fixe l’axe Entrée → Remparts → Passage de la corniche → Bastion du Souverain → Sortie. La cave forme un détour en aller-retour depuis les remparts. Chaque liaison a un seuil et une arrivée au sol de chaque côté. Vaincre le Souverain débloque le passage du bastion à la sortie.

La graine départage deux profils de la corniche. Si le profil tiré est indisponible, le plan prend l’autre profil ou, à défaut, une galerie horizontale creusée dans le massif. Le profil retenu entre dans l’empreinte du plan des Crêtes et suffit à reconstruire les salles. Les Crêtes gardent le statut « à venir » dans le graphe du monde.

La suite `suite_gen_cretes.gd` couvre le tracé, les liaisons et leurs arrivées, l’ancrage des terrains, le verrou du boss, la reconstruction des variantes et du repli, ainsi que la traversée du passage dans les deux sens avec `ReachSim`. Exécution Godot réservée à GitHub Actions.
