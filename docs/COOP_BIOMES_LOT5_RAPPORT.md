# Biomes coop, lot 5 — Âmes, XP et reçus de profil

Dans l’essai `--coop-biomes-trial`, l’hôte attribue la jauge d’âmes au dernier héros ayant touché la cible, une fois par élimination, avec les règles du kit. Chaque place qui a touché la cible dans les dix dernières secondes reçoit l’XP, l’essence et les compteurs prévus. L’or ordinaire rejoint la bourse d’expédition de cette place. Les gains de profil deviennent acquis au seuil suivant. L’âme permanente d’un mini-boss est acquise à sa défaite et la quête conserve une âme par biome.

Les profils de l’essai et la file de l’hôte sont isolés des sauvegardes publiques. Chaque gain porte un identifiant d’expédition, de place et d’événement. Les gains en attente de l’invité suivent son jeton. L’invité applique chaque lot et inscrit ses reçus dans la même écriture atomique, puis confirme les identifiants. Après une coupure, la relecture du même profil permet de confirmer un renvoi sans l’appliquer de nouveau. Les champs sont facultatifs et les échanges réutilisent les messages fiables existants. La reprise du monde et du secteur après arrêt de l’hôte relève du lot 6.

La suite hors ligne couvre l’ancien format, un échec d’écriture, la relecture, le renvoi et l’âme permanente d’un mini-boss. Le scénario ENet à 80 ms par sens et 2 % de pertes fait combattre deux Faucheuses sur des profils distincts. Il contrôle l’âme du dernier coup, l’aide récente et l’aide vieillie sur l’horloge de la cible. À 150 ms et 5 %, le premier invité écrit son profil puis son processus est tué avant confirmation. Il redémarre avec le même jeton et le même profil. Le test exige un renvoi, sa confirmation et la relecture inchangée des deux profils. La route A historique est rejouée sous latence.

`bash -n tools/run_net_tests.sh` et `git diff --check` passent. Exécution Godot et résultats ENet en attente de la CI.

Le commit est livré dans le bundle Git `COOP_BIOMES_LOT5.bundle`. Les métadonnées du worktree sont hors du dossier autorisé pour les écritures.
