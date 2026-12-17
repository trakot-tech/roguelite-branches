# CB-20261214-51 | Un seul tendon, détails de chair
Patch unique contre v2 65af50cd39bbfa7eb84ba76ce1b2337c43075ccc ; point de départ cand-cb50 2c5f34303178633357208dac15e521b5eb37c59d. CB50 a amélioré le relief, mais le joueur demande plus de détail. Pas de généralisation.

## Traitement
Une seule zone de la salle 1, graine 51803 : vrai tablier de 80 px à (-296, -48), juste à droite du héros. La planche RGBA originale apporte deux replis superposés, leur ombre au contact, plusieurs fibres alignées sur la courbe, une veine qui bifurque et de petites touches humides. Quatre poses abaissent le bord libre de 0 à 3 px à 8 i/s en régime normal. Les deux lignes de dessus et les extrémités d’ancrage restent fixes. La texture n'est utilisée que sur ce rectangle de grille dans le pilote solo activé ; terrain, caméra, attaques, PNG CB50 des autres surfaces et colliders inchangés. Pas d'animation au réglage Effets désactivé.
Revues réelles : pixel art 2D (ordre des replis, contre-jour et regroupement des fibres) ; recette (comparaison CB50/CB51 à phase identique, pixels hors zone, appui, recadrage nearest clairement séparé).

## Captures WIP, avant verdict
Workflow « Captures en jeu », scène res://tests/organica_sprite_pilot_compare.tscn, arguments vides. Les PNG maîtres sont natifs 640×360. 01 = terrain d'origine, 02 = CB51, 03 = contrôle CB50 reconstruit à la même phase. 04 et 05 sont le même recadrage agrandi x2 en nearest (source x302 y245, 191×103 ; pas un zoom de caméra). anim_00 à anim_11 sont à assembler à 8 i/s. Les deux fichiers fixture sont un témoin physique séparé, volontairement hors zone détaillée. Le manifeste result_cb51.json doit rester vert : mêmes poses/colliders, quatre phases, différence localisée au tablier dans 02 contre 03. Le mouvement doit ensuite être jugé à 640×360 et vitesse normale, et non dans le crop seul.

## Vérifié
Godot 4.7.2 sans fenêtre, réel menu ON/OFF et 36 contrôles voisins (9+11+16). Comparatif à blanc : caméra et formes physiques identiques, traversée du témoin passant par dessous et même y=156.0 à l'atterrissage ; zone projetée x317 y260 (161×73) et quatre poses locales. Planche vérifiée : quatre silhouettes connexes, empreinte du dessus inchangée, profondeurs [28, 29, 30, 31] px. Provenance et compatibilité du patch sur index de base exact vérifiées.

## Non vérifié
Aucun PNG natif ou GIF rendu ici. La lecture humide, l'impression de matière, la perception du mouvement, l'absence de débordement à l'écran et la domination d'un véritable télégraphe restent à vérifier au rendu. Aucune modification du jeu publié. Pas de généralisation avant retour du joueur.
