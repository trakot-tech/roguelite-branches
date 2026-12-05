# Corruption V4 — lot 1

Le HUD de route affiche « Corruption 0/100 » au départ. Chaque nouveau nettoyage de route ajoute 15 points, dans la limite de 100. L’annonce de victoire indique le gain effectif. Une halte ou un combat de boss ou de mini-boss ne crédite aucun point à lui seul.

Le total et les identifiants des secteurs crédités suivent l’expédition, y compris au changement de biome. Ils sont écrits ensemble dès le nettoyage dans le point de reprise existant. Le combat est rejouable depuis l’entrée du secteur, avec le crédit déjà acquis. Le score absent d’une ancienne reprise est lu à zéro. L’invité lit l’état transmis par l’hôte dans les métadonnées existantes du protocole 5. Le compteur V4 est indépendant des tirages de combat. La corruption régionale de l’ancien déroulé conserve ses règles.

La suite couvre le départ, l’annonce, la reprise immédiate, le retour, le détour, le plafond et les champs absents. Pour le détour avec combat, elle charge une deuxième route existante dans l’expédition de test. Vérification statique avec `git diff --check`. Exécution Godot réservée à GitHub Actions.
