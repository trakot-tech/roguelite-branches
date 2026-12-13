# Organica · pilote de terrain en chair (salle 11)

Base f66ce3442c279c456f8364c2bd21e5f5e695cb8f. Une seule salle du grand bloc, essai solo natif, graine monde 51803. Le commutateur de lancement `--organica-flesh-pilot` est absent par défaut, inactif en Web et en duo. Aucun changement de collisions, de plateforme, de génération, de sauvegarde ou de réseau.

## Intention et mise en œuvre

Le pilote masque le TileMap d'habillage de cette salle uniquement. Il garde ses corps physiques et dessine une peau continue le long des arêtes du vrai terrain : masse prune, plis épais différents au plafond et au sol, fibres, veinules, trames dessinées pixel par pixel, reflets discontinus et profondeur dans le décrochement sombre. L'appui du sol ne monte pas dans l'air ; seules les franges sombres de murs/voûte débordent de quelques pixels. Une petite modulation locale fait respirer le fond ; ni jaune ni rouge d'alerte introduit. Un CanvasItem statique par cellule montée et au plus un tracé modulé ; aucune nouvelle texture et aucun redessin complet chaque image.

La peau tendon utilise le dessus de l'emprise de chaque tablier existant. Les salles 9 et 11 du **vrai run** de la graine 51803 n'ont aucune plateforme one-way ; le tendon a donc été contrôlé séparément sur une grille fixture et n'est pas ajouté artificiellement aux captures.

## Capture avant/après

Workflow privé « Captures en jeu », scène `res://tests/organica_flesh_pilot_compare.tscn`, argument `--out=<dossier neuf>`, résolution 640×360. Ne pas passer `--organica-flesh-pilot` à cette scène : elle vérifie d'abord son absence, joue le même état gelé deux fois et applique elle-même le pilote pour le second plan. `01_original_organica_11.png`, `02_membranes_organica_11.png` et `result_cb47.json`. Taille brute du viewport, pas de redimensionnement. La scène refuse deux PNG identiques ou réutilisés ; restaure l'aide et la protection, masquées seulement le temps du cliché.

## Vérifié

Godot 4.7.2 : état et corps physiques identiques entre OFF et ON ; les voisines restent intactes, le décor d'origine revient quand on le coupe. Comparatif en mode `--dry-run-bloc-shots` : salle 11, capteur au même zoom ×2, position du héros identique et vraie pose sur le sol, caméra et acteurs identiques, 24 contours détectés, aucun PNG produit.

## Non vérifié avant rendu

La lisibilité visuelle à 640×360, la qualité exacte des couleurs et le contraste des télégraphes ; rien n'est déclaré validé graphiquement. Voir les deux images côte à côte avant généralisation et exiger un second vrai témoin pour le tendon dans une salle qui en comporte. Performance Web non mesurée ; pilote Web désactivé. Aucun export ni publication.
