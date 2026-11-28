# Rapport J3 — refuge, routes A/B, convergence et repaire fixe

Date : 2026-11-20 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J3_2026-11-20/`.
Périmètre : aucune faction, aucun boss définitif, aucune relique (J4/J5). Graphismes provisoires. **J4 non commencé.**
Règles de réanimation et d'équilibrage **inchangées**.

## 1. Fonctionnalités réalisées
- **Expédition** : refuge → route A *ou* B → carrefour (convergence obligatoire) → repaire fixe → retour provisoire au refuge. Le menu démarre au refuge ; les rencontres de test restent sur 1/2/3.
- **Refuge** : deux vraies sorties physiques, éloignées et à des hauteurs différentes — **A ↑ Escarpement** (en hauteur, on grimpe) et **B → Basses terres** (au sol). On part en s'y tenant, pas par un menu.
- **Route A « Escarpement »** (verticale) : 4 ennemis au corps à corps sur des corniches, deux voies de montée (gauche/droite) reliées par une passerelle, alcôve avec trouvaille. Les ennemis ne se jettent plus dans le vide en poursuivant.
- **Route B « Basses terres »** (horizontale, 1600 px) : 2 **lanceurs** à distance (tir en cloche télégraphié sur marque) sur perchoirs atteignables, **ronces** au sol, choix entre passage bas (rapide, ronces) et chemin haut (sans ronces, exposé aux tirs), trouvaille risquée sous le feu d'un lanceur, sortie en hauteur.
- **Carrefour** (emplacement réservé au conflit J4) : deux accès opposés (A en hauteur à l'ouest, B au sol à l'est), structure centrale qui monte vers le repaire.
- **Repaire** : site fixe, boss provisoire ; retour fermé tant que le boss vit ; victoire → « Palier 1 franchi (contenu provisoire) », **jamais « expédition réussie »**.
- **Passage de groupe** [P] : toute l'équipe présente, debout, dans la même sortie pendant 0,6 s ; l'hôte arbitre. Consignes affichées : « J1 attend à la sortie… », « Relevez J2 avant de partir ». Invité déconnecté emmené avec l'équipe. PV et recharges conservés (aucun soin en changeant de branche).
- **Échec d'équipe** pendant l'expédition → retour au refuge (rencontres de test : rejouées).
- **Géographie** : chaque secteur a une place sur la carte du monde (`world`), une teinte propre, un identifiant de variante ; chaque sortie est du côté où mène sa destination (vérifié automatiquement).
- **Trouvailles** : récompense individuelle — chacun ramasse la sienne ; décompte par joueur (aucun effet de jeu encore).
- **Ronces** : propriété générique du terrain — blessent héros **et** ennemis (cadence limitée) ; l'esquive les traverse.
- **Validateur `RunGraph`** : graphe (deux routes, convergence obligatoire, pas d'impasse, pas de retour gratuit au refuge, géographie) et accessibilité **saut par saut avec la vraie physique** (portée selon la hauteur à gagner, héros le plus lent, marge « humaine » de 30 px), chemins sûrs sans ronces, retour depuis chaque détour.
- **Réseau** : version de secteur et état des sorties dans l'instantané ; méta-données fiables (bannière, consigne, expédition) avec mise en attente si elles devancent le secteur ; **registre des entités répliquées** ; compression ENet ; envoi immédiat (flush) ; mesure de l'aller-retour ; latence et pertes **simulées** pour les tests.

## 2. Tests réellement exécutés
| Commande | Résultat |
|---|---|
| `--headless --fixed-fps 60 res://tests/test_runner.tscn` | **304 ok / 0 échec** (J1 + J2 préservés, + J3) |
| `bash tools/run_net_tests.sh` — vraies instances séparées, ENet 127.0.0.1, temps réel | **8 scénarios, tout passe** (J2 : 4 ; J3 : 4) |
| `res://tests/balance_report.tscn` (solo) | CONFORME, inchangé (×1,01 ennemis ; ×1,10 boss) |
| `res://tests/route_demo.tscn` + Movie Maker | vidéo `media_j3/demo_routes_j3.avi` + 17 captures |

**Parcours de bout en bout** (bot de navigation qui suit le chemin calculé par le validateur, combat, relève son partenaire) : route A et route B, **Sabreur seul, Mage seul, et en coop** — refuge → route → carrefour → repaire (boss vaincu) → refuge, détours compris (trouvaille ramassée par chaque joueur), les deux héros arrivant ensemble à chaque transition.

