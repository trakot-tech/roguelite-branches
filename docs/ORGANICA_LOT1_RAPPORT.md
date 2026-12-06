# Organica · Lot 1 — Seuil après la Retenue

La démo garde son carton de fin, le Relevé de la Retenue et le retour au Refuge. Une ancienne reprise garde son parcours, même si l’essai est activé à la relance.

L’essai solo s’ouvre avec `--solo --dev --organica-trial`. Il utilise un dossier de sauvegarde séparé. Le Refuge fixe le parcours avec le champ facultatif `extended_route_version` (version 1).

Dans l’essai, le Veilleur donne le Relevé et un bilan intermédiaire. Après validation du bilan, la porte de la Retenue mène à une salle d’attente d’Organica. L’équipement, l’or et les améliorations suivent le héros. Le passage ne crédite aucune victoire complète. On peut quitter l’essai depuis la pause.

La suite `suite_organica_lot1.gd` couvre la démo, l’accès interne, la porte, le crédit et les reprises avant la victoire, après la victoire et après la porte. Vérification statique locale avec `git diff --check`. Exécution Godot attendue sur GitHub.
