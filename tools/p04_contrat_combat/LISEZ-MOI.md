# Bac isolé du contrat combat (Production 04, lot B01)

Copie telle quelle de `combat/godot/` du pack P04 : un petit projet Godot à part, qui ne dépend pas du jeu.
Il vérifie la grammaire C/T des 33 combos et les phases des coups (`golden.json`) dans le vrai moteur.
Le fichier `.gdignore` empêche le jeu de l'importer. La CI le copie hors du dépôt puis le lance :
`godot --headless --path <copie> --script res://test_contract.gd`.
Ne jamais copier ce `project.godot` dans le jeu.
