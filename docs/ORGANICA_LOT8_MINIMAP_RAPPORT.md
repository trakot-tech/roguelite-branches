# Organica, lot 8 : mini-carte personnelle permanente

Base : `9d736edd55cd121891524e4cbff0c36c976c073e`. La mini-carte reste en haut à droite dans l'essai Organica, sans bouton d'ouverture ni capture de commandes. En quittant l'essai, elle disparaît et le HUD reprend sa largeur habituelle.

## Sources et confidentialité

- Solo/hôte : `organica_chart_view()` projette la mémoire de la place hôte et la graine active. Invité : le même point d'entrée lit déjà `coop_maps.organica_chart` pour la place invitée ; la graine est déjà présente dans `_client_gen.organica_map` du pin de sa propre salle. Pas de nouveau champ réseau ni de lecture de la mémoire hôte côté invité. Pendant un chargement, le panneau est présent mais ne montre pas l'ancienne carte.
- Les cases sont tirées du même placeur que le futur bloc. Une salle ne figure que si elle est vue dans ce carnet. Un passage complet demande une liaison observée et les deux salles vues ; un couloir est affiché avec son trajet connu. Un seuil visible dans la salle actuelle peut donner un chevron ou un badge local, jamais l'identifiant ni la case du débouché caché. Deux salles voisines sans liaison observée ne se raccordent pas.
- La salle actuelle a un cadre et un point ; un portail a un losange, la valve ajoute un trait et la sortie visitée a une équerre. Les portails ne tracent pas de couloir à travers des pièces. La carte ne consomme aucun clic ni commande. Les limites de cadrage partent des seules cases déjà vues.
- Dans la fenêtre de référence 640 × 360 : panneau 130 × 100, rectangle (502,4)–(632,104). La colonne de droite garde ses textes et barres à gauche du panneau, les PV restent à gauche et les invites centrales restent en dessous.

## Vérification ciblée

```sh
godot --headless --path . res://tests/test_runner.tscn -- --only=res://tests/suite_organica_minimap.gd
```

La suite reconstruit deux carnets réels indépendants, vérifie le couloir et les repères, interdit la révélation du débouché, puis observe l'entrée et la sortie d'Organica dans l'arène. Le chemin invité reçoit un pin et une méta à la forme existante, sans utiliser le carnet hôte ; une méta retardée ne remet pas un repère de position faux. Le panneau ne chevauche pas les PV, le titre ni une invite dans le viewport de référence.

## Non vérifié

Rendu visuel à l'écran (contraste perçu, captures et lecture sur téléphone) et rendu navigateur du jeu non vérifiés. Le modèle de cases est prêt pour le futur grand bloc, mais cette livraison ne construit pas le bloc et ne fait pas bouger le repère à l'intérieur d'une salle. Aucun changement de sauvegarde/protocole, aucun ajout au Ver et aucune publication.
