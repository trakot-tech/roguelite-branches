# Combat V4 · Lot 3 — Enchaînement du Sabreur

Un léger au sol ouvre la fenêtre de combo existante. Si le lourd démarre dans cette fenêtre, son impact ouvre 0,45 s après sa récupération pour placer le finisseur léger existant au sol. Le lourd conserve sa préparation, son maintien chargé et la plongée en l’air. Une interruption ferme les liaisons et annule le lourd encore en préparation.

Le léger et le lourd au sol orientent leur zone vers le haut ou le bas si l’axe vertical tenu dépasse 0,5 en valeur absolue. Sinon, le coup part de face. Le léger lit la direction à son activation et le lourd la mémorise au début de la préparation. Un nouvel appui sur léger dans les 0,45 s suivant la fin du dash utilise le profil de frappe aérienne existant. Les dégâts et les recharges réemploient les valeurs du kit.

L’hôte résout chaque impact par une seule requête de mêlée, qui déduplique les cibles. Le rejeu restaure les fenêtres et la direction du lourd via une extension facultative de l’état de mouvement du Sabreur. Le protocole 10, les intentions et les sauvegardes gardent leur format.

La suite `suite_combat_sabreur.gd` couvre les liaisons courtes et chargées, l’expiration, les trois orientations, la sortie de dash, l’annulation, les cibles à plusieurs formes et le rejeu d’une charge. `git diff --check` passé. Exécution Godot réservée à GitHub Actions.
