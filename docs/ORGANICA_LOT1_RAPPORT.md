# Organica · Lot 1 — Seuil après la Retenue

La démo garde son carton de fin, le Relevé de la Retenue et le retour au Refuge. Une ancienne reprise garde son parcours, même si l’essai est activé à la relance.

L’essai solo s’ouvre avec `--solo --dev --organica-trial`. Il utilise un dossier de sauvegarde séparé. Le Refuge fixe le parcours avec le champ facultatif `extended_route_version` (version 1).

Dans l’essai, le Veilleur donne le Relevé et un bilan intermédiaire. Après validation du bilan, la porte de la Retenue mène à une salle d’attente d’Organica. L’équipement, l’or et les améliorations suivent le héros. Le passage ne crédite aucune victoire complète. On peut quitter l’essai depuis la pause.

La suite `suite_organica_lot1.gd` couvre la démo, l’accès interne, la porte, le crédit et les reprises avant la victoire, après la victoire et après la porte. Vérification statique locale avec `git diff --check`. Exécution Godot attendue sur GitHub.

## 13/12 · Validation des passages

- Gravité moyenne. Rester dans un seuil déclenchait une transition involontaire. Dans le hall et les salles d'Organica, l'hôte attend désormais 0,6 s d'action continue d'un même joueur debout dans la porte. L'équipe peut partir ensemble quand le partenaire est hors du seuil. Les essais split et mirror gardent leur fonctionnement expérimental, avec action maintenue à l'aller et au retour.
- Un objet interactif à portée réserve l'appui jusqu'au relâchement. L'invite est calculée localement avec le remappage. Le bit d'action et les formats réseau restent ceux de v2.
- La suite `suite_organica_porte_bouton.gd` couvre l'attente sans action, le seuil de 0,6 s, les appuis simultanés, le partenaire hors seuil, la priorité de l'autel, la coupure simulée suivie d'une reprise, la porte classique et l'encodage du maintien. Les scénarios ENet Organica existants utilisent aussi l'action pour les passages.

### Non vérifié

- La suite, les scénarios ENet et l'affichage en jeu restent à vérifier sur la CI de v2. Godot n'a pas été lancé sur le serveur.
- La suite simule la coupure et intercepte la transaction au départ de l'aperçu. Le workflow **Tests (hors ligne + réseau)** couvre le transport ENet et le chargement effectif des salles.

### Correction du contrôle de la porte classique

- À la 36e image, la porte classique atteint le seuil sans action. Le fixture compte le départ et laisse la jauge pleine, ce qui le fait recompter à la 37e image.
- En jeu, `_take_gate` vide les jauges dès que le départ coop est accepté. Le passage Organica précédent remet déjà sa jauge à zéro.
- Le fixture consomme désormais la jauge et exige zéro nouveau départ à l’image 35, puis exactement un à l’image 37, avec les deux héros debout dans le seuil.

### Correction du scénario réseau 72

- Après la réunion miroir, le pilote plaçait les deux héros dans la porte commune sans maintenir l’action. L’aller et le retour solo de l’invité envoyaient déjà cet appui.
- L’hôte exige désormais 0,6 s d’action continue. Sans appui au passage commun, la visite attendue n’était jamais annoncée.
- Le pilote hôte maintient l’action pour ce dernier passage et vérifie aussi que la jauge reste à zéro pendant le gel. Les contrôles de destination, de seuil et de visite sont conservés.