**À deux vraies instances (J3)** :
- *Route A complète* et *route B complète avec 60 ms simulés par sens + 2 % de pertes* : expédition terminée, 4 transitions sans joueur perdu ni dupliqué, et **à chaque secteur l'invité affiche le même secteur, les mêmes sorties et les mêmes entités** que l'hôte. Les décisions du bot de l'invité passent par l'instance invitée puis reviennent par le vrai canal d'entrée (délai = un aller-retour, perception comprise).
- *Divergence* : J1 à la sortie A, J2 à la sortie B → personne ne part ; l'invité voit la consigne ; J2 rejoint par ses commandes réseau → transition commune.
- *Latence ressentie* (commande → mouvement affiché chez l'invité), fourchette sur deux passes : **43–65 ms** sans latence ajoutée, **152–192 ms** à 50 ms/sens, **249–275 ms** à 100 ms/sens (progression linéaire, aucun tampon caché ; variation due à la charge de la machine). N'inclut pas le rendu ni l'écran (+1 à 3 images).
- *Débit* : instantané brut moyen ~1,4 Ko (max ~2,3 Ko en combat, ~2,1 Ko à une transition) ; **sur le fil ≈ 270 kbit/s** (compression et en-têtes compris).

## 3. Défauts trouvés et corrigés
- **Physique** : héros perché sur l'angle d'une plateforme, incapable de sauter (trouvé par les parcours de bout en bout).
- **Conception** : sauts de la route A trop serrés (montée + écart au-delà de la portée réelle) → route redessinée ; validateur trop indulgent (règles séparées, écarts à plat et chutes non physiques) → calcul physique avec marge humaine.
- **Réplication** : **lanceurs et trouvailles invisibles chez l'invité** (type absent de la table de création) — trouvé à deux instances ; registre explicite + test sur chaque secteur.
- **Bot** : maintien de « saut défensif » qui bloquait les sauts de navigation.
- **Revue level design** : fenêtres de 30 px avant les ronces → 60 px ; ronces sur plateformes ignorées ; poches sans retour non vérifiées ; ennemis qui tombaient des corniches ; côtés des sorties incohérents avec la carte (b1, carrefour) ; trouvaille de B sans risque ; libellés de sorties sans destination.
- **Vidéo** : ennemi immobile et invulnérable dans les ronces → ronces génériques (blessent aussi les ennemis).
- **Revue réseau** : méta-données non renvoyées à un invité reprenant sa place ; méta et instantanés non ordonnés entre canaux ; fragmentation (compression) ; relais des tests qui favorisait le bot invité ; mesure de débit qui ignorait la compression ; liste de résultats non bornée.

## 4. Points ouverts
- **Rien n'a été joué par un humain** (voir `TESTS_HUMAINS_RESTANTS.md`, mis à jour).
- **Latence de l'invité** : ~150 ms ressentis dès 50 ms/sens — probablement gênant pour un jeu nerveux. Recommandations chiffrées de la revue, **non implémentées** : prédiction du héros local avec réconciliation (l'accusé d'intention existe déjà), interpolation des entités distantes (~50 ms de tampon), envoi redondant des dernières intentions, fenêtre d'esquive de l'invité élargie côté hôte. À décider avant de figer le combat.
- Latence simulée = délai constant sans gigue ni réordonnancement ; **aucun test sur Internet réel**.
- Instantané > MTU avant compression ; viser < 600 octets (tableaux compacts, entités statiques envoyées une fois) si le débit pose problème.
- Variantes de secteurs et chemins ouvrables/fermables (mutations, cahier §4) : données prêtes (`variant`, `world`), mécanisme non implémenté.
- Carrefour : on peut le traverser sans combattre (volontaire : en J4, ne pas intervenir est un choix valide).
- Validateur : ne modélise ni plafonds ni murs intermédiaires (aucun dans les secteurs actuels).
- Bifurcation après le conflit (facultative au cahier) : non réalisée.

## 5. Validation humaine nécessaire
Voir `TESTS_HUMAINS_RESTANTS.md` — en priorité : lecture du refuge comme un choix, différence ressentie entre A et B, confort des sauts, passage de groupe, latence de l'invité en LAN puis par Internet.
