# J7 — Version testable par un humain : rapport

Date : 2026-11-22. Statut : **livré, en attente de validation du joueur**. J8, sprites définitifs et nouvelles régions : non commencés.
Sauvegarde avant J7 : `../roguelite-branches_sauvegarde_avant_J7_2026-11-22/`.

## 1. Livrables

| Livrable | Emplacement |
|---|---|
| Build Windows autonome (sans éditeur, 110 Mo, non signé) | `../roguelite-branches_build_PC/RogueliteBranches.exe` |
| Mode d'emploi | `../roguelite-branches_build_PC/LISEZMOI.txt` |
| Fiche de test humain (15 questions, ~15 min) | `FICHE_TEST.txt` (build) = `docs/FICHE_TEST_HUMAIN.md` |
| Lanceurs | `1 - Jouer (menu)`, `2 - Coop - Heberger`, `3 - Coop - Rejoindre`, `4 - Arene de test (developpeur)` |
| Vidéo de démonstration (3 min 42 s, 960×540, 15 Mo, bots) | `docs/media_j7/demo_j7.mp4` (copie dans le build) |
| Captures | `docs/media_j7/01…06_*.png` |
| Contrat d'intégration des sprites | `docs/CONTRAT_INTEGRATION_SPRITES.md` |

La vidéo montre des **bots**, pas un test humain (accélérée ×1,5 pendant l'expédition).

## 2. Fonctionnalités J7 (selon les arbitrages du joueur)

- **Soins rares** : une source par itinéraire (A : secteur a1, B : secteur b1), donc une seule sur une expédition ; +25 % des PV max, plafonné ; une fois par héros ; maintenir « interagir » 0,5 s ; refusée à PV pleins et sur un héros à terre (ne réanime jamais). Vasque verte marquée « + ». Validateur : chemin sans ronces garanti jusqu'à la source.
- **Trouvailles** : indépendantes des soins. Celui qui ramasse reçoit une offre individuelle (relique ou technique, règles du butin J5-b, choix explicite) ; le lieu est mémorisé comme découverte du monde (conservée même après panne + abandon).
- **Défaite** : conservés = monde, découvertes, déblocages permanents ; perdus = reliques, technique équipée, avantages d'expédition. Bilan explicite « Conservés : … · Perdus : … ». Ni monnaie, ni compensation, ni puissance brute.
- **Entraide des ennemis** (simple, lisible) : tour de rôle (une seule préparation de mêlée par héros, attaque + récupération comprises) ; le lanceur ne tire pas pendant un coup imminent ; garde de 0,35 s contre les menaces empilées ; alerte des voisins (icône bleue) ; un grunt protège un allié affaibli (bouclier, dégâts frontaux ×0,5). Aucun coup inévitable ajouté ; types d'ennemis préservés ; icônes répliquées chez l'invité.
- **Sons provisoires** : 15 sons synthétisés par le jeu (aucun fichier, aucun asset tiers) ; avertissement court qui ne masque pas les télégraphes ; volume + coupure.
- **Les 5 défauts de l'audit** : arènes de test réservées au mode développeur (`--dev`) ; « Nouveau monde » protégé (confirmation, l'ancien monde est archivé, jamais effacé) ; menu principal entièrement utilisable à la manette (y compris rejoindre via la dernière adresse mémorisée) ; invites adaptées clavier/manette ; trouvailles utiles.
- **Écran « À propos de cette démo »** (au premier lancement et depuis le menu) avec les limites ; page **« Comment jouer »** (menu et pause).
- **Options persistantes** (`reglages.cfg`) : volume, couper les sons, plein écran, texte agrandi, aide au démarrage.
- **Adresse de l'hôte** : adresse IPv4 LOCALE affichée, distinguée de l'adresse publique ; « par Internet : non testé », aucune promesse.
- **Pause** : Options, Comment jouer, Menu principal (= abandon avec confirmation en expédition), Quitter ; jamais un abandon en soi.
- **Fin de démo claire** : « FIN DE LA DÉMO — Palier 1 franchi · fin du contenu disponible », sans fausse victoire finale.
- **Journal de session local** (`journal_sessions/`, aucun envoi, aucune adresse IP écrite).

## 3. Tests exécutés (code final)

