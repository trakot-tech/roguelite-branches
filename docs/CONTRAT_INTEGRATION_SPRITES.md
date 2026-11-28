# Contrat d'intégration des sprites — Roguelite Branches

Version 1.0 — 2026-11-22. Établi à partir du code réel du jeu (jalon J7) ; toutes les valeurs ci-dessous
sont lues dans les sources (`scripts/heroes/hero.gd`, `data/heroes/*.tres`, `scripts/heroes/kits/*.gd`,
`scenes/heroes/hero.tscn`, `project.godot`).

**But** : permettre de produire des sprites (direction artistique : pixel art peu détaillé, qualitatif, expressif, lisible, adapté à l'animation) **directement compatibles**, et de les intégrer **sans modifier les mécaniques de combat**.

**Statut** : aucun sprite définitif n'est intégré. Les formes géométriques provisoires restent en place jusqu'à la validation de chaque asset par le joueur.

> **Unité 9 (28/11/2026, [D] en attente de l'avis du joueur)** : une première planche générée par script (`tools/gen_sprites.py`) est intégrée pour les deux héros, le grunt, le lanceur et les deux chefs, avec repli géométrique (`SpriteArt.enabled`). Dérogations (cadre 96×64 pour les héros, planche unique par personnage, pas de `SpriteFrames`) : voir `docs/JOURNAL_DECISIONS.md`. Captures : `docs/media_v1/`.

> Règle d'or : **le sprite est uniquement visuel.** Collisions, zones de coup, zones vulnérables, durées et télégraphes sont définis par le code et ne changent jamais pour s'adapter à un dessin. Si un dessin demande un autre timing ou une autre portée, il faut une décision de conception explicite, jamais un ajustement silencieux.

---

## 1. Rendu interne et échelle
| Paramètre | Valeur actuelle |
|---|---|
| Résolution interne | **640 × 360** (`window/stretch/mode = viewport`) |
| Mise à l'échelle | **entière uniquement** (`scale_mode = integer`) : ×2 en 1280×720, ×3 en 1920×1080, ×4 en 2560×1440, ×6 en 3840×2160 |
| Filtrage | **Nearest** (`default_texture_filter = 0`), aucun lissage |
| Accrochage | positions et sommets accrochés au pixel (`snap_2d_transforms_to_pixel`, `snap_2d_vertices_to_pixel`) |
| Unité monde | **1 px de sprite = 1 unité de jeu**, échelle de nœud toujours **1** (jamais de mise à l'échelle non entière, jamais de rotation des personnages) |

Repères de taille en jeu (pour juger la lisibilité) :
- saut d'environ **66 px** de haut ;
- plateformes de **8 px** d'épaisseur ;
- sol à y = 320 dans un écran de 360 px ;
- grunt de 16 × 24 px ;
- chefs d'environ 22 × 34 px (Crêtes) et plus larges (Puits).

## 2. Gabarit, pivot, ancrage au sol
| Élément | Valeur | Remarque |
|---|---|---|
| **Collision du héros** | 12 × 28 px, centrée en (0, −14) | décide des collisions avec le décor ; **immuable** |
| **Zone vulnérable** | la même boîte 12 × 28 | les coups ennemis testent ce rectangle |
| Corps provisoire affiché | 14 × 30 px | silhouette de référence actuelle |
| **Cadre de sprite recommandé** | **48 × 48 px** par image | marge pour l'arme, les effets de main, les poses d'esquive |
| **Origine du nœud** | **pieds**, au centre en bas | (0, 0) = point de contact avec le sol |
| **Ancrage dans le cadre** | ligne de sol entre les rangées 47 et 48 (bas du cadre), centre horizontal à x = 24 | les pieds touchent la dernière rangée de pixels |
| Réglage Godot | `centered = false`, `offset = (-24, -48)` | les pieds tombent exactement sur l'origine |
| **Silhouette** | corps (tronc + jambes) entre 12 et 18 px de large et 26 à 32 px de haut | elle doit couvrir visuellement la boîte vulnérable, ±2 px |
| Tête et chapeau | peuvent dépasser jusqu'à 34–36 px de haut | pas au-delà : le libellé J1/J2 est affiché à y = −34 |

Pour les **poses basses** (esquive, à terre, relève), les pieds ou le corps restent posés sur la ligne de sol ; aucun flottement.

Si un **cadre plus grand** devient nécessaire (par exemple 64 × 64 pour une grande arme) :
- garder le même ancrage : centre en bas, pieds sur la dernière rangée ;
- `offset = (-largeur/2, -hauteur)`.

## 3. Orientation et directions
- **Vue de profil** uniquement. Les images source regardent **vers la droite**.
- **Vers la gauche** : retournement horizontal (`flip_h`) piloté par `facing` (−1 ou +1).
- Les détails asymétriques (main de l'arme, grimoire) seront donc inversés. C'est accepté pour le prototype ; des images dédiées à la gauche restent une option [O].
- Pas de sprites de face ni de dos. Exceptions : les **poses de visée du Mage** (§4.3) et l'**esquive en 8 directions du Mage**, qui demandent des variantes (§4.3).

## 4. Animations nécessaires (capacités réelles du jeu)
Le jeu tourne à 60 images/s ; les animations peuvent tourner à **12 images/s** (≈ 83 ms par image) ou à une cadence propre. Les durées ci-dessous sont des **durées de jeu** : une animation peut être plus courte (elle se fige alors sur sa dernière image), mais **jamais plus longue** qu'une action verrouillée, sinon l'image ment sur l'état réel.

### 4.1 Communes aux deux héros
| Animation | État de jeu | Durée / boucle | Contraintes |
|---|---|---|---|
| `idle` | immobile au sol | boucle | lisible, discrète |
| `run` | course (Sabreur 135 px/s, Mage 130 px/s) | boucle | cycle calé sur la vitesse (pas de glissement visible) |
| `jump` | montée (vitesse verticale < 0) | courte, se fige | départ du saut, 345 px/s vers le haut |
| `fall` | descente | boucle ou image fixe | aussi pour descendre à travers une plateforme |
| `land` *(optionnelle)* | contact au sol | ≤ 80 ms | ne doit jamais retarder le contrôle |
| `hurt` | coup reçu : étourdi **0,25 s** | 0,25 s | le jeu fait aussi clignoter le héros (invulnérabilité de 0,7 s) ; **pas de rouge ni d'orange dominants** (couleurs des télégraphes) |
| `downed` | « à terre », réanimable (pas une mort définitive) | boucle | le corps au sol doit rester repérable : jauge de relève affichée au-dessus |
| `reviving` | relève un allié : immobile **2,0 s**, sans défense | boucle | pose penchée vers l'allié |
| `get_up` *(optionnelle)* | relevé (30 % des PV) | ≤ 0,3 s | |

### 4.2 Sabreur (katana)
**Important — coup instantané** : le jeu applique les dégâts **à l'image même de l'appui**, puis verrouille le héros pendant la durée indiquée.
- L'image de contact doit donc être **la 1re image, ou au plus la 2e (≤ 33 ms)**.
- L'élan visible (anticipation) n'est pas possible avant le coup ; on montre le coup puis l'accompagnement.

| Animation | Durée verrouillée | Zone de coup réelle (code) | Remarques |
|---|---|---|---|
| `attack_1` | 0,20 s (mouvement ×0,25) | rectangle 30 × 18 px, centré à (±21, −15) | combo au sol, 8 dégâts |
| `attack_2` | 0,20 s | 32 × 18 px, centré à (±22, −15) | enchaîné dans les 0,45 s |
| `attack_3` (coup final) | 0,30 s | 38 × 24 px, centré à (±25, −15) | gros recul : pose plus ample |
| `air_attack` | 0,22 s (mouvement libre) | 34 × 30 px, centré à (±23, −10) | en l'air ; ne relance pas le combo |
| `zone_wave` (onde tranchante) | 0,28 s (immobile) | cercle de rayon 52 px centré à (0, −14) | recharge 4 s ; effet circulaire dessiné par le code |
| `zone_upcut` (technique « Taillade montante ») | 0,28 s | rectangle 56 × 60 px **au-dessus** du héros | variante de la zone ; projette vers le haut |
| `dodge` | 0,18 s, 330 px/s (≈ 59 px), invulnérable 0,2 s | — | au sol ou en l'air (une fois par saut), horizontale |

**La portée visuelle d'une lame doit correspondre à la zone de coup (±4 px).** Une lame dessinée plus loin que la zone fait croire que des coups « passent à travers ».

### 4.3 Mage elfe (grimoire)
| Animation | Durée / cadence | Données réelles | Remarques |
|---|---|---|---|
| `cast` (trait) | verrou 0,08 s, recharge 0,2 s, **tir maintenu possible** | le projectile part de **(±10, −17)** px | jusqu'à 5 tirs/s, **en se déplaçant** (mouvement ×0,85) |
| `cast_up` | idem | tir en diagonale haute (touche haut) | pose de visée |
| `cast_down_air` | idem | tir en diagonale basse, en l'air seulement | pose de visée |
| `zone_cast` | verrou 0,12 s (mouvement ×0,6) | explosion **0,18 s plus tard**, 60 px devant, rayon 36 | même animation pour « Prison de givre » (seul l'effet change, dessiné par le code) |
| `dodge` (esquive magique) | 0,15 s, 420 px/s (≈ 63 px), invulnérable 0,2 s | **8 directions** (au sol : pas vers le bas) | une animation neutre suffit au départ ; variantes haut / diagonales recommandées ; un effet de « clignement » est possible |

Exigences propres au trait (`cast`) :
- La **main ou le grimoire** doit coïncider avec le point de départ du projectile (±2 px) dans les trois poses.
- Comme le Mage tire en courant, prévoir l'une des deux solutions :
  - une **variante `run_cast`** (bras du sort sur le cycle de course) ;
  - un **calque haut du corps** superposé.

  À trancher avec l'artiste ; le jeu peut gérer l'une ou l'autre.

### 4.4 Récapitulatif minimal par héros
- **Sabreur** : `idle, run, jump, fall, hurt, downed, reviving, attack_1, attack_2, attack_3, air_attack, zone_wave, dodge`, plus `zone_upcut`.
- **Mage** : `idle, run, jump, fall, hurt, downed, reviving, cast, cast_up, cast_down_air, zone_cast, dodge`, plus `run_cast` ou le calque haut du corps.
- **Optionnelles pour les deux** : `land`, `get_up`, variantes d'esquive du Mage.

## 5. Ce qui reste dessiné par le code (jamais dans les sprites des héros)
- **Télégraphes ennemis** : rectangles, contours, remplissage progressif, zones d'impact, marques au sol. Ils restent dessinés par le code, au-dessus des personnages, et ne sont jamais intégrés à un sprite.
- **Zones des héros** : cercle de l'onde, cercle d'explosion du Mage, zone de givre. Ce sont des effets codés ; des effets dessinés pourront s'y superposer plus tard, à la même taille.
- **Indications d'interface** : libellés J1/J2, jauges de relève, barres de PV, icônes d'alerte et de garde des ennemis, invites.
- **Clignotement d'invulnérabilité** et éclair blanc d'impact : appliqués par le code (modulation) **par-dessus** le sprite. Le sprite ne doit pas contenir ses propres clignotements.
- **Couleurs réservées** : rouge et orange pour les avertissements ; blanc éclatant pour les impacts ; vert pâle pour les soins ; bleu pâle pour l'affleurement. Les héros doivent s'en distinguer. Un **contour sombre d'1 px** est recommandé pour la lisibilité sur tous les fonds.

## 6. Sélection des animations et réseau
- L'animation est **choisie uniquement à partir de l'état répliqué** du héros :
  - `state` : NORMAL, LOCKED, DODGE, HURT, DEAD (à terre) ou REVIVING ;
  - `facing`, `combo_step`, `velocity`, au sol ou non ;
  - indicateur d'attaque en cours ; direction de visée pour le Mage.

  Chez l'invité, aucun événement de combat local n'existe : une animation déclenchée uniquement par du code de combat local ne s'y jouerait pas.
- **Aucune piste d'animation ne doit appeler de logique de jeu** : pas de méthode qui crée une zone de coup, pas de déplacement du personnage, pas de modification de collision. L'animation suit le jeu, jamais l'inverse.
- Le décalage visuel de prédiction (`visual_offset`) est appliqué au **nœud visuel**. Le sprite doit donc vivre dans un nœud enfant (par exemple `HeroVisual/AnimatedSprite2D`), pas remplacer le corps physique.

## 7. Feuilles d'images, découpage, nommage
- **Une bande horizontale par animation**, cadres de **48 × 48 px**, sans espacement ni marge ; images de gauche à droite, nombre d'images libre.
- **Format** : PNG 32 bits avec transparence, palette libre, sans anticrénelage sur les bords (pixels nets).
- **Arborescence** : `res://art/heroes/<hero_id>/<hero_id>_<animation>.png`, par exemple `res://art/heroes/mage/mage_cast.png` ou `res://art/heroes/sabreur/sabreur_attack_3.png`. Les identifiants `<hero_id>` sont **`sabreur`** et **`mage`** (ceux du code).
- **Assemblage Godot** : une ressource `SpriteFrames` par héros, `res://art/heroes/<hero_id>/<hero_id>_frames.tres`. Les noms d'animation sont **exactement** ceux du §4 ; la boucle est activée pour `idle, run, fall, downed, reviving` et désactivée pour les autres.
- **Fiche d'accompagnement**, un `<hero_id>_anim.md` par héros, qui indique pour chaque animation :
  - le nombre d'images et la cadence ;
  - l'image de contact pour les attaques ;
  - le point de main pour le Mage ;
  - les écarts connus.
- **Versionnage** : un dossier `art/_propositions/` pour les assets non validés, qui ne sont **jamais** référencés par le jeu. Le passage vers `art/heroes/` se fait seulement après validation.

## 8. Paramètres d'importation Godot (pixel art)
| Paramètre | Valeur |
|---|---|
| Préréglage | 2D pixel |
| `compress/mode` | **Lossless** |
| `mipmaps/generate` | **désactivé** |
| `process/fix_alpha_border` | activé |
| `process/premult_alpha` | désactivé |
| `detect_3d/compress_to` | désactivé |
| Filtre de texture | **Nearest** (hérité du projet, ne pas le surcharger) |
| Répétition | désactivée |
| Taille | aucune mise à l'échelle à l'import, aucun redimensionnement |
| Nœud | `AnimatedSprite2D`, `centered = false`, `offset = (-24, -48)` pour un cadre de 48, échelle (1, 1), `flip_h` selon l'orientation |

## 9. Critères de validation avant intégration (rien ne change dans le combat)
Un asset n'est intégré que si **tous** les critères sont remplis.

**Géométrie**
1. Cadre 48 × 48 px (ou dérogation écrite), pieds sur la ligne de sol, centre à x = 24 : vérifié sur un sol plat **et** sur une plateforme de 8 px. Les pieds coïncident avec le bas de la collision, à 0 px près.
2. Silhouette au repos couvrant la zone vulnérable 12 × 28, ±2 px ; aucun membre qui suggère une vulnérabilité absente (ou l'inverse).
3. Portée visuelle des attaques = zones de coup du §4, ±4 px (capture de comparaison avec les rectangles de débogage).
4. Mage : main ou grimoire au point de départ des projectiles, ±2 px, dans les trois poses de tir.

**Temps**

5. Aucune animation plus longue que l'action qu'elle illustre. Image de contact du Sabreur à la 1re ou 2e image. Esquives ≤ 0,18 s (Sabreur) et ≤ 0,15 s (Mage). `hurt` ≤ 0,25 s.

**Lisibilité**

6. Lisible à ×2 (1280×720) sur les fonds des 5 secteurs.
7. Distinct des couleurs réservées du §5, le contour aidant.
8. Sabreur et Mage reconnaissables l'un de l'autre en silhouette seule.
9. Lecture du sens de la marche dans les deux orientations.

**Non-régression (à exécuter à l'intégration)**

10. Suite hors réseau : même nombre de tests réussis qu'avant, 0 échec.
11. `chief_report`, `loop_report` et `balance_report` : aucun critère nouvellement échoué, durées inchangées à la variance des bots près (le sprite ne doit avoir **aucun** effet).
12. Scénarios réseau à deux instances : tous passent ; l'animation de l'invité correspond à celle de l'hôte pour les mêmes états.
13. Captures avant/après publiées ; la boîte de collision et les zones de coup sont identiques au pixel.
14. Aucun fichier de combat modifié par l'intégration (`hero.gd`, kits, `combat.gd`, valeurs dans `data/heroes`). Seuls des fichiers visuels sont ajoutés : un nœud `HeroVisual` et les ressources d'art.

## 10. Démarche d'intégration prévue (après validation, jalon à autoriser)
1. Ajouter un nœud `HeroVisual` (enfant visuel) qui lit l'état du héros et choisit l'animation (§6). Les formes provisoires restent disponibles et activables (repli et comparaison).
2. Tests dédiés :
   - correspondance état → animation ;
   - ancrage au sol ;
   - durées ≤ verrous ;
   - point de départ du projectile ;
   - identité chez l'invité.
3. Captures de validation, puis bascule héros par héros, **Mage elfe en premier** dès que sa version animée est validée.

## 11. Ennemis et chefs (pour mémoire)
Mêmes principes :
- pieds à l'origine ;
- collisions et zones de coup définies par le code ;
- télégraphes dessinés par le code.

Gabarits actuels :
- grunt : 16 × 24 ;
- lanceur : propre gabarit dans `lanceur.gd` ;
- unités de faction : 18 × 26 (défenseur), 15 × 22 (assaillant), 14 × 20 (porteur) ;
- chefs : voir `boss_puits.gd` et `boss_cretes.gd`.

Les ennemis ont une **préparation visible** (éclaircissement du corps, « ! ») : leur animation de préparation doit durer **exactement** le temps de préparation du code (0,38 à 0,75 s selon l'attaque). Un contrat dédié sera écrit avant leur production.
