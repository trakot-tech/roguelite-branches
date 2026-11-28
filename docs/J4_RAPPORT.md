# Rapport J4 — réactivité réseau de l'invité, conflit des communautés

Date : 2026-11-21 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J4_2026-11-20/`.
Périmètre respecté : pas de boss définitifs, pas de reliques, pas de successions de dirigeants,
pas de run « génocide », aucun phénomène surnaturel (drapeaux seulement). **J5 non commencé.**
Règles de réanimation et équilibrage des héros **inchangés**. Graphismes provisoires.

## 1. Priorité 1 — réactivité de l'invité (prédiction + réconciliation)

**Étude** : le héros est piloté par une intention déterministe et l'hôte accusait déjà la dernière
intention appliquée : une prédiction fiable ne demandait **aucune refonte** de l'architecture réseau.

**Réalisé**
- L'invité simule **immédiatement** le mouvement de SON héros (course, saut, esquive, descente,
  verrous et animations d'attaque). Les kits n'infligent aucun dégât et ne créent aucun projectile
  en prédiction : **dégâts, PV, collisions de combat, invulnérabilités, réanimations et résultats
  restent décidés par l'hôte.** Les autres héros et toutes les entités restent en affichage seul.
- **Réconciliation** à chaque instantané : état de mouvement autoritaire (21 champs, dont « au sol »),
  oubli des intentions accusées, rejeu des autres. L'écart est absorbé par un **décalage visuel**
  qui s'estompe en 0,08 s (aucune téléportation visible) ; recalage franc seulement au-delà de 48 px
  (réapparition, recul important) ou au changement de secteur.
- **Hôte** : le héros de l'invité avance d'**un pas par intention reçue** (au rythme exact que
  l'invité prédit) ; paquets perdus comblés ; **seau de jetons** (1 pas par image de l'hôte, réserve
  de 3) : impossible d'accélérer le héros en envoyant plus d'intentions ; séquences forgées
  ignorées ; invulnérabilité décomptée au **temps de l'hôte** ; sans intention depuis 250 ms → simulation
  normale avec intention neutre.
- Désactivable pour comparaison : `--no-predict`. Solo : aucun de ces mécanismes n'est actif.

**Mesures à deux vraies instances** (boucle locale, latence **simulée** par sens, **2 % de pertes**,
8 essais chacune ; commande → mouvement **affiché** chez l'invité, rendu/écran non compris) :

| Latence simulée | Sans prédiction (J3) | Avec prédiction (J4) | RTT | Corrections (moy / max) | Recalages francs | Sauts > 16 px / image |
|---|---|---|---|---|---|---|
| 0 ms | 50 ms (max 55) | **33 ms** (max 35) | 22 ms | 1,9 px / 7,6 px | 0 | 0 (sans prédiction : 0) |
| 50 ms | 147 ms (max 152) | **33 ms** (max 35) | 134 ms | 7,2 px / 22,6 px | 0 | 0 (sans prédiction : 0) |
| 100 ms | 252 ms (max 269) | **35 ms** (max 35) | 227 ms | 10,2 px / 26,8 px | 0 | 0 (sans prédiction : 1) |

À l'arrêt, la position affichée chez l'invité est identique à celle de l'hôte (écart < 2 px, vérifié).
Le plus grand déplacement affiché d'une image à l'autre reste celui d'un mouvement normal (≤ 8 px, esquive
comprise) : aucune téléportation. **Limite honnête** : des corrections résiduelles subsistent pendant la
séquence de test (course + sauts + esquives en continu) et grandissent avec la latence (moy. 7–10 px à
50–100 ms) ; elles sont lissées, mais leur cause n'est pas entièrement identifiée (piste : état de
mouvement encore incomplet ou désaccord ponctuel sur les appuis lors des paquets comblés). À suivre ;
une latence simulée fixe et symétrique **n'équivaut pas à Internet** (pas de gigue
réelle, de rafales de pertes ni de fragmentation) : test humain sur un vrai réseau indispensable.

## 2. Priorité 2 — conflit des communautés

**Données séparées** : `WorldState` (persistant : eau, forces, rancune/reconnaissance envers l'équipe,
tension entre communautés, historique, jalons, surnaturel planifié ; sérialisable pour J6) /
`ConflictState` (une expédition : **issue**, **camp de l'équipe**, **hostilité constatée**,
premier engagement, arbitrages) / `ConflictDirector` (mise en scène hôte dans le carrefour).

| Règle imposée | Mise en œuvre |
|---|---|
| 1. Deux communautés, ressource vitale | « Gardiens du Puits » / « Pillards des Crêtes » (noms [P]) ; réserve d'eau potable ; la soif empêche la reconstitution des forces. |
| 2. Découverte naturelle | À l'arrivée au carrefour (par A ou par B), le pillage est **déjà en cours** : défenseurs autour des cuves, assaillants, porteurs. Aucun dialogue, aucun menu. L'arrivée A a été abaissée pour que la bataille soit dans le champ dès l'arrivée. |
| 3. Sans intervention, les assaillants gagnent | Ils ne frappent qu'en supériorité (garnison + 1) ; les défenseurs font face aux combattants avant les porteurs ; les porteurs emportent 2 charges (~17 s). **120/120 batailles calibrées conformes** (4 états du monde × 6 graines × modes). Hors présence : même règle (avantage d'initiative). |
| 4. Qui soutient qui | Frapper un assaillant → soutien des défenseurs ; frapper un défenseur → soutien des assaillants ; laisser faire → soutien de fait aux assaillants. Avec l'aide d'un bot, l'issue s'inverse (48/48 de chaque côté). |
| 5. Premier engagement, simultanéité | Premier coup **volontaire** d'un héros qui porte (environnement et unités : jamais). Même image : J1 avant J2 ; même joueur → camp le plus frappé ; égalité → coup sur les assaillants. Engagements contraires journalisés, jamais réécrits. |
| 6. Fuite ; trois données distinctes | La fuite ne change pas le camp ; l'épisode se termine hors présence. Testé : assaillants vainqueurs + équipe alliée des défenseurs + rancune des assaillants. |
| 7. Récurrence et persistance | Nouvel épisode à chaque expédition ; la communauté qui manque d'eau attaque ; eau, forces, rapports et tension persistent (4 expéditions enchaînées testées, rôles inversés observés ; économie de l'eau stable sur 25 pillages). |
| 8. Boss du camp opposé (pour J5) | `boss_faction` = camp opposé à l'équipe, jamais « qui tient le territoire » ; affiché au repaire (« Repaire — chef du Puits / des Crêtes ») ; le boss reste provisoire. |
| 9. Pas de succession ni de génocide | Aucun état de chef ; forces minimales et garnison ≥ 2. |
| 10. Surnaturel | Aucun à la 1re expédition ; programmé pour l'expédition qui suit la 1re victoire de palier (drapeau, une seule fois) ; victoire de palier → `prototype_content_end`, jamais `expeditions_completed`. |

**Hostilité ≠ camp** : une communauté n'attaque l'équipe que sur des **faits** (engagement contre
elle, 3 agressions distinctes — un combo = une —, ou rancune persistante lourde si l'équipe ne combat
pas à ses côtés). Laisser faire ne rend personne hostile ni « allié ». Les héros indécis ne sont jamais
visés. Lisibilité sans texte : chevron rouge = hostile, fanion vert = a vu l'équipe frapper ses
ennemis ; rôles distincts (bouclier, lance, outre pleine/vide) ; niveau des cuves = eau réelle.
Seules deux phrases de fait du monde : « Les … vous prennent pour cible », « Les … emportent l'eau… ».

## 3. Tests réellement exécutés
| Commande | Résultat |
|---|---|
| `--headless --fixed-fps 60 res://tests/test_runner.tscn` | **370 ok / 0 échec** (304 existants conservés + 66 nouveaux) |
| `res://tests/conflict_report.tscn` (bataille réelle, hôte) | **120 batailles, 0 échec de règle** → `docs/J4_CALIBRAGE_CONFLIT.md` |
| `bash tools/run_net_tests.sh` (vraies instances, ENet 127.0.0.1, temps réel) | **10 scénarios, tout passe** (J2 : 4 ; J3 : 3 ; latence : 6 passes ; J4 conflit : 2) |
| `res://tests/conflict_shots.tscn` (rendu réel) | 8 captures `docs/media_j4/` |
| `res://tests/balance_report.tscn` (solo, non-régression) | CONFORME, inchangé (×1,01 ennemis ; ×1,10 boss) |

