# PNJ du premier palier

Chaque planche PNG RGBA présente six colonnes de cases de **96 × 64 px**, lues de gauche à droite. Le pivot local est **(48, 56)**. Dans la convention utilisée ici, y = 56 est le bord inférieur de la dernière rangée de pixels d’appui (indice 55). Les indices 56 à 63 restent transparents. Les cases inutilisées sont transparentes. Les portraits de dialogue font **48 × 48 px**. Toutes les silhouettes regardent vers la droite.

| PNJ | Planche | Hauteur du corps au repos | Accessoires |
|---|---:|---:|---|
| Vernelle | 576 × 320 | 30 px | Canne intégrée, corde depuis le haut de la case dans `pull_rope` |
| Cabre | 576 × 256 | 37 px | Bâton encoché intégré, luge séparée de 64 × 24 px, pivot de bord (32, 24) |
| Tracelin | 576 × 256 | 33 px | Règle de 40 px et poussière de craie intégrées |
| Lisandre | 576 × 256 | 32 px | Crible, outils de taille et conduite intégrés |
| Nève | 576 × 256 | 22 px assise, 28 px debout | Pierre fixe, filet, navette et bandage intégrés |

## Rangées et cadences conseillées

| PNJ | Rangée (indice) | Animation | Images | Images/s | Boucle |
|---|---:|---|---:|---:|---|
| Vernelle | 0 | `idle` | 6 | 5 | oui |
| Vernelle | 1 | `talk` | 4 | 8 | oui |
| Vernelle | 2 | `cane_tap` | 4 | 8 | non |
| Vernelle | 3 | `pull_rope` | 4 | 8 | non |
| Vernelle | 4 | `walk` | 6 | 8 | oui |
| Cabre | 0 | `idle` | 6 | 5 | oui |
| Cabre | 1 | `talk` | 4 | 8 | oui |
| Cabre | 2 | `notch` | 6 | 8 | non |
| Cabre | 3 | `walk` | 6 | 8 | oui |
| Tracelin | 0 | `idle` | 6 | 5 | oui |
| Tracelin | 1 | `talk` | 4 | 8 | oui |
| Tracelin | 2 | `freeze` | 4 | 8 | non |
| Tracelin | 3 | `walk` | 6 | 8 | oui |
| Lisandre | 0 | `idle` | 6 | 5 | oui |
| Lisandre | 1 | `talk` | 4 | 8 | oui |
| Lisandre | 2 | `arms_crossed` | 4 | 8 | non, dernière image tenue |
| Lisandre | 3 | `inspect` | 6 | 8 | oui |
| Nève | 0 | `idle` | 6 | 5 | oui |
| Nève | 1 | `talk` | 4 | 8 | oui |
| Nève | 2 | `scoff` | 4 | 8 | non |
| Nève | 3 | `stand_up` | 6 | 8 | non, dernière image tenue |

## Couleurs effectivement utilisées

Union des couleurs opaques de la planche et du portrait, hors luge.

- **Vernelle** · `#17131A` `#3F4048` `#4A3628` `#565866` `#5A4232` `#6E5E4C` `#6E7080` `#765A44` `#8A6A4A` `#8A7660` `#8C8780` `#8E644E` `#A48E72` `#B08A68` `#B88A6E` `#B8B2A8` `#D0A486` `#D6D0C6`
- **Cabre** · `#17131A` `#2E241E` `#2E2F33` `#3A3A40` `#3E2E24` `#4A382C` `#4D4C59` `#5A4232` `#5E3E30` `#5E4636` `#7A5240` `#7A5C46` `#8A6A4A` `#8C8780` `#8E8676` `#94684F` `#B8AE98` `#C8BCA4`
- **Tracelin** · `#17131A` `#3E3946` `#4A423C` `#4E4858` `#5A4232` `#5A5048` `#655E70` `#6E6458` `#7E7688` `#8A6A4A` `#8C7060` `#9C988E` `#A08470` `#C8A890` `#C8C4BC` `#D8D2C4` `#E2DED6`
- **Lisandre** · `#17131A` `#2D3A40` `#38484F` `#464C56` `#4E3A2C` `#51646A` `#58544E` `#5E6672` `#6A8088` `#6B4E3A` `#6E7480` `#7E5A46` `#86644A` `#8890A0` `#8C877E` `#A47A60` `#B4BAC4` `#C49A7E`
- **Nève** · `#17131A` `#3A302C` `#473E48` `#4D4C59` `#4E4C44` `#584E57` `#5E5048` `#6E5E4C` `#6E5F6C` `#8A7660` `#8A7888` `#8A8470` `#8E6450` `#9C9282` `#A48E72` `#B08060` `#C8BCA4` `#D0A486`
- **Luge** · `#17131A` `#5A4232` `#8A6A4A` `#8E8676` `#B8AE98`

