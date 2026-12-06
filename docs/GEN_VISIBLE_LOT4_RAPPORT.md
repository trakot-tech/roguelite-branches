# Génération visible · Lot 4 · Forêt

La porte du Refuge mène à la lisière en solo normal. Après le Geôlier ou le Souverain, la carte du monde propose la Forêt si elle reste à franchir. Le champ facultatif `public_foret` conserve les destinations des reprises antérieures jusqu’au retour au Refuge. La coop conserve son parcours historique.

La carte locale révèle les salles visitées. Une fois la lisière et la clairière découvertes, le voyage relie les deux repères de racines avec leurs arrivées dédiées sur sol plein. Le passage par les racines conserve les PV et inscrit le seuil de reprise. Après l’Esprit, la trouée mène au Refuge et le bilan annonce que le boss final est à venir.

La suite `suite_gen_visible_lot4.gd` couvre les seuils dans les deux sens, les arrivées du voyage rapide, les reprises au repère et après l’Esprit, l’ancienne reprise des Puits et le filtrage des portes du robot. Elle vérifie chaque arrivée contre tous les seuils avec `SectorGate.contains`, y compris au retour vers le Refuge, sur les deux profils et le repli. La suite `suite_gen_foret.gd` conserve les vérifications de reconstruction et de franchissement des trois terrains avec `ReachSim`.

La case **puits_publics** de **Captures en jeu** ajoute la Forêt aux exports Linux et Web. Le Sabreur et le Mage jouent les graines 51803 et 2, en direct ou avec un aller-retour complet par la galerie avant l’Esprit. Sur Linux, la commande accepte `--fumee-puits --fumee-foret` et `--fumee-detour`. Le robot déclenche uniquement le seuil qu’il vise.

En lecture statique, au moins 48 px séparent horizontalement toute arrivée du centre du seuil le plus proche, pour une demi-largeur de détection de 22 px. Le diff, la provenance des visuels, le YAML et la matrice Python avec des résultats simulés ont été vérifiés localement. Les suites Godot et les trajets autonomes restent à exécuter sur GitHub Actions.
