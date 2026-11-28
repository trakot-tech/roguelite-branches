# J5-a — Conception des deux chefs de faction (provisoire, à valider en jeu)

Statut : **[P]** (proposition de travail). Noms, silhouettes, éléments exacts : **[O]** (cahier 04 §4).
Formes temporaires, aucune image définitive.

## Règles imposées (rappel)
Deux chefs = deux adversaires **alternatifs** du palier 1 (jamais enchaînés) ; on affronte toujours
le chef du camp **opposé** (actes réels au carrefour) ; même repaire, occupant et détails variables ;
une défaite = **mise hors de combat / retraite**, le chef revient aux expéditions suivantes (aucun
successeur) ; gameplays réellement différents ; attaques lisibles, esquivables, utilisant des
propriétés **génériques** du terrain ; chaque héros peut gagner seul ; la coop ne doit pas être un sac
à PV ; victoire = palier 1 franchi + retour provisoire, **jamais** victoire de run.

## Propriétés génériques ajoutées au monde (pas réservées aux boss)
- **Bloc fragile** (`fragile` dans `SectorDefs`) : bloc plein avec une **résistance** ; tout coup qui
  porte une **force d'impact** ≥ résistance le détruit (`DamageInfo.impact`). Bloque déplacements et
  projectiles tant qu'il tient. Les attaques des héros ont une petite force (onde du Sabreur et
  explosion du Mage : 1) ; les grosses frappes des chefs : 3. Les reliques (J5-b) pourront augmenter
  la force des héros. Remis en état à chaque chargement du secteur.
- **Sol brûlant** : danger de terrain **temporaire** (même système que les ronces, avec une durée et
  un élément « feu ») ; blesse héros et ennemis ; une créature d'affinité « feu » n'y est pas blessée
  (propriété générique `element_immunities`, pas une exception codée pour un boss).

## Repaire (même lieu, 640×360)
Sol, deux plateformes latérales, une plateforme haute centrale (héros perché), **deux piliers
fragiles** (couverture contre les tirs, que les chefs peuvent détruire). Détails selon l'occupant :
teinte, étendard, jarres d'eau décoratives = eau réelle de sa communauté.

## Chef du Puits (camp défenseur) — lourd, terre/eau [P]
Lent, gros PV, punit l'imprudence au sol, se punit lui-même sur les murs.
| Attaque | Télégraphe | Effet | Contre-jeu |
|---|---|---|---|
| Martèlement | 0,8 s, posture levée + zone | Coup devant lui + **onde au sol** (un côté ; les deux en phase 2) | Sauter l'onde ; être sur une plateforme ; frapper dans le dos |
| Jet de pierre | 0,7 s, arc + marque au sol | Pierre en cloche sur la position de la cible (une par héros en coop, phase 2) | Bouger ; se cacher derrière un pilier |
| Charge du bélier | 0,9 s, ligne au sol | Charge jusqu'à un mur/bord ; **force 3** : brise un pilier fragile (puis 0,6 s sonné) ; mur plein → **sonné 1,4 s** | Esquive/saut ; l'attirer vers un mur pour une fenêtre de punition |

## Chef des Crêtes (camp assaillant) — mobile, feu [P]
Rapide, moins de PV, contrôle l'espace par des zones temporaires et atteint les hauteurs par le saut.
| Attaque | Télégraphe | Effet | Contre-jeu |
|---|---|---|---|
| Bond ardent | 0,6 s accroupi + marque à l'atterrissage | Saut jusqu'à la surface sous la cible (plateformes comprises), éclat à l'atterrissage | Quitter la marque ; frapper pendant la réception |
| Traînée de braises | 0,6 s, ligne au sol | Course rasante qui laisse un **sol brûlant** 3,5 s (5 s phase 2) | Sauter/esquiver ; jouer en hauteur le temps que ça s'éteigne |
| Lance de feu | 0,75 s, longue bande | Estoc long horizontal ; **force 3** (brise un pilier) | Sauter au-dessus ; être sur une plateforme ; contourner |

## Coop (deux joueurs)
PV ×1,4 seulement ; attention partagée (cible la moins visée, rotation) ; cadence ×0,85 ; attaques qui
couvrent deux cibles (une pierre par héros, bonds successifs). Pas de PV ×2.

## Défaite non canonique
À 0 PV : le chef met un genou à terre puis **se retire** (« … bat en retraite »). Le monde enregistre
la victoire de palier, le nombre de défaites de ce chef, et sa communauté perd un peu de force [P].
Il est de nouveau présent à une expédition suivante si son camp redevient l'adversaire.

## Décisions ouvertes signalées
- Éléments exacts (terre/eau, feu) et table de réactions : [O] — étiquettes provisoires.
- Repaire chargé sans conflit (outil/test) : chef du Puits par défaut (documenté).
