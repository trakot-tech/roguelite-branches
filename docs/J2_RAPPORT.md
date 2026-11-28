# Rapport J2 — coopération en ligne à deux joueurs (hôte autoritaire)

Date : 2026-11-20 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J2_2026-11-20/`.
Réorganisation validée par le joueur : J2 = coop (ex-J5), refuge/graphe → J3. Plan J0 et journal mis à jour. **J3 non commencé.**
Aucun sprite, aucune relique, faction, synergie ni boss définitif implémentés.

## 1. Architecture réseau
- **Hôte autoritaire** (ENet, API multijoueur haut niveau) : l'hôte simule tout — héros, ennemis, projectiles, dégâts, mise à terre, réanimation, victoire.
- **Invité = affichage** : aucune simulation de gameplay chez lui (vérifié par test). Il envoie ses intentions et affiche l'état de l'hôte → **aucune divergence de simulation possible par construction**. Coût : latence d'entrée ≈ un aller-retour réseau (pas de prédiction locale en J2) [P].
- **Intentions** : non fiables et ordonnées, 60/s, avec numéro de séquence ; les appuis sont des **compteurs cumulés** → un paquet perdu ne perd aucun appui, un paquet en retard est ignoré. Valeurs bornées, NaN/infini neutralisés.
- **Instantanés** : 60/s, non fiables ordonnés, ~1,3 Ko typique. Bannière et résultats de rencontre en **fiable, seulement quand ils changent**.
- **Connexion** : poignée de main (version, jeton, héros) ; pair muet déconnecté après 3 s ; 2 places ENet pour pouvoir refuser poliment et reprendre sa place ; détection de coupure ramenée à 2–5 s ; sans instantané pendant 3 s, l'invité considère l'hôte perdu.
- **Reconnexion** : jeton persistant (`user://net_token.txt`) ; place réservée 120 s ; un autre joueur est refusé pendant la réserve ; le même joueur reprend sa place même si l'ancienne connexion n'a pas encore expiré.
- **Solo intact** : le nœud réseau reste inactif ; nouveau menu (Solo / Héberger / Rejoindre).

## 2. Règles d'équipe (cahier [V])
- Deux héros indépendants, choisis par chaque joueur ; PV individuels ; caméra propre à chaque instance.
- PV à 0 → **à terre**. Un allié debout le relève en maintenant E (LB) 2 s **sans pouvoir bouger ni attaquer** ; un coup reçu interrompt et remet la jauge à zéro (risque réel). Relevé avec 30 % de PV et 1 s d'invulnérabilité [T].
- Tous les présents à terre → **défaite d'équipe**, et la rencontre est **rejouée entière** (ennemis compris).
- **Victoire d'un survivant créditée à toute l'équipe** (y compris à terre ou momentanément déconnecté). Crédit par joueur = fondation des futures récompenses individuelles (aucune récompense implémentée).
- Une rencontre résolue ne peut plus changer de résultat (pas de victoire après un wipe).
- **Fondations des synergies Sabreur–Mage** (non implémentées) : chaque coup porte l'auteur (`source_slot`) ; chaque ennemi mémorise le dernier coup de chaque joueur (`last_hit_by`).

