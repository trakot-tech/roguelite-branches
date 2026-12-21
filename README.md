# Roguelite Branches

Démo d’un roguelite d’action-plateforme en pixel art. Depuis le **Refuge**, explorez les **Puits oubliés**, les **Crêtes brisées** et la **Forêt engloutie**. Battez le Geôlier, le Souverain et l’Esprit dans la même expédition pour ouvrir la **Retenue** et affronter le Veilleur.

- **Sabreur** : combattant au katana.
- **Mage** : attaques à distance ; maintenez l’attaque pour un tir continu.
- **Faucheuse** : combattante à la faux, disponible à l’entraînement depuis le menu. Terminez sa quête pour la choisir au Refuge dans une partie normale.

## Jouer dans le navigateur (solo)

[Jouer à Roguelite Branches](https://trakot-tech.github.io/roguelite-branches/)

Le bouton **« Essayer Organica (solo, essai) »** ouvre directement le hall d’Organica. Explorez les salles, combattez les créatures et consultez la carte. L’essai reprend au hall et utilise sa propre sauvegarde, séparée de la partie normale. Le navigateur vous avertit si son stockage n’est pas persistant.

## Jouer sur PC (solo ou coop à deux)

Les versions Windows et Linux sont dans les [Releases](https://github.com/trakot-tech/roguelite-branches/releases). Un joueur héberge et l’autre rejoint par adresse IP. En coop, les deux héros doivent être debout à la même porte ou au même repère pour partir ensemble. Un joueur peut relever son partenaire à terre. Le jeu par Internet requiert l’accès au port UDP 24570 de l’hôte ; ce mode n’a pas encore été vérifié avec des joueurs sur Internet.

## Commandes (modifiables dans Options → Commandes)

| Action | Clavier | Manette |
|---|---|---|
| Se déplacer | flèches ou ZQSD | stick / croix |
| Sauter (bas + saut : descendre) | Espace | A / Croix |
| Attaque légère (Mage : maintenir pour un tir continu) | J ou X | X / Carré |
| Attaque lourde (maintenir pour charger) | I | Y / Triangle |
| Défense | U | LT / L2 |
| Technique / ultime | O / P | Stick gauche / droit (clic) |
| Attaque de zone (avec recharge) | K ou C | B / Rond |
| Esquive | L, V ou Maj | RB / R1 |
| Prendre, boire, relever (maintenir) | E | LB |
| Changer de héros (au Refuge) | Tab | Pause → Changer de héros |
| Pause | Échap | Start / Options |
| Aide des commandes / plein écran | F1 / F11 | Aide depuis la pause |

## Accessibilité

Les touches clavier et manette sont modifiables. Les options permettent aussi de régler les secousses et flashs (normal, réduit ou désactivé), d'activer une aide aux daltoniens (le danger passe en jaune avec des hachures) et d'agrandir le texte.

## État du projet

- C’est une **démo**, pas le jeu complet. Certains essais ont une sauvegarde séparée ; les réglages de combat expérimentaux ne sont pas des règles de toutes les parties.
- Les visuels et les sons restent **provisoires**. Les héros et ennemis sont générés par `tools/gen_sprites.py`. Les décors, accessoires et l'écran titre sont des illustrations originales créées avec la génération d'images de ChatGPT, puis converties en pixel art par `tools/gen_environment.py` et `tools/gen_props.py` (charte : `art/environment/STYLE.md`). Les sons sont synthétisés par le jeu au démarrage.
- Des vérifications automatisées couvrent le solo et la coop avec deux instances. Elles ne remplacent pas des sessions de jeu humaines pour juger la prise en main, l’équilibre et la coop sur Internet.

## Développement

- Moteur : **Godot 4.7.2**, rendu Compatibilité, résolution interne 640×360 à l'échelle entière.
- Tests : `godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn` (code de sortie 0 si tout passe) et `bash tools/run_net_tests.sh` pour le réseau.
- La version navigateur est exportée et publiée automatiquement par `.github/workflows/pages.yml` à chaque mise à jour de `main`.
- Les captures et vidéos des jalons J1 à J8 citées dans les rapports ne sont pas incluses dans ce dépôt (poids) ; seules celles de la V1 le sont (`docs/media_v1/`).
- Conception : `docs/cahier/` (cahier des charges) et `docs/JOURNAL_DECISIONS.md`. Dans ce journal, les décisions marquées [V] ont été validées par l'auteur ; celles marquées [D] ont été déléguées aux agents de développement.

## Licence

Le code est sous licence **MIT** (`LICENSE`), et les visuels de `art/` sont sous licence **CC BY 4.0** (`art/LICENSE.md`). Les crédits et la licence du moteur Godot sont dans `CREDITS.md`.

Ce projet a été développé avec l'aide de Claude (Anthropic) et de ChatGPT (OpenAI).
