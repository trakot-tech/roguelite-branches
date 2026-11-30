# Commande de sprites — 5 PNJ du premier palier

Destinataire : ChatGPT (génération d'images et finition pixel art).
Demandeur : Lead Narration du projet, 30/11/2026. Statut des designs : **[D] délégué** (proposition,
pas une validation du joueur).

Ce document est **autonome**. Fichiers du dépôt à consulter (chemins relatifs à la racine du dépôt) :
- `art/environment/STYLE.md` — charte des décors : palettes, lisibilité, couleurs réservées ;
- `art/heroes/sabreur/sabreur_sheet.png` et `art/heroes/mage/mage_sheet.png` — **référence d'échelle
  et de niveau de détail** (même case, même pivot) ;
- `art/props/puits_defender.png` et `art/props/cretes_raider.png` — signes des deux communautés
  (couvre-chef droit bleu pétrole / capuchon fourchu mauve) ;
- `art/environment/refuge/mid.png` et `art/environment/refuge/far.png` — fond sur lequel les PNJ
  doivent rester lisibles ;
- (facultatif, pour l'attitude) `docs/narration/PNJ.md` et `docs/narration/BIBLE.md`.

## 1. Règles générales (valables pour les 5 PNJ)

### Originalité
- Personnages **entièrement originaux** : aucune ressemblance avec un personnage, un costume ou un
  style reconnaissable d'un jeu, film, BD ou dessin animé existant. Pas de couvre-chef ou de silhouette
  emblématique d'une œuvre connue. Aucune image trouvée sur Internet utilisée comme source.
- Aucun texte, logo, signature ni filigrane dans les images.

### Format technique
- **PNG RGBA**, fond **transparent**, **alpha binaire** (0 ou 255, aucune semi-transparence).
- **Aucun flou, aucun anticrénelage, aucun tramage**, aucune ombre portée au sol, aucun halo.
  Pixels francs, posés sur la grille native.
- **Case : 96 × 64 px**, identique aux héros. **Pivot (pieds) : (48, 56)** dans chaque case :
  le bas des pieds (ou du siège, pour un PNJ assis) touche la ligne **y = 56**, centré sur **x = 48**,
  à toutes les images. Les 8 px du bas restent vides.
- **Planche** : 6 colonnes (largeur **576 px**), **une rangée par animation**, dans l'ordre indiqué
  pour chaque PNJ ; images de gauche à droite ; cases non utilisées entièrement transparentes.
  Hauteur = nombre de rangées × 64 px.
- **Orientation** : de profil (trois-quarts profil accepté pour le visage), **tourné vers la droite**.
  Le jeu retourne l'image pour regarder à gauche : pas d'élément asymétrique indispensable (texte,
  blason latéral). Lumière venant **du haut** (légèrement de face) pour que le retournement reste juste.
- **Échelle** : 1 px d'image = 1 px du jeu (écran interne 640 × 360). Les héros mesurent **31–33 px**
  du sommet du crâne aux pieds ; les hauteurs des PNJ sont données ci-dessous.
- **Zone de dessin** : le personnage tient entre x = 20 et x = 76 et entre y = 8 et y = 56
  (débords d'accessoires autorisés dans la case, jamais coupés au bord de la case).
- Si l'image est d'abord générée en grand : réduction **au plus proche voisin** à la taille exacte,
  puis **quantification à la palette indiquée sans tramage**, puis retouche pixel par pixel.
  Vérifier que chaque image est alignée sur le pivot (pas de « saut » d'une image à l'autre).

### Style : « assez détaillé »
- Au niveau des héros (voir leurs planches), **plus détaillé que les ennemis de base**.
- Contour extérieur **1 px** couleur **`#17131A`** (charbon violacé), sauf éventuellement les
  lumières hautes ; contours intérieurs en teinte sombre de la matière (pas de noir).
- **Trois valeurs par matière** au minimum (ombre, base, lumière), 12 à 18 couleurs par PNJ en tout
  (contour compris).
- Détails lisibles de 1–2 px : boucles, coutures, encoches, rapiéçages, mèches, bandages.
  Visage : yeux d'1–2 px, pas d'yeux géants ; expression portée par la posture.
- **Lisibilité sur roche sombre** : les fonds du jeu vont de `#15111B` à `#5E5560` (voir
  `STYLE.md`). Les grandes masses de chaque PNJ ont une **valeur moyenne à claire** et au moins une
  zone claire (visage, linge, cheveux, craie) qui se détache. Tester sur `#222123` et sur
  `refuge/mid.png`.

### Couleurs réservées (interdites dans les PNJ)
- **Sarcelle / vert d'eau saturé et bleu roi saturé** : réservés aux héros (`#309C80`, `#68D2AE`,
  `#4270D8`, `#76A6FC`…).
- **Rouge, orange vif, jaune vif** : réservés au danger (télégraphes, projectiles hostiles ;
  jaune = danger en mode daltonisme).
- Autorisés : teintes **sourdes** — gris ardoise, bruns, ocres gris, cuivre éteint, bleu pétrole
  désaturé, mauve éteint, écru, vert sauge très gris.

### Animations communes
- **repos** : 6 images, boucle (respiration, petit geste propre au personnage).
- **parole** : 4 images, boucle (bouche/tête/main ; le corps reste ancré au pivot).
- **marche** : 6 images, boucle, uniquement pour les PNJ qui se déplacent (Vernelle, Cabre, Tracelin).
- **réaction propre** : 4 à 6 images, non bouclée sauf mention.
- Cadences indicatives : repos 5 i/s, parole 8 i/s, marche 8 i/s, réaction 8 i/s (le jeu les règle).

### Portrait de dialogue (facultatif, un par PNJ)
- **48 × 48 px**, buste tourné vers la droite, mêmes couleurs et contour, fond transparent,
  alpha binaire. Expression neutre propre au personnage.
- Fichier : `art/npcs/<id>/<id>_portrait.png`.

## 2. Les cinq PNJ

### 2.1 `vernelle` — gardienne du Refuge (guide du début)
- **Qui** : femme d'une soixantaine d'années, solide, chaleureuse et brusque ; ancienne porteuse
  d'eau. Elle montre plus qu'elle ne parle.
- **Hauteur** : 30 px (légèrement voûtée), carrure large.
- **Silhouette** : châle épais sur les épaules en triangle, robe longue droite jusqu'aux chevilles,
  **canne** plus haute qu'elle tenue main avant ; chignon bas ; à la ceinture, une **louche de cuivre**
  et une gourde de cuir.
- **Matières / couleurs** :
  - châle laine ocre-gris `#6E5E4C` / `#8A7660` / `#A48E72`
  - robe gris ardoise `#3F4048` / `#565866` / `#6E7080`
  - ceinture et gourde cuir `#4A3628` / `#5A4232` / `#765A44`
  - peau `#8E644E` / `#B88A6E` / `#D0A486`
  - cheveux gris-blanc `#8C8780` / `#B8B2A8` / `#D6D0C6`
  - canne bois `#5A4232` / `#8A6A4A` ; louche cuivre éteint `#725348` / `#91725A` / `#B08A68`
- **Rangées** :
  0. `idle` — 6 images : appuyée sur la canne, respiration, tapote une fois la canne du doigt.
  1. `talk` — 4 images : main libre qui accompagne la parole, tête qui hoche.
  2. `cane_tap` — 4 images (réaction) : frappe le sol de sa canne, petit rebond, retour.
  3. `pull_rope` — 4 images (réaction) : saisit une corde au-dessus d'elle et tire d'un coup
     (corde courte dessinée dans la case, partant du haut de la case), retour.
  4. `walk` — 6 images : marche lente avec la canne.
- Planche : 576 × 320.

### 2.2 `cabre` — brancardier
- **Qui** : homme d'une cinquantaine d'années, très grand, voûté, épaules énormes, bougon et
  généreux. Il ramène les blessés sur une luge à brancard.
- **Hauteur** : 37 px (le plus grand ; tête projetée en avant).
- **Silhouette** : dos rond, **sangle de traction** en travers du torse, tunique courte, bandes de
  laine aux avant-bras, barbe courte grise, un **bâton couvert d'encoches** passé dans la sangle
  dans le dos (dépasse au-dessus de l'épaule).
- **Matières / couleurs** :
  - tunique brun-roux sourd `#4A382C` / `#5E4636` / `#7A5C46`
  - sangle et bottes cuir `#2E241E` / `#3E2E24` / `#5A4232`
  - pantalon gris `#2E2F33` / `#3A3A40` / `#4D4C59`
  - peau `#5E3E30` / `#7A5240` / `#94684F`
  - barbe et cheveux `#6A6560` / `#8C8780` / `#A8A39A`
  - bandes de laine écrue `#8E8676` / `#B8AE98`
  - bâton : bois `#8A6A4A`, encoches claires `#C8BCA4`
- **Rangées** :
  0. `idle` — 6 images : debout, mains sur la sangle, respiration lourde, roule une épaule.
  1. `talk` — 4 images : tête qui avance, main ouverte.
  2. `notch` — 6 images (réaction) : sort le bâton du dos, y grave une encoche au couteau, le remet.
  3. `walk` — 6 images : marche penchée en avant, comme s'il tirait une charge.
- Planche : 576 × 256.
- **Accessoire séparé** : `art/npcs/cabre/cabre_luge.png`, **64 × 24 px**, une seule image :
  luge à brancard en bois et toile, patins courbes, une couverture pliée. Pivot proposé : bas-centre
  (32, 24). Même contour et mêmes couleurs (bois `#5A4232`/`#8A6A4A`, toile `#8E8676`/`#B8AE98`).

### 2.3 `lisandre` — fontainière des Gardiens du Puits
- **Qui** : femme d'une trentaine d'années, sèche, précise, fière et méfiante. Elle entretient
  les filtres de pierre (« cribles ») de sa communauté.
- **Hauteur** : 32 px, mince, très droite.
- **Silhouette** : **couvre-chef droit bleu pétrole** des Gardiens du Puits (forme de cylindre bas,
  bord net — même famille que `puits_defender.png`, mais plus fin et plus détaillé), tunique
  serrée gris-bleu, **long tablier de cuir**, outils de taille (marteau léger, ciseau) pendus à la
  ceinture, une **pierre plate et poreuse** tenue sous le bras.
- **Matières / couleurs** :
  - couvre-chef bleu pétrole `#2D3A40` / `#38484F` / `#51646A` (lumière `#6A8088`)
  - tunique gris-bleu `#3A3E46` / `#464C56` / `#5E6672`
  - tablier cuir `#4E3A2C` / `#6B4E3A` / `#86644A`
  - outils acier gris `#6E7480` / `#8890A0` / `#B4BAC4`
  - pierre `#58544E` / `#6E6A64` / `#8C877E`
  - peau `#7E5A46` / `#A47A60` / `#C49A7E`
  - cheveux brun-noir `#1E1A18` / `#2E2622`
- **Rangées** :
  0. `idle` — 6 images : tourne la pierre dans ses mains, l'examine.
  1. `talk` — 4 images : parle sans lâcher la pierre, menton levé.
  2. `arms_crossed` — 4 images (réaction, la dernière image peut boucler) : pose la pierre contre
     sa hanche et croise les bras, regard froid (utilisée quand le Puits en veut aux héros).
  3. `inspect` — 6 images (réaction d'ambiance, boucle) : accroupie, frappe doucement une conduite
     au sol avec le marteau et écoute.
- Planche : 576 × 256. Elle ne marche pas.

### 2.4 `neve` — tisseuse de brume des Pillards des Crêtes
- **Qui** : adolescente maigre, vive, sarcastique, fière ; elle cache sa peur. Cheville foulée :
  elle reste **assise sur une pierre** et répare un filet qui sert à recueillir la brume.
- **Hauteur** : 28 px debout ; **assise** : environ 22 px, assise sur une **petite pierre dessinée
  dans la case** (la base de la pierre touche y = 56).
- **Silhouette** : **capuchon fourchu mauve** des Pillards des Crêtes (deux pointes vers l'arrière —
  même famille que `cretes_raider.png`, plus détaillé), gilet de corde tressée, pantalon resserré,
  **bandage écru** à la cheville avant, un **filet** gris sur les genoux et une navette à la main.
- **Matières / couleurs** :
  - capuchon mauve éteint `#473E48` / `#584E57` / `#6E5F6C` (lumière `#8A7888`)
  - gilet de corde `#6E5E4C` / `#8A7660` / `#A48E72`
  - pantalon brun `#3A302C` / `#4A3E38` / `#5E5048`
  - bandage `#9C9282` / `#C8BCA4`
  - filet gris-vert très sourd `#4E4C44` / `#6D6858` / `#8A8470`
  - peau `#8E6450` / `#B08060` / `#D0A486`
  - mèches roux éteint `#4E3428` / `#6E4A3A`
  - pierre `#36353A` / `#4D4C59` / `#5E5560`
- **Rangées** :
  0. `idle` — 6 images (assise) : passe la navette dans le filet, tire le fil.
  1. `talk` — 4 images (assise) : lève la tête, geste sec de la main à la navette.
  2. `scoff` — 4 images (réaction) : relève le menton, souffle par le nez, épaules qui haussent.
  3. `stand_up` — 6 images (réaction) : se relève en s'appuyant sur la pierre, grimace, se tient
     debout sur un pied (dernière image tenue). La pierre reste à sa place.
- Planche : 576 × 256. Elle ne marche pas.

### 2.5 `tracelin` — l'errant des contours
- **Qui** : vieil homme très maigre, doux et distrait. Il dessine à la craie des formes que
  personne d'autre ne voit.
- **Hauteur** : 33 px (bâton : 40 px).
- **Silhouette** : long **manteau rapiécé** jusqu'aux mollets, couvert de **traits de craie**
  (lignes fines, angles droits, comme un plan d'architecte), longue barbe blanche, crâne dégarni,
  **bâton de mesure gradué** (encoches régulières claires), bâtonnets de craie à la ceinture.
- **Matières / couleurs** :
  - manteau gris-violet passé `#3E3946` / `#4E4858` / `#655E70` (lumière `#7E7688`)
  - pièces `#4A423C` / `#5A5048` / `#6E6458`
  - traits de craie et poussière `#D8D2C4` (pas de bleu, pas de lueur)
  - bâton `#5A4232` / `#8A6A4A`, graduations `#D8D2C4`
  - peau `#8C7060` / `#A08470` / `#C8A890`
  - barbe `#9C988E` / `#C8C4BC` / `#E2DED6`
- **Rangées** :
  0. `idle` — 6 images : trace lentement une ligne dans l'air avec la craie, l'examine.
  1. `talk` — 4 images : se tourne à demi, doigt levé.
  2. `freeze` — 4 images (réaction) : se fige, lève la tête et regarde « à travers » quelque chose
     devant lui ; un peu de poussière de craie tombe de sa main (2–3 pixels écrus).
  3. `walk` — 6 images : pas lents et réguliers, le bâton posé à chaque pas.
- Planche : 576 × 256.

## 3. Fichiers attendus

| Fichier | Contenu |
|---|---|
| `art/npcs/vernelle/vernelle_sheet.png` | 576 × 320, 5 rangées |
| `art/npcs/cabre/cabre_sheet.png` | 576 × 256, 4 rangées |
| `art/npcs/cabre/cabre_luge.png` | 64 × 24, accessoire |
| `art/npcs/lisandre/lisandre_sheet.png` | 576 × 256, 4 rangées |
| `art/npcs/neve/neve_sheet.png` | 576 × 256, 4 rangées |
| `art/npcs/tracelin/tracelin_sheet.png` | 576 × 256, 4 rangées |
| `art/npcs/<id>/<id>_portrait.png` | facultatif, 48 × 48 |
| `art/npcs/NPCS.md` | description des planches (voir ci-dessous) |
| `art/npcs/_controle_pnj.png` | planche de contrôle (voir ci-dessous) |

**`art/npcs/NPCS.md`** : pour chaque PNJ, taille de la planche, case (96 × 64), pivot (48, 56),
liste des rangées (nom, nombre d'images, cadence conseillée, boucle oui/non), palette réellement
utilisée (codes hex), remarques (accessoires séparés, débords). Préciser la méthode (génération
puis finition, outils). Licence : visuels de `art/` sous **CC BY 4.0** comme le reste du dépôt.

**`art/npcs/_controle_pnj.png`** : sur une même image, la première image de repos de chaque PNJ
et du Sabreur et du Mage, côte à côte et **alignés sur la même ligne de sol**, à l'échelle 1 et à
l'échelle 3 (agrandissement au plus proche voisin), une fois sur un aplat `#222123` et une fois sur
`art/environment/refuge/mid.png` ; plus les portraits s'ils existent.

## 4. Vérifications avant livraison

- Dimensions exactes des fichiers ; alpha binaire ; aucune couleur hors des familles autorisées
  (pas de sarcelle, de bleu roi, de rouge, d'orange ou de jaune vifs).
- Pieds (ou base de la pierre de Nève) sur y = 56 à **toutes** les images ; aucun glissement du
  corps entre images de repos et de parole.
- Contour `#17131A` présent et lisible sur les deux fonds de la planche de contrôle.
- Hauteurs respectées (Vernelle 30, Cabre 37, Lisandre 32, Nève 28 debout, Tracelin 33 px).
- **Aucun chemin privé** (dossier personnel, nom d'utilisateur, nom de machine) dans les fichiers,
  les métadonnées PNG ni `NPCS.md` : le dépôt est public. Supprimer les métadonnées texte des PNG.
- Ne modifier aucun fichier hors de `art/npcs/`.
