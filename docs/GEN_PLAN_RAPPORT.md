# Génération V4 — Plan minimal des Puits (lot 1)

`BiomeLayout.build_puits()` construit un axe fixe entre cinq salles, de l’entrée à la sortie via l’antre du Geôlier. `validate()` contrôle les salles fixes, les liaisons bidirectionnelles et l’accessibilité depuis l’entrée. La sortie est reliée uniquement à l’antre. Le plan est indépendant du chargement en jeu.

**[D]** Cible de 5 à 10 min hors boss, à mesurer après raccordement, avec 10 à 15 min réservées à un biome plus ample. L’axe alterne un cachot serré et un grand puits vertical. Pour les lots suivants, le premier raccourci débouchera sur un lieu reconnaissable. La Forêt utilisera des passages entre racines avec la commande de voyage commune. Une fissure et un bruit de chaînes signaleront le premier cachot secret. Une halte calme sur un détour court accueillera d’abord l’autel d’arme et le soin, puis la vente de reliques. Une route cachée sera affichée dès la victoire sur son boss secret et proposée après la victoire sur le boss principal.

La suite `suite_gen_plan.gd` couvre la stabilité des identifiants, l’indépendance des constructions, les connexions invalides, une salle isolée et le passage obligé par l’antre. Exécution Godot attendue sur GitHub Actions.
