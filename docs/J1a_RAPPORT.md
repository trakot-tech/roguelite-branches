# Rapport J1-a — squelette + contrôleur de héros solo

Date : 2026-11-20 · Godot 4.7.2 · Périmètre : J1-a uniquement (pas d'ennemi IA, pas de boss, pas de réseau, pas de graphe).

## Réalisé
- **Projet Godot** `roguelite-branches/` : 640×360, stretch viewport + échelle entière, filtre nearest, snap pixel 2D, rendu Compatibilité. Fenêtre au plus grand multiple entier tenant dans 90 % de l'écran ; F11 = plein écran (×3 / ×4 / ×6 en 1080p / 1440p / 4K).
- **InputMap clavier + manette** (touches physiques : ZQSD sur AZERTY = WASD sur QWERTY). Régénérable par `tools/setup_input_map.gd`. Mapping [P].
- **Contrôleur commun** `Hero` : course, saut à hauteur variable, coyote time, tampon de saut, esquive avec invulnérabilité, une esquive aérienne par saut, tampon d'attaque. Entrée via `HeroIntent` (données) → pilotable par tests et, plus tard, par l'hôte.
- **Sabreur** [kit P, valeurs T] : combo 3 coups (8/9/14), attaque aérienne (10), onde tranchante 360° à recharge 4 s (18), dash horizontal.
- **Mage** [kit P, valeurs T] : projectile gratuit en tir maintenu (7, 0,2 s, visée diagonale), zone télégraphiée 0,18 s à recharge 4 s (20), esquive magique orientable 8 directions. Se déplace en tirant. Pas de mana.
- **Arène de test** (placeholders géométriques, aucun sprite) + 3 mannequins affichant dégâts et DPS 3 s.
- Combat par requêtes de forme instantanées (`Combat`), cibles via `receive_hit()` : résultat immédiat et déterministe.

## Choix [P] à valider plus tard
- `DisplayManager` est un **nœud de la scène d'arène**, pas un autoload (règle projet : pas d'autoload sans accord). À promouvoir en autoload quand il y aura plusieurs scènes — demande d'accord à ce moment.
- Police : police par défaut de Godot. Une police pixel art (avec licence) sera à choisir pour la DA.
- Parité Sabreur/Mage : mesures brutes seulement (voir tests). Le ressenti doit être jugé en jeu.

## Vérifications exécutées
| Commande | Résultat |
|---|---|
| `--headless --path . --import` | aucune erreur de parse / chargement |
| `--headless --path . --fixed-fps 60 res://tests/test_runner.tscn` | **59 ok, 0 échec**, code de sortie 0 |
| `--path . --fixed-fps 60 res://tests/screenshot_tour.tscn -- --out=…` (lancement réel) | 8 captures 640×360 agrandies ×3 dans `docs/captures_j1a/` ; seules erreurs : périphérique audio WASAPI indisponible (sans lien avec le jeu) |

Mesures relevées : saut 54 px (≈ 2 hauteurs de héros) pour les deux ; esquive 68 px Sabreur / 77 px Mage ; Mage avance de 57 px en 0,5 s en tirant.

## Non testé / limites
- **Prise en main réelle clavier et manette non testée** : aucune entrée humaine ni manette branchée pendant la session. Le mapping est vérifié par test (chaque action a clavier + manette) mais pas joué.
- Plein écran 1080p/1440p/4K et ajustement de fenêtre non observés sur écran réel (seul le rendu ×3 est capturé).
- Équilibrage : valeurs [T], aucune conclusion de parité.
- Petits défauts connus : chiffres de dégâts qui se chevauchent sur coups rapprochés ; la ligne d'aide du HUD recouvre la bande du sol.
