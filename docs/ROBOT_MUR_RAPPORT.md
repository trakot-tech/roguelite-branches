# Robot du Mage contre un pilier

La mesure du Geôlier relevait trois défaites sur trois, avec 10,7 coups reçus en moyenne. Le Mage restait à x ≈ 432 contre le pilier, à 21 px du bord du boss, en demandant un recul dans le mur. Le robot de cette scène est créé sans `nav_arena`, alors que la défense contre les marques fixes du Geôlier dépendait de ce champ.

Le robot identifie désormais le Geôlier à partir de l'émetteur du télégraphe. Il teste les deux bords des marques et prend la sortie praticable la plus proche. La défense générique contre les frappes de mêlée et de sol utilise aussi ce choix quand le recul est bloqué. Si la marche ne suffit pas, le robot peut tenter un saut tenu au-dessus d'une bande basse ou d'un obstacle, ou une esquive tardive vers l'issue disponible. Il utilise les commandes normales du héros et les collisions du terrain. Les boss et leurs réglages restent identiques.

- **Parcours** (`suite_geolier_ci`, suites de route et de boucle) — mêmes plans, mêmes seuils, priorité conservée pour un saut ou un élan de navigation déjà lancé. Les positions, la première touche et le temps de traversée d'un combat près d'un mur peuvent varier. L'antre utilise le même choix des bords que la salle de mesure.
- **Bestiaire** (`bestiaire_report`) — mêmes groupes, graines et seuils. Les mesures sur terrain plat peuvent varier si un combat atteint une paroi. Les réponses aux charges, vagues et projectiles suivent leurs branches existantes.
- **Équilibre** (`equilibre_report`, `suite_equilibrage`, `mesure_geolier`) — mêmes montages, reliques et critères. Les PV perdus, coups reçus, durées et victoires peuvent varier après une sortie de zone, en particulier pour le Mage face au Geôlier. Les chiffres précédents servent de référence avant correction.

`suite_robot_mur` place le Mage contre un pilier à x ≈ 432 et annonce une grille du Geôlier à x = 470. Le test exige que le corps entier ait franchi le bord droit avant la phase active, puis vérifie l'absence de coup reçu à l'impact. Le robot tourne avec son délai de perception habituel et sans bruit de timing pour rendre ce cas reproductible.

Vérification locale par relecture des appels et `git diff --check`. Le test ciblé et les mesures de combat restent à exécuter sous Godot en CI.
