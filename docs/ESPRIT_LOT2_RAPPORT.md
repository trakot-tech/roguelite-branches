# Esprit 2 — poses et duo

Une génération ImageGen intégrée a dessiné l’Esprit en pixel art 16 bits, avec de l’écorce brune, de la mousse olive, une ramure bleu-vert et un cœur de sève ambrée. La consigne demandait le même arbre dans neuf cases transparentes, dans l’ordre suivant.

| Rangée source | Poses de gauche à droite |
| --- | --- |
| 1 | Repos, racine levée, balayage au sol |
| 2 | Racine qui se relâche, pousses repliées, pousses qui percent |
| 3 | Racines retirées, cœur exposé, ramure repliée autour du tronc |

Pillow a détouré la génération brute par seuil alpha et réduit la [source compacte](../art/enemies/_sources/esprit.png) à 641 × 614 px. Le [générateur](../tools/gen_esprit_sprites.py) découpe les silhouettes, aligne chaque tronc au pivot (64, 80) et produit la [planche de jeu](../art/enemies/boss_esprit/esprit_poses.png) et son [masque](../art/enemies/boss_esprit/esprit_poses_mask.png).

Les poses suivent les phases du combat. Le relâchement du balayage s’affiche en phase 1. En phase 2, la reprise montre le cœur pendant toute l’ouverture. À la défaite, la ramure repliée reste visible sous le fondu. Les formes simples servent de repli quand la planche manque.

L’invité choisit sa pose à partir de la phase, du coup, du sens et de la pause à mi-vie déjà transmis par l’hôte. Le champ de pause reste facultatif. La suite vérifie les neuf poses, le masque, le repli et les annonces en passant par la fabrique réseau. La régénération pixel pour pixel et l’inventaire ont été contrôlés localement. Les suites Godot, les captures et la recette à deux restent à exécuter sur GitHub Actions.
