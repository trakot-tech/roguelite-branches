# Backlog de Roguelite Branches

Tenu avec l'atelier du studio depuis le 07/12/2026.
Une **épopée** = un grand morceau du jeu. Un **récit** = un morceau livrable en une ou deux sessions, avec des
critères d'acceptation vérifiables. Statuts : à faire · en cours · en revue · fait. Un récit « fait » cite sa preuve.
L'historique d'avant le 07/12 est dans `docs/*_RAPPORT.md` et `docs/JOURNAL_DECISIONS.md`.

## Épopée E-1 : Organica, la région vivante
But : après la Retenue, le joueur explore une région organique qui réagit à ce qu'il détruit.
Source : cahier V4 (Organica) et rapports `docs/ORGANICA_LOT*_RAPPORT.md`. Tout est caché du jeu public.

### H-1 : Hostilité et cœurs (lots 6 et 7)
En tant que joueur, je veux que chaque cœur détruit rende la région plus hostile, pour sentir mes choix peser.
Critères d'acceptation :
- [x] 4 niveaux d'hostilité, un niveau par cœur détruit, Agonie au dernier cœur
- [x] 7 cœurs, chacun avec son pouvoir et sa conséquence durable
Estimation : L · Statut : fait
Preuve : tests `suite_organica_lot6.gd`, `suite_organica_lot7.gd` ; CI verte du 06/12 (9 699 ok). Relecture ChatGPT prévue le 11/12.

### H-2 : Mutations et cadavres (lot 8)
En tant que joueur, je veux que les monstres mutent selon ce qu'ils font, pour que chaque combat évolue.
Critères d'acceptation :
- [x] 3 stades, plafonnés par l'hostilité ; une mutation n'est jamais perdue
- [x] un cadavre ne sert qu'une fois (serviteur ou dévoré)
- [x] sauvegarde relue avec contrôles ; anciennes sauvegardes lisibles
Estimation : M · Statut : fait
Preuve : `suite_organica_lot8.gd` ; CI verte du 07/12 (9 716 ok). Relecture ChatGPT prévue le 11/12.

### H-3 : Les 10 espèces et le peuplement (lot 9)
En tant que joueur, je veux 10 espèces aux contre-jeux différents, pour devoir adapter ma façon de combattre.
Critères d'acceptation :
- [x] chaque espèce a 3 stades distincts, avec une attaque annoncée et un contre-jeu
- [x] chaque espèce compte les actions qui la font muter
- [x] tirage des salles : entrée vide, 2 à 4 monstres, les 10 espèces présentes
- [x] CI verte sur la dernière version (correction de la Gueule murale)
Estimation : L · Statut : fait
Preuve : `suite_organica_lot9.gd` ; run CI 47783549599 vert (9 757 ok, réseau tout passe) ; captures `tests/organica_species_shots.tscn`. Relecture ChatGPT prévue le 11/12.

### H-4 : Les monstres apparaissent dans les salles
En tant que joueur, je veux rencontrer les monstres tirés pour chaque salle, pour vraiment combattre dans Organica.
Critères d'acceptation :
- [x] chaque salle crée ses monstres depuis le registre, au bon stade et à la bonne hostilité (`OrganicaRoomSpawner`)
- [x] un monstre tué reste mort quand on revient dans la salle
- [x] les signaux « acted » des monstres arrivent au registre (`OrganicaBestiary.record`)
- [x] aucune régression des tests existants
Estimation : M · Statut : fait
Preuve : `tests/suite_organica_h4.gd` ; run CI 47795547641 vert (9 774 ok, réseau tout passe). Relecture ChatGPT prévue le 11/12.

### H-9 : Brancher les monstres dans la vraie boucle de jeu
En tant que joueur, je veux que les salles d'Organica soient jouables avec leurs monstres.
Critères d'acceptation :
- [ ] entrer dans une salle d'Organica appelle `OrganicaRoomSpawner.spawn_room`
- [ ] les monstres disparaissent quand on quitte la salle, sans fuite de mémoire
- [ ] la partie à 2 n'est pas cassée (en attendant H-5, l'invité reste dans l'ancienne salle d'attente si besoin)
- [ ] les petits nés en combat (division du rampant, ponte de la Génitrice) comptent dans les monstres de la salle :
      la salle ne se termine pas avant leur mort (relecture du 07/12)
Estimation : L · Statut : à faire · Revue croisée : oui (boucle de jeu, `test_arena.gd`) ; à faire après la relecture ChatGPT du 11/12

### H-5 : Organica à deux joueurs (lot 5)
En tant que joueurs en coop, nous voulons voir les mêmes monstres et les mêmes mutations, pour jouer ensemble.
Critères d'acceptation :
- [ ] l'invité voit les monstres, leur stade et leurs attaques annoncées comme l'hôte
- [ ] une partie à 2 traverse deux salles sans écart, même avec 150 ms et 5 % de pertes
- [x] l'invité sait créer chaque espèce et le cœur, et reçoit le stade (registre réseau `NetSync.ENTITY_REGISTRY`)
Estimation : L · Statut : en cours · Revue croisée : oui (réseau)
Preuve : `_test_network` de `suite_organica_lot9.gd` (CI à venir).

### H-6 : Serviteurs de la Faucheuse dans Organica
En tant que joueur Faucheuse, je veux relever un cadavre de monstre muté, pour retourner la région contre elle-même.
Critères d'acceptation :
- [x] le serviteur garde le stade du monstre (règle déjà écrite au lot 8)
- [x] un cadavre dévoré ne peut plus être relevé, et l'inverse
- [ ] le serviteur montre sa mutation à l'écran (avec les vrais dessins, H-7)
Estimation : M · Statut : en revue · Revue croisée : oui (touche `servant.gd`, utilisé par la Faucheuse dans tout le jeu)
Preuve : test `_test_servants` de `suite_organica_lot9.gd` ; run CI 47795547641 vert.

### H-7 : Vrais dessins des 10 espèces
En tant que joueur, je veux reconnaître chaque espèce et son stade d'un coup d'œil.
Critères d'acceptation :
- [ ] une planche par espèce, 3 stades visibles, palette Organica
- [ ] captures validées par le joueur
Estimation : L · Statut : à faire · Qui : ChatGPT (génération d'images, méthode des PNJ)

### H-8 : Nettoyage signalé par le vérificateur
En tant qu'équipe, nous voulons que le vérificateur ne signale plus d'anciens problèmes, pour voir tout de suite les nouveaux.
Critères d'acceptation :
- [x] anciens rapports Organica (lots 2 à 4) complétés d'une section « Non vérifié »
- [ ] fonctions de plus de 80 lignes découpées quand on y retouche (au fil de l'eau)
Estimation : S · Statut : en cours
Preuve : `verifier.py --tout` ne signale plus aucun rapport sans « Non vérifié ».
