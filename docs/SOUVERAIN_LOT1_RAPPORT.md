# Souverain 1 — combat

Le Bastion des Crêtes active le nouveau combat. À mi-vie, le Souverain termine son coup, puis redresse sa lance pendant 0,8 s. En phase 2, chaque bond a sa propre annonce et la dernière réception ouvre 1,4 s de riposte. Si le deuxième bond est refusé, cette fenêtre commence à la première réception. Le duo garde son deuxième bond dès la phase 1.

La course annonce séparément le passage du boss et la bande de braises. La lance s'arrête sur le premier obstacle. Les contrôles prennent en compte le relief, les dangers déjà présents et le temps de fuite des deux héros. L'hôte refait le contrôle avant de poser les braises. Le chef historique garde ses règles. Les PV, les dégâts et les durées des coups sont conservés.

La suite couvre les zones, l'annulation du deuxième bond, la récupération, le seuil de phase, l'activation dans le Bastion et la fuite du partenaire. Les champs réseau ajoutés sont facultatifs.

`git diff --check` passe. La suite, la régression `suite_j5a` et les mesures de combat restent à lancer sur GitHub. Ajouter `--mesure-souverain` au lancement ciblé de `suite_souverain_lot1.gd` pour comparer les deux versions dans le même Bastion avec les trois héros, sur les graines 1 à 3.

L’estoc projette le héros du test, et le repositionner conserve sa vitesse verticale, si bien que deux images plus tard le contrôle de fuite à pied rejette la course faute d’appui immédiat.
