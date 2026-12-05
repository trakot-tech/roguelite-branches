# Génération V4 · Lot 6 · Détour, retour et raccourci

Le nouveau départ solo des salles des Puits ouvre le plan V3. Les portes de l’axe permettent de revenir de la sortie jusqu’à l’entrée des Puits. Le retour au Refuge reste lié à la victoire sur le Geôlier. Depuis le cachot, le joueur peut explorer la réserve et ouvrir un coffre de 15 or temporaire. Traverser le raccourci depuis l’antre l’ouvre aussi dans l’autre sens.

Le prochain point d’entrée conserve les éliminations par poste, le nettoyage des salles, les obstacles brisés, les offres encore disponibles, le coffre et le raccourci. Les ennemis encore vivants reprennent leur emplacement initial. Un aller-retour ne recrédite ni le nettoyage ni ses gains. Les reprises V1 et V2 gardent leur plan. Le réglage expérimental reste désactivé par défaut, avec son dossier de sauvegarde existant.

La suite `suite_gen_retours.gd` passe par les portes et les récompenses du jeu, recharge une reprise V3 et couvre le réservoir et son repli. Elle chiffre l’aller et le retour hors combat pour le Sabreur et le Mage à partir des déplacements simulés et du maintien des portes. Les graphes précalculés des 48 cartes `a1` ont été contrôlés hors Godot pour la liaison retour et les appuis continus aux deux extrémités. Les mesures de la suite et les tests Godot restent à exécuter sur GitHub Actions.
