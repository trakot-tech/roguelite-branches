# Coupe de précision en coop

L’hôte transmet un identifiant croissant avec le rectangle de la Coupe pendant sa durée d’affichage. Le Sabreur invité conserve ses autres effets locaux et affiche chaque activation reçue une seule fois. La prédiction applique le verrou lorsque la jauge le permet. Le Rayon du Mage et le Balayage de la Faucheuse affichent déjà l’effet reçu de l’hôte, y compris pour un héros prédit.

La suite Sabreur couvre le rejeu sous le seuil, la prédiction réussie, les instantanés répétés jusque après expiration et la lecture d’un ancien instantané. Vérification statique avec `git diff --check`. Suite Godot à exécuter sur la CI.
