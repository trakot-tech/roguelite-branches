# Combat V4 · Lot 15c · Poses de la Faucheuse

ImageGen intégré a produit une [planche détourée de 1 774 × 887 px](../art/heroes/_sources/faucheuse/poses_v4.png) à partir de la planche active de la Faucheuse. La consigne demandait quatre colonnes en profil droit, avec le manteau ardoise déchiré et la faux à lame bleu glacier. L’impact puis la reprise occupent les deux premières rangées en forme normale et les deux suivantes en Éveil, avec les liserés cyan et le manteau plus effilé. De gauche à droite, la faux frappe au-dessus de la tête, plonge devant les bottes, prolonge la fente de sortie du Pas spectral et balaie à l’horizontale en appui large. Les silhouettes portent seules la direction du geste.

[Pillow](../tools/gen_heros_v3_faucheuse.py) détoure, réduit au plus proche voisin et applique la palette existante. Les seize images occupent les rangées 19 à 26 de la [planche active](../art/heroes/faucheuse/faucheuse_sheet.png), en cases de 96 × 64 px au pivot (48, 56). Le [masque de voie](../tools/gen_faucheuse_voies.py) suit les repères de cape, d’yeux et de lame. Les dix-neuf premières rangées de la planche et des deux masques sont identiques pixel pour pixel.

Le Pas spectral utilise les poses haute et basse sur ses sorties orientées existantes et la fente en sortie de face. Le Balayage prend sa pose au déclenchement. Les animations jouent une fois et la locomotion reprend à la fin du verrou existant. Les effets de sortie et l’anneau du Balayage suivent le réglage des effets. Les commandes, zones, dégâts et durées de verrou sont conservés. Le mécanisme de verrou de `HeroKit` transmet la pose avec les champs facultatifs déjà utilisés pour l’affichage et le rejeu. L’hôte résout les impacts avec le protocole en vigueur.

La [suite](../tests/suite_poses_faucheuse.gd) couvre les deux formes, les appuis, les trois sorties, le Balayage, le retour au repos et les états reçus. La régénération, les pivots, la conservation des pixels d’origine et la provenance ont été vérifiés localement. L’exécution de la suite et la vérification en jeu restent à faire en CI.

```sh
python3 tools/gen_heros_v3_faucheuse.py --check
python3 tools/gen_faucheuse_voies.py --check
python3 tools/gen_provenance_visuels.py --check
```

Le montage en lecture seule des métadonnées Git du worktree empêche la création du verrou de l’index.
