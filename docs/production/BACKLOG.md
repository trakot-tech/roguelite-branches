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
- [x] entrer dans une salle d'Organica appelle `OrganicaRoomSpawner.spawn_room`
- [x] les monstres disparaissent quand on quitte la salle, et ils sont libérés de la mémoire (run 48134836277)
- [x] la partie à 2 n'est pas cassée : l'essai ne marche qu'en solo (en attendant H-5, l'invité reste dans l'ancienne salle d'attente si besoin)
- [ ] les petits nés en combat (division du rampant, ponte de la Génitrice) comptent dans les monstres de la salle :
      la salle ne se termine pas avant leur mort (relecture du 07/12)
Estimation : L · Statut : en cours (étapes 1 à 5 faites, derrière l'interrupteur `organica_rooms`, coupé par défaut) · Revue croisée : oui (boucle de jeu, `test_arena.gd`) ; à faire après la relecture ChatGPT du 11/12
Plan (08/12, après lecture de `test_arena.gd`) :
1. En passant la sortie vers Organica (solo seulement), créer l'expédition (`OrganicaState.begin`, graine tirée du monde) et la garder avec la partie.
2. Remplacer la salle d'attente par la salle d'entrée d'Organica (`OrganicaState.room_definition`) : même format que les salles des biomes, donc chargeable par `_load_sector`.
3. Les portes d'une salle mènent aux salles reliées (`chart()` / liens du plan) ; chaque passage enregistre la position sûre.
4. À l'entrée d'une salle : `OrganicaRoomSpawner.spawn_room` (avec le répit de 1 s). À la sortie : les monstres sont retirés, leurs blessures sont gardées (BUG-07).
5. Sauvegarde et reprise : `OrganicaState.save` avec la partie ; une reprise remet le joueur dans sa dernière salle sûre.
6. À deux : l'invité garde la salle d'attente jusqu'à H-5 (aucun changement réseau dans cette étape).
Preuves attendues : un robot solo entre dans Organica, traverse 3 salles peuplées, en revient, sauvegarde et reprend ; toutes les parties à 2 simulées passent toujours.
Durée estimée : 6 à 10 h de travail, en 3 envois testés séparément (étapes 1-2, puis 3-4, puis 5-6).
Écart au plan [D] : une reprise repart de la salle d'attente, pas de la dernière salle sûre (voir journal du 08/12).
Preuves 08/12 (`tests/suite_organica_h9.gd`) :
- run 48103359666 : 9 886 ok, réseau tout passe. Porte vers Organica, salle d'entrée, salle peuplée (2 monstres avec répit), le mort reste mort.
- run 48111509378 : 9 890 ok, réseau tout passe. Blessures gardées (35 PV au retour, attendu 35).
- run 48120116910 : 9 892 ok, réseau tout passe. Sauvegarde dans Organica, reprise à la salle d'attente avec la même vie et l'expédition gardée.
- run 48127373156 : 9 893 ok, réseau tout passe. Un robot solo traverse 3 salles peuplées, tous les monstres à leur place.
- run 48134836277 : 9 894 ok, réseau tout passe. En quittant une salle, ses monstres sont libérés de la mémoire.
Reste : les petits nés en combat (aujourd'hui ils disparaissent si on quitte la salle ; à trancher quand une salle d'Organica pourra se terminer), relecture ChatGPT.

### H-18 : Les cœurs d'Organica dans le vrai jeu
En tant que joueur, je veux trouver et détruire les cœurs dans leurs salles, pour qu'Organica se transforme et devienne plus hostile.
Critères d'acceptation :
- [x] un cœur encore debout apparaît dans sa salle (même type, force selon l'hostilité)
- [x] sa chute annonce la contraction (bandeau) ; l'hostilité monte
- [x] la contraction se fait au passage de la porte suivante : la salle du cœur change, une valve s'inverse
- [x] un cœur détruit ne revient jamais ; la reprise garde le cœur détruit et la nouvelle forme de la salle (run 48185441752)
Estimation : M · Statut : en cours · Revue croisée : oui (boucle de jeu, sauvegardes)
Décision [D] : un cœur quitté sans être détruit revient à pleine vie (comme un boss qu'on fuit). Question posée à l'utilisateur le 08/12.
Preuve : `_hearts` de `tests/suite_organica_h9.gd` ; runs 48171116340 et 48178341588 (9 898 ok).

### H-5 : Organica à deux joueurs (lot 5)
En tant que joueurs en coop, nous voulons voir les mêmes monstres et les mêmes mutations, pour jouer ensemble.
Critères d'acceptation :
- [ ] l'invité voit les monstres, leur stade et leurs attaques annoncées comme l'hôte
- [ ] une partie à 2 traverse deux salles sans écart, même avec 150 ms et 5 % de pertes
- [x] l'invité sait créer chaque espèce et le cœur, et reçoit le stade (registre réseau `NetSync.ENTITY_REGISTRY`)
Estimation : L · Statut : en cours · Revue croisée : oui (réseau)
Preuve : `_test_network` de `suite_organica_lot9.gd` ; run CI 47803356951 vert (9 775 ok, réseau tout passe).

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

## Épopée E-2 : Organica, les boss et la fin
But : finir Organica par un vrai combat final et des sorties, comme prévu dans `docs/v4/ORGANICA_PLAN.md` (lots 10 à 13).

### H-10 : Cœur primordial, combat de base (lot 10, 1re tranche)
En tant que joueur, je veux que le dernier cœur se réveille en Cœur primordial, pour que tous mes choix pèsent dans le combat final.
Critères d'acceptation :
- [x] il hérite des pouvoirs de tous les cœurs détruits ; le dernier cœur domine (son pouvoir est plus fort)
- [x] 3 phases, chacune annoncée ; chaque phase ajoute des pouvoirs hérités, jamais tous d'un coup
- [x] chaque attaque reste annoncée et évitable (reprend les attaques et le contrôle de refuge des cœurs)
- [x] PV et dégâts dans les bornes d'équilibrage (1 260 PV en Agonie)
- [x] la phase (1/3, 2/3, 3/3) s'affiche à côté du nom du boss, avec ses seuils sur la barre de vie
- [ ] la phrase de chaque phase s'affiche en bandeau (avec le branchement, H-11)
Estimation : L · Statut : en revue
Preuve : `tests/suite_organica_lot10.gd` ; run CI 47809865478 vert (9 782 ok, réseau tout passe). Relecture ChatGPT prévue le 11/12.

### H-11 : Cœur primordial, arène et fin A (lot 10, tranches suivantes)
Critères d'acceptation :
- [x] les pouvoirs du Cœur primordial viennent des cœurs détruits pendant la partie (`OrganicaState.primordial_powers`)
- [ ] la salle du dernier cœur se transforme en arène, sans coincer un héros
- [ ] la chute du Cœur ouvre la sortie A, une seule fois
Estimation : L · Statut : à faire · Revue croisée : oui (boucle de jeu, sauvegardes)

### H-12 : Ver secret, traque et combats (lots 11 et 12)
Critères d'acceptation :
- [x] règles : présent une fois sur deux, réveillé seulement par un coup volontaire (`OrganicaWorm`)
- [x] règles : 2, 3 ou 4 combats selon le nombre de cœurs ; PV, blessures et matériaux gardés entre les combats
- [x] règles : vaincu avant le Cœur primordial, il fuit et ouvre la brèche B, sans retour
- [x] le Ver en combat : morsure, balayage et éruption annoncés ; partie touchée selon la position du coup ; parties détruites qui affaiblissent ses attaques ; retraite au seuil (`OrganicaWormBoss`)
- [ ] sa traque entre les salles, sa cachette, son réveil par un vrai coup dans le jeu
- [ ] aucun signe de sa présence tant qu'il dort (ni son, ni image, ni effet sur les monstres)
Estimation : L (plusieurs tranches) · Statut : en cours
Preuve : `tests/suite_organica_lot11.gd` ; run CI 47854936960 vert (9 802 ok, réseau tout passe). Combat : `tests/suite_organica_worm_boss.gd` ; run CI 47870427845 vert (9 812 ok, réseau tout passe).

### H-13 : Triangulaire et sorties B et C (lot 13)
Critères d'acceptation :
- [x] règles : combat à trois avec absorption interruptible (fenêtre proposée : 3 s) (`OrganicaShowdown`)
- [x] règles : chaque ordre de chute mène à la bonne sortie, jamais deux fins
- [x] formes absorbées : Cœur parasitaire et Ver primordial (+35 % de PV max sans soin complet, +20 % de dégâts, une seule fois)
- [ ] le combat à trois dans le jeu (les deux boss se ciblent aussi), et les vraies sorties A, B et C
Estimation : L · Statut : en cours · Revue croisée : oui
Preuve : `tests/suite_organica_lot13.gd` ; run CI 47883108855 vert (9 826 ok, réseau tout passe).

## Épopée E-3 : Organica, finition et coop de bout en bout
But : lots 14 à 18 du plan : reliques, coop complète, Chambre des Jumeaux, visuels et sons, recette finale.

### H-14 : Reliques d'Organica et journal (lot 14)
Critères d'acceptation :
- [x] règles : 15 reliques, dont 6 vivantes à 3 stades ; plafonds ; évolution limitée par rencontre (`OrganicaRelics`)
- [x] règles : parasitaires acceptées par le joueur ; trophées donnés par une issue de boss ; journal permanent
- [ ] les reliques dans le jeu : butin, effets réels sur les héros, affichage au Refuge
Estimation : L · Statut : en cours
Preuve : `tests/suite_organica_lot14.gd` ; run CI 47894413499 vert (9 840 ok, réseau tout passe).

### H-15 : Coop de bout en bout et Chambre des Jumeaux (lots 15 et 16)
Critères d'acceptation :
- [ ] une partie à 2 va du seuil d'Organica à une sortie, même avec une coupure
- [x] règles de la Chambre des Jumeaux : 30 % des parties à 2, jamais en solo, 3 à 5 salles, épreuves distinctes, Frères à battre dans les 5 s, sortie de secours si un joueur part (`OrganicaTwins`)
- [ ] la Chambre des Jumeaux dans le jeu : n'exige jamais une classe précise et ne bloque jamais un joueur seul
Estimation : L · Statut : en cours · Revue croisée : oui (réseau)
Preuve : `tests/suite_organica_lot16.gd` ; run CI 47909184204 vert après relance (9 846 ok, réseau tout passe).

### H-16 : Recette finale et ouverture au public (lots 17 et 18)
Critères d'acceptation :
- [ ] robots Linux et Web sur les sorties A, B et C ; temps, mémoire et images par seconde mesurés
- [ ] accord du joueur avant d'ouvrir Organica au public
Estimation : L · Statut : à faire

## Hors épopée
### H-17 : test réseau instable « porte ouverte puits_soins » (deux Faucheuses)
Le scénario échoue de temps en temps (« premier invité coupé avant confirmation », graine 12345), sans lien avec Organica :
vu le 07/12 aux runs 47776407393 et 47818064955, puis passé à la relance.
Critères d'acceptation :
- [ ] cause trouvée et corrigée, ou attente bornée et documentée
  Piste du 07/12 : l'hôte attend 5 s que la porte du marchand s'ouvre après les deux combats, et elle reste fermée.
  La porte s'ouvre quand la salle est vidée : un ennemi est peut-être encore compté.
  Le test écrit maintenant l'état de la salle (ligne « NET diag porte ») au prochain échec.
  08/12 : deux autres échecs passés à la relance (run 48086792570) : « Réanimation : J2 relève J1 » et
  « Anti-abus : 6 demandes de changement ». Cause probable : attentes fixes à l'horloge réelle alors que le jeu
  prend du retard sur une machine chargée. Corrigé : attente bornée jusqu'à l'événement (jusqu'à 2 à 3 s de plus).
  1er passage vert après correction : run 48145718837.
  08/12, cause trouvée (run 48171116340, « NET diag porte » : rencontre=puits_autel) : le test plaçait le fantassin
  à côté de la porte de l'autel du Cachot ; en le frappant, les deux joueurs restaient dans cette porte et partaient
  dans la salle de l'autel. Corrigé dans le test (fantassin 40 px plus à l'ouest). Le jeu n'est pas en cause.
  1er passage vert après correction : run 48178341588.
  Nouveau test instable vu le 09/12 (run 48185441752) : « PNJ (J8) : l'hôte reçoit le drapeau de conversation… » (sans lien avec Organica, à étudier).
  Autre test instable, même famille : « Latence : prediction quasi exacte » (vu le 07/12 aux runs 47776407393 et 47909184204 ; 25 corrections, écart max 15,6 px).
- [ ] 10 passages de suite sans échec
Estimation : M · Statut : à faire · Revue croisée : oui (réseau)

### Relecture ChatGPT du 08/12 (statique, paquet relecture_organica.zip)
- [x] Corrigés, avec tests : BUG-01, 02, 03, 04, 05, 06, 08, 09, 10, 11, 12, 13 (monstres), 14, 15, 16.
- [x] BUG-07 (les blessures des monstres sont oubliées quand on recharge la salle) : corrigé le 08/12 avec H-9 (run 48111509378).
- [x] CDC-04, 05, 06 (choisis par l'utilisateur le 08/12) : yeux du Ver, attaques prises par les boss hybrides, 3 phases du Cœur primordial. Ils restent à brancher dans le vrai combat (H-11, H-13).
- [ ] CDC-01, 02, 03, 07 : pas retenus pour l'instant.
- [x] 2e message (résumé) : morts simultanées des deux boss (même sortie dans les deux ordres), Essence sur les effets oui/non, plafonds qui n'effacent plus une contrepartie, places sur 20 expéditions.
- [ ] Résistance cumulée des Abominations : à mesurer en jeu une fois les salles branchées (H-9). Pas de défaut prouvé aujourd'hui.
- H-4, H-12 et H-14 restent « en cours » : pas encore branchés dans le vrai jeu.
- Preuve 08/12 : run 48034163229 (f3c4b27), 9 878 tests hors ligne OK + réseau OK : relecture ChatGPT, places des monstres (20 expéditions), choix 4, 5 et 6.
- Mesure 08/12 (run 48042799360) : sur 258 salles peuplées (20 expéditions), 156 ont un monstre à moins de 96 px d'une entrée. Il est à 48 px ou plus dans 153 de ces salles, à moins de 48 px dans 3. À traiter avec H-9 : un court répit à l'entrée (monstres inactifs environ 1 s), à valider en jeu.
- Preuve 08/12 : run 48078125103 (répit d'entrée), 9 879 tests hors ligne OK + réseau OK.