**Volume réseau** (sur le fil, compression comprise) : expédition ~350 kbit/s (instantané moy. ~1,9 Ko,
max ~3,4 Ko) ; **pendant la bataille du carrefour ~480–520 kbit/s** (instantané moy. ~3,0–3,1 Ko,
max 3,6 Ko, état des combattants compacté). Conflit à 100 ms + 5 % de pertes : 9/9.

Tests hors réseau ajoutés : rejeu déterministe (Sabreur/Mage, 150 pas : écart 0 px), aucune autorité
locale (aucun dégât/projectile/réanimation prédits), lissage et recalage franc, file d'intentions,
paquet perdu comblé, **anti-accélération** (180 intentions forgées en 60 images → 62 pas), invulnérabilité
au temps de l'hôte, état « en l'air » respecté ; conflit : données séparées et sérialisables, arbitrage
T-06 (4 cas), découverte, sans intervention, héros indécis épargné, dégâts involontaires sans effet,
intervention Sabreur et Mage (deux camps), retraite, tirs amis, coop simultanée, engagement de J2 qui
lie l'équipe, mort des héros, récurrence, inaction sans hostilité, cuves = monde, économie de l'eau,
épisode hors expédition non persisté, calendrier du surnaturel.

Scénarios réseau à deux instances : J2 (coop, déconnexion/intrus/reconnexion, perte de l'hôte,
plantage + reprise), J3 (route A, route B à 60 ms + 2 %, divergence), latence 0/50/100 ms + 2 % avec
et sans prédiction, **conflit** (l'invité voit la bataille, son premier coup validé par l'hôte fixe le
camp de toute l'équipe, J1 frappe ensuite l'autre camp sans rien réécrire, l'invité voit les hostiles,
retraite → issue hors présence, repaire du chef adverse), **conflit en mauvaise connexion** (100 ms +
5 % de pertes).

