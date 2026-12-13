# P04 G04 — Raccord solo du tronçon pilote

Le tronçon `rb2_puits_niche` habille **une seule salle existante** dans cet essai : la Descente. Le Cachot et l’Antre restent les salles originales, avec leurs portes natives en sens inverse. La variante est un test de franchissement, sans combat ni gain ajouté (pas d’activation d’une nouvelle rencontre) ; **l’interrupteur OFF conserve** les terrains, monstres et sauvegardes natifs. Le duo n’est pas activé ou validé dans cette tranche.

## Ouverture volontaire (Godot natif, pas le Web)

```sh
godot --path . res://scenes/ui/main_menu.tscn -- --solo --p04-g04-puits
```

Depuis le Refuge, rejoindre les Puits, puis **Cachot → Descente (tronçon d’essai) → Antre du Geôlier**. La marche centrale fait 24 px : sauter dans chaque sens, puis rester dans la zone de la porte comme en partie normale. Le retour depuis l’Antre ramène au seuil droit ; le seuil gauche mène au Cachot. L’essai utilise `user://p04_g04_puits`, une copie isolée sans accès au profil normal. La Faucheuse suit les mêmes règles de déblocage que d’habitude ; les tests la débloquent seulement dans leur profil synthétique. Le flag combiné à l’hôte, à l’invité, à l’autre essai Organica ou au Web ne l’active pas.

La graine de visite native reste conservée. L’essai mémorise l’identifiant du tronçon et son empreinte en plus du seuil natif ; une autre géométrie ou une reprise du pilote ouverte sans le flag ne remplace pas le terrain à la volée. Après une coupure, relancer la même commande : on repart du **dernier seuil validé**, pas à la position exacte au milieu du tronçon. Pour revenir au jeu normal, lancer sans le flag ; ne pas déplacer la sauvegarde isolée dans son dossier.

## Recette

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- \
  --only=res://tests/suite_p04_g04_live.gd
```

Test moteur de la traversée aller/retour avec le Sabreur, le Mage et la Faucheuse, par leurs intentions et les vraies zones de transition ; les positions dans les salles voisines servent à préparer le passage, pas à traverser le tronçon. Vérification du terrain/reprise natifs quand le flag est coupé.

La recette d’arrêt utilise deux processus Godot distincts avec le même dossier de test (XDG isolé), `tests/p04_g04_interruption.gd` puis `--g04-coupe` et `--g04-reprend`. Le premier processus s’interrompt lui-même après être entré au milieu, **sans** passer par « Quitter » ; le second prouve le même seuil, le même héros, son équipement et la sortie réelle. Ne pas l’exécuter contre un profil normal.
