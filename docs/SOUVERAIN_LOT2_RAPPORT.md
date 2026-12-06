# Souverain 2 — poses et duo

Deux générations ImageGen intégrées ont pris le [sprite des Crêtes](../art/enemies/boss_cretes/boss_cretes_sheet.png) pour référence. La [planche de combat](../art/enemies/_sources/souverain_combat.png) demandait douze silhouettes de profil, en pixel art à fond transparent, avec armure ardoise et mauve, jambes bronze et lance. La [bande de retrait](../art/enemies/_sources/souverain_retrait.png) demandait le genou à terre pour ramasser la lance, le redressement et deux pas dans l’autre sens.

[Pillow](../tools/gen_souverain_sprites.py) détoure par seuil alpha, découpe les poses, réduit au plus proche voisin et appuie chaque silhouette sur le pivot (40, 80). Le [montage actif](../art/enemies/boss_cretes/souverain_poses.png) et son [masque](../art/enemies/boss_cretes/souverain_poses_mask.png) pèsent environ 26 Kio ensemble. Les deux sources servent à régénérer les cases.

La préparation, le vol, la réception et la reprise distinguent les temps du bond. L’estoc et la course ont chacun une préparation et une reprise. La pause de phase redresse la lance. La défaite joue le ramassage, le redressement puis deux pas sous le fondu existant. Le repos, la marche et le déséquilibre emploient la planche historique, qui sert aussi de repli quand la nouvelle planche manque. Le retrait déplace le dessin seul.

L’invité lit la phase, le temps restant, le sens et le coup en cours de l’hôte. Un seuil facultatif indique la fin de la pose de réception. Un ancien instantané affiche directement la reprise. Le protocole du dépôt reste à 11 et les zones et durées de combat suivent les règles du lot 1.

La suite vérifie le catalogue, les cases, le repli et les images choisies par le chemin normal d’application des instantanés. La recette réseau 52 compare aussi les images et les zones des trois coups dans le Bastion, avec les héros de part et d’autre, 150 ms de latence et 5 % de pertes. La scène `res://tests/souverain_shots.tscn` produit les captures des poses dans les quatre modes de confort. Les parcours direct et par la cave utilisent la recette Crêtes existante. Godot, les captures et la recette réseau restent à exécuter sur GitHub.

Contrôles locaux réussis avec `tools/gen_souverain_sprites.py --check`, `tools/gen_provenance_visuels.py --check` et `git diff --check`.
