# Rapport J1-b — premier ennemi, boss provisoire, tests en situation

Date : 2026-11-20 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J1b_2026-11-20/`.
Périmètre respecté : aucun élément de J2 (pas de refuge, graphe, factions, reliques, réseau). Graphismes 100 % provisoires.

## 1. Défauts J1-a corrigés
| Défaut | Correction | Preuve |
|---|---|---|
| Chiffres de dégâts superposés | Chaque chiffre prend une case libre (4 cases, décalage vertical + alternance) | test « 4 chiffres simultanés sans chevauchement » |
| Aide qui recouvrait le sol | Aide en panneau en haut, repliée seule après 12 s, F1 pour l'afficher | test « aucun élément de HUD sous y = 300 » |

## 2. Contenu J1-b
- **Ennemi de base** (nom de travail, aucune faction) : patrouille, poursuite, frappe frontale télégraphiée 0,5 s (zone rouge qui se remplit + « ! »), récupération 0,6 s punissable, étourdissement par poise. Pas de dégâts de contact [P].
- **Boss provisoire** (n'est aucun des deux chefs du cahier, prévus en J4) — 800 PV, phase 2 à 50 % :
  - *Charge* (0,75 s) : couloir au sol montré, posture basse 30 px → se saute (saut 66 px), s'esquive à travers, ou s'évite sur plateforme ; s'arrête net au bout du couloir.
  - *Frappe au sol* (0,85 s) : zone + flèches ; deux ondes naissent sous les flèches → sortir de la zone puis sauter l'onde.
  - *Salve* (0,65 s) : orbes lancés d'au-dessus de la tête vers des marques au sol figées au début du télégraphe (3 puis 5 en phase 2).
  - Phase 2 : récupérations −30 %, salve plus large ; **durées de télégraphe inchangées**.
- **Arène de test** : 1/2/3 (Start manette) = mannequins / 4 ennemis / boss. Tab = changer de héros (refusé à terre). Réapparition auto.
- **Héros** : prise de coup (recul, 0,25 s sans contrôle, 0,7 s d'invulnérabilité), mort, descente des plateformes (bas + saut).

## 3. Tests exécutés (réellement)
| Commande | Résultat |
|---|---|
| `--headless --import` | 0 erreur |
| `--headless --fixed-fps 60 res://tests/test_runner.tscn` | **142 ok / 0 échec** (59 J1-a + 83 J1-b) |
| `--headless --fixed-fps 60 res://tests/balance_report.tscn` | **CONFORME** — voir `J1b_EQUILIBRAGE.md` (48 combats complets + test de déterminisme) |
| `--resolution 1280x720 --write-movie … res://tests/combat_demo.tscn` | vidéo `media_j1b_final/demo_combat_j1b.avi` (~47 s, 25,6 Mo, MJPEG) + 15 captures automatiques |

