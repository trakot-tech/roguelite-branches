# Organica · habillage lot 1 (CB-20261213-43)

Candidat isolé sur `bb8af8cffad54d6358e83e5ab8ca0d4e1fd00d19`. Organica, les Entrailles du Monde, doit lire comme une créature vivante que l'on blesse. Pas d'ajout de jauge : le décor doit donner le niveau sans son ni dépendre uniquement de la couleur.

- `art/environment/organica/{far,mid}.png` : 640 × 360, lointain opaque à couture horizontale, membranes à alpha binaire à la base du cadre. Parallaxes horizon 0,15 et membranes 0,45, selon la caméra locale. Dans le bloc, l’ancrage vertical suit le cadre pendant les transitions entre étages ; pas de bande répétée en y.
- `tiles.png` : atlas 48 × 16, dessus de chair striée, remplissage en fibres, tablier cartilagineux 16 × 8. La source visuelle s'applique aux mêmes cellules SOLID / ONE_WAY. Les anciens congés et herbes sont masqués uniquement quand l’atlas est présent ; empreintes et corps de collision inchangés.
- `heart.png` : 4 × 64 px horizontaux ; contraction puis second battement, cycle de 1,8 s. La silhouette ne blanchit plus à l'impact : le signal passe au contour et les anciennes fissures sont dessinées par-dessus et recentrées dans la chair sur les quatre poses. En effets désactivés, pose stable et cicatrices inchangées.
- Dormance : artères fines ; Irritation : calibre plus large et bifurcations visibles ; Agression : premières côtes perçant la voûte ; Agonie : davantage de côtes, bandes plus épaisses et palpitation plus rapprochée. Les couleurs restent sourdes, pas de flashes décoratifs. L'hôte envoie le rang optionnel via la méta coop existante ; aucune modification de décision, rythme, sauvegarde ou simulation. Sans atlas compatible/effets, repli sur le rendu prévu.

## Provenance

Les fonds et le cœur sont des compositions originales d'OpenAI ImageGen, ramenées en planches sources à palette contrôlée dans `art/environment/_sources/organica_*.png`. `python3 tools/gen_organica_art.py` reproduit les PNG en nearest, quantifiés sans trame. Les tuiles sont dessinées à la grille dans ce script. Les sources et le générateur ne sont pas requis à l'exécution. Aucun art des bêtes, Ver, Cœur primordial, interface de valve ou parcours ajouté.

## Vérifié

Godot 4.7.2, import Linux sans affichage. Deux processus ENet à 80 ms / 2 % (recette CB41) : mêmes PV/fissures chez l’hôte et l’invité au retour (840 → 176 → 508 → 508). La synchronisation visuelle des quatre rangs à l’écran n’est pas comprise dans cette preuve. 18 contrôles ciblés (terrain 6, cœur 8, ambiance 4) + 16 contrôles de non-régression (fissures CB41, rétention des répliques CB40, position des seuils CB39). PNG vérifiés : dimensions, alpha binaire, couture opaque bord à bord, transparence des marges et dessous du tablier.

Comparaison sans rendu : mêmes états de jeu et même cadrage à 640 × 360 sur les deux checkouts, 3/3 : `04_valve_fermee.png`, `05_valve_ouverte.png`, `06_coeur_blesse.png`. Le jeu produit le cœur vivant à 348/600 PV, avec une fissure conservée après un véritable aller-retour à pied salle 11 → 0 → 11. Le contrôle sans rendu ne génère ni ne vérifie de PNG.

## Non vérifié : captures natives et validation visuelle

Pas de framebuffer graphique disponible dans l'environnement de travail. Ne pas traiter une planche d'assets ou les captures CB42 à 1280 × 720 comme preuve du candidat. Le candidat embarque `res://tests/organica_bloc_shots_640.tscn`; pour les six captures appariées, extraire le parent exact et le candidat sur un Linux graphique autorisé et suivre [la recette 640 × 360](../tools/CB43_COMPARISON.md). Le workflow privé **Captures en jeu** peut rendre le côté candidat séparément (même scène, `args=--organica-bloc`, autres options désactivées) ; il faut attester le manifeste et les trois PNG, pas seulement la couleur du run. Examiner les deux côtés de la valve, le contour des appuis, le contraste des héros/attaques et la fissure du cœur. Comparer les quatre rangs à cadrage identique avec HUD, effets OFF et niveau de gris, en particulier dans une salle à voûte basse. Les signes ont été descendus dans le tiers supérieur dégagé après la revue pixel art et décor. Mesures GPU, qualité des quatre états sur écran, export Web/Windows et e2e duo rendu restent à contrôler. Aucune publication.
