# Décors et accessoires du début guidé

L’arène habille chaque définition jouable après la pose du terrain et des sorties. Les cartes J7, les sites fixes creusés et les routes J8 utilisent le même système. La liste découle du nom du secteur pour J7 et les sites fixes, de l’empreinte de la carte MapPool pour le réservoir et de l’empreinte de grille pour les routes générées hors réservoir. L’hôte et l’invité utilisent les mêmes données de carte.

## Placement et densité

- Le pivot du manifeste se pose sur une face de roche pleine. La bande de contact couvre toute la dimension du sprite le long de la face et respecte `surface_min`. Les planches traversables et les obstacles destructibles ne servent pas d’appui.
- En J8, les motifs de fond tiennent entièrement dans l’air sur `BACK_CAVE`. En J7, ils sont atténués et placés dans la partie basse du fond peint. Les zones réservées peuvent laisser certaines salles ou certains étages moins garnis.
- Le décor de combat apparaît derrière les télégraphes. Le premier plan est réservé au refuge, avec deux éléments au maximum, de 20 × 10 px ou moins. La zone du sac inclut son télégraphe. Les placements protègent aussi les deux variantes des PNJ, les récompenses potentielles et les tracés surnaturels possibles.
- `DENSITY_STEP` dans `scripts/world/decor_dresser.gd` fixe le nombre de pixels de largeur de carte par élément. Augmenter la valeur réduit la densité. `GAP` règle la distance entre deux éléments. Chaque secteur reçoit au plus une pièce maîtresse, définie par un décor de sol d’au moins 28 px de haut. Le poids du manifeste départage les variantes qui tiennent à un emplacement donné.
- Le sac superpose le balancement à la potence et conserve son télégraphe. Le pantin utilise les cases de repos, de touche et de vacillement. Les décisions de phase, les collisions et les statistiques suivent le code existant.

## Vérification sur GitHub Actions

Exécuter la suite ciblée après la préparation des imports Godot sur le runner.

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_decor.gd
```

La suite couvre les atlas, le contact avec le terrain, les zones réservées, l’absence de corps physique de décor, les empreintes et audits de terrain, les sites J7/J8 et trois cartes par route du réservoir. Elle compare aussi les plans obtenus après reconstruction invitée. Contrôler ensuite la lisibilité en jeu avec les captures et un passage des chefs en combat.

Pour générer les huit images avec un affichage X11, depuis la racine du dépôt.

```sh
godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
  --fixed-fps 60 res://tests/decor_shots.tscn -- --out=res://docs/media_decor
```

Sur une machine équipée de `studio-display`, préfixer la commande avec cet outil. Le dossier de sortie peut aussi être donné par un chemin absolu. Les captures grossissent le viewport par deux en nearest et utilisent la carte 0 du réservoir pour chaque route J8. L’option `--legacy` conserve les cadrages de l’outil précédent.

Godot n’a pas été exécuté pendant l’implémentation. La compilation GDScript, le rendu, les captures et l’exécution des tests restent à vérifier sur le runner.
