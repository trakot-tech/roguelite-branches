# Rapport — coups V2 du Geôlier

La salle développeur teste la grille retardée, les enchaînements conditionnels et les fenêtres de riposte. L'antre continue d'instancier son boss actuel. Les paramètres et les issues de chaque coup figurent dans [GEOLIER_COUPS_V2.md](GEOLIER_COUPS_V2.md).

La suite du Geôlier couvre les contours, les dégâts et l'annonce inoffensive de la grille retardée, ses sorties à pied avec le Mage et la Faucheuse, la reprise de la visée entre deux coups, la traîne et son repli à distance, la garde et la riposte, ainsi que la copie des marques et le retrait d'une seconde colonne qui coincerait l'invité. Les attentes de PV, de récupération et le plafond de la simulation de victoire ont été adaptés à la V2. Cette simulation injecte les impacts des kits et vérifie la victoire et la Clef. Le banc séparé `tests/mesure_geolier.gd` conserve ses robots et ses graines pour comparer les résultats aux essais précédents.

Vérification locale par `git diff --check`. Les suites Godot, la mesure des victoires et la durée réelle du combat restent à relever sur GitHub Actions.
