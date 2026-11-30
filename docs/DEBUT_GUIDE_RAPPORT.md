# Unité « début guidé » : rapport d'intégration

Branche `debut-guide` (non fusionnée). Demande du joueur [V] du 30/11 : « un début assez guidé ». Conception :
`docs/narration/DEBUT_GUIDE.md` (étapes E0–E9). Décisions de l'intégration : **[D]** (journal du 30/11).

## 1. Ce qui est en jeu

| Étape | Validée quand (geste réel du héros local) | Invite (clavier / Xbox / PS5) |
|---|---|---|
| E0 cartons | joués par le menu **avant l'arrivée au Refuge** (aucune arène dessous) : 3 cartons sur le lointain du Refuge ; 4 s chacun, ou accept / saut / attaque ; pause (Échap, Start, Options) passe tout | « Échap : passer » / « Start : passer » / « Options : passer » |
| E1 bouger | ≥ 48 px de déplacement horizontal cumulé (un replacement ne compte pas) | `{move} : se déplacer` → Flèches/ZQSD, Stick/croix, Stick/flèches |
| E2 sauter | posé sur une surface ≥ 24 px au-dessus du sol : planche (J7), **gradin rattaché au sol** (J8) | `{jump} : sauter` → Espace, A, Croix |
| E3 descendre | J7 : vraie commande « bas + saut » à travers une planche. J8 : redescendre du gradin (chute ≥ 40 px) | J7 `{down} + {jump} : descendre` ; J8 `{move} : redescendre du gradin` |
| E4 parler (facultative) | 1re boîte du dialogue du guide de Vernelle (pantin, sac, puis la vasque) | invite « parler » existante du PNJ |
| E5 attaquer | 3 coups de CE joueur sur le pantin (comptés par l'hôte) ; invite à < 120 px du pantin | `{attack} : attaquer` (Mage : « maintenir : tir continu ») |
| E6 zone | attaque de zone qui touche le pantin, ou lancée à < 120 px de lui | `{zone} : attaque de zone (se recharge)` |
| E7 esquiver | dans la zone au début du télégraphe et pas touché (esquive invulnérable ou sortie de zone) ; cochée après 3 ratés | `{dodge} : esquiver — ou sortez de la zone` |
| E8 prendre / boire | après le Refuge : invites « prendre » / « boire » du HUD agrandies jusqu'au 1er geste ; à PV pleins, + « Une seule gorgée par route… » | invites existantes |
| E9 départ | franchir une sortie (A ou B) termine le guide, mémorisé `[jeu] guide_termine` | bulle « À gauche, ça grimpe… » (une fois) |

- **Ordre libre, rien ne bloque** : chaque étape est cochée dès que le geste est fait, même avant son invite ; l'invite
  montrée est celle de la 1re étape non faite ; sorties ouvertes dès la 1re seconde ; le jeu n'est jamais mis en pause ;
  aucune commande n'est retenue au Refuge (les cartons passent avant). Bulles de Vernelle au-dessus d'elle, ~3 s,
  remplacées au passage à l'étape suivante, masquées sous une boîte de dialogue.
- **Aucun guidage vers le repaire / le chef**, aucun surnaturel, aucun choix de camp (textes vérifiés par la suite).
- **Accessoires** (présents seulement quand un joueur est guidé) : pantin = mannequin d'entraînement existant (x 660,
  sol) ; sac lesté sur potence (x 750, sol), objet mécanique : télégraphe de danger standard (zone au sol qui se remplit,
  contour, « ! », hachures en aide daltonisme), 0,8 s, impact à l'instant où il part, **aucun dégât**, petite poussée,
  réarmé après 2 s, ne vise que les joueurs guidés dont l'esquive n'est pas acquise. Aucune collision : ni sol, ni
  obstacle ; loin des sorties et hors de portée de parole de Vernelle et Cabre.
- **Passage du guide** : « Passer le guide » dans la pause (pendant le guide seulement) ; option « Début guidé (nouveau
  joueur sur cet appareil) » dans Options (la désactiver pendant le guide le termine ; la réactiver relance le guide à la
  partie suivante). Un nouveau monde ne relance pas le guide. Mémoire : `reglages.cfg` `[jeu] guide_termine`, jamais
  dans la sauvegarde du monde.
