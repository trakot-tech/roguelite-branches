# Combat V4 · Lot 2 · Esquive parfaite

Le compteur `Hero.perfect_dodges` augmente une fois par esquive lorsque l'hôte résout un impact hostile bloqué ou frappe une zone de mêlée quittée par le héros pendant le dash. Une protection préexistante exclut le crédit. L'entraînement peut compter des parfaites. Le circuit historique de maîtrise continue seul à créditer les défis et les âmes de la Faucheuse.

Le compteur vit sur l'instance du héros. Le protocole 9 et les formats d'état et de sauvegarde sont conservés. Le compteur n'accorde aucun bonus de jeu.

La suite `suite_combat_esquive.gd` couvre les impacts répétés, la sortie de zone, le décor, les coups ratés, l'invulnérabilité préexistante, l'entraînement, les crédits historiques, la prédiction et le rejeu, la traversée d'un ennemi face à un mur et le réarmement au sol. Exécution Godot réservée à GitHub Actions.
