# CB40 – Organica, coupure native au portail

Linux / Godot 4.7.2. Sur un projet déjà importé :

```sh
python3 tools/run_cb40_organica_portal_cut.py --project /chemin/vers/le/projet
```

Deux mondes indépendants de graine 51803. Chaque cas est une vraie session
ENet sur le loopback, conditions simulées de 80 ms par sens et 2 % sur les
paquets éligibles, avec profil et XDG jetables sous `/tmp/rb-cb40-*`.
Le driver met en place une progression d'accès à Organica et pose les deux
corps près du vrai raccourci canonique. Le franchissement ne peut être demandé
que via l'action Godot `interact` tenue par le véritable processus invité.

- **hold** : lorsque l’hôte observe un maintien de 17–30 % sans transaction,
  Python envoie SIGKILL au processus invité. Toute nouvelle transaction,
  tout changement de visite/salle ou conservation indue du maintien est
  refusé par la recette.
- **pending** : le crochet de test natif existant retient la réponse de
  préparation côté invité. Le driver attend la preuve que l’invité a
  effectivement reçu le numéro de prévisualisation de l’hôte, sans
  acquittement ni arrivée, puis Python tue uniquement ce processus.
  L'hôte doit émettre exactement une annulation de déconnexion avec les
  mêmes identifiants de transaction et de visite, pas un commit ni un timeout.

Dans les deux cas, attendre l'absence transport observée et la place
réservée, lancer un nouveau processus avec le même jeton/dossier, et vérifier
nouveau pair ENet, mêmes corps hôte/invité autoritaires, une seule entité
vivante dans la place de l'invité sur les deux vues, visite/secteur/source
inchangés, cartographie sémantique inchangée et pied au sol dans la bonne
salle, à 5 px ou moins entre hôte et invité. Le principal du serveur doit
décoder les deux positions de la salle source ainsi que la même découverte
avant la coupure, après la déconnexion et après la reprise. Les journaux
contiennent des empreintes, jamais le jeton à transmettre.

Cela ne certifie pas la stabilité WAN, un véritable clavier/manette, la
géométrie de toutes les graines, le rendu des pixels de la minicarte, ou une
coupure de l'hôte. Le choix du moment est visible dans `kill.json`; aucun
paquet gameplay n'est fabriqué par la recette.
