# Unité PNJ : les cinq PNJ en jeu, avec leurs dialogues

Branche `pnj-integration` (non fusionnée). Demande du joueur [V] du 30/11 : lore, PNJ avec sprite et planche
d'animation, début guidé. Cette unité couvre **les PNJ et leurs dialogues** ; le début guidé (`DEBUT_GUIDE.md`)
est l'unité suivante. Décisions de l'intégration : **[D]** (journal du 30/11).

## 1. Ce qui est en jeu

| PNJ | Lieu | J7 (pieds) | J8 (pieds) | Gestes |
|---|---|---|---|---|
| Vernelle | Refuge | (560, 320) sol | (560, 320) sol de la nef | repos, parole, coups de canne (attente, routes, pierre) |
| Cabre | Refuge, près de la sortie B | (820, 320) sol, luge derrière lui | (820, 320) | repos, parole, encoches (attente, échecs) |
| Tracelin | Refuge tant que le surnaturel n'est pas vu ; ensuite entrée de la route qui porte une manifestation | (230, 320) au **pied** de la plateforme du milieu | (230, 208) sur le gradin creusé | marche lente (±18 px), se fige |
| Nève | Entrée de la route A | (192, 320) | 43 cartes sur 48 : 80 à 150 px après l'entrée ; 5 cartes : derrière le point d'arrivée, contre la paroi | repos assise, parole, moquerie |
| Lisandre | Entrée de la route B | (192, 320) | 48/48 : ~170 px après l'entrée | repos, parole, inspection, bras croisés (répliques hostiles) |

- **Acteur** (`scripts/npc/npc_actor.gd`) : `AnimatedSprite2D` construit depuis la planche (cases 96 × 64, pivot (48, 56),
  rangées, nombres d'images, cadences et boucles de `art/npcs/NPCS.md`, recopiés dans `scripts/npc/npc_defs.gd`).
  Repos par défaut, « parole » pendant la boîte, se tourne vers le héros qui lui parle, réaction propre quand la
  réplique en prévoit une (champ `reaction` du JSON), geste d'attente toutes les 5 à 9 s.
- **Intouchable** : aucun `CollisionObject2D`, aucun groupe de combat (`threats`, `enemies`, `faction_units`, `heroes`) ;
  les coups le traversent ; il n'est jamais une `FactionUnit`, donc `ConflictDirector` ne le voit pas (testé au carrefour :
  90 images d'attaque sur un PNJ, camp toujours « indécis », 0 coup compté).
- **Placement** (`scripts/npc/npc_placer.gd`) : pieds sur le dessus d'une masse **pleine** (grille J8 ou rectangles
  pleins J7 ; jamais une plateforme traversable), 10 px d'appui de chaque côté, 48 px libres au-dessus ; à 56 px au moins
  de toute sortie et du point d'arrivée, à 48 px des ronces, loin des sources et trouvailles, et assez loin des ennemis
  pour qu'un héros qui lui parle (28 px) ne soit pas repéré : grunts |dx| ≥ 270 (détection 190 + patrouille 50 + 28) sauf
  plus de 60 px de dénivelé, lanceurs |dx| ≥ 330 ou |dy| ≥ 160. Repli si le premier ennemi est trop près de l'entrée :
  **derrière** le point d'arrivée, contre la paroi (à 20 px de l'arrivée, hors du passage) — 5 cartes A sur 48 ; sur 2
  d'entre elles (a1/12, a1/41) l'équipe est déjà à portée du premier grunt dès son arrivée, Nève y est donc posée derrière
  l'arrivée sans garantie de distance (pas pire que l'arrivée elle-même).
- **Coop** : les PNJ sont des entités répliquées (`npc` ajouté à `NetSync.ENTITY_REGISTRY` ; **PROTOCOL passé à 4**,
  voir §5). L'hôte choisit les répliques et les transmet (indices) ; l'invité voit les mêmes PNJ aux mêmes places et
  peut leur parler : boîte locale chez lui, ses commandes ne partent plus vers l'hôte tant qu'elle est ouverte.

## 2. Conversation

- Invite « `E : parler` » / « `LB : parler` » / « `L1 : parler` » (`InputHints.key(&"interact")`) au-dessus du PNJ
  quand le héros local est à moins de 28 px (40 px en hauteur).
