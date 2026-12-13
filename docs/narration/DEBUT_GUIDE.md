# Début guidé — première partie (présentation → Refuge → 1re route)

Statut : **[D] délégué** (Lead Narration, 30/11/2026), d'après la demande [V] du joueur du 30/11
(« un début assez guidé »). Conception seulement : rien n'est implémenté.
PNJ et univers : `PNJ.md`, `BIBLE.md`.

## 1. Principes

1. **Le guidage porte sur les commandes, le Refuge et la lecture du monde** (deux départs, soin,
   combat, télégraphes). **Jamais sur l'itinéraire du chef** : pas de flèche, pas de repère de
   quête, aucun PNJ ne dit où est le repaire (cahier 01 §6 [V]).
2. **Rien ne bloque.** Les deux sorties du Refuge sont ouvertes dès la première seconde. Aucune
   étape n'exige d'en finir une autre. Le jeu n'est jamais mis en pause par le guide.
3. **On valide par l'action réelle.** Chaque étape est cochée dès que le joueur a fait le geste,
   **dans n'importe quel ordre**, même avant que l'invite apparaisse. L'invite affichée est toujours
   celle de la première étape non faite.
4. **Joueur expérimenté < 1 minute** : bouger, sauter sur une planche, descendre, trois coups et
   une zone sur le pantin, une esquive sous le sac, sortir : 20 à 30 s. Parler à Vernelle est
   facultatif.
5. **Première expédition sans surnaturel** : le sac lesté est un objet mécanique (corde, poulie),
   son télégraphe est le télégraphe de danger standard du jeu.
6. **Deux formes de texte** :
   - **Bulle** : 1–2 lignes au-dessus de Vernelle, sans pause ni bouton, disparaît après ~3 s
     ou au passage à l'étape suivante ;
   - **Invite** : courte consigne avec la touche, au-dessus du héros concerné (police ≥ 12 px,
     règle du projet), affichée jusqu'à ce que l'étape soit faite.

## 2. Affichage clavier / manette

Les touches sont écrites sous forme de jetons remplacés à l'affichage, d'après le **dernier appareil
utilisé** et les commandes remappées (déjà géré par `InputHints.key(action)`).

| Jeton | Clavier (défaut) | Manette Xbox | Manette PlayStation |
|---|---|---|---|
| `{move}` | Flèches/ZQSD | Stick/croix | Stick/croix |
| `{down}` | Bas | Bas | Bas |
| `{jump}` | Espace | A | Croix |
| `{attack}` | J | X | Carré |
| `{zone}` | K | Y | Triangle |
| `{dodge}` | L | B | Rond |
| `{interact}` | E | LB | L1 |
| `{pause}` | Échap | Start | Options |

`{move}` et `{down}` n'existent pas encore dans `InputHints` (tables `KEY_NAMES` / `PAD_NAMES`) :
à ajouter par l'intégration (en clavier remappé, réutiliser la logique de `Hud.help_text()`).
Si le joueur change d'appareil en cours d'étape, l'invite se met à jour à la volée.

## 3. Disposition proposée du Refuge (géométrie existante inchangée)

Refuge : 960 × 360, sol y = 320, apparition x = 480. Planches P1 (300–400, y 264), P2 (180–280,
y 208), P3 (20–170, y 152). Sortie A en haut à gauche (x 30, y 92), sortie B au sol à droite (x 905).

| Élément | Position (pieds) | Rôle |
|---|---|---|
| Vernelle | x ≈ 560, sol | Guide, bulles, dialogue |
| Pantin d'entraînement | x ≈ 680, sol | Cible des coups (réutiliser le mannequin existant) |
| Sac lesté sur potence | x ≈ 760, sol | Télégraphe à esquiver (nouvel accessoire) |
| Cabre et sa luge | x ≈ 840, sol | PNJ facultatif (dangers des routes) |
| Tracelin | P2, x ≈ 230 | PNJ facultatif (rumeur des pâleurs) |

Les sorties restent lisibles par leurs libellés existants (« A ↑ Escarpement », « B → Basses
terres ») ; aucune ne reçoit de mise en avant de la part du guide.

## 4. Étapes

Le guide ne s'active qu'à la **première expédition d'un appareil** qui ne l'a jamais terminé
(voir §6). Identifiants = clés de traduction.

### E0 — Présentation (3 cartons)
- **Où** : entre « Jouer » et l'arrivée au Refuge, sur le lointain du Refuge (`refuge/far.png`).
- **Qui** : narration neutre (pas de voix).
- **Textes** :
  - `guide.carton.1` : « Le Hautcreux. Une montagne creusée par l'eau,\npuis par ceux qui avaient soif. »
  - `guide.carton.2` : « En haut, les Crêtes n'ont plus rien à boire.\nEn bas, le Puits garde ses cuves. »
  - `guide.carton.3` : « Entre les deux, un refuge où l'on ne se bat pas.\nC'est là que vous arrivez. »
