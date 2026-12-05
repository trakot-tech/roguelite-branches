# Combat V4 · Lot 15b · Poses du Mage

ImageGen intégré a produit deux planches détourées en prenant le Mage existant comme référence. La [première planche](../art/heroes/_sources/mage/poses_v4.png) de 1 774 × 887 px montre le tir haut, le tir bas, la fente de sortie d’esquive et l’appui frontal à deux mains du Rayon. La [seconde](../art/heroes/_sources/mage/poses_rayon_v4.png) de 1 261 × 1 247 px reprend cet appui avec la baguette à 45° vers le haut et vers le bas. Les consignes demandaient un profil droit, une capuche bleue pointue, un manteau ardoise à liseré clair et une baguette brune, avec l’impact en haut et la reprise en bas. Les effets ne sont pas dessinés dans les sprites.

[Pillow](../tools/gen_heros_v3_mage.py) détoure, découpe, réduit au plus proche voisin et applique la palette du Mage. Les douze images occupent les rangées 12 à 17 de la [planche active](../art/heroes/mage/mage_sheet.png), dans des cases de 96 × 64 px au pivot (48, 56). Les douze rangées d’origine sont identiques pixel pour pixel, y compris dans les deux masques.

Le Trait et le tir lourd choisissent leur pose à l’émission selon leur direction effective. La sortie d’esquive garde sa silhouette accroupie, y compris quand son tir attend la fin de la recharge. Le Rayon choisit entre trois appuis selon sa direction et peut miroiter la pose indépendamment de l’orientation du héros. Le seuil vertical de 0,35 sert uniquement à choisir le sprite. Le dessin du faisceau s’atténue en effets réduits et disparaît en mode désactivé. Les touches, dégâts, zones de coup et durées des verrous sont conservés.

Le verrou passe par `HeroKit` pour le Mage et le Sabreur. Les animations jouent une fois, puis cèdent à la locomotion à la fin du verrou. La pose et son orientation sont facultatives dans les instantanés et l’état de mouvement pour le rejeu. L’hôte conserve la résolution du tir et du Rayon avec le protocole en vigueur.

La régénération des deux héros, les pivots, la conservation des pixels d’origine et la provenance ont été vérifiés. La [suite Godot](../tests/suite_poses_mage.gd) couvre les planches, la sélection des poses, le retour au repos et les champs d’affichage reçus. Son exécution et la vérification en jeu restent à faire en CI.

```sh
python3 tools/gen_heros_v3_mage.py --check
python3 tools/gen_heros_v3_sabreur.py --check
python3 tools/gen_provenance_visuels.py --check
```

Le commit reste à créer. Le montage en lecture seule des métadonnées Git empêche la création du verrou de l’index.