- **Un seul propriétaire par geste** sur interagir : relâché en 0,3 s au plus (compté en images physiques) = parler ;
  au-delà = prendre / boire / relever, le dialogue ne s'ouvre jamais. Pression et relâchement sont mémorisés par
  **événements** : un appui très bref (pression et relâchement dans la même image) n'est pas perdu. À côté d'un PNJ et
  d'un allié à terre : le maintien relève l'allié ; l'appui court ouvre le dialogue et annule la relève à peine
  commencée (jauge remise à zéro, comme tout relâchement).
- **Ouverture seulement héros au sol et libre** (ni en l'air, ni en esquive, ni en attaque, ni sous un coup).
- Boîte en bas d'écran (`scripts/ui/dialogue_box.gd`, calque au-dessus du HUD) : portrait 48 × 48 encadré, nom, 1 à 3
  lignes, invite « E : suite » puis « E : fermer ». **[D] Elle ne cache jamais ceux qui parlent** : sur sol plat la caméra
  est en butée et les personnages sont dans la bande du bas (y 283–320 à l'écran) ; la boîte remonte alors juste
  au-dessus de leurs têtes (refuge : y 175–270), et le HUD masque ses consignes centrales tant qu'elle est ouverte. Sur
  les cartes où le héros est plus haut à l'écran (route B creusée), elle reste en bas. Suite : interagir, accept, saut ou attaque. Fermeture : après la
  dernière boîte, Échap / Rond (sans ouvrir la pause), en s'éloignant de plus de 64 px, à terre, au changement de secteur.
- **Le jeu ne se met pas en pause** ; le héros qui parle est **réellement immobilisé** dans la simulation
  (`Hero.step`) : intentions ignorées, tampons de saut et d'attaque vidés, vitesse horizontale à zéro (arrêt net même
  en pleine course), gravité conservée. Hôte/solo : `Hero.dialogue_lock`. Invité : il ne lit plus ses périphériques et
  envoie un drapeau « en conversation » (bit 128 des intentions, même paquet de 4 valeurs) ; **l'hôte applique la même
  immobilisation au héros de l'invité dans SA simulation** (même poussé), la prédiction de l'invité aussi.
- Les commandes reviennent quand **toutes** les touches de suite et de fermeture sont relâchées (interagir, accept,
  saut, attaque, ui_cancel, esquive, zone) : Rond (= ui_cancel et esquive sur manette) ferme la boîte sans esquiver,
  Échap la ferme sans ouvrir la pause ; côté invité, rien n'est lu ni envoyé avant ce relâchement.
- **Mesure du texte** avec la police réelle du jeu à la taille courante : en texte normal (14 px) la ligne la plus large
  fait 411 px pour 550 disponibles ; en **texte agrandi** (18 px) 527 / 550 px : aucune ligne n'est recoupée. Si une
  réplique future dépassait, elle serait coupée aux espaces et répartie en pages de 3 lignes (code en place, testé par
  la suite). Boîte : 624 × 95 px (normal) ou 624 × 118 px (agrandi), entièrement dans 640 × 360.

## 3. Répliques et conditions

- `data/narration/pnj.json` : 69 répliques, 75 boîtes, transposées **fidèlement** de `PNJ.md` par script (id, pnj,
  quand, priorite, une_fois, texte) + `reaction` (geste). Format écran vérifié : ≤ 3 lignes de ≤ 60 caractères.
- `scripts/npc/npc_lines.gd` lit les conditions dans l'état **déjà sauvegardé** (`WorldState`) :

| Clé | Source |
|---|---|
| `premiere`, `exp` | `expeditions_started - 1` (au refuge, l'expédition qui commence est déjà comptée) |
| `dernier_retour` | dernière entrée de `expedition_log` (`fin_contenu` = victoire ; `retour` = retour au refuge sans chef vaincu, ne déclenche aucune réplique d'issue) |
| `echecs` | nombre d'`echec` dans `expedition_log` (12 au plus) ; remplace `{echecs}` |
| `dernier_camp`, `dernier_vainqueur`, `dernier_attaquant` | `history[-1]` |
| `dernier_cause` | `ConflictState.alignment_cause` gardé **en mémoire** par l'arène à la fin de l'expédition ; après relance du jeu, déduit : soutenir les défenseurs = engagement ; soutenir les assaillants sans aucune rancœur des défenseurs = inaction |
| `paliers`, `chef_*_vaincu`, `rancoeur_*`, `dette_*`, `eau_*`, `surnaturel_vu` | `tier_boss_defeats`, `chief_defeats`, `relations`, `factions`, `supernatural_intro_seen` |
| `coop` | deux héros dans la partie |

- Sélection (PNJ.md §1) : à l'arrivée dans le secteur, priorité la plus haute (égalité : première du fichier) ;
  reparler pendant la visite : `*.repete` si elle existe, sinon les répliques d'ambiance dans un ordre tiré de la graine
  du monde et de l'expédition (identique chez l'invité : c'est l'hôte qui choisit).
- **Repli « sans une_fois »** (aucun champ ajouté à la sauvegarde) : une réplique `une_fois` n'est retenue qu'à **sa
  première occasion**, déduite de données existantes : `exp_min: k` → exactement k expéditions ; `surnaturel_vu` →
  l'introduction a été vue pendant l'expédition précédente (`witness_log[0]`) ; `chef_X_vaincu_min` → **première**
  défaite du chef X (`chief_defeats` égal au seuil), survenue à l'expédition précédente (`expedition_log`) : les
  répliques de Lisandre et de Nève sur un chef ne reviennent pas à sa 2e défaite. **Limite** : la lecture elle-même
  n'est pas sauvegardée ; après une reprise (ou un retour dans le secteur) dans la même fenêtre, la réplique peut être
  redite une fois. Sans cela, « Le sol a changé sous tes pieds ? » serait redit à
  chaque visite pour toujours. Les autres `une_fois` dépendent déjà de la dernière issue.

## 4. Vérifications

- Suite hors ligne complète : `RESULTAT : 1430 ok, 0 echec(s)` (1304 avant l'unité + 126 nouvelles), après corrections de la revue croisée.
- Suite ciblée `tests/suite_pnj.gd` : `RESULTAT : 126 ok, 0 echec(s)` — protocole 4, ouverture refusée en l'air et en esquive, arrêt net en pleine course avec tampons vidés, héros de l'invité immobilisé par le drapeau réseau dans la simulation de l'hôte, événements réels (appui très bref dans une seule image, Rond qui ferme sans esquive, Échap sans pause), PNJ + allié à terre (maintien = relève, appui court = dialogue), 2e défaite d'un chef sans réplique « une fois » ; planches et dimensions, animations, appui à y = 56, 69 répliques
  et format, conditions comprises, choix des répliques (1re rencontre, victoire, « une fois » non répétée, défaite seul
  et en coop, 3e échec, chaque camp, inaction déduite, surnaturel frais puis non), mesures du texte (normal et agrandi),
  **les 96 cartes du réservoir** (Nève et Lisandre posées), placement en jeu J7 et J8 (physique réelle : sol plein sous
  les pieds, aucune plateforme), marche de Tracelin, Tracelin sur la route de la manifestation, intouchable au carrefour,
  conversation (invite clavier / PS5 / Xbox, appui maintenu sans effet, ouverture, portrait, PNJ tourné et parlant,
  boîte qui ne cache ni le PNJ ni le héros, héros immobile, saut sans saut, fermeture, commandes rendues au relâchement, reprise « repete », Échap sans pause,
  texte agrandi, éloignement).
- Suite réseau : `RÉSULTAT RÉSEAU : TOUT PASSE` (397 vérifications « NET ok », 0 échec, aucune erreur moteur), dont trois scénarios nouveaux (35 refuge J7, 36 refuge creusé J8, 37 invité protocole 3 refusé) : l'invité voit les
  3 PNJ aux mêmes places avec les mêmes répliques, voit l'invite, ouvre SA boîte (Vernelle, accueil), n'envoie plus de
  commandes, rien ne s'ouvre chez l'hôte qui continue de jouer, l'hôte reçoit le drapeau de conversation et garde le
  héros de l'invité immobile même poussé, la boîte se ferme et les commandes reviennent ; fermeture par Rond (vrai
  événement manette chez l'invité) sans aucune esquive chez l'hôte.
- Captures (`docs/media_pnj/`, rendu réel sous X virtuel, ×2) : voir §6.

## 5. Points ouverts, limites

- **PROTOCOL réseau passé de 3 à 4** (revue croisée ChatGPT) : entité `npc` et drapeau de conversation. Un invité de
  la version précédente (protocole 3) est refusé proprement par l'hôte (« Version incompatible », scénario 37) ; dans
  l'autre sens, un hôte de la version précédente refuse tout protocole différent de 3 (même contrôle, non rejoué ici
  faute de binaire de l'ancienne version).
- `godot --import` bloque sur cette VM : les `.import` des 11 PNG utilisés ont été écrits sur le modèle de
  `terrain_j8.png.import` (sans mipmaps), et les textures importées locales fabriquées à l'identique du format Godot
  (en-tête GST2 + PNG) pour pouvoir tester ; la CI réimporte. `art/npcs/_sources/` est exclu de l'import (`.gdignore`,
  comme `art/props/_sources`). Repli de chargement : PNG brut si la texture importée manque.
- Export Web non relancé ici (pas de thread ajouté ; le JSON est chargé comme ressource `JSON`, inclus par l'export
  « all_resources ») : à confirmer par la CI de publication.
- Non vérifié par un humain : lisibilité réelle de la boîte sur grand écran, ressenti de l'appui court, manette physique.
- Tracelin « sur la route de la manifestation » : s'il ne trouve pas de place sûre sur cette route (5 cartes A sur 48),
  il n'apparaît nulle part pendant cette expédition (il n'est pas non plus au refuge). Sur ces mêmes 5 cartes, Nève est
  derrière le point d'arrivée.
- Le petit « ! » / « … » au-dessus des PNJ proposé par PNJ.md §8 n'est pas fait. L'aide F1 dit toujours « E : prendre /
  relever » (texte du HUD, hors périmètre).
- Les phénomènes surnaturels peuvent changer la consistance de certains appuis : les PNJ sont posés sur le sol plein de
  la carte, pas sur les appuis d'empreinte ; non testé avec un affleurement actif à l'entrée.

## 6. Captures

Rendu réel (OpenGL sous X virtuel), ×2 : `tests/pnj_shots.tscn` (commande en tête du script).

| Capture | Contenu |
|---|---|
| `docs/media_pnj/pnj_dialogue_clavier_vernelle.png` | Refuge J7, 1re rencontre : boîte remontée au-dessus des personnages, portrait, « E : suite » |
| `docs/media_pnj/pnj_dialogue_texte_agrandi_cabre.png` | Même boîte en texte agrandi (18 px), Cabre et sa luge visibles dessous |
| `docs/media_pnj/pnj_dialogue_manette_ps5_lisandre.png` | Route B creusée (J8), manette PS5 : « L1 : suite », boîte en bas |
| `docs/media_pnj/pnj_j8_refuge_vernelle_cabre.png` | Refuge creusé : Vernelle et Cabre (luge) au sol |
| `docs/media_pnj/pnj_j8_refuge_tracelin.png`, `pnj_j7_refuge_tracelin.png` | Tracelin sur le gradin creusé (J8), au pied de la plateforme (J7) |
| `docs/media_pnj/pnj_j7_refuge_vernelle_cabre.png` | Refuge J7 |
| `docs/media_pnj/pnj_j7_a1_neve.png`, `pnj_j8_a1_neve.png` | Nève à l'entrée de la route A |
| `docs/media_pnj/pnj_j7_b1_lisandre.png`, `pnj_j8_b1_lisandre.png` | Lisandre à l'entrée de la route B |

## 7. Fichiers

Nouveaux : `scripts/npc/{npc_defs,npc_placer,npc_lines,npc_actor,npc_talk}.gd`, `scripts/ui/dialogue_box.gd`,
`data/narration/pnj.json`, `tests/suite_pnj.gd`, `tests/pnj_shots.{gd,tscn}`, `art/npcs/*/*.png.import`,
`art/npcs/_sources/.gdignore`, `docs/media_pnj/`.
Modifiés : `scripts/ui/hud.gd` (consignes centrales masquées sous la boîte), `scripts/arena/test_arena.gd` (création des PNJ, contrôleur de conversation, cause du camp en mémoire),
`scripts/heroes/hero.gd` (`dialogue_lock`), `scripts/net/net_sync.gd` (registre : `npc`), `tests/test_runner.gd`,
`tests/net_test_driver.gd` (scénario `pnj`), `tools/run_net_tests.sh` (scénarios 35 et 36), `docs/JOURNAL_DECISIONS.md`.
