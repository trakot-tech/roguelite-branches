# CB37 — Reprise native d’Organica Bloc

Après import de l’arbre Godot, lancer depuis sa racine :

```sh
python3 tools/run_cb37_organica_resume.py --case all
```

Si les fichiers de recette restent à part, `--root /chemin/de/l-arbre-importe`
donne le projet à exécuter. Dossiers XDG et fichiers de jeu jetables sous
`/tmp/rb-cb37-*`. Le lanceur conserve un résultat par phase et l’agrégat.
Linux natif seulement. Le jeu doit avoir ses ressources importées.

## Assertions

- **OFF réel** : lancement solo normal depuis le vrai MainMenu, Refuge, aucune
  zone du bloc montée, et chemin de sauvegarde normal distinct.
- **ON réel, graine 51803** : monde neuf créé avec le chemin ordinaire de
  sauvegarde; vrai lancement natif `--organica-bloc`. Mise en place de
  laboratoire dans une vraie salle; pose vérifiée physiquement au sol.
  La fermeture passe par le vrai bouton de confirmation de Pause. Un
  **nouveau processus** ouvre les mêmes fichiers et retrouve le même focus et
  la même position sûre (tolérance 3 px). Relit le nouveau marqueur directement
  dans le fichier principal, vérifie que le lecteur ne l’accepte pas sans
  option et que le fichier de profil n’a pas changé.
- **ON réel, graine 91827** : même recette dans une autre salle, pieds sur
  une vraie plateforme traversable en haut d’un puits. Le lanceur vérifie
  la présence de cette ouverture verticale et le type `ONE_WAY` avant la
  fermeture, ainsi que l’appui physique au retour.
- **Ancienne reprise réelle** : copie du seuil du hall écrit par le vrai jeu
  avant de monter le bloc, lue dans un nouveau processus. Attend retour au
  hall sans montage ni réécriture, ou refus clair si le format historique
  est volontairement non supporté.
- **Version future** : dans un clone de la reprise réellement écrite, ne
  change que le numéro de version de l’extension d’Organica, primaire et
  secours. Vérifie que le vrai menu affiche le motif de refus au lieu de
  relancer le monde, et que les deux fichiers restent identiques. Pour ne
  rejouer que ce témoin, passer
  `--case future --fixture /tmp/rb-cb37-…/room` sur un dossier produit par
  une recette précédente ; la fixture originale n’est pas éditée.

**Limites.** La préparation peut monter une salle et y placer le héros avant
l’assertion au sol. Elle ne prétend pas faire physiquement toute la traversée
depuis le Refuge. Pas de preuve caméra à l’écran, manette, navigateur, ou coop
dans ce lanceur. La perturbation de version n’est pas une preuve d’une panne
d’écriture, ni d’un repli vers une autre position dans la même salle.
