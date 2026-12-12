# Roguelite Branches (prototype V1)

Roguelite d'action-plateforme en pixel art. Deux héros (le **Sabreur**, au katana, et le **Mage**, au grimoire) quittent un refuge par l'une de deux routes, traversent un carrefour où **deux communautés s'affrontent**, puis affrontent le chef du camp adverse dans son repaire. Votre premier coup au carrefour décide du camp que vous soutenez, sachant que ne frapper personne est aussi un choix. Le monde se souvient : réserves, rancunes et chefs reviennent d'une expédition à l'autre, et une première victoire de palier fait affleurer le surnaturel sur le chemin suivant.

## ▶ Jouer dans le navigateur

**https://trakot-tech.github.io/roguelite-branches/**

### Version d'essai : nouveaux combos et sensations de combat

Dans le navigateur, le combat est en essai. Ces changements ne sont pas encore dans les versions PC.

- **Combos à 4 coups** : appuyez 4 fois sur l'attaque pour enchaîner 4 coups, le dernier plus fort. Ça marche avec les 3 héros.
- **Coup léger puis 2 lourds** (Sabreur et Faucheuse) : un coup léger, puis 2 fois l'attaque lourde (touche I par défaut).
- **Finisseur** : après 3 coups légers, l'attaque lourde termine le combo, si votre héros a une voie active.
- **Lourde gardée** : une attaque lourde appuyée un peu trop tôt part quand même à la fin du coup en cours.
- **Petit pas en avant** : le Sabreur et la Faucheuse avancent un peu en frappant. Ils ne passent jamais un mur et ne tombent jamais dans le vide.
- **Bêtes plus malignes** : le rat géant, le loup et le sanglier attaquent chacun leur tour. Pendant qu'ils attendent, ils vous prennent en tenaille au lieu de rester plantés.

Vos retours sur ces sensations sont les bienvenus.

### Essai : Organica, la région vivante

Dans le menu du navigateur, le bouton **« Essayer Organica (solo, essai) »** mène tout droit dans le hall d'Organica, sans finir le reste du jeu.

- **Ce qu'on peut faire** : passer les portes, explorer des salles qui changent à chaque essai, combattre les monstres d'Organica et consulter la carte. En quittant, on garde l'avancée de l'essai, et on reprend dans le hall d'Organica.
- **Ce qui n'est pas encore là** : le boss d'Organica et les fins. Les monstres utilisent des dessins provisoires.
- **Difficulté** : Organica est prévue pour la fin d'une expédition. Avec un héros neuf, elle peut être rude : dites-nous si vous mourez trop vite.
- **Sauvegarde à part** : l'essai a son propre dossier. Votre partie normale n'est jamais touchée.

La version navigateur se joue **en solo**. La coop en ligne à deux, avec un hôte et un invité, existe dans le projet mais n'est pas disponible dans un navigateur. Les sauvegardes restent dans le navigateur, sauf en navigation privée, qui les efface : un message vous prévient dans ce cas.

## 💾 Version PC (coop en ligne à deux)

Les versions **Windows** et **Linux** sont dans les [Releases](https://github.com/trakot-tech/roguelite-branches/releases). Elles permettent de jouer en solo ou en **coop à deux** : un joueur héberge la partie et l'autre la rejoint avec son adresse IP. Par Internet, l'hôte doit ouvrir le port du jeu sur sa box. Le jeu par Internet n'a pas encore été vérifié par des joueurs.

## Commandes (modifiables dans Options → Commandes)

| Action | Clavier | Manette |
|---|---|---|
| Se déplacer | flèches ou ZQSD | stick / croix |
| Sauter (bas + saut : descendre) | Espace | A |
| Attaque (Mage : maintenir pour un tir continu) | J ou X | X |
| Attaque de zone (avec recharge) | K ou C | Y |
| Esquive | L, V ou Maj | B ou RB |
| Prendre, boire, relever (maintenir) | E | LB |
| Changer de héros (au refuge) | Tab | Select |
| Pause / aide / plein écran | Échap / F1 / F11 | Start |

## Accessibilité

Les touches clavier et manette sont modifiables. Les options permettent aussi de régler les secousses et flashs (normal, réduit ou désactivé), d'activer une aide aux daltoniens (le danger passe en jaune avec des hachures) et d'agrandir le texte.

## État du projet

- C'est un **prototype** : le premier palier de la première région. Le retour au refuge marque la fin du contenu disponible, sans fausse « victoire finale ».
- Les visuels et les sons restent **provisoires**. Les héros et ennemis sont générés par `tools/gen_sprites.py`. Les décors, accessoires et l'écran titre sont des illustrations originales créées avec la génération d'images de ChatGPT, puis converties en pixel art par `tools/gen_environment.py` et `tools/gen_props.py` (charte : `art/environment/STYLE.md`). Les sons sont synthétisés par le jeu au démarrage.
- **Tests** : 875 vérifications automatisées hors ligne, plus 22 scénarios réseau à deux instances (voir `docs/RECETTE_V1.md`). Le ressenti, l'équilibre réel des deux héros et la coop sur de vrais réseaux restent à juger par des joueurs (`docs/TESTS_HUMAINS_RESTANTS.md`).

## Développement

- Moteur : **Godot 4.7.2**, rendu Compatibilité, résolution interne 640×360 à l'échelle entière.
- Tests : `godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn` (code de sortie 0 si tout passe) et `bash tools/run_net_tests.sh` pour le réseau.
- La version navigateur est exportée et publiée automatiquement par `.github/workflows/pages.yml` à chaque mise à jour de `main`.
- Les captures et vidéos des jalons J1 à J8 citées dans les rapports ne sont pas incluses dans ce dépôt (poids) ; seules celles de la V1 le sont (`docs/media_v1/`).
- Conception : `docs/cahier/` (cahier des charges) et `docs/JOURNAL_DECISIONS.md`. Dans ce journal, les décisions marquées [V] ont été validées par l'auteur ; celles marquées [D] ont été déléguées aux agents de développement.

## Licence

Le code est sous licence **MIT** (`LICENSE`), et les visuels de `art/` sont sous licence **CC BY 4.0** (`art/LICENSE.md`). Les crédits et la licence du moteur Godot sont dans `CREDITS.md`.

Ce projet a été développé avec l'aide de Claude (Anthropic) et de ChatGPT (OpenAI).
