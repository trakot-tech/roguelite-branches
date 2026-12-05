# Combat V4 · Lot 4 — Enchaînement du Mage

Un trait ouvre une fenêtre de 0,45 s après son verrou pour commencer un lourd au sol. Le lourd conserve sa préparation, sa charge et sa récupération. S’il a été lié, le premier trait tiré dans les 0,45 s après sa récupération prend le rayon du projectile lourd (5 px). Le lourd lancé en l’air conserve la plongée et son explosion à l’atterrissage.

Un nouvel appui sur léger dans les 0,45 s suivant la fin de l’esquive réserve un tir de sortie du même rayon. Si le trait est en recharge, le tir part dès qu’il est prêt, dans la direction enregistrée à l’appui. Le maintien continue de produire des traits ordinaires en attendant un nouvel appui. Les dégâts, les recharges et la vitesse des traits gardent leurs valeurs existantes.

La visée manuelle donne la priorité au second stick, puis à l’axe vertical tenu. Le Mage peut orienter un trait ou un lourd vers le bas même au sol. Le lourd lit l’intention au moment du tir. Une interruption ferme les fenêtres et annule une préparation en cours.

Les deux kits partagent les points d’entrée de `HeroKit` pour ouvrir, avancer et restaurer les fenêtres. L’hôte crée les projectiles. La prédiction et le rejeu simulent les fenêtres grâce au champ facultatif de l’état de mouvement. Le protocole en vigueur et les sauvegardes gardent leur format.

La suite `suite_combat_mage.gd` couvre le lourd court et chargé, le retour au trait, l’expiration, la visée haute et basse, la sortie pendant la recharge, le maintien, la plongée, l’annulation et le rejeu. `git diff --check` passé. L’exécution Godot reste à vérifier dans GitHub Actions.
