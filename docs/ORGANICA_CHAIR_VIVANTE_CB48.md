# CB-20261214-48 : Organica, pilote chair vivante
Base exacte : 441eade426be6e03cefc35e594c25ea2714bc362 (v2). Point de départ graphique : prototype bobby 8df3f7a, puis revue indépendante décor et recette.

## Périmètre
Même salle 11, graine 51803, solo natif explicite (`--organica-flesh-pilot`). Toujours OFF par défaut ; mêmes contours et rectangles physiques, mêmes acteurs et portes. Aucune publication, aucun asset importé. Le bord d’appui existant reste fixe. Les masses asymétriques, ombres de contact, cavités et reflets à pixels entiers sont dessinés en couches, avec des teintes mates dans l’espace de combat. Deux plans arrière plus sombres ont des déplacements distincts. Les veines et fibres ont une animation locale désynchronisée à 12 Hz maximum ; la surface statique n’est pas redessinée en boucle. Intensité liée à Effets, sans marque jaune ni flash rouge. La contraction déforme seulement l’habillage, pas la grille.

## Rendu à exécuter
Workflow privé « Captures en jeu », scène `res://tests/organica_flesh_pilot_compare.tscn`, champ args vide (ni le flag de jeu, ni dry-run). La scène charge l’arène réelle, capture OFF puis ON gelés de la même caméra, avance manuellement l’animation du vrai nœud de décor à huit images par seconde, puis restaure l’état. Le manifeste result_cb48.json doit indiquer ok=true, same_frame_state=true, same_physical_shapes=true, opaques_native=true, 12 phases et au moins 3 empreintes PNG distinctes. Les douze anim_XX.png peuvent être assemblés en GIF à 8 images/s. Le témoin plateforme donne deux PNG supplémentaires explicitement hors salle 11.
Validation visuelle recommandée : contrôler la transition fond/sol à 640×360, la profondeur en déplacement réel et, en combat, la priorité du vrai télégraphe sur la pulsation du décor.

## Exécuté
Godot 4.7.2 Linux natif sans affichage : suite pilote 9/9, habillage CB46 11/11, montage des salles 16/16. Comparatif à blanc : caméra, position, image du héros dans son atlas, état d’arène et colliders identiques ; 24 contours sur la peau principale, aucune plateforme traversable dans cette salle. Fixture séparée sur vraie forme one-way : le corps monte au travers et retombe à y=156.0 dans les deux cas, marge et collision inchangées. Ce corps témoin n’est pas le héros. Douze phases ordinaires de l’animation sont vérifiées, sans pixels. Provenance des assets et git diff --check : OK.

## Non vérifié
Aucun PNG natif ni GIF rendu localement : le serveur X11 n’a pas pu démarrer. La profondeur perçue, la lisibilité en attaque, le coût GPU/FPS (en particulier Web), et l’appréciation de Timothy restent à vérifier. Aucune scène coop ou export public modifiés. Attendre la validation de Timothy avant toute généralisation.
