# Héros V3

## Sabreur · 1er décembre

- **Intégration vérifiée sur fichiers.** 36 poses sur 14 rangées, dans des cases de 96 × 64 px au pivot (48, 56). Repos de 33 px. Les PNG actifs comprennent la planche, le masque blanc et les régions de clan (peau rouge, cheveux verts, tenue bleue, accessoires jaunes). Les trois PNG V2 archivés sont identiques aux originaux. La collision de 12 × 28 px reste celle de la scène. [Catalogue](../scripts/visual/sprite_catalog.gd#L7) · [Collision](../scenes/heroes/hero.tscn#L8)
- **Gravité moyenne · taillade montante.** Les trois coups au sol et le coup aérien atteignent respectivement +37, +39, +43 et +41 px au bord de la lame, soit 1 px d’écart aux portées de base. L’onde atteint +48 px pour un rayon de 52 px, à la limite des 4 px. La pointe de la taillade atteint −56 px, 8 px sous le sommet de la zone à −64 px. Avec ce pivot, elle occupe déjà la rangée supérieure de la case. Les rangs de maîtrise élargissent les coups primaires de 2 px par rang. Pour satisfaire la tolérance verticale, prévoir un effet de lame hors de la case et vérifier sa lecture en jeu. [Portées et effets](../scripts/heroes/kits/sabreur_kit.gd#L6)
- **Cadences vérifiées statiquement.** Les trois coups au sol durent au plus 200, 200 et 299 ms, le coup aérien 219 ms et les deux zones 278 ms. Les verrous sont de 200, 200, 300, 220 et 280 ms. L’esquive tient en 179 ms sur 180 ms et la blessure en 250 ms sur 250 ms. La synchronisation perçue, la coloration appliquée par le shader et l’import en jeu restent à vérifier. [Cadences](../scripts/visual/sprite_catalog.gd#L15) · [Esquive](../data/heroes/sabreur.tres#L14) · [Blessure](../scripts/heroes/hero.gd#L30)

### Sources et contrôle

Quatre générations ImageGen intégrées, avec Lisandre comme référence de style, puis la planche de déplacement comme référence du Sabreur. Toutes demandent un profil droit détouré, une lumière haute, des aplats sourds, un contour sombre, une tenue de voyage ardoise, un bandeau et une écharpe sarcelle, deux jambes lisibles et un katana visible, sur fond transparent.

- `mouvement.png` · grille 6 × 3. Quatre respirations, six phases de course, saut groupé, chute jambes tendues, deux esquives basses et recul de blessure.
- `combat.png` · grille 4 × 6. Trois coups au sol avec 3, 3 et 4 images, trois images d’attaque aérienne, deux d’onde et deux de taillade. Allonge en avant pour les contacts horizontaux.
- `relevement.png` · grille 2 × 2. Deux poses à terre et deux poses de redressement avec le katana en main.
- `taillade.png` · une pose de contact, pieds au sol et bras levé, katana presque vertical. La demande réserve environ 42 % de la hauteur à la portion de lame au-dessus de la tête.

Pillow découpe les silhouettes, réduit au plus proche voisin, limite la palette à 19 teintes et aligne les poses. Le script rééchantillonne la portion de lame après la garde sur les cinq contacts horizontaux pour ajuster la portée. Les contacts ouvrent les rangées d’attaque, puisque les dégâts sont appliqués au déclenchement. [Générateur](../tools/gen_heros_v3_sabreur.py) · [Comparatif V2/V3 à ×3](controles/heros_v3_sabreur.png)

Depuis la racine du dépôt, avec Python et Pillow :

```sh
python3 tools/gen_heros_v3_sabreur.py --check
```

## Mage · 01/12/2026

**Intégration.** 23 cels sur 10 rangées, dans des cases de 96 × 64 px au pivot (48, 56). Au repos, la robe trapèze bleu roi et la capuche en profil droit mesurent 33–34 px. Le script Pillow découpe et réduit au plus proche voisin avec une palette fixe, puis dérive les deux masques. La planche et les masques V2 sont archivés à l’identique. [Catalogue, l. 27–40](../scripts/visual/sprite_catalog.gd#L27) · [Générateur, l. 48–101](../tools/gen_heros_v3_mage.py#L48) · [Archive V2](../art/heroes/_v2/mage/)

**Sources et consignes ImageGen intégré.** Personnage original en pixel art détouré, profil droit, lumière haute, aplats sourds, contour sombre, robe bleu roi à liseré glacier. `locomotion.png` prend le PNJ Cabre comme référence de rendu et demande repos, course, saut et chute. `companion.png` reprend le Mage de cette planche pour l’esquive, la blessure, la chute au sol et la relève. `bolt.png` reprend le même Mage et demande une anticipation puis un lâcher avec un focalisateur court, à mi-hauteur, appuis stables. `zone.png` reprend la silhouette de locomotion et demande un bâton levé puis tendu à hauteur de taille vers le bord proche de la zone. [Sources PNG et cadrage](../art/heroes/_sources/mage/)

**Contrôles.** Le contrôle pixel confirme l’alpha, les masques, la palette, les cases vides et l’embout au point (+10, −17) pour les deux cels de tir. Durées nominales contrôlées par lecture du code, en secondes : tir 0,080 sur 0,080, zone 0,1198 sur 0,120, esquive 0,1493 sur 0,150, blessure 0,250 sur 0,250. Le bout opaque du bâton de zone atteint (+23, −15), à environ 1 px du bord nominal. Avec Ambre, le cercle rendu par le jeu matérialise la portée supplémentaire. La collision reste à 12 × 28 px. [Générateur, l. 133](../tools/gen_heros_v3_mage.py#L133) · [Kit du Mage, l. 6–24 et 35–64](../scripts/heroes/kits/mage_kit.gd#L6) · [Collision, l. 8](../scenes/heroes/hero.tscn#L8)

**Validation à poursuivre en jeu.** Contrôler la lisibilité à taille native, la jonction du trait en mouvement, le cercle de zone et la recoloration de plusieurs membres de clan. La lecture en jeu reste à vérifier. Le vérificateur Pillow a culminé à 141 Mio de mémoire résidente. [Sélection des animations, l. 83](../scripts/visual/hero_art.gd#L83) · [Planche V2/V3 à ×3](controles/heros_v3_mage.png)

Depuis la racine, avec Python 3 et Pillow :

```sh
python3 tools/gen_heros_v3_mage.py --check
```

Utiliser le générateur V3 pour réexporter le Mage actif. Les anciennes commandes `gen_sprites.py` et `gen_heros_v2_mage.py` écrivent encore aux chemins historiques de la planche active.
