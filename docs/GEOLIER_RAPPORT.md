# Geôlier des Puits — Lot 1

Lancer le jeu avec les arguments `--solo --dev --encounter=geolier_test --no-guide`. La rencontre s’ouvre sur le gradin gauche de la voûte, avec les deux piliers et la caisse de l’antre. Elle utilise une session sans sauvegarde ni récompense de progression.

Le Geôlier a 760 PV. Le verrou annonce 60 × 36 px pendant 0,85 s et inflige 16 dégâts. La grille annonce une colonne de 48 px centrée sur la cible au premier instant pendant 1,05 s et inflige 18 dégâts. Le contour fixe sert aux dégâts. Chaque héros peut être touché une fois par coup. Après l’impact, le boss récupère 0,90 s puis attend 0,50 s. Le sprite du chef et le signal standard servent pour ce prototype.

La suite exerce les quatre bords de chaque impact, neutralise les i-frames entre les images pour éprouver la touche unique et utilise les commandes du Sabreur pour sortir à pied et en sautant du verrou au sol et de la grille sur le gradin. Elle vérifie aussi la géométrie et les obstacles de la rencontre. Exécution Godot réservée à GitHub Actions.