| Suite | Résultat |
|---|---|
| Hors ligne (`test_runner`, suites J1→J7, dont ~45 vérifications J7 et navigation réelle manette/clavier par `push_input`) | **578 ok / 0 échec** |
| Réseau, 2 instances réelles (`tools/run_net_tests.sh`, 19 scénarios dont J7 et J7 avec latence 100 ms + 2 % de pertes) | **176 ok / 0 échec** |
| Boucle complète (`loop_report` : 2 héros × 2 routes × 2 chefs × solo/coop) | **12/12 cas, 120 vérifications** (2 cas ont demandé une 2e tentative après une défaite légitime du bot) |
| Chefs (`chief_report`) | 0 critère en échec, chiffres inchangés (aucun réglage de dégâts) |
| Conflit / équilibrage | 120 ok / 0 ; équilibrage conforme |
| Import headless | 0 erreur de script |
| **Exe exporté** : hôte + invité (scénario `core`) | 27 ok / 0 |
| **Exe exporté** : hôte + invité (scénario `j7` : soin de l'invité, refus du 2e soin, trouvaille, icônes d'entraide) | 5 ok / 0 |
| **Exe exporté** : lancement fenêtré solo (sauvegarde `monde.sav` écrite, journal créé sans IP) et arène développeur | 0 erreur de script |

Note : lors d'un essai de l'exe lancé avec de **mauvais arguments** (invité dans le mauvais mode), l'hôte s'est terminé par une erreur de segmentation à la fermeture, après expiration du test. Non reproduit avec les bons arguments ; à surveiller.

## 4. Revues spécialisées et corrections

**Gameplay / IA** : empilement grunt + projectile → garde de 0,35 s et lanceur qui attend ; changement de cible en coop pendant une attaque → cible figée ; fenêtre de punition préservée (récupération comptée dans le tour) ; garde placé entre le héros et l'allié faible.

**Architecture** : découverte perdue après panne + abandon → reportée dans le point de reprise ; journal de l'invité vide → journal de secteur côté client ; IP retirée du journal ; B (retour) déclenchait une esquive → commandes réactivées après 0,15 s ; échec d'archivage signalé ; tests qui écrivaient dans les vraies données → dossiers de substitution ; chargement des réglages robuste ; sons chez l'invité.

**UX** : rejoindre à la manette (dernière adresse) ; débordements de texte (retour à la ligne) ; polices ≥ 11 ; défilement dans les menus ; page « Comment jouer » ; pause → menu ; fin de démo claire ; touches X/C/V ; intro marquée vue même si annulée ; chemin du journal affiché ; équilibre sonore ; « + » sur la source ; icônes d'alerte plus épaisses.

Correction d'audit : les raccourcis d'arène étaient déjà bloqués au refuge depuis la stabilisation J6 (l'audit l'affirmait à tort).

## 5. Risques restants et points ouverts

1. **À arbitrer** : volume de butin des trouvailles (offre à chaque expédition) face aux 5 emplacements de reliques [T].
2. **Internet non testé** (seul le réseau local simulé sur une machine a été testé ; aucun test entre deux PC réels).
3. Exécutable **non signé** : avertissement SmartScreen probable (procédure dans le LISEZMOI).
4. Ressenti, difficulté, lisibilité de l'entraide : **non vérifiés par un humain** (bots seulement).
5. Écart Mage/Sabreur ×1,45 contre le chef des Crêtes (inchangé, non retouché sans décision).
6. Unités de faction exclues des tactiques d'entraide (documenté).
7. Journal de l'invité : la source des dégâts est notée « net ».
8. Mode « texte agrandi » : mise en page vérifiée partiellement.
9. Dette technique : `test_arena.gd` très volumineux.
10. Segfault à la fermeture observée une fois avec de mauvais arguments (§3).

## 6. Validation humaine nécessaire

Suivre `FICHE_TEST.txt` : solo avec chaque héros, les deux routes, les deux chefs, coop sur **deux PC du même réseau**, menus à la manette, options, abandon/pause/reprise après fermeture forcée. Les journaux de session (dossier indiqué dans le LISEZMOI) peuvent être joints aux retours.

## 7. Sprites

Conformément à la consigne du joueur, aucun sprite de personnage n'a été généré ni intégré ; formes provisoires conservées. Le contrat `CONTRAT_INTEGRATION_SPRITES.md` fixe dimensions (48×48, pivot aux pieds), animations et timings réels, séparation visuel / hitbox / hurtbox / télégraphes, import Godot et critères de validation.
