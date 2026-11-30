# J8-b, unité 5 : carte de l'hôte autoritaire en coop (branche j8b-u5, 29/11/2026)

`generated_routes` reste `false` par défaut (menu non basculé). J7 (`--legacy-routes`) et la coop J7 inchangés (22 scénarios historiques au vert).

## Ce qui a été fait
- **Requête/réponse de grille liées à la visite et à l'identité** (`net_sync.gd`) : la requête porte `{secteur, visite (sector_version), identité de génération complète}` ;
  l'hôte ne répond que si elle vise sa visite et son identité en cours (sinon compteur `grids_refused`, aucune réponse) ; la réponse rappelle secteur, visite, identité.
  L'identité complète = `gen` de l'instantané : `{p, s, a, c, v}` + `pool = {sector, version, index, fp}` (réservoir) ; la visite = `sv`.
- **Invité en chargement** (`test_arena.gd`, `_client_generated_def`) : 1) carte du réservoir par `MapPool.load_identity` (version + empreinte d'enregistrement)
  puis empreinte de grille = celle de l'hôte ; sinon reconstruction de la tentative (hors réservoir) ; 2) si rien ne concorde : **état de chargement**
  (0 terrain, 0 collision, 0 porte, héros prédit figé, plus de prédiction, bannière « Chargement de la carte de l'hôte… »), JAMAIS une géométrie J7 provisoire (l'ancien repli J7 est supprimé) ;
  3) redemande toutes les 1,5 s tant que la carte n'est pas validée. Un secteur que l'hôte joue en J7 (pas d'identité) reste J7 chez l'invité.
- **Réponse périmée ignorée** (`client_receive_grid`) : ignorée si autre secteur, **autre visite**, autre identité, invité pas en attente, ou grille qui ne correspond pas à l'empreinte
  (compteurs par raison : `sector, visit, identity, idle, invalid`). La grille acceptée est validée avant de recharger le secteur.
- **Grille complète** (`SectorBuilder.grid_bytes/from_grid_bytes`) : transporte maintenant aussi les tracés du phénomène (`ph`) ; la définition de l'invité conserve l'identité complète (réservoir comprise) :
  `MapPool.def_fingerprint` hôte = invité (grille, origine, portes, entrées, placements, phénomène).
- **Robustesse** : un chargement local de l'invité (décodage + habillage, 0,5-1,1 s, plus sur 1 vCPU avec l'hôte qui charge en même temps) ne compte plus comme silence de l'hôte
  (`NetSync.note_local_stall`, seuil de 3 s inchangé). Cause supposée d'un échec observé une fois au scénario 28 (invité parti pendant le chargement), non prouvée par un rejeu ; 3 rejeux propres après correctif.
- Hooks de test uniquement : `TestArena.test_reject_local_map`, `NetSync.test_grid_delay_ms`, `NetSync.test_grid_tamper_once` (options `--diverge`, `--grid-delay=MS`, `--grid-tamper` du pilote).

## Tests ajoutés
- **Réseau, 6 scénarios à deux processus** (`tools/run_net_tests.sh` 23-28, pilote `tests/net_test_driver.gd` : `j8map`, `j8_resume_1/2`) ; chacun compare hôte et invité sur :
  identité, empreinte complète de la définition, collisions réellement posées (hash des rectangles), portes, ennemis par type, trouvailles (positions), visite.
  23 route A et 24 route B, reconstruction normale (aucune grille demandée) ; 25 divergence forcée route A avec réponse retardée 2,5 s : l'invité attend sans terrain/porte/J7 et héros figé, puis converge ;
  26 réponse tardive : nouvelle visite du même secteur (route B) pendant que la réponse part, la réponse d'une autre visite est ignorée (`visit` >= 1), convergence sur la nouvelle visite ;
  27 identité falsifiée une fois (route A), ignorée (`identity` >= 1), la suivante acceptée ; 28 panne de l'hôte en J8 (route B, processus tué), reprise (`--resume`, sans `--generated`) : même carte qu'avant la panne,
  l'invité revient avec son jeton en divergence forcée, valide la grille de l'hôte et converge.
- **Hors ligne** (`suite_j8b_pool.gd`, +6) : grille envoyée = définition de l'hôte (2 routes), empreinte différente refusée, octets altérés refusés.