## 4. Revues spécialisées (agents, lecture seule)
**Factions / scénario émergent** — verdict : architecture saine, 10 règles respectées ou défendables,
aucun bloquant. Défauts importants **corrigés** : eau qui s'épuisait irréversiblement (purification),
cuves toujours pleines (niveau = eau réelle), hostilité des défenseurs après une simple inaction
(supprimée : une communauté ne lit pas les pensées), tirs amis trop vite hostiles (agressions
distinctes), épisode chargé directement qui modifiait le monde, eau emportée perdue si les défenseurs
gagnaient, rancune contradictoire avec un soutien actif. **Non corrigé (documenté)** : engagement sans
risque depuis une plateforme — les combattants restent au sol (rôle à distance prévu avec les boss/J5
ou à décider) ; règle « inaction = soutien aux assaillants » quand l'épisode se termine hors présence
(le cahier la laisse [O]) ; priorité fixe de J1 en cas de simultanéité.

**Architecture réseau** — verdict : autorité de l'hôte respectée, solo intact, réconciliation correcte
dans son principe, aucun bloquant. **Corrigés** : accélération possible par rafales/séquences trouées
(seau de jetons), invulnérabilité de l'invité décomptée en pas (temps de l'hôte), effets du Sabreur
raccourcis par le rejeu, recollage au sol faussant le rejeu (« au sol » transmis), réanimation prédite
touchant l'autre héros, état de mouvement envoyé pour tous les héros (invité seulement), méta renvoyée
à chaque coup, historique de rejeu non borné, héros invité figé après fermeture. **Restent (documentés)** :
héros invité vu saccadé par l'hôte quand les intentions arrivent irrégulièrement (pas de tampon de
gigue) ; l'invité voit les ennemis avec un aller-retour de retard (pas de compensation de latence :
fenêtres d'esquive à juger en test humain) ; instantanés de bataille ~3,8 Ko fragmentés sur Internet
(pistes : 30 Hz ou envois différentiels).

## 5. Défauts trouvés en cours de lot et corrigés
- Gigue de pas : l'hôte avançait le héros invité à son propre rythme → corrections de 7–10 px ; corrigé
  (un pas par intention).
- Bataille d'abord « au premier qui frappe » (défenseurs vainqueurs sans intervention) puis expédiée en
  7 s sans perte → calibrage (dégâts entre communautés ×0,4, pas d'étourdissement en chaîne, une cible
  par coup, priorités de défense).
- Arrivée haute de la route A : la bataille était hors champ de la caméra → point d'arrivée abaissé.
- Titre du repaire tronqué dans le HUD ; fanion « allié » affiché après une simple inaction.
- Cycle de chargement `hero.gd` ↔ `NetSync` (constante locale + test de cohérence).

## 6. Fichiers
Nouveaux : `scripts/world/{world_state,conflict_state,conflict_director,faction_unit,water_reserve}.gd`,
`tests/{suite_j4,suite_j4_conflict,conflict_report,conflict_shots}.gd` (+ `.tscn`),
`docs/J4_RAPPORT.md`, `docs/J4_CALIBRAGE_CONFLIT.md`, `docs/media_j4/`.
Modifiés : `scripts/net/net_sync.gd`, `scripts/heroes/hero.gd`, `scripts/heroes/kits/{sabreur,mage}_kit.gd`,
`scripts/arena/test_arena.gd`, `scripts/run/sector_defs.gd` (carrefour : bataille, arrivée A),
`scripts/ai/hero_bot.gd` (outil de test : `engage_faction`), `scripts/ui/main_menu.gd` (`--no-predict`),
`tests/{test_runner,suite_j2,suite_j3,net_test_driver}.gd`, `tools/run_net_tests.sh`,
`docs/{JOURNAL_DECISIONS,TESTS_HUMAINS_RESTANTS,00_AUDIT_ET_PLAN_JALON0}.md`.

## 7. Non testé / limites
- Aucun test humain (ressenti de la prédiction, lisibilité du conflit, durée de bataille) : voir
  `TESTS_HUMAINS_RESTANTS.md`.
- Réseau : boucle locale uniquement, latence simulée ≠ Internet ; pas de test sur deux machines.
- Persistance du monde en mémoire pour la session (sauvegarde disque = J6).
- Boss réels, choix effectif du boss selon `boss_faction` : J5.
