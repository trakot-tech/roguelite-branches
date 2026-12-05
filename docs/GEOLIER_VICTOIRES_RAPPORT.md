# Geôlier des Puits — Lot 3

Dans `geolier_test`, la victoire du Sabreur, du Mage ou de la Faucheuse crée un seul socle personnel. Prendre la Clef du Geôlier applique le facteur de recharge 0,94. La suite vérifie l'absence de socle avant la victoire et l'unicité de l'offre et de la prise après répétition du dernier coup et de l'interaction.

Chaque essai commence avec un héros sans bonus d'équipement et un boss à 760 PV. Les impacts des attaques primaires reprennent les dégâts et cadences de départ. Le placement d'esquive est simulé. Le boss joue ses deux phases, avec au moins un impact observé dans chacune. La durée jusqu'à la victoire figure dans le résultat de chaque essai, plafonné à 59 s simulées. Ces durées mesurent les scénarios de test.

La salle développeur est hors expédition. Les vérifications du retour, du raccourci, de la sortie et des anciennes reprises relèvent des suites `suite_gen_parcours.gd`, `suite_gen_retours.gd` et `suite_gen_reprise.gd`. La reprise avant et après la prise de la Clef du prototype ne s'applique qu'une fois le combat raccordé au parcours.

Vérification locale avec `git diff --check`. Les résultats Godot sont à relever sur GitHub Actions.
