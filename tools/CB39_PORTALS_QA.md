# CB39 – Portes Organica, recette solo native

Après import de la cible (Godot 4.7.2), exécuter :

```sh
python3 tools/run_cb39_organica_portals.py --root /chemin/vers/le/projet
```

Le lanceur préserve les journaux et les profils jetables dans des dossiers
XDG distincts sous `/tmp/rb-cb39-*` ; le jeu ou les profils réels ne sont pas
modifiés. Les trois processus couvrent :

- Le bloc natif depuis MainMenu, graine 51803. La préparation place le corps
  près du seuil canonique de la salle source. Le corps traverse physiquement
  le rectangle de déclenchement du premier raccourci sans interaction, sans
  changer de salle. Sur chaque seuil ouvert testé : 42 ticks au repos, 18
  ticks d'appui partiel, relâchement avec remise à zéro, puis un nouvel appui
  continu par l'action Godot `interact` d'environ 0,6 s. Ni invocation directe
  de la porte testée ni avance artificielle du chronomètre.
- Aller-retour raccourci, refus de valve dans le mauvais sens, traversée
  dans le bon sens, mort d'un cœur vivant via le moteur de dégâts, une
  contraction effectivement consommée au seuil, direction inversée et
  nouveau refus du côté fermé. Le cœur est touché par un impact de test
  attribué, donc aucun test de visée ou de hitbox de l'arme. L'entrée du
  hall et les mises en place à certaines portes ne sont pas des parcours
  continus. Les retours réciproques n'utilisent pas de chargement de fixture.
- Le mode historique sans bloc : même graine dans le chemin dev natif,
  seuils classiques, aucune géométrie du bloc et comparaison de l'état réel
  après sortie (hall, expédition encore active, biome, aucun montage).
  Un troisième processus OFF ordinaire vérifie en plus le Refuge sans créer
  une reprise du bloc.

Périmètre : Linux headless, aucune manette physique, aucune promesse sur Web
ni duo, ni sur toutes les graines. Les timings sont exprimés en images
physiques, pas en secondes d'horloge surchargée.
