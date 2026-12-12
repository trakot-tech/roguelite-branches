# Organica — lot 6 : hostilité et premier cœur

Écrit par Claude seul le 06/12, pendant la pause de ChatGPT. ChatGPT le relira le 11/12, à la demande du joueur.

## Ce qui est fait (essai, rien n'est visible dans le jeu public)

- `scripts/run/organica_hostility.gd` : 4 niveaux d'hostilité, Dormance, Irritation, Agression et Agonie. Le niveau dépend seulement du nombre de cœurs détruits, pour qu'aucun seuil ne puisse être sauté.
  - 3 cœurs : Dormance, puis Irritation, puis Agonie.
  - 4 cœurs : Dormance, Irritation, Agression, puis Agonie.
  - 5 cœurs : Dormance, Dormance, Irritation, Agression, puis Agonie.
  - L'Agonie arrive toujours quand il ne reste qu'un cœur.
  - Chaque niveau a ses multiplicateurs de PV et de dégâts (proposition B du cahier), qui ne se cumulent pas. Une phrase d'ambiance est prévue quand le niveau monte. Aucun chiffre n'est affiché au joueur.
- `organica_state.gd` : ajout de `heart_total()`, `destroyed_count()`, `hostility()` et `final_room()`. Un cœur compte comme détruit dès son annonce. Après le dernier cœur, `final_room()` donne la salle où ouvrir le combat final (HRT-02). L'ancien garde-fou empêche toujours une double destruction.
- `scripts/enemies/organica_heart.gd` : le premier cœur, le cœur musculaire.
  - Il reprend les gestes déjà testés de l'Esprit : une contraction au contact, qu'on peut sauter, et des ondes qui jaillissent du sol plus loin.
  - Après la mi-vie, il reste exposé un moment après chaque série.
  - Ses PV et ses dégâts suivent l'hostilité. Sa conséquence après destruction, les « effondrements », sera appliquée au lot 7.
  - Il n'a pas encore de dessin : son corps est tracé à la main.

## Tests (`tests/suite_organica_lot6.gd`)

- Les niveaux d'hostilité pour 3, 4 et 5 cœurs.
- Les multiplicateurs, et la phrase d'ambiance, qui ne s'affiche que quand le niveau monte.
- Une expédition complète par nombre de cœurs. Les cœurs sont détruits un par un, avec une contraction entre chaque. On vérifie :
  - qu'il y a un niveau par cœur et qu'aucun n'est sauté ;
  - qu'un cœur ne peut pas être détruit deux fois ;
  - que l'Agonie arrive quand il reste un cœur ;
  - que le combat final s'ouvre dans la salle du dernier cœur.
- Le cœur musculaire : réglage, PV et dégâts selon le niveau, contraction annoncée qui touche une seule fois, et choix de l'attaque selon la distance.

## Reste à faire

- Le lot 5, l'essai du jeu à 2 en salles séparées : il demande le réseau, il viendra après.
- Les 6 autres cœurs au lot 7, avec leurs conséquences.
- Les monstres qui suivent l'hostilité au lot 8.
