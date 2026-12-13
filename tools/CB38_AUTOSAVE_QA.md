# Organica Bloc : reprise native après coupure

Godot 4.7.2, Linux. Après import du projet, depuis le dossier contenant ces
trois fichiers, exécuter :

```sh
python3 tools/run_cb38_organica_autosave.py --root /chemin/vers/le/projet
python3 tools/run_cb38_organica_autosave.py --root /chemin/vers/le/parent --baseline
```

Le lanceur préserve les journaux et les profils jetables sous `/tmp/rb-cb38-*`.
Le témoin OFF ouvre le Refuge ordinaire avec son répertoire normal isolé.

Pour chaque graine : lancement depuis le vrai MainMenu dans un monde neuf.
Le test prépare la position de départ près d'une couture horizontale entre
deux salles mises en place par le vrai plan (entrée hall et chargement de la
salle source dirigés par la fixture). Ensuite, **aucun chargement ou réglage
de position par le test** : la physique déplace le même corps à partir du
seul champ direction de HeroIntent. La cible doit être inconnue avant le
passage, devenir le focus effectivement enregistré côté hôte et apparaître
dans la mémoire locale. Le test exige à ce stade que la reprise principale
du jeu soit décodable, indique la nouvelle salle et contienne la découverte.
Le témoin parent est vert uniquement si ce passage est bien observé en jeu
mais absent du point de reprise principal.

Dans la destination, le test inflige un coup attribué de façon synthétique
via Enemy.receive_hit à une véritable bête instanciée par la salle. Le test
ne modifie ni HP ni registre directement : il exige l'acceptation du coup,
le passage vivant → 0 PV, un unique signal defeated et le destin qui en
résulte dans le registre. Il attend un **nouveau** principal avec le même
focus, la découverte et ce destin, puis ne ferme pas le jeu : Python le
termine avec SIGKILL et vérifie le code du signal. Le processus suivant
rouvre réellement MainMenu avec les mêmes données et vérifie le fichier
préservé, l'appui dans la bonne salle et l'absence de réapparition de la bête.

Ce scénario mesure un passage horizontal (pas la jouabilité d'une montée
de puits), ni visée/hitbox du coup synthétique, ni duo, ni export Web, ni
coupure électrique avant la confirmation du fichier.
