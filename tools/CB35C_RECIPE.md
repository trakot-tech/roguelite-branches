# Recette CB35 4c — Organica Bloc à deux

Depuis la racine du candidat, après import Godot :

```sh
python3 tools/run_cb35c_organica_duo.py --case both
# ou --case off / --case on
```

Le lanceur préserve les rapports et journaux dans un nouveau dossier temporaire
(ou sous `CB35C_REPORT_DIR`), démarre deux **processus** Godot sur un port local,
et réserve à chaque rôle ses XDG et sa sauvegarde. Il passe par la vraie scène
du menu, les arguments natifs Host et Join, le vrai transport ENet et ses
conditions 80 ms par sens / 2 % de perte. Le code est 0 seulement si les deux
processus et leurs rapports sont verts. Aucune séance concurrente n'est requise.

## Interface optionnelle de la mise en place

Ces méthodes ne sont **pas** ajoutées par cette recette. Elles sont à brancher
dans `TestArena` lors de l'assemblage 4c ; ne les rendre actives que pour les
arguments de recette et des répertoires jetables. Une version sans elles échoue
explicitement au lieu de déclarer ON réussi à partir d'une scène sans bloc.

- `cb35c_recipe_stage(seed: int, block: bool) -> Dictionary` est appelé **une
  fois côté hôte**, après admission réelle de l'invité et carte initiale prête.
  Pour ON, préparer la progression d'essai et monter **le bloc par son chemin
  de production**. Choisir un bord ordinaire latéral entre deux véritables
  salles ou couloirs (pas un portail) et poser les deux héros **avant mesure**,
  sur le sol de la même salle et dans l'approche du bord (environ 64–95 px).
  Retourner `{from: int, to: int, direction: float}`, direction strictement
  -1 ou +1. Aucun déplacement de fixture ne doit intervenir après l'envoi de
  la base de mesure. Le script ne prétend pas effectuer tout le trajet
  Retenue → hall sans ce raccourci de mise en place. Pour OFF, on peut
  retourner `{}` (témoin Refuge) ou une preuve de mise en place avec un
  dictionnaire non vide et une salle Organica classique réellement chargée.
- `cb35c_recipe_wire() -> Dictionary` est un getter sans effet de bord, pour les
  deux rôles : `{e: StringName, sv: int, rev: int, ready: bool}`. Sur l'hôte,
  renvoyer **les valeurs annoncées au pair**, pas le titre de la salle locale ;
  sur l'invité, les valeurs du **dernier état réseau accepté**. `rev=-1` hors
  bloc. `ready=true` seulement une fois la géométrie et les colliders existants
  de cette révision effectivement utilisables de chaque côté (pas dès la
  première annonce). Sur OFF sans getter, le test se limite à l'état public
  de l'arène / présence du montage, pas à une inspection de trames.
- `organica_block_mount` doit désigner le vrai montage de chaque rôle. La recette
  appelle ses interfaces existantes `zone_ids()`, `zone_node(id)`,
  `stream.focus()`, `stream.room_at()` directement. Aucun hook ne simule une
  zone prête, n'a le droit de fabriquer son empreinte ou de bouger les héros
  à la place du moteur.

Le test engage ensuite la **marche du joueur hôte**, attend le vrai changement
de focus, puis donne une commande de marche à **l'invité** qui la transmet via
NetSync. Il compare le secteur et la visite réseau stables, la nouvelle
révision, les identités des deux corps conservées sur chaque processus, le
centre, les IDs et les nœuds de zone conservés, ainsi que l'empreinte des
rectangles statiques réellement montés (position mondiale, masque, caractère
traversable) et la convergence des deux positions (≤ 3 px). Pendant la mesure,
aucun héros ne doit se trouver hors des zones montées ; ni split ni miroir.
Avec les hooks absents, le témoin OFF utilise une marche réelle au Refuge qui
doit fonctionner sans montage ni révision de bloc.

**Limites.** Ce n'est pas une validation complète 4c : pas de contrôle du
ressenti/manette ou de performances Web, pas de test vertical multigraine,
d'interruption pendant une préparation, de portail au bouton ou d'allocation
de gains en salle voisine dans cette première recette. Le témoin OFF Refuge ne
compare pas à lui seul deux traversées d'Organica classique.
