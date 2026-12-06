# Final 4 — poses et salle

Deux générations ImageGen intégrées ont servi de source. La [planche du Veilleur](../art/enemies/_sources/veilleur.png) demandait neuf poses du même gardien de profil en pixel art 16 bits, avec des plaques de crible rivetées, un bras lesté et des fibres dans les articulations. La [planche de la Retenue](../art/enemies/_sources/retenue.png) demandait le gardien affaissé et deux états d’un mur rocheux à trois conduites, avec un treuil, un collecteur de brume et des racines dans les joints. La seconde version montre la vanne centrale levée et un mince filet d’eau.

Pillow a détouré les sources par seuil alpha, avec un seuil de luminosité en plus pour retirer le fond clair de la Retenue. Le [générateur](../tools/gen_final_sprites.py) découpe les silhouettes, les pose sur le pivot (64, 80) et remplace le panneau central lors de l’ouverture. Les sources compactes, la planche de jeu, son masque et le décor pèsent environ 349 Kio ensemble.

Les préparations et les impacts suivent le coup courant. Les reprises exposent le crible et les pauses de phase lèvent le bras. La dernière pose reste en salle à la défaite. Le décor est derrière les personnages, le terrain et les annonces. L’hôte et l’invité lisent les mêmes états de combat déjà transmis. Le dessin en formes simples sert de repli.

Contrôles locaux avec `tools/gen_final_sprites.py --check` et `tools/gen_provenance_visuels.py --check`. La suite Final 4 vérifie les imports, les pivots, le repli et les poses chez l’invité. Les captures restent à produire sur GitHub Actions avec `res://tests/final_shots.tscn` et l’argument `--web-frame` pour le cadre de 640 × 360. La scène présente les coups, la pause, la reprise et la défaite en duo dans les quatre modes de confort.
