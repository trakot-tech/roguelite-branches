# CB41 – Cœur Organica en solo natif

Godot 4.7.2 sous Linux. Sur un projet déjà importé :

```sh
python3 tools/run_cb41_organica_heart.py --root /chemin/vers/le/projet
python3 tools/run_cb41_organica_heart.py --root /chemin/vers/le/parent --baseline
```

Données XDG jetables distinctes sous `/tmp/rb-cb41-*`; gameplay et profils
réels inchangés. Quatre processus : écriture, reprise exacte, reprise de
l'ancien format et contrôle natif historique OFF.

Le test démarre avec le vrai MainMenu, graine 51803. Il prépare la pose près
d'une couture horizontale et inflige un coup attribué de test via
`Enemy.receive_hit` au cœur vivant produit par la salle. Ni les PV ni le
registre ne sont modifiés directement. Il fait traverser physiquement le même
héros dans les deux sens avec `HeroIntent.move`; aucun chargement ou réglage
de position par le test après la mise en place. Le même cœur passe de 600
à 96 PV, retient 348 PV au départ et garde cette valeur au retour, sans second
soin. Le vrai bouton « Conserver le seuil et quitter » produit la sauvegarde.
Le prochain MainMenu vérifie le modèle de blessure, les PV actifs exacts et
le marqueur de salle sur disque, puis les mêmes PV en jeu au même point sûr.

Le clone indépendant du point sain réellement écrit dans le hall retire
uniquement le champ optionnel `heart_wounds`, pour couvrir l'ancien format.
Il reprend au hall historique et permet de remonter le cœur sain de la même
salle, à 600 PV. Le témoin classique OFF prépare la progression Retenue
par le RunFlow validé et vérifie l'ancienne géométrie de cicatrice sans
montage du bloc (pas une preuve de tout le parcours).

Les tests vérifient le booléen injecté dans l'acteur, les seuils 75/50/25 et
les tableaux de géométrie effectivement sélectionnés par son chemin de
dessin : zéro trait sain, trois motifs à deux branches après l'impact, un
motif retenu à 348 PV. OFF continue les simples motifs historiques à trois
points. Headless/dummy : aucune affirmation sur le rendu des pixels, la
lisibilité humaine, la manette physique, le duo ou le Web. Les frappes de
la fixture ne testent pas la visée de l'arme.
