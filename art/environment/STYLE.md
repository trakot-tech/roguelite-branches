# Décors du premier palier

Illustrations originales produites avec ImageGen. Les panoramas et le titre sont réduits en nearest et quantifiés sans tramage. Les tuiles sont dessinées directement sur la grille native. Les emblèmes et l’architecture du Carrefour sont des propositions visuelles pour les deux communautés.

## Placement et lisibilité

- Afficher à 640×360 en nearest, avec agrandissement entier et défilement aligné au pixel à l’affichage.
- Répéter les panoramas tous les 640 px horizontalement. Facteurs horizontaux conseillés de **0,15** pour `far` et **0,45** pour `mid`. Garder `far` derrière `mid`, puis les tuiles, les acteurs et les télégraphes.
- Au cadrage de base, aligner le bas de `mid` sur le bas du cadre, 40 px sous la surface du sol (y monde 320). Pour les secteurs de 720 px, garder `far` couvrant toute la vue pendant l’ascension et éviter de répéter `mid` verticalement.
- Garder les fonds sombres, sourds et peu contrastés au niveau des silhouettes. Réserver les accents saturés au sarcelle des héros et aux rouges et jaunes de danger. Les lanternes, les braises et le couchant restent cuivrés ou ocre gris. Au Carrefour, les fanions droits bleu pétrole et les fanions fourchus mauves prolongent les silhouettes opposées des ouvrages.
- Appliquer les tuiles sur la géométrie existante. La première rangée de terrain commence à la surface de collision. Les plateformes utilisent uniquement les huit premières lignes de leur case. Recadrer la dernière répétition à la largeur du rectangle et vérifier les contours des obstacles destructibles. Les contrastes du haut de l’écran titre laissent la place au lettrage.

## Fichiers

| Emplacement sous `art/environment/` | Contenu |
|---|---|
| `{refuge,escarpement,basses_terres,carrefour,repaire}/far.png` | 640×360 RGB opaque, ciel et horizon, raccord horizontal |
| `{refuge,escarpement,basses_terres,carrefour,repaire}/mid.png` | 640×360 RGBA à alpha binaire, silhouettes ancrées en bas, raccord horizontal |
| `{refuge,escarpement,basses_terres,carrefour,repaire}/tiles.png` | 48×16 RGBA. Cases x=0, 16 et 32 pour le dessus du sol, le remplissage répétable sur les deux axes et la plateforme de 16×8 |
| `title.png` | 640×360, Sabreur et Mage devant les deux routes |
| `_sources/{refuge,escarpement,basses_terres,carrefour,repaire}.png` | Planches originales à deux bandes, lointain en haut et silhouettes détourées en bas |
| `_sources/title.png` | Illustration originale du titre |
| `_sources/mid_v2.png` | Planche ImageGen des cinq silhouettes complètes de la deuxième passe |
| `_controle_raccords.png` | Trois copies juxtaposées de far et mid par lieu, à échelle réduite |
| `STYLE.md` | Cette charte |

Le générateur est `tools/gen_environment.py`. Régénérer depuis la racine du dépôt. Prérequis « python3 avec Pillow ».

```sh
python3 tools/gen_environment.py
```

Pour cette passe, conserver les lointains de la première planche à deux bandes. Au Repaire, la brume raccorde les lointains de part et d’autre de la répétition. Les cinq nouvelles silhouettes viennent de `mid_v2.png`. Chaque format natif reste à 640×360. Les silhouettes sont ancrées en bas et laissent 16 px transparents de chaque côté. Le ciel et l’horizon restent continus dans `far`.

## Accessoires

