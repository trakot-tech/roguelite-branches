# P04 G04 — Raccord du tronçon pilote

Le tronçon `rb2_puits_niche` habille **une seule salle existante** dans cet essai : la Descente. Le Cachot et l’Antre restent les salles originales, avec leurs portes natives en sens inverse. La variante est un test de franchissement, sans combat ni gain ajouté (pas d’activation d’une nouvelle rencontre) ; **l’interrupteur OFF conserve** les terrains, monstres et sauvegardes natifs.

## Ouverture volontaire (Godot natif, pas le Web)

```sh
godot --path . res://scenes/ui/main_menu.tscn -- --solo --p04-g04-puits
```

Depuis le Refuge, rejoindre les Puits, puis **Cachot → Descente (tronçon d’essai) → Antre du Geôlier**. La marche centrale fait 24 px : sauter dans chaque sens, puis rester dans la zone de la porte comme en partie normale. Le retour depuis l’Antre ramène au seuil droit ; le seuil gauche mène au Cachot. L’essai utilise `user://p04_g04_puits`, une copie isolée sans accès au profil normal. La Faucheuse suit les mêmes règles de déblocage que d’habitude ; les tests la débloquent seulement dans leur profil synthétique. Les essais Organica et Web ne peuvent pas activer ce pilote.

La graine de visite native reste conservée. L’essai mémorise l’identifiant du tronçon et son empreinte en plus du seuil natif ; une autre géométrie ou une reprise du pilote ouverte sans le flag ne remplace pas le terrain à la volée. Après une coupure, relancer la même commande : on repart du **dernier seuil validé**, pas à la position exacte au milieu du tronçon. Pour revenir au jeu normal, lancer sans le flag ; ne pas déplacer la sauvegarde isolée dans son dossier.

## Recette

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- \
  --only=res://tests/suite_p04_g04_live.gd
```

Test moteur de la traversée aller/retour avec le Sabreur, le Mage et la Faucheuse, par leurs intentions et les vraies zones de transition ; les positions dans les salles voisines servent à préparer le passage, pas à traverser le tronçon. Vérification du terrain/reprise natifs quand le flag est coupé.

La recette d’arrêt utilise deux processus Godot distincts avec le même dossier de test (XDG isolé), `tests/p04_g04_interruption.gd` puis `--g04-coupe` et `--g04-reprend`. Le premier processus s’interrompt lui-même après être entré au milieu, **sans** passer par « Quitter » ; le second prouve le même seuil, le même héros, son équipement et la sortie réelle. Ne pas l’exécuter contre un profil normal.

## Pilote natif à deux, volontaire

Sur le même réseau, l’hôte et l’invité lancent la même version avec le même flag :

```sh
# Hôte
godot --path . res://scenes/ui/main_menu.tscn -- --host --p04-g04-puits
# Invité, remplacer ADRESSE par l’adresse de l’hôte
godot --path . res://scenes/ui/main_menu.tscn -- --join=ADRESSE --p04-g04-puits
```

Sans le flag côté hôte, la partie reste native, même si l’invité propose la capacité.
Un hôte en essai refuse un invité qui ne l’annonce pas ou ne possède pas exactement
le tronçon attendu. Le protocole commun ne change pas. Le duo d’essai utilise les
dossiers `user://p04_g04_puits_duo/host` et `user://p04_g04_puits_duo/client`, séparés
du solo et du jeu normal. La partie reprend au même seuil après la reconnexion de
l’invité avec son jeton, tant que sa place est réservée. Aucune visite de la Descente
n’est validée avant l’accord de l’invité sur les portes, le seuil et la géométrie.
Un échec de chargement, un refus ou une coupure pendant la validation laisse les joueurs dans la salle d’origine.

### Recette ENet (Godot 4.7.2)

```sh
bash tools/run_p04_g04_duo.sh host       28750  # géométrie, décès, secours, aller-retour, coupure
bash tools/run_p04_g04_duo.sh off        28751  # duo normal, aucun marqueur G04
bash tools/run_p04_g04_duo.sh refusal_h  28752  # client sans capacité
```

Deux vrais processus Godot sur loopback ; retour de l’invité par troisième
processus avec le même jeton après arrêt brutal du premier. Les déplacements
dans la niche passent par les intentions, avec la latence et la perte simulées
du réseau du jeu (80 ms/sens et 2 % par défaut, modifiables par
`G04_LAG_MS` et `G04_LOSS`). Les déplacements hors de la niche et les dégâts
mortels sont préparés par la recette ; le passage, le secours, la défaite et la
reconnexion utilisent le moteur normal. Le harnais n’ouvre aucun profil du joueur
et conserve ses journaux dans le dossier temporaire annoncé. Ce n’est ni une
recette humaine, ni une activation de l’essai sur le Web.

### Réanimation répétée et réseau (CB-20261213-05)

```sh
bash tools/run_p04_g04_revive.sh native 80  28815
bash tools/run_p04_g04_revive.sh native 100 28816
bash tools/run_p04_g04_revive.sh pilot  80  28817
bash tools/run_p04_g04_revive.sh pilot  100 28818
```

Chaque lancement exécute 20 secours distincts sur la même visite, la Descente.
L’invité utilise l’action normale « interagir » sans pilote automatique de porte
et le paquet de jeu reste non fiable. Le journal de l’hôte marque l’âge maximal
des commandes, la file, la garde et la visite ; le journal invité marque les
transitions de l’intention. Les dégâts et la mise à portée sont des fixtures ;
un essai ne compte que si le moteur restaure les PV attendus sans changer de visite.

Le candidat antérieur reconstruisait la grille du pilote chaque fois que la
méta réseau préparait la carte locale. La signature de l’asset validé est
désormais calculée une fois par processus. Lors d’un vrai chargement,
la grille et son empreinte sont toujours contrôlées de part et d’autre. Le
délai de sécurité des commandes et le temps de réanimation restent inchangés.

Le scénario d’aller-retour ne repositionne aucun joueur dans la niche :
le client calcule ses commandes de mouvement localement et les envoie au jeu
comme en partie normale. Le retour après coupure exige que les deux positions
autoritaires passent sous x=200, au-delà de l’ancien arrêt signalé vers x=244.