- **Passage** : chaque carton attend un nouvel appui sur `ui_accept` / `jump` / `attack`. La commande de suite est affichée au clavier ou à la manette.
  `{pause}` (ou `ui_cancel`) passe les trois d'un coup. Petite mention « {pause} : passer » en bas.
- **Sans délai automatique** : une touche maintenue ou répétée n’avance pas de carton supplémentaire. Le joueur peut toujours tout passer via la commande de pause indiquée.

### E1 — Bouger
- **Invite** : `guide.invite.bouger` « {move} : se déplacer »
- **Bulle Vernelle** : `guide.bulle.bouger` « Doucement. Tu tiens debout ?\nViens par ici. »
- **Fait quand** : ≥ 48 px de déplacement horizontal cumulé.

### E2 — Sauter
- **Invite** : `guide.invite.sauter` « {jump} : sauter »
- **Bulle** : `guide.bulle.sauter` « Les planches, là. Monte voir. »
- **Fait quand** : le héros se pose sur une planche (P1, P2 ou P3).

### E3 — Descendre d'une planche
- **Invite** : `guide.invite.descendre` « {down} + {jump} : descendre »
- **Bulle** : `guide.bulle.descendre` « Pour redescendre sans te rompre le cou :\nbas et saut. »
- **Fait quand** : le héros traverse une planche vers le bas par la commande de descente.

### E4 — Parler à Vernelle (facultatif, jamais exigé)
- **Invite** (au-dessus de Vernelle, quand le héros est à < 24 px) : `guide.invite.parler`
  « {interact} : parler »
- **Dialogue** (boîtes, avance avec `attack`/`jump`/`interact`) `guide.vernelle.parler` :
  - « Ici, c'est le Refuge. On ne s'y bat pas.\nSauf contre lui : le pantin. Il ne rend pas les coups. »
  - « Après, le sac. Quand ça s'annonce, tu ne restes pas dessous.\nLà-haut, tout ce qui frappe s'annonce. Presque tout. »
- **Fait quand** : la première boîte est affichée. Ne bloque aucune autre étape.

### E5 — Attaquer
- **Invite** (dès que le héros est à < 120 px du pantin) : `guide.invite.attaquer`
  « {attack} : attaquer » ; Mage : « {attack} : attaquer (maintenir : tir continu) »
- **Bulle** : `guide.bulle.attaquer` « Frappe le pantin. Il a l'habitude. »
- **Fait quand** : 3 coups (mêlée ou projectile) ont touché le pantin.

### E6 — Attaque de zone
- **Invite** : `guide.invite.zone` « {zone} : attaque de zone (se recharge) »
- **Bulle** : `guide.bulle.zone` « La grosse frappe, maintenant.\nElle met du temps à revenir. Choisis ton moment. »
- **Fait quand** : une attaque de zone touche le pantin (ou est simplement lancée à < 120 px de lui).

### E7 — Esquiver un télégraphe
- **Mécanique** : quand un héros entre à < 48 px du sac, Vernelle tire la corde (bulle) ; le sac
  **annonce** son balancement avec le télégraphe de danger standard (zone au sol qui se remplit et
  « ! », au moins 0,6 s, comme un chef), puis balaie la zone. Le sac est en toile : **aucun dégât**,
  une petite poussée seulement. Il se réarme après 2 s.
- **Invite** : `guide.invite.esquiver` « {dodge} : esquiver — ou sortez de la zone »
- **Bulle** (au déclenchement) : `guide.bulle.esquiver` « Attention, ça part ! »
- **Bulle** (touché) : `guide.bulle.esquiver.rate` « Encore. Regarde le sol, pas le sac. »
- **Fait quand** : le héros était dans la zone au début du télégraphe et n'est pas touché
  (esquive à travers ou sortie de zone). **Après 3 essais ratés, l'étape est cochée quand même**
  avec la bulle `guide.bulle.esquiver.assez` « Bon. Tu comprendras là-haut. Ça rentre vite. »

### E8 — Prendre et boire (contextuel, sur la 1re route)
Le Refuge n'a ni trouvaille ni vasque ; le soin plein au départ rendrait l'essai vide de sens.
L'apprentissage se fait donc **sur place**, avec les invites existantes du HUD, renforcées la
première fois :
- **Mention au Refuge** (fin du dialogue de Vernelle, ou bulle à l'approche d'une sortie, une seule
  fois) : `guide.bulle.vasque` « Sur la route : une vasque verte, une gorgée chacun.\nEt ce qui
  brille, ramasse-le. »
- **E8a Prendre** : à la première trouvaille ou au premier piédestal, l'invite existante
  (« Maintenir {interact} : prendre ») s'affiche en plus grand jusqu'à la première prise.
