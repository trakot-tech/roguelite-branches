# Mage — Récompense d’esquive parfaite

Pendant les 0,45 s du bonus, le prochain tir ordinaire disponible émet le projectile du lourd non chargé (14 dégâts de base, rayon de 5 px, brise-garde et son du lourd). Le tir conserve son verrou et sa recharge ordinaires. Un essai pendant la recharge préserve le bonus.

Le tir consomme la fenêtre via l’état de liaison existant, y compris au rejeu. L’hôte émet le projectile et résout les dégâts. La visée vers le bas fonctionne aussi au sol.

La suite du bonus vérifie la recharge, la restauration et l’expiration de la fenêtre. La nouvelle suite vérifie le tir renforcé unique, le rejeu sans projectile et le retour immédiat au profil ordinaire au tir suivant. Vérification statique avec `git diff --check`. Suites Godot à exécuter sur GitHub Actions.
