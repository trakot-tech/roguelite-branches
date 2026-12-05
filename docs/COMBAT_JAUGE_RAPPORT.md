# Combat V4 · Lot 9 · Jauge d’ultime

Le Sabreur (Tempête de lames), le Mage (Pluie d’étoiles) et la Faucheuse (Légion spectrale) passent par `Hero.try_ultimate`. Le kit lance l’action, puis `ultimate_cd` démarre avec une base de 20 s modulée par `cd_factor()`. Avant ce lot, seule la Faucheuse disposait d’une jauge de combat, celle des âmes.

La nouvelle jauge commence à zéro à l’initialisation des données du héros. Elle gagne un point par PV réellement retiré et 20 points supplémentaires pour le coup fatal admissible, jusqu’à 100. Avec 60 PV pour un fantassin, il faut ainsi plus d’une élimination ordinaire à partir de zéro. Ces valeurs sont provisoires pour la première mesure. La prime revient à la place du dernier coup admissible qui tue, même si d’autres joueurs ont contribué. Un coup fatal exclu ne transfère sa prime à personne.

L’hôte crédite la place indiquée par `DamageInfo.source_slot` dans `Enemy.receive_hit`, après les réductions et après acceptation par `Health`, avant les effets en chaîne. Les projectiles et les coups directs suivent la même règle. Les mannequins et pantins ont leur propre circuit. Les serviteurs, doubles (y compris Permutation spectrale), dégâts dérivés (reliques, réactions, états), renvois du Mage et dégâts bonus d’esquive ne chargent pas la jauge. Les lames de Tempête, les étoiles différées et les morsures du Dévoreur sont également exclues. Les attaques directes indépendantes restent admissibles pendant un ultime.

Ce lot ajoute uniquement le comptage en mémoire sur le héros. La consommation et la condition de lancement relèvent du lot 10, la reprise du lot 12, l’affichage et la réplication du lot 13.

La suite couvre les dégâts réduits, le crédit par place, le surcroît d’un coup fatal, le plafond, les refus et les exclusions. Exécution Godot réservée à GitHub Actions.