- **E8b Boire** : à la première vasque, même renfort (« Maintenir {interact} : boire »).
  Si le héros a tous ses PV, ajouter `guide.invite.vasque.plein` « Une seule gorgée par route :
  garde-la pour plus tard. »
- **Fait quand** : première prise / première gorgée (ou fin de la 1re expédition).

### E9 — Choisir un départ
- **Bulle** (quand E1–E7 sont faites, ou à l'approche d'une sortie, une seule fois) :
  `guide.bulle.depart` « À gauche, ça grimpe. À droite, ça pique.\nLes deux mènent au Carrefour.
  Après, c'est ton affaire. »
- **Fait quand** : le héros franchit l'une des deux sorties. **Le guide du Refuge se termine alors**,
  quelles que soient les étapes restantes (elles ne reviennent pas ; E8 reste contextuelle).

### Après le Refuge
- **Route** : aucune invite nouvelle, hors E8. Les PNJ de route (Nève sur A, Lisandre sur B) sont
  facultatifs ; ils donnent leur version du conflit, jamais de consigne.
- **Carrefour** : **aucun texte de guide.** Le conflit se lit par l'action (déjà en jeu) ; la page
  « Comment jouer » reste la seule explication écrite de la règle du camp.
- **Repaire, retour** : rien.

## 5. Sauter le guide

- **Automatique** : un joueur qui fait les gestes coche les étapes sans lire ; un joueur qui
  sort tout de suite termine le guide en sortant.
- **Volontaire** : entrée « Passer le guide » dans le menu de pause (pendant la 1re expédition
  seulement), et option « Début guidé : activé / désactivé » dans Options (réactivable pour un
  nouveau joueur sur le même appareil).
- **Nouveau monde** : ne relance pas le guide si l'appareil l'a déjà terminé (le réactiver dans
  Options si besoin).

## 6. Coop (deux joueurs en ligne)

- **Écrans séparés** (coop en ligne seulement) : chaque joueur voit **ses** invites, calculées sur
  **son** héros. Le guide est mémorisé **par appareil** (`reglages.cfg`, section `[jeu]`, clé
  proposée `guide_termine`, à côté de `presentation_vue`) : un invité débutant est guidé même si
  l'hôte ne l'est pas, sans toucher au monde ni au profil (l'invité n'en a pas en V1).
- **Événements** : le pantin, le sac et la descente de planche doivent pouvoir être reconnus pour
  chaque héros (l'hôte arbitre les coups ; l'invité reçoit un petit événement « étape faite » pour
  son emplacement, ou le détecte d'après son héros prédit — choix technique laissé à l'intégration).
- **Bulles de Vernelle** : visibles des deux joueurs ; en coop, variante au pluriel quand elle
  existe (`guide.bulle.bouger.coop` « Doucement. Vous tenez debout ?\nVenez par ici. »,
  `guide.bulle.depart.coop` « À gauche, ça grimpe. À droite, ça pique.\nLes deux mènent au
  Carrefour. Le reste vous regarde. »). Les autres bulles restent valables telles quelles.
- **Sac lesté** : vise le héros le plus proche ; un seul balancement à la fois ; l'autre héros
  attend 2 s.
- **Départ** : la règle existante d'itinéraire commun s'applique. Quand l'équipe franchit une sortie,
  le guide du Refuge se termine pour les deux, sans attente supplémentaire.
- **Relever** : pas d'étape dédiée (pas de héros à terre au Refuge) ; l'invite existante
  « Maintenir {interact} : relever » suffit le moment venu, renforcée la première fois comme E8.

## 7. Expéditions suivantes

**Rien n'est guidé**, sauf :
- les invites contextuelles existantes du HUD (prendre, boire, relever, détruire une relique) ;
- les répliques des PNJ, qui changent selon la mémoire du monde (`PNJ.md`) ;
- E8 si elle n'a jamais été faite (première trouvaille / première vasque rencontrée).
Le premier affleurement (expédition suivant la 1re victoire de palier) n'a **aucune** invite :
il se découvre (cahier 04 §6). Tracelin peut en parler **après coup** au Refuge.

## 8. Critères d'acceptation proposés (pour l'équipe d'intégration)

1. Un joueur qui sort du Refuge dans les 5 premières secondes n'est jamais retenu ni rappelé.
2. Un joueur expérimenté termine E1–E7 et sort en moins de 60 s (mesure par script : suite
   d'actions simulées).
3. Aucune étape n'empêche une autre ; aucune pause du jeu ; aucun texte ne pointe vers le repaire.
4. Les invites affichent les bonnes touches au clavier, en Xbox, en PlayStation, et après remappage.
5. En coop, l'invité débutant voit ses invites et l'hôte expérimenté n'en voit aucune.
6. Aucun phénomène surnaturel actif pendant tout le guide et toute la 1re expédition (inchangé).
7. Toutes les boîtes respectent 3 lignes × 60 caractères.
