# J8-b, unités 3 et 4 : bots et scénarios sur J8, reprise (branche j8b-u3, 29/11/2026)

`generated_routes` reste `false` par défaut, menu non basculé. Aucune valeur de gameplay changée.
Tout passe par le chargement NORMAL du réservoir (`MapPool.pick(graine du monde, n° d'expédition, route)`).

## Unité 3 : bots et scénarios

### Ce qui était cassé et corrigé
- **Bots** (`scripts/ai/hero_bot.gd`, seulement quand un graphe de navigation J8 est actif ; J7 inchangé) :
  1. Un mouvement planifié (saut, élan) était interrompu par l'esquive ou l'attaque, le bot retombait au départ sous le feu d'un lanceur : `_nav_committed()`.
  2. Devant un tireur hors de portée de combat (autre étage), le bot reculait puis revenait sans fin : `_pushing_through()` (esquive en avançant, pas de recul).
  3. Engagement sans effet (ennemi qui ne perd aucun PV pendant 8 s) : l'ennemi est ignoré 25 s (`_track_engagement`).
  4. Le Mage ne s'engage plus sur un ennemi à plus de 16 px d'écart vertical (ses tirs sont horizontaux ; il restait bloqué sur une corniche au-dessus de grognards).
- `route_runner.gd` : rien à corriger, il lit déjà portes, trouvailles et définition du secteur courant. Les seules coordonnées J7 en dur sont celles du Carrefour dans `tests/loop_report.gd` (le Carrefour reste J7 jusqu'à l'unité 9, donc correctes).
- **Introduction surnaturelle (le « absente en B » du rapport historique, vérifié)** : cause réelle = la zone de déclenchement n'était pas sur le chemin principal. Mesure sur les 96 cartes du réservoir v1 (`tests/j8_intro_reach.tscn`) : zone traversée par le chemin humain 30/48 (a1) et 43/48 (b1) ; avec la marge d'un demi-écran 45/48 et 48/48. Correctifs :
  - `PhenomenonPlanner` : le premier tracé (l'introduction) doit être traversé par le chemin principal (repli hors chemin seulement si aucun candidat ; jamais utilisé : 96/96 sur le chemin).
  - Réservoir **v2** : les 96 mêmes cartes (mêmes graines, grilles vérifiées identiques) regénérées avec le nouveau planificateur (`tools/map_pool_build.tscn --mode=rephase --version=2`). Poids inchangé (≈ 219 Kio). Les reprises J8 écrites avec la v1 retombent en J7 explicite (avertissement visible) : aucune n'existe hors tests.
  - `Imprint` : sur un tracé généré, l'introduction se déclenche dès que la zone est dans l'écran du joueur (marge 320 x 180), car deux étages parallèles mènent à la même sortie (le bot prenait l'étage du bas, à 130 px de la zone). J7 : zone exacte, inchangé.

### Outils et scénarios
- `tests/loop_report.tscn -- --sample=N` (nouveau) : N boucles complètes refuge → A ou B → carrefour → repaire → retour, 2 expéditions chacune (A puis B, ou B puis A), héros, route de départ et camp alternés, graine du monde choisie pour que les 2N cartes tirées soient toutes différentes par route. Vérifie pour chaque route jouée : identité de carte `{sector, version, index, fp}` présente, index = `MapPool.pick` attendu, empreinte = manifeste, définition avec `terrain` (pas de repli J7) ; arrivée au carrefour avec compte des ennemis de route abattus ; combat du carrefour (premier coup) et du chef ; introduction surnaturelle réellement survenue sur la route de la 2e expédition ; relance du jeu depuis la sauvegarde.
- `tests/j8_route_bot.tscn` (nouveau) : un bot avec combat, du refuge au carrefour, sur des cartes précises (`--plan --hero --cards=0-47 [--intro]`).
- `tests/j8_intro_reach.tscn` (nouveau) : la zone d'introduction est-elle sur le chemin principal, carte par carte.

### Résultats (VM 1 vCPU, headless, `--fixed-fps 60`)
| Mesure | Résultat |
|---|---|
| Avant corrections, échantillon de 16 boucles (32 cartes) | 15 boucles sur 16 en échec (67 échecs de vérification) : bots bloqués (b1 surtout, 8 expéditions sur 16 au délai de 420 s) |
| Boucles complètes finales, 16 boucles (8 Sabreur, 8 Mage ; 8 départs A, 8 départs B ; 2 camps), cartes distinctes jouées | **16/16 passent, 0 échec** ; 16 cartes a1 et 16 cartes b1 distinctes, 32 identités de réservoir vérifiées, 0 écart |
| Traversée avec combat refuge → carrefour, introduction programmée (`--intro`), 48 cartes par route et par héros | a1 Sabreur 48/48, a1 Mage 48/48, b1 Sabreur 48/48, b1 Mage 48/48 : **192/192**, introduction survenue sur chacune |
| Même traversée avant les corrections de bot (sans `--intro`) | b1 Sabreur 48/48 (après 1re correction), b1 Mage 34/48, a1 Sabreur 46/48, a1 Mage 37/48 |

## Unité 4 : reprise
- **Mode de carte épinglé** : `run["map_mode"]` = `"j8"|"j7"` fixé au départ du refuge d'après `generated_routes` ; `TestArena.map_mode_j8()` le lit (sinon le réglage). Une expédition commencée en J7 reste J7 même si le réglage passe à vrai, et inversement ; l'expédition suivante prend le réglage courant. Reprise : le mode est relu du fichier ; sans clé (ancien fichier) : J8 s'il y a une identité de génération, sinon J7.
- **Avertissement visible** : carte inutilisable à la reprise (version ou empreinte changée, index ou secteur inconnu, `pool` d'un mauvais type, génération ancienne non reconstruisible) : secteur repris en J7, message dans la bannière de reprise + `save_log`, sans plantage (deux gardes de type ajoutées dans `_generated_def`).
- **Tests de reprise réels** (`tests/suite_j8b_resume.gd`, dans `test_runner`) : fichiers écrits par le jeu (`_take_gate` → `write_recovery`, `_save_world` → `SaveStore`), arène détruite, NOUVELLE instance qui relit le dossier. Route A et B, réglage à la reprise identique ou inversé : même identité (secteur, version, index, empreinte), même empreinte de grille complète (`MapPool.def_fingerprint`), mêmes portes, entrées, largeur, ennemis, trouvailles ; graine du monde relue ; point de reprise suivant conserve l'identité. Ancien format J7 (champs `map_mode` et `gen` retirés d'un vrai fichier) : se charge, secteur repris en J7 même avec le réglage J8, expédition épinglée J7, suite jouable, expédition suivante J8. Reprise J8 sans `map_mode` : même carte. Identités périmées (5 cas) et `gen` de mauvais type ou inconnu (3 cas) : J7 + avertissement.

## Suites
- `test_runner` : **RESULTAT : 991 ok, 0 echec(s)** (937 avant ; +54 : suite de reprise et introduction).
- Réseau (`tools/run_net_tests.sh`, 22 scénarios) : **RÉSULTAT RÉSEAU : TOUT PASSE**.

## Non vérifié / points ouverts
- Pas de vrai `monde.sav` d'une version antérieure du jeu sur disque : l'« ancien format » est un vrai fichier écrit par le jeu dont on retire les champs ajoutés depuis. Le schéma de `monde.sav` n'a pas changé.
- Zone d'introduction : le déclenchement à l'écran suppose un joueur qui passe à portée ; un joueur qui contourne par un étage à plus d'un demi-écran de la zone la manquerait (le planificateur garantit seulement le chemin principal). Aucun humain n'a regardé la manifestation.
- Coop (unité 5) non traitée : l'invité reconstruit toujours par tentative (inchangé). Les 22 scénarios réseau passent, mais aucun n'a joué une carte du réservoir en J8 avec le nouveau planificateur.
- Web non mesuré.
