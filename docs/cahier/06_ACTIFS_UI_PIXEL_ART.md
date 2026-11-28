# 06 — Direction artistique, UX, contrôles et pipeline d'assets

## 1. État de validation

**[V]** Pixel art stylisé lisible, vues 2D de profil ; contrastes entre lieux épiques et étranges ; pas de copie de la DA d'un autre jeu. Effets spectaculaires autorisés mais télégraphes ennemis et héros toujours prioritaires.

**[O]** Palette, résolution interne, taille des tuiles, dimensions des personnages, orientation pixel, proportions, densité du décor, niveaux de détails, éclairage et interface exacte. **Ne pas supposer** les 640×360 de l'ancien jeu indépendant.

## 2. Règles à inscrire à la bible artistique [P]

- Silhouette du Sabreur et du Mage immédiatement reconnaissable à l'échelle native ; arme identifiable en repos, marche, attaque et dash.
- Toute arme fixe à un héros : pivots, portée et hitboxes établis en même temps que les poses.
- Prévoir orientations réellement nécessaires au jeu de profil, sauts, chutes, dashs, attaques aériennes et animations de blessure, mort/réanimation ; éviter spritesheets « de face » inadaptées.
- Attaques de zone et éléments : code de formes et de contours pour distinguer feu, froid, choc, dégâts au sol, danger différé et zone de soin ; ne pas dépendre uniquement de la couleur.
- Priorité au contraste héros/ennemis/sol dangereux, y compris sur un écran partagé ou des fenêtres de petite taille.
- Marquer visuellement l'attaque/charge d'un boss **avant** impact ; les destructions de décor ne masquent pas l'attaque suivante.
- Pour les cycles : nouveaux états de décor clairement repérables et collisions cohérentes avec le visuel. Après reset entre runs, pas de traces physiques trompeuses.

## 3. Inventaire d'assets à réaliser, PAS encore produits

| Famille | Premier besoin | Détails à déterminer |
|---|---|---|
| Sabreur | idle, course, saut, chute, dash, combo, air attack, zone, blessure, à terre, réanimation, fin | Frames, pivots, taille, palette |
| Mage | idle, course, saut, chute, esquive, projectile, zone, blessure, à terre, réanimation, fin | Geste du grimoire, sorts, pivots |
| Factions | silhouettes de deux peuples, trois rôles pédagogiques, états combat/retraite | Tenues, diversité, comportement en animation |
| Boss x2 | silhouettes, phases, télégraphes, coups élémentaires, coup destructeur, défaite non forcément mortelle | Arènes et props adaptés aux deux boss |
| Région 1 | terrain principal stable, ramifications, ressources, réserve, site fixe de repaire | Tileset, modularité et collisions |
| Surnaturel | indice discret initial, manifestation introductive, transitions | Distinction intro garantie / cycles normaux |
| Reliques | icônes familles, slots, remplacement, VFX de propriétés | 5 slots provisoires, lisibilité avant effets |
| UI | PV solo/coop, cooldowns, actions, butin personnel, menus refuge, indication run/palier | Résolution et tailles de police |
| Audio | impacts katana, sort/zone, dash, télégraphes, boss, environnement | Références originales et licence vérifiée |

## 4. Interface et confort

**[V]** Commandes directionnelles ; clavier/manette ; mobilité équivalente et solo viable pour Mage/Sabreur. **[P]** Un ensemble d'actions communes : gauche/droite, saut, esquive, attaque de base, attaque de zone, action spéciale/interagir. Ne pas fixer de touches sans audit ergonomique.

- Deux barres de vie et informations de cooldown distinctes en coop.
- Présentation de l'inventaire et remplacement des reliques avec comparaison des propriétés et confirmation explicite ; aucune pression à sélectionner instantanément une relique.
- Les événements de faction apparaissent dans le monde. Pas de boîte de dialogue A/B « attaquer/ne pas attaquer ».
- Introduction pédagogique par l'action et les réactions des ennemis, sans notifications explicatives envahissantes.
- Journal de monde facultatif, informatif sur ce qui est déjà su, jamais un détecteur de secrets ou de boss.
- Une pause/menu ne doit pas désynchroniser la partie en ligne ; règles de pause coop à définir.

## 5. Processus de production d'assets conseillé

1. Fixer la résolution et une grille cohérente ; faire des maquettes d'une seule silhouette de chaque héros.
2. Valider face/profil, hauteur, portée d'armes, centre des collisions et cadence de mouvement.
3. Produire les animations essentielles avec spritesheet à cellules constantes, alignement contrôlé, palettes limitées et frames sans coupes.
4. Vérifier chaque animation à taille réelle dans Godot avant d'en fabriquer vingt autres.
5. Ajouter VFX en couches indépendantes de l'animation de base ; contrôler le recouvrement et les performances.
6. Archiver sources et licences de chaque asset ; ne pas utiliser sans validation des images d'inspiration trouvées sur Internet comme sprites du jeu.

## 6. NOUVEAU — Signalétique, transitions et lisibilité des embranchements

- **[V]** Le refuge devient un premier choix de trajet, perceptible dans le lieu, pas seulement dans un menu de destination.
- **[P]** Deux sorties physiquement reconnaissables, dont les silhouettes et arrière-plans annoncent des parcours différents ; signalétique organique, aucune promesse de butin précis.
- **[P]** Prévoir tiles / portes / plateformes / panneaux de direction minimalistes et variations d'environnement pour les deux routes, avec accès reproductibles à la zone de conflit ; vérifier la compréhension sans flèche « objectif boss ».
- **[P]** En duo, montrer discrètement le partenaire et l'état de transition commune ; privilégier l'information visuelle à une boîte de dialogue obligatoire.
- **[P]** Distinguer visuellement « secteur franchi », « boss de palier vaincu » et « expédition réussie » ; **ne jamais célébrer la victoire de palier comme la fin complète**.
- **[O]** Carte du parcours consultable ou uniquement environnement / repères ; écran de carte facultatif à arbitrer après test, sans copier l'interface de références externes.
