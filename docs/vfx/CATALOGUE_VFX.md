# Effets visuels de Branches — bibliothèque et procédure (directive permanente du joueur, 18/12/2026)

## Avant de créer un effet
Avant de créer ou modifier une attaque, un personnage, un ennemi, un boss, une relique, une interaction ou un environnement :
1. chercher dans le catalogue de la bibliothèque (dépôt de développement, branche de la bibliothèque PixelFX,
   `bibliotheque/vfx/CATALOGUE.md` et `catalogue-vfx.json` : 452 effets de 8 sources, statut, licence, lien au commit, usage prévu) ;
2. ne créer de zéro que si rien ne convient ; garder la ressource **à distance** (aucun clone complet, fichiers ciblés, générateurs en ligne) ;
3. vérifier la licence (MIT, Apache-2.0 avec NOTICE, CC BY avec crédit) ; aucune ressource aux droits incertains dans le jeu distribué ;
   la police « Patch Pixel » de PixelFX n'est pas utilisable ;
4. régénérer, pas copier : palette et découpe propres à Branches (`tools/vfx/pixelfx_branches.json` + `tools/vfx/bake_pixelfx.mjs`) ;
5. un effet n'est **Intégré** que déclenché en jeu (pas en scène de démonstration) et vérifié : rendu Godot en CI, combat à plusieurs ennemis,
   coop (caméras indépendantes), pas de détourage blanc, ne cache ni plateformes, ni personnages, ni attaques ennemies ; poids et perfs notés ;
6. mettre à jour le statut dans le catalogue (Disponible à distance / Présélectionné / À tester / Validé / Intégré / À retravailler / Écarté)
   et `THIRD_PARTY_LICENSES.txt`.

## Dans le jeu
- Planches : `art/vfx/*.png` ; description générée : `scripts/visual/vfx_catalog.gd` (ne pas éditer à la main).
- Lecture : `VfxBurst.play()` (effet ponctuel, se libère seul) et `VfxBurst.draw_frame()` (effet lié à l'état du héros, sans nœud).
  Les deux respectent « Secousses et flashs » (`GameSettings.effects_scale`) et ne font aucun message réseau :
  chaque machine les dérive des contacts (`ImpactSparks.spawn`) ou de l'état visuel répliqué du kit (`HeroKit.art_vfx`, `vfx_key`, `vfx_on_change`).
- Points d'accroche : contact (`ImpactSparks.spawn`, planche par héros, grande planche dès 24 dégâts (finisseurs)), Sabreur `vfx_on_change` (katana planté),
  Mage `art_vfx` (Triangle tenu), Faucheuse `vfx_on_change` (pas du suaire, rappel).

## Finitions du 18/12 (décision du joueur)
- Mort d'un ennemi : `en_mort` (bouffée de cendre) + éclair blanc + petite secousse si le joueur local est à moins de 260 px ;
  chef : `boss_mort`. Chef qui change de phase : `boss_phase` + secousse marquée. Hôte et invité (dérivé de l'état reçu).
- Gros coup (≥ 12 dégâts) : la silhouette de l'ennemi tremble 0,12 s (1 px).
- Ambiance de biome (`BiomeAmbience`, dessinée par le jeu, rien de la bibliothèque ne convenait) : gouttes (Puits), spores (Forêt), vent (Crêtes) ;
  le Refuge a déjà ses flammes et braises, Organica son habillage.
- Écartés à l'essai : implosion (disque sombre trop grand), smite (pas un reflet), gouttes/bulles/clé/corps gelé (décor ou objet dessiné).