## Fabrication et contrôle

Les sept illustrations sources du lot 1 de [`_sources/`](./_sources/) proviennent de l’outil ImageGen intégré et reprennent des personnages originaux du brief. Les commandes demandent une source détourée par livrable, en pixel art, de profil vers la droite sous une lumière haute. Elles décrivent la gardienne voûtée au châle ocre-gris, à la robe ardoise et au chignon bas, le brancardier massif à la tunique brune, à la sangle et aux bandes de laine écrue, l’errant maigre au manteau gris-violet tracé à la craie et à la longue barbe blanche, et la luge de bois à patins courbes, toile et couverture pliée. Les planches sources reprennent les rangées de gestes du brief et les portraits reprennent les bustes de ces trois personnages.

Le lot 2 emploie quatre sources ImageGen intégrées, une planche et un buste détourés par personnage. Les commandes demandent un profil droit sous une lumière haute, en aplats sourds, avec une grille 6 × 4 et les gestes du brief pour les planches. Pour Lisandre, elles reprennent le couvre-chef droit bleu pétrole du Puits, le tablier de cuir et le crible. Pour Nève, elles reprennent le capuchon fourchu mauve des Crêtes, le gilet de corde, le filet, la navette, la pierre et la cheville bandée. Les bustes gardent les mêmes signes de communauté.

Le [script Pillow](../../tools/gen_npc_sprites.py) découpe les sources, réduit les poses au plus proche voisin, quantifie à une palette fixe sans tramage, binarise l’alpha, recale les appuis et retouche le contour et les accessoires. Il produit la [planche de contrôle](../../docs/controles/pnj_lot1_planche.png) avec les poses de repos et les héros alignés sur une ligne de sol commune, les portraits et la luge, à ×1 et ×3 sur aplat et sur le décor du Refuge. La [planche du lot 2](../../docs/controles/pnj_lot2_planche.png) réunit les cinq PNJ, leurs portraits et les deux héros à ×3 sur `#222123` et sur `art/environment/carrefour/mid.png`. Les retouches du lot 2 fixent les appuis du repos et de la parole, le crible et la conduite de Lisandre ainsi que la pierre, les fourches du capuchon et le bandage de Nève.

Depuis la racine du dépôt, avec Python 3 et Pillow.

```sh
python3 tools/gen_npc_sprites.py          # Régénérer les PNG puis les contrôler
python3 tools/gen_npc_sprites.py --check  # Contrôler les PNG présents sans les réécrire
```

Le contrôle vérifie les dimensions, le mode RGBA, l’alpha binaire, l’appartenance à la palette autorisée, les cases vides, le contact au sol et la proximité de l’appui avec x = 48 à chaque image. Il vérifie la hauteur de la pose de référence, la hauteur debout de Nève, la zone de dessin et la stabilité des appuis du lot 2, puis compare les pixels livrés à la régénération. Les sources et les PNG livrés sont dépourvus de métadonnées.

Licence des visuels de `art/` · **CC BY 4.0**.