- Afficher les PNG de `art/props/` à taille native en nearest. Le manifeste donne l’emprise métier et l’ancre locale à chaque case en coordonnées de bords de pixels. La boîte de la case peut inclure le débord du graphisme. Les planches se lisent de gauche à droite.
- Les Gardiens du Puits (`puits`) portent des couvre-chefs droits bleu pétrole. Les Pillards des Crêtes (`cretes`) portent des capuchons fourchus mauves. Les rôles se reconnaissent au bouclier, à la lance ou à l’outre. Les quatre poses sont de profil vers la droite avec inversion selon `facing` autour de l’ancre.
- Pour la réserve, poser le cadre vide et dévoiler le masque d’eau du bas vers le haut. Les jarres du Repaire utilisent deux états complets. Leur encoche de pierre est disponible comme variante décorative.
- Répéter les tuiles destructibles dans le rectangle de l’obstacle, rogner à ses limites et composer avec la fissure correspondant à son état. Pour la porte, conserver les marges de 6 px aux quatre bords de la case sélectionnée. Les pictogrammes ou libellés gérés par le jeu se placent selon le manifeste.
- Les ombres tendent vers le charbon, le gris ardoise et le violet basaltique. Garder les accents sourds, notamment le vert sauge de la vasque, le bleu grisé de l’eau et le cuivre des lanternes.

Régénérer les accessoires depuis la racine du dépôt. Prérequis « python3 avec Pillow ».

```sh
python3 tools/gen_props.py art/props/_sources/atlas.png
```

## Palettes

Les couleurs ci-dessous documentent les décors de la première passe. La deuxième passe conserve les six teintes de matériau de chaque lieu. Les nouvelles silhouettes sont quantifiées à 24 couleurs visibles par lieu, sans tramage.

### refuge · 30 couleurs

`#222123` `#252426` `#2A282A` `#2A282B` `#2C2C2D` `#312A2D` `#2E2F33` `#322F30` `#373032` `#31333A` `#36353A` `#33353E` `#3F3736` `#39383D` `#463B3B` `#3D3F48` `#424551` `#474552` `#494754` `#4D4851` `#4D4C59` `#524E5A` `#58564C` `#584F58` `#725348` `#5E5560` `#675A63` `#6D6858` `#726166` `#91725A`

### escarpement · 30 couleurs

`#232C35` `#262E34` `#2C343A` `#2B343E` `#323A3F` `#313C46` `#374046` `#3C4346` `#42494C` `#3D4953` `#434D52` `#43515B` `#45525D` `#4A555A` `#4C5966` `#4D5A68` `#4F5C68` `#515E6C` `#54616F` `#56656A` `#556271` `#586573` `#5B6977` `#5F6C7A` `#63707D` `#667381` `#6B7778` `#6A7683` `#6F7B88` `#788390`

### basses_terres · 30 couleurs

`#252623` `#292A29` `#2E2D29` `#30312C` `#34352E` `#383730` `#393830` `#3C3D36` `#3F3F39` `#43443E` `#484639` `#47473F` `#4A4A46` `#4D4F4E` `#4F504F` `#51514F` `#525352` `#545654` `#575755` `#5D6049` `#5A5856` `#5C5A58` `#5F5D5A` `#63605C` `#67615D` `#6A655F` `#706860` `#71725A` `#786D63` `#8A7869`

### carrefour · 30 couleurs

`#212428` `#2A2D30` `#282C35` `#30323C` `#2D3742` `#36393D` `#313A45` `#363942` `#333E49` `#31464C` `#35414D` `#38434F` `#3A4550` `#40454B` `#4C3D4B` `#3F4A56` `#4A4A51` `#434F5C` `#4A5159` `#40585D` `#495563` `#4D5764` `#62505E` `#5F5B5A` `#505C6A` `#596471` `#706966` `#616D7B` `#6A7683` `#78828E`

### repaire · 29 couleurs

`#15111B` `#18141E` `#1C1623` `#1D1825` `#201A28` `#231C2B` `#241E2E` `#252030` `#272132` `#282234` `#292432` `#2A2234` `#2B2438` `#2D2639` `#2D273C` `#312837` `#2F283D` `#322A3E` `#342D44` `#382E40` `#372F46` `#393249` `#3B354D` `#3E3750` `#483A4E` `#423B55` `#4E4863` `#5B4C5E` `#706173`
