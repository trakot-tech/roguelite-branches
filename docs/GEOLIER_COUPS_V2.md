# Geôlier, attaques V2

Combat des Puits, également accessible en salle développeur en solo et en coop. Les poses, contours et sons déjà présents servent aux annonces. Le remplissage indique le moment de l'impact. Le HUD nomme la « Grille retardée » dès son annonce et affiche « Ouverture » pendant la récupération ou l'étourdissement.

| Coup | Annonce et durée | Impact | Comment l'éviter | Ouverture |
| --- | --- | --- | --- | --- |
| Verrou | Claquement, pose du verrou et bande basse de 60 × 36 px devant lui, 0,85 s | 10 dégâts, 0,10 s | Reculer hors de la bande, passer derrière lui ou sauter au-dessus. | 1,35 s sur place |
| Chute de grille | Pose du treuil et colonne de 48 px sur la position initiale de la cible, 1,05 s | 12 dégâts, 0,10 s | Marcher de côté hors du contour. La colonne atteint aussi les gradins. | 1,35 s sur place |
| Grille retardée | Pose du treuil, colonne de 36 px et mention « Grille retardée », 1,65 s. La marque garde sa position pendant l'attente. | 8 dégâts, 0,10 s | Sortir à pied par le bord libre. Le Mage peut s'écarter latéralement et rester à portée de tir. La Faucheuse peut sortir du côté du boss pour rendre la Moisson. | 1,65 s sur place, assez pour se replacer avant la riposte |
| Double chute | Deux marques de 48 px, à 80 px l'une de l'autre, 1,20 s | 12 dégâts, 0,10 s, une seule touche par héros | Sortir par le bord libre ou prendre les 32 px entre les colonnes. La seconde est retirée si elle ferme la fuite d'un héros ou déborde de la salle. | 1,25 s sur place |
| Traîne | Pose du contrepoids et bande basse de 120 × 36 px, 1,10 s | 14 dégâts, 0,10 s | Saut tenu au-dessus de la bande, passage derrière le Geôlier ou retrait par le bord libre. | 1,85 s sur place, le temps de revenir pour Moisson ou Guillotine |

En phase 1, le verrou ou la chute simple peuvent être suivis d'une grille retardée. En phase 2, le verrou appelle une double chute, puis la traîne si la cible est à portée. À distance, la grille retardée peut prendre le relais après la double chute. À chaque maillon, l'hôte choisit la cible selon l'attention partagée et fixe les zones à sa nouvelle position. Il vérifie une sortie pour chaque héros pris dans la zone, compte tenu des collisions. Il peut changer de coup ou attendre si aucune option sûre ne se présente. La colonne étroite sert aussi de repli quand les coups principaux échouent à cette vérification.

Il y a toujours l'ouverture prévue après l'impact, puis 0,50 s sans attaque avant l'annonce d'une suite. Entre les séries, la pause passe de 0,85 s à 0,50 s à mi-vie. La transition intervient après la récupération du coup en cours et laisse 0,45 s à sa pose pendant la pause de 0,50 s. Un étourdissement annule la suite prévue.

En garde, le Geôlier encaisse 40 % des dégâts des héros, ou 60 % pour le Trait et les éclats du Mage, avec un minimum de 1 par touche positive. Tous les coups infligent leurs dégâts entiers pendant la récupération ou l'étourdissement. Le Geôlier part avec 1 120 PV en solo et 1 568 PV en duo. Le Mage peut conserver une ligne de tir dégagée depuis le côté droit du sol. La Faucheuse peut revenir à la pointe de la faux pendant les ouvertures et garder le saut pour la traîne. La prochaine mesure vise au moins deux victoires sur trois par héros et des victoires de 45 à 120 s. Voir [le rapport de réglage](GEOLIER_REGLAGE_RAPPORT.md).

L'invité lit les zones globales de l'hôte dans `gz` et la durée restante de la pose de phase dans `pu`. Le protocole est à 10 depuis le raccordement aux Puits. Les messages qui omettent ces champs restent lisibles. Les contours d'un impact et ceux de son annonce coïncident.
