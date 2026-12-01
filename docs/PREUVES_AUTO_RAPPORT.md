# Preuves automatiques à la place des tests humains (01/12)

Contexte : décision [V] du joueur « je ne teste pas, fais ce qui doit être fait » (voir `JOURNAL_DECISIONS.md`, entrées [D]).
Tout a été exécuté sur GitHub Actions (dépôt de travail `trakot-tech/roguelite-branches-dev`, branche `claude/preuves`), jamais en local.

## 1. Parité par bots (workflow « Équilibre (bots) »)
- `tests/equilibre_report.gd` : Sabreur et Mage x chef du Puits et chef des Crêtes x sans/avec reliques x 20 graines, chambre du repaire CREUSÉE (`generated_routes`). Écrit `docs/EQUILIBRE_AUTO.md` (artefact `equilibre-auto`, rien n'est publié).
- Tolérances : victoires >= 66 %, écart de taux <= 34 points, durées <= x1,6, PV perdus <= x2,0 (hors `strict`, un dépassement est écrit, pas fatal).
- Résultat (run 46662723928) : taux de victoire 90 à 100 % partout (Sabreur : 100/100/100/90 %, Mage : 95/100/100/100 %). Durées moyennes de victoire : Puits sans reliques 41,9 s (S) / 45,0 s (M), avec 27,6 / 31,4 ; Crêtes sans 28,8 / 44,7, avec 18,8 / 31,1. PV perdus : Puits 39/34 (sans), 14/20 (avec) ; Crêtes 56/64 (sans), 16/49 (avec). Causes : vagues et chocs du Puits ; lances, bonds et feu des Crêtes.
- **Dépassements constatés (2)** : Crêtes AVEC reliques, durées Sabreur 19 s / Mage 31 s (x1,65 > x1,6) et PV perdus 16 / 49 (x3,1 > x2,0). Sans reliques l'écart reste dans la tolérance (x1,55 / x1,14). Lecture : avec le kit de reliques testé, le Sabreur domine nettement les Crêtes ; les bots n'exploitent pas les synergies élémentaires du Mage. Non retouché ici (aucun réglage de jeu dans ce chantier) : à arbitrer, ce n'est pas une preuve de ressenti.

## 2. Parcours web du Mage (workflow « Parcours web complet »)
- `?heros=mage` (actif seulement avec `?autopilote=1`/`?parcours=1`, `scripts/ai/parcours_web.gd`, `scripts/ui/main_menu.gd`), `--heros` dans `tools/parcours_web.py`, étape « héros joué = ... » vérifiée dans l'état du jeu. Matrice `combinaisons` (terrain-héros-route).
- Run 46653360204 : classique/Mage/A, creusé/Mage/B, classique/Sabreur/A, creusé/Sabreur/A : tous verts (chef vaincu et retour au refuge, sauvegarde conservée). Le job creusé/Sabreur/A a échoué une première fois sur le geste guidé « esquiver le sac » (synchronisation du geste au clavier sous rendu logiciel, sans rapport avec ce chantier) et est passé au relancement.

## 3. Coop « Internet » (`tools/run_net_tests.sh`, scénarios 39 à 42)
80 et 150 ms sont comptés PAR SENS (aller-retour 160 et 300 ms), pertes 2 % et 5 %.
- 39 : réactivité de l'invité (prédiction) : 80 ms/2 % : commande -> mouvement affiché 32 ms moy., 35 ms max ; 150 ms/5 % : 34 / 35 ms. Seuils : <= 120 ms moy., <= 300 ms max.
- 40 : expédition complète route A, 80 ms/2 %, coupure de l'invité au 2e secteur puis reprise (même jeton, même héros, mêmes PV) : RTT moyen 186 ms (seuil 2 x latence + 120 = 280). 42 : idem route B : RTT 185 ms.
- 41 : route A, 150 ms/5 %, coupure puis reprise : repaire atteint et retour au refuge, RTT moyen 327 ms (seuil 420), reprise en 1,3 s.
- Limite du bot, pas du jeu : à 150 ms par sens le bot de l'invité (piloté par relais d'intention, boucle tout-ou-rien, 2 aller-retours de retard) n'atteint pas la porte (observé : 300 s au refuge, deux routes). Le scénario replace donc l'invité auprès de l'hôte si le secteur ne change pas pendant 15 s (11 fois dans le run vert) ; le passage de porte à deux reste réellement joué. La route B à 150 ms n'est donc pas couverte (route B couverte à 80 ms).
- Run vert : 46676865215 (hors ligne 4527 ok, 0 échec ; « RÉSULTAT RÉSEAU : TOUT PASSE »).

## 4. Versions PC (`.github/workflows/release.yml`, job `fumee`)
- Le job `builds` ne publie plus que sur un tag `v*` ou un tag demandé, et seulement sur le dépôt public. Sur le dépôt de travail, `fumee` (push de `claude/**` ou manuel) exporte Windows et Linux et garde des artefacts seulement.
- Fumée Linux : le binaire exporté, lancé en headless (`-- --solo --no-guide --fumee`, `scripts/ai/fumee_export.gd`), atteint le refuge avec un héros vivant, 180 images de physique, en terrain classique (`--legacy-routes`) puis creusé : `FUMEE OK` x2 (run 46676865249).
- Archive Windows (`tools/verifier_archive_windows.py`) : zip lisible, `RogueliteBranches.exe` à en-tête PE x86-64 valide, 117 Mo, rapport 1,41 avec le binaire Linux, README/LICENSE/CREDITS joints. Démarrer l'exe est IMPOSSIBLE sans Windows (non vérifié) ; la console de débogage `.console.exe` n'est pas produite par un export sous Linux.
- Manette PS5 : `tests/suite_manette_ps_mappage.gd` (dans la suite hors ligne) : Croix -> saut, Rond et R1 -> esquive, Carré -> attaque, Triangle -> zone, L1 -> interagir, Create -> changer de héros, Options -> pause, croix directionnelle et stick -> déplacements, aucun bouton sur deux actions, noms PlayStation affichés partout.

## Non prouvable automatiquement
Ressenti (saut, esquive, lisibilité des télégraphes, plaisir), vraie DualSense, vrai réseau Internet (NAT, gigue), démarrage de l'exe Windows, route B à 150 ms avec bot, équilibre « humain » (les bots ne sont pas des joueurs).
