# Organica, lots 8 et 9 : mutations, espèces, peuplement

Écrit par Claude seul, le 07/12. ChatGPT doit tout relire le 11/12 (décision du joueur du 06/12).
Rien de tout cela n'est visible dans le jeu public : Organica s'arrête encore sur sa salle d'attente.

## Lot 8 : mutations et cadavres (`scripts/run/organica_bestiary.gd`)
- Chaque monstre a 3 stades : Originel, Muté (3 actions de son déclencheur), Abomination (6 actions).
- L'hostilité limite le stade : Dormance → Originel ; Irritation → Muté ; Agression et Agonie → Abomination.
  Quand l'hostilité monte, chaque monstre vivant atteint le stade qu'il a déjà mérité.
- Une mutation n'est jamais perdue. Un cadavre sert une seule fois : relevé par la Faucheuse
  (le serviteur garde le stade) ou dévoré.
- La liste des monstres est sauvegardée avec l'expédition. Une sauvegarde truquée est refusée
  (stade trop haut, salle inconnue, identifiant déjà pris). Les anciennes sauvegardes restent lisibles.
- Tests : `tests/suite_organica_lot8.gd`.

## Lot 9 : les 10 espèces (`scripts/enemies/organica/`)
Base commune `OrganicaBeast` : PV +25 % par stade, puis multiplicateurs d'hostilité ; signe du stade dessiné
(pics d'os, contour violet) ; cadavre laissé 8 s à la mort (`OrganicaCorpse`).

| Espèce | Originel | Muté | Abomination |
|---|---|---|---|
| Parasite rampant | morsure | + bond annoncé | se divise en 2 petits à sa mort (une fois) |
| Œil sentinelle | fixe, alerte à 200 px | rayon annoncé de 200 px | rayon de 300 px |
| Gardien de chair | coup lourd | armure : moitié des dégâts, sauf après son coup | frappe aussi derrière lui |
| Sangsue abyssale | morsure, se soigne de la moitié des dégâts | drain à distance | drain tout autour |
| Anticorps | rapide, frappe | bouclier qui bloque un coup, revient en 4 s | 2 frappes de suite, chacune annoncée |
| Gueule murale | fixe, morsure | langue de 90 px qui tire le héros | les Gueules à moins de 240 px mordent ensemble |
| Assimilé | griffe | la dernière technique qui l'a touché lui fait moitié moins | retient 2 techniques |
| Génitrice | pond 1 rampant toutes les 5 s (1 vivant au plus) | 2 vivants au plus | 3, nés Mutés |
| Tisseur nerveux | relie 1 monstre (+20 % de dégâts) | 2 monstres | 3 monstres ; liens coupés à sa mort |
| Dévoreur | mange un cadavre proche : +25 % de PV | + 10 % de dégâts par repas (3 au plus) | +40 % de PV |

## Peuplement (`scripts/run/organica_population.gd`)
- Tirage une fois par expédition, avec la graine, sans changer le plan des salles.
- Salle d'entrée vide ; salle à cœur : 2 monstres ; autres : 2 à 4.
- Au plus une Génitrice, un Tisseur et un Dévoreur par salle. Les 10 espèces apparaissent toutes.
- Tests : `tests/suite_organica_lot9.gd` (80 graines vérifiées, chaque espèce et chaque stade).

## Pas encore fait
- Faire apparaître ces monstres dans les vraies salles : touche la boucle de jeu (`test_arena.gd`),
  donc relecture ChatGPT d'abord (règle du projet).
- Déclencheurs de mutation branchés sur le combat réel (aujourd'hui : règles et compteurs prêts).
- Synchronisation réseau des espèces (lot 5, partie à 2).
- Vrais dessins (aujourd'hui : formes simples). Captures : `tests/organica_species_shots.tscn`.

## Points à relire en priorité le 11/12
1. `OrganicaWeaver` : bonus multiplié puis divisé sur `damage_mult` (risque d'arrondi ou de lien oublié).
2. `OrganicaCrawler.split` et `OrganicaBrooder.lay_egg` : pas de chaîne sans fin (petits sans division, limite de petits).
3. `OrganicaBestiary.from_dict` : contrôles des sauvegardes.
4. Équilibrage : tous les chiffres ci-dessus sont des propositions [D], pas encore essayées en jeu.