Les tests J1-b sont **en situation** (scènes, physique et collisions réelles, commandes simulées image par image) : plateformes (traversée, pose, descente, accessibilité de chaque plateforme des arènes), murs, collisions héros/ennemis, enchaînements (tampon d'attaque, annulation par esquive et par zone, mitraillage), invulnérabilités (esquive, après coup, une frame ne protège pas de toute une attaque), coups ennemis, contrats de bord (2 px hors zone = intact, 2 px dedans = touché), orbes tombant sur leurs marques, règles de choix d'attaque du boss (déterminisme, jamais 3 fois la même), étourdissements, mort/réapparition, outils de l'arène.

**Esquivabilité** : un bot qui ne voit que les télégraphes, réagit après 0,25 s et apprécie le timing à ±0,08 s évite chaque attaque du boss et l'ennemi au contact, avec les deux héros (0 dégât sur 3 essais par attaque et par héros).

## 4. Équilibrage Sabreur / Mage (bot, même pilotage)
Réflexe 0,25 s : ennemis — 13,3 s / 13,4 s (×1,01) ; boss — 35,6 s / 35,7 s (×1,00) ; 100 % de victoires des deux côtés. Profils distincts : Sabreur = dégâts au contact, onde puissante, étourdit vite ; Mage = distance, mitraillage, esquive orientable, zone retardée.
Évolution : un premier passage donnait le Mage **2,3× plus lent** contre le boss (il ne pouvait pas tirer en reculant) → ajout du *mitraillage* [P]. Après les corrections d'équité, le Mage devenait plus rapide **et** intouché (×1,56) → projectile 7→6, coup final du combo 14→16, onde 18→22 [T].

## 5. Revues effectuées
Deux revues indépendantes (agents en lecture seule : gameplay/équilibrage/lisibilité, architecture/qualité). Constats retenus et corrigés :
- **P0 équité** : une seule frame d'invulnérabilité immunisait contre toute une attaque → la cible n'est marquée touchée que si le coup passe.
- **P0 équité** : les ondes naissaient dans la zone qu'on venait de quitter → nées sous les flèches.
- Salve impossible à éviter en se déplaçant → refonte avec points d'impact marqués au sol ; nombre d'orbes figé au début du télégraphe ; plus de pointillés sous le sol.
- Esquive du Mage plus avantageuse (0,12 s) → 0,15 s, ~63 px, comme le Sabreur (~59 px).
- Étourdissement qui ne réarmait pas le délai d'attaque ; frappe au sol active sur une seule frame ; élan du boss après la charge (glissade de ~90 px hors couloir, trouvée par un nouveau test).
- Couleur de héros touché = couleur de danger → blanc ; « ! » qui chevauchait les plateformes ; palette provisoire (héros froids, ennemis bruns/violets, rouge réservé au danger).
- Arène : changer de héros à terre le ressuscitait ; changement de rencontre qui laissait d'anciens ennemis actifs une frame ; réapparition décomptée hors boucle physique.
- Ordre de simulation explicite (bot → héros → ennemis → projectiles), invulnérabilité avancée par le propriétaire, masque de plateforme nommé.
- Tests qui ne pouvaient pas échouer (télégraphe comparé à lui-même) → remplacés par des contrats de bord ; bot bruité ; graines qui varient vraiment les rencontres.

## 6. Restent ouverts
- **Ressenti non validé** : personne n'a joué. Bot ≠ humain (aucune erreur de manipulation, lecture parfaite des zones).
- Le bot ne prend quasiment aucun dégât (0 à 7 PV en moyenne) : les télégraphes sont peut-être **trop généreux** pour un humain entraîné, ou au contraire justes pour un débutant — seul un test humain le dira. Les combats contre l'ennemi de base ne discriminent pas les héros (0 dégât des deux côtés).
- Mage sur plateforme : charge/frappe/ondes ne l'atteignent pas, seule la salve le menace → possible « zone sûre » à vérifier en jeu (cahier 04 §2).
- Mage piloté à 70–160 px ; un joueur restant plus loin changerait la fréquence des attaques à distance.
- Déterminisme vérifié dans un même processus seulement. Identifiants réseau stables, état RNG sérialisable, attribution des dégâts par joueur : reportés à J5.
- Tests dépendants de 60 pas physiques/s (vérifié en prérequis). Allocations par image (filtres, requêtes de groupes) acceptables sur PC, à revoir si profilage.
- Ancien dossier `docs/media_j1b/` : captures d'avant corrections (ancienne palette), à supprimer manuellement si souhaité.

## 7. Validation humaine nécessaire
1. Prise en main clavier **et** manette des deux héros (ZQSD/AZERTY, Start/Select).
2. Lisibilité réelle des trois attaques du boss et de l'ennemi, en plein écran 1080p/1440p/4K.
3. Difficulté perçue : télégraphes trop longs/courts ? i-frames trop généreuses ?
4. Plaisir comparé Sabreur / Mage, mitraillage du Mage, descente des plateformes.
5. Sensation du saut (66 px), de l'esquive, du recul après coup.