- **Activation** : seulement en jeu réel (le menu pose `guide` dans la configuration de lancement, sauf scénario
  `--net-test` ; `--no-guide` pour s'en passer). Les arènes créées par les tests, les bots et les scénarios réseau n'ont
  pas de guide (vérifié).
- **Textes** : `data/narration/guide.json` (clés stables `guide.*`, jetons `{move}`…), réécrivables sans toucher au code
  (ChatGPT va les reprendre). Aucune police ni taille figée hors de `GameSettings.font`.

## 2. Règle [V] « aucune plateforme flottante » : choix pour E2 / E3

- **J7** (géométrie d'origine, inchangée) : les planches P1–P3 existent déjà ; on s'y pose (E2) et on les traverse par
  « bas + saut » (E3), comme le prévoit DEBUT_GUIDE.md. Rien n'est ajouté.
- **J8 (refuge creusé)** : il n'y a aucune planche traversable et je n'en ajoute pas (une passerelle traversable serait
  comptée « planche ONE_WAY » par `SectorValidator.audit_masses`, et « bas + saut » ne sert nulle part en J8). E2 = se
  poser sur un **gradin plein rattaché au sol** (dessus à y 264 / 208 / 152) ; E3 = en redescendre par un pas dans le
  vide. Invite et bulle dédiées (`guide.invite.descendre_j8`, `guide.bulle.*_j8`).
- Vérifié : planches du Refuge identiques avec le guide (J7 et J8), `audit_masses` à zéro défaut en J8, potence et sac
  non praticables (un héros lâché dessus tombe au sol).

## 3. Coop (protocole réseau inchangé : 4)

- Chaque machine a son guide, calculé sur SON héros et SON réglage (`reglages.cfg` de l'appareil).
- L'hôte fait autorité sur le pantin et le sac : coups par joueur (base / zone) et état du sac (phase, résultats par
  joueur, dernier événement) sont portés par l'**état réseau du pantin** (entité « dummy » existante, clé facultative
  `g` ; les autres mannequins gardent exactement leur état). L'invité les lit pour cocher ses étapes et voit le même sac.
- L'invité signale qu'il est guidé par un **bit de ses intentions** (`HeroIntent.BIT_GUIDED` = 256) : l'hôte pose alors
  pantin et sac et laisse le sac viser J2. Un hôte d'une version précédente ignore ce bit (aucun refus de connexion).
- Bulles du sac visibles des deux joueurs ; variantes au pluriel en coop (`.coop`). Sortir ensemble termine le guide
  des deux.

## 4. Vérifications

- Suite hors ligne complète : §7.
- Suite ciblée `tests/suite_debut_guide.gd` : `RESULTAT : 137 ok, 0 echec(s)` (§7) — événements réels (InputEventAction,
  touches Espace / Échap / F2, boutons de manette Start / stick) : chaque étape au vrai geste en J7 et en J8, ordre libre
  (zone et attaque avant de bouger), sac (esquive réelle réussie ; 3 ratés sans dégât, poussée, bulles, étape cochée),
  invites clavier / Xbox / PS5 et retour au clavier à la volée, remappage, Mage, cartons (4 s, Espace, Échap sans pause,
  Start), passage par la pause et par l'option, mémorisation et relecture, sortie immédiate jamais retenue, E8 (source à
  PV pleins puis gorgée), coop (bit d'intention, coups comptés par joueur, sac visant le seul joueur guidé, hôte
  expérimenté sans invite, réplication dans l'état du pantin, bulles au pluriel), aucune plateforme ajoutée,
  **joueur expérimenté : J7 7,5 s, J8 6,7 s simulées** (< 30 s) toutes étapes faites puis sortie B.
- Suite réseau : voir §7.

## 5. Captures (`docs/media_debut_guide/`, rendu réel ×2)

Commande : `tests/guide_shots.tscn` (en tête du script). J7 au clavier, J8 creusé à la manette PS5.

| Capture | Contenu |
|---|---|
| `guide_j7_clavier_e0_carton1.png`, `guide_j8_ps5_e0_carton1.png` | Carton 1 sur le lointain du Refuge, « Échap : passer » / « Options : passer » |
| `guide_*_e1_bouger.png` | Invite au-dessus du héros, bulle de Vernelle |
| `guide_*_e2_sauter.png`, `guide_*_e3_descendre.png` | Planche J7 (« Bas + Espace : descendre ») ; gradin J8 (« Stick/flèches : redescendre du gradin ») |
| `guide_*_e5_attaquer.png`, `guide_*_e6_zone.png` | Pantin, « Carré : attaquer », « Triangle : attaque de zone » |
| `guide_*_e7_esquiver_invite.png`, `guide_*_e7_sac_telegraphe.png` | Potence et sac, télégraphe standard, « ! », bulle « Attention, ça part ! » |
| `guide_j7_clavier_e4_vernelle_dialogue.png` | Dialogue du guide de Vernelle |
| `guide_j7_clavier_pause_passer_le_guide.png` | Pause avec « Passer le guide » |
| `guide_*_e9_bulle_depart.png` | Bulle du départ (deux sorties, aucune mise en avant) |
| `guide_*_e8_source_renfort.png` | Route : invite « boire » agrandie à PV pleins |

## 6. Limites, points ouverts

- **Placeholder à faire dessiner (ChatGPT)** : la **potence et le sac lesté** (`scripts/guide/guide_bag.gd`, formes
  simples : poteau, bras, poulie, corde, sac 14 × 24 avec sangle) — prévoir une petite planche (repos, recul, balayage).
  Le pantin réutilise le mannequin existant (formes géométriques, sans planche lui non plus).
- `--no-guide` côté hôte : plus de limite (l'hôte arbitre quand même pour J2) ; hôte d'une version SANS guide : repli
  « E5–E7 non disponibles ici » après 3 s au Refuge.
- Coop **non jouée en réseau réel** avec le guide actif : les scénarios réseau tournent sans guide (non-régression) ; le
  chemin coop est vérifié hors ligne (deux héros dans la même arène, bit d'intention emballé/déballé, état du pantin
  appliqué à un pantin d'affichage). À vérifier par deux humains.
- E8 n'est renforcée que pendant l'expédition qui suit le guide (pas mémorisée au-delà, contrairement à §7 de la
  conception) ; la gorgée/prise « première fois » n'est pas sauvegardée.
- Sur une route où le héros est haut à l'écran (route B creusée), l'invite « boire » du HUD (préexistante, centre de
  l'écran) peut passer sur le héros ; le renfort E8 l'agrandit légèrement (14 px au lieu de 12).
- Courir à travers la zone du sac compte comme « sortie de zone » (conforme à la conception) : un joueur pressé valide
  E7 sans esquiver.
- `.godot/global_script_class_cache.cfg` complété à la main pour les 4 nouvelles classes (`godot --import` bloque sur
  cette VM) ; la CI réimporte.
- Non vérifié par un humain : ressenti, lisibilité réelle des bulles et invites sur grand écran, manette physique.

## 6 bis. Corrections de la revue croisée (ChatGPT, `roguelite-branches-audit-20261130-102825.md`)

| # | Constat | Correction | Test (suite_debut_guide) |
|---|---|---|---|
| 1 (maj.) | E0 bloquait le déplacement jusqu'à 12 s au Refuge | Cartons joués par le **menu, avant l'arène** ; rien ne retient le héros au Refuge. Coop : l'invité voit ses cartons avant de rejoindre | Départ rapide par le **lancement normal** (menu → cartons passés d'un appui → Refuge → sortie B) : solo 3,8 s, hôte 3,8 s ; invité : cartons avant de rejoindre |
| 2 (maj.) | Entrées d'E0 qui fuient | Les cartons consomment **toutes** les entrées (Tab, flèches…) ; l'entrée qui ferme le dernier carton est neutralisée **jusqu'à son relâchement** (aucun délai fixe) ; au menu, la fermeture de fenêtre reste au système | Tab / flèches sans effet ; attaque maintenue pour fermer → arrivée seulement au relâchement ; `auto_accept_quit` vrai |
| 3 (maj.) | Invité débutant sans pantin ni sac (hôte `--no-guide`) | Guide local (`local_enabled`) distinct de l'arbitrage : l'hôte compatible pose pantin et sac pour J2 même en `--no-guide`. Hôte ancien : après 3 s au Refuge sans pantin, E5–E7 « non disponibles ici » (ni invite, ni attente ; bulle du départ) | Hôte `--no-guide` + J2 guidé → accessoires ; hôte sans accessoires → E5–E7 non disponibles |
| 4 (moy.) | Sac : deux héros sur un balayage, poussée après « Passer », accessoires restants | Un seul héros armé (le plus proche) ; éligibilité revérifiée à l'impact ; accessoires retirés dès que plus personne n'est guidé | Deux héros → J1 seul armé, un seul résultat ; « Passer » pendant l'annonce → ni impact ni poussée ; retrait |
| 5 (moy.) | Nouvel invité héritant des gestes de l'ancien J2 | Compteurs de J2 effacés à la libération (réservation expirée) et à l'arrivée d'un **nouvel** invité ; conservés à la reconnexion du même invité | absent → revenu : conservés ; `remove_guest` / `spawn_guest` : remis à zéro |
| 6 (moy.) | E8 « prendre » ratée sur un remplacement ; relève non renforcée | Validée sur l'événement `RewardPedestal.taken` (hôte/solo) et sur tout changement d'équipement (invité, remplacement compris). Première relève coop : invite « Maintenir {interact} : relever » au-dessus du héros, jusqu'à la première relève réussie | remplacement de technique ; événement d'attribution ; relève renforcée puis terminée |
| 7 (faible) | Case « Début guidé » non resynchronisée | Resynchronisée à chaque ouverture du panneau, sans déclencher son action | case décochée à la réouverture, réglage inchangé |
| 8 (faible) | Bulle du départ perdue derrière la vasque | Près d'une porte, la bulle du départ passe en premier, la vasque en file | bulle du départ affichée, vasque en attente |

## 7. Résultats

Après les corrections de la revue croisée (code final) :
- Suite hors ligne complète : `RESULTAT : 1567 ok, 0 echec(s)` (1430 avant l'unité + 137 de `suite_debut_guide`).
- Suite ciblée : `RESULTAT : 137 ok, 0 echec(s)`.
- Suite réseau : `RÉSULTAT RÉSEAU : TOUT PASSE` (397 « NET ok », protocole 4 inchangé ; scénarios sans guide local).
- Note : avant les corrections, un passage complet avait montré un échec intermittent sans lien avec le guide
  (`suite_j8b_resume`, « introduction J8 : équipe à 520 px… », arène sans guide), non reproduit depuis (4 passages).

## 8. Fichiers

Nouveaux : `scripts/guide/{debut_guide,guide_bag,guide_cards,guide_texts}.gd`, `data/narration/guide.json`,
`tests/suite_debut_guide.gd`, `tests/guide_shots.{gd,tscn}`, `docs/media_debut_guide/`, ce rapport.
Modifiés : `scripts/arena/test_arena.gd` (création du guide, attribution E8, place J2 réattribuée), `scripts/core/game_settings.gd` (`guide_termine`),
`scripts/ui/input_hints.gd` (`{move}`, `{down}`, `fill`), `scripts/ui/hud.gd` (renfort E8, rappel du Refuge masqué
pendant le guide), `scripts/ui/pause_menu.gd`, `scripts/ui/options_panel.gd` (case resynchronisée), `scripts/ui/main_menu.gd` (cartons E0 avant l'arène),
`scripts/npc/npc_talk.gd` (dialogue du guide de Vernelle), `scripts/enemies/training_dummy.gd` (pantin du guide),
`scripts/heroes/hero.gd` (`is_dropping`), `scripts/heroes/hero_intent.gd` (`BIT_GUIDED`), `scripts/net/net_sync.gd`
(`guest_guided`), `tests/test_runner.gd`, `docs/JOURNAL_DECISIONS.md`.