## 3. Vigilance J1-b : plateforme du Mage
Constat par calcul puis par test : la salve passait **sous** un héros posté sur une plateforme → refuge total. Corrections : salve **en cloche** retombant sur des marques posées sur la surface de la cible (sol ou plateforme) ; le boss privilégie la salve contre une cible en hauteur, sans limite de répétition dans ce cas ; en coop, le boss **répartit ses attaques** (vise le joueur qu'il a le moins attaqué). Constat supplémentaire : debout sur une plateforme, le Mage tire au-dessus du boss → la position n'est **ni sûre ni offensive**.

## 4. Tests réellement exécutés
| Commande | Résultat |
|---|---|
| `--headless --import` | 0 erreur |
| `--headless --fixed-fps 60 res://tests/test_runner.tscn` | **199 ok / 0 échec** — 142 J1 (préservés) + 57 J2 hors réseau |
| `bash tools/run_net_tests.sh` — **vraies instances Godot séparées** (ENet, 127.0.0.1, temps réel) | **TOUT PASSE**, deux passes consécutives |
| `--headless --fixed-fps 60 res://tests/balance_report.tscn` (solo, après changements du boss) | CONFORME : ×1,01 ennemis, ×1,10 boss ; 100 % de victoires |
| Captures à deux fenêtres (hôte + invité, synchronisées par RPC) | `media_j2/` (8 images) |

**Scénarios à vraies instances** :
1. *Coop complète* (26/26) : connexion ; deux héros indépendants ; invité sans simulation locale ; caméra de l'invité sur son héros ; **déplacements simultanés** opposés ; héros qui se croisent sans se bloquer ; positions identiques chez l'invité (écart 0,00 px) ; **attaques simultanées** toutes comptées ; ennemi simulé par l'hôte qui blesse J2, PV identiques chez l'invité ; **mort et réanimation dans les deux sens** (J2 relève J1 par l'entrée réseau) ; équipe à terre, bannière synchronisée, réapparition ; changement de héros demandé par l'invité ; rafale de 6 demandes → un seul changement, aucun soin ; intention NaN neutralisée ; **victoire de J2 survivant créditée à J1 et J2** ; ~1 000 instantanés / intentions échangés.
2. *Déconnexion / intrus / reconnexion* (10/10, 4 instances) : départ détecté, héros conservé hors jeu, partie continue sans défaite, aucun ennemi ne vise l'absent, **intrus refusé** (« place réservée »), retour avec jeton, PV conservés, protection courte au retour.
3. *Perte brutale de l'hôte* : l'invité l'affiche et sort proprement.
4. *Plantage de l'invité (processus tué)* (7/7) : intention « maintenue » neutralisée en < 0,6 s ; relance immédiate → place reprise sans attendre l'expiration ; commandes acceptées ; toujours connecté après l'expiration de l'ancienne connexion.

**Hors réseau (57)** : intentions (compactage, pertes, retards, NaN, jetons), réanimation (portée, immobilité, interruption par coup ou mouvement), ennemis qui ignorent un héros à terre, défaite d'équipe et rencontre rejouée, boss achevé après le wipe ≠ victoire, **vraie victoire de survivant** (J2 seul contre le boss à PV pleins, 34 s, bot), invité absent (crédité, restitué), aller-retour complet d'un instantané (héros, télégraphes du boss, projectiles, disparitions), coups dans la même frame, une seule victoire pour deux coups mortels, plateforme solo et coop, changement de héros sans avantage, **situations défavorables** (héros passif vaincu par le boss, réflexes lents punis, encerclement).

## 5. Revues effectuées (agents en lecture seule)
Deux revues : architecture réseau / désynchronisation, gameplay coop / couverture de tests. Corrigé :
- **Réseau** : une seule place ENet (reconnexion bloquée, place squattable) ; intention figée après coupure ; changement de héros qui soignait et remettait les recharges ; NaN accepté ; instantané qui grossissait (résultats/bannière renvoyés 60/s) ; entrée fiable à 60/s ; aucun garde-fou côté invité ; jeton non validé ; pair remis à `null` ; touches actives chez un invité déconnecté ; signaux absents chez l'invité ; accès nul.
- **Gameplay** : victoire possible après une défaite et boss usé par les wipes ; double défaite à la déconnexion ; reconnexion qui téléportait (évasion / rapprochement du corps) ; Mage oublié par le boss en coop ; fenêtre sans danger sur plateforme (« jamais 3 fois la salve ») ; réanimation relancée en bougeant ; lisibilité (étiquette J1/J2 à terre, jauges, % de relève dans le HUD, touche E dans l'aide).
- **Tests** : assertions trop faibles ou tautologiques remplacées (coups simultanés exacts, protection au retour, plateforme, survivant en vrai combat).
- **Trouvé par les tests à instances réelles** : deux lancements identiques obtenaient le **même identifiant réseau** (générateur aléatoire non initialisé) → confusion entre relance et ancienne connexion ; corrigé et vérifié.

## 6. Points ouverts
- **Ressenti, difficulté réelle, latence perçue : non validés** (aucun humain n'a joué, ni en solo ni en coop). Tests en boucle locale uniquement : **jamais sur un vrai réseau Internet** (NAT, pertes, latence).
- Pas de prédiction locale : sur Internet, ~1 aller-retour de latence sur ses propres actions → à mesurer avant J3 ou à traiter plus tard [P].
- Débit ~75 Ko/s à 60 Hz, davantage avec beaucoup de projectiles (risque de fragmentation au-delà de ~1,4 Ko) ; passer à 30 Hz ou compacter si nécessaire.
- Méthode de connexion grand public (relais/NAT) : [O] du cahier, non traitée.
- Réanimations répétées sans limite (30 % de PV + 1 s d'invulnérabilité à chaque fois) : à juger en jeu.
- Victoire créditée à un invité déconnecté : choix [P] à confirmer.
- Statistiques de bots : indicatives seulement. Le Mage piloté par bot ne prend presque aucun dégât contre le boss ; seul un test humain dira si c'est un biais du bot.
- Pour J3 : changement de secteur annoncé en fiable avec accusé de réception, registre de types d'entités, persistance indexée par jeton (J6).

## 7. Validation humaine nécessaire
1. Partie coop réelle sur deux PC (LAN puis Internet) : latence ressentie, lisibilité, caméra.
2. Réanimation : durée, risque, intérêt ; réanimations répétées.
3. Boss en coop : répartition des attaques perçue comme juste ? Salve en cloche lisible ?
4. Menu : héberger / rejoindre par IP, messages d'erreur.
5. Solo : rien ne doit avoir changé à la prise en main (sauf changement de héros sans soin).