## Corrections de la revue croisée ChatGPT (même branche)
1. **Carte reçue bornée et validée** (`MapPool.valid_record`, `SectorBuilder.from_grid_bytes`) : message <= 256 Kio, enregistrement décompressé <= 1 Mio (taille annoncée vérifiée avant décompression),
   w <= 1024, h <= 256, w*h <= 262 144, schéma strict (clés exactes, types, longueurs = w*h, valeurs de cellules/fond/matière/appuis, coordonnées finies et bornées, <= 128 éléments par liste, clés des repères et des tracés) AVANT toute allocation de grille.
   Bornes déduites des 96 cartes réelles : max 801 x 136 (78 498 cases), enregistrement 315 Ko ; marge environ x3. Les 96 cartes passent le schéma (test).
2. **Empreinte complète** : l'invité n'accepte la grille que si l'empreinte de l'ENREGISTREMENT complet (grille, origine, repères/rencontres, tracés du phénomène, identité d'origine) = celle annoncée par l'hôte dans l'identité
   (`pool.fp` du réservoir ; `rf` pour une carte hors réservoir, calculée par l'hôte au chargement), puis l'empreinte de grille `c`. Hors réservoir l'invité ne reconstruit plus localement (la reconstruction ne couvre pas placements ni phénomène) : il prend toujours l'enregistrement de l'hôte.
3. **Visite annoncée en fiable** : l'hôte envoie la méta (qui porte la visite) AVANT la réponse, par le même flux fiable ; l'invité retient la dernière visite annoncée et ignore une réponse plus ancienne (raison `announced`). L'hôte revérifie aussi visite et identité au moment d'envoyer (une réponse devenue périmée ne part pas).
   Scénario 29 : réponse périmée (envoi forcé) reçue avant le 1er instantané de la nouvelle visite, ignorée. Le scénario 26 vérifie maintenant que l'hôte ne l'envoie pas (compteur de refus).
4. **Délai** : 10 s par visite (réglable pour test) puis bannière « Carte de l'hôte indisponible… [R] Réessayer [Échap] Quitter », arrêt des relances ; R relance une attente complète, Échap ouvre le menu de sortie. Scénario 31 : délai de 3 s dépassé, erreur affichée, héros toujours figé, puis réessai abouti.
5. **Pair actif** : l'hôte ne sert que le pair invité actif, vérifié à la requête ET juste avant l'envoi (après le délai de test).
6. **Commandes neutralisées** : côté invité (aucune commande envoyée pendant le chargement, vérifié par l'intention rapportée) ; côté hôte, sur secteur généré, les paquets de commandes sont ignorés tant que l'invité n'a pas confirmé (`_rpc_map_ready`) sa carte pour la visite en cours (compteurs de fronts avancés, aucun appui rejoué ensuite). J7 inchangé (filtre actif seulement avec une identité de génération). Scénarios 30 (côté invité) et 30b (fuite forcée côté invité : 95 à 121 paquets écartés, héros immobile).
7. **PROTOCOL 2 -> 3**. Scénario 32 : un invité annonçant un autre protocole reçoit « Version incompatible », aucune place prise, la partie de l'hôte intacte.

## Résultats EXACTS (VM 1 vCPU, branche j8b-u5, code final)
- Suite hors ligne : `RESULTAT : 1006 ok, 0 echec(s)` (997 avant la revue ; +9 tests de durcissement).
- Suite réseau : `RÉSULTAT RÉSEAU : TOUT PASSE` (32 scénarios, 351 lignes `NET ok`, 0 `NET ECHEC`, aucune erreur de script) ; scénarios 1-22 historiques inchangés, 23-32 J8-b u5.
- Historique : voir plus haut (flake du scénario 1, scénario 28). Pendant la revue : 1re passe hors ligne = 2 échecs, tous deux des erreurs de MES tests (copie de tableau, `rf` absent de la définition comparée), corrigés ; la suite réseau a été jouée sur le code final de production (seuls des tests hors ligne ont changé ensuite).
  Un hold d'instantanés de 3 s dans le scénario 29 provoquait la perte de l'hôte côté invité (seuil de 3 s) : ramené à 2,6 s.

## Non vérifié / points ouverts
- Pas de contrôle négatif automatisé (retirer chaque garde et constater l'échec du scénario correspondant).
- Le correctif `note_local_stall` n'a pas de test dédié ; sa cause est une hypothèse.
- Pas de scénario à deux connexions qui se chevauchent (ancien pair en fermeture + nouveau) : la garde « pair actif » est lue dans le code, non rejouée.
- Scénario 1 : une occurrence d'échec sur ~5 exécutions (J7, antérieure), non investiguée ; scénario 30 : un échec de comparaison d'ennemis vu une fois (avant l'attente de 0,6 s ajoutée après la validation), non revu depuis.
- Latence/pertes simulées non combinées avec les scénarios J8 ; pas de Web, pas de machine distante ; seuls a1 et b1 sont générés ; le phénomène n'est pas rejoué chez l'invité.
