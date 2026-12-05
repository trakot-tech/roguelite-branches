# Corruption V4 — lot 4, Duo

Le parcours V4 en duo n’est pas jouable. Le menu réserve le mode biome au solo et `_solo_biome_rooms()` réserve les salles V4 au mode solo. En coop classique, le compteur V4 ne s’affiche pas et les routes ne déclenchent pas sa récompense.

Le scénario réseau 44 emprunte la sortie A du Refuge classique avec deux processus ENet. À 150 ms par sens et 5 % de pertes simulées, il vérifie d’abord la lecture d’une méta sans compteur et d’un instantané sans `ct`. L’hôte injecte ensuite un compteur, un solde d’expédition et une cible de givre. L’invité doit recevoir les mêmes valeurs et reconnaître l’unique créature marquée par son identifiant réseau, son espèce et son élément. Après la coupure, le même jeton doit retrouver la cible et les valeurs mises à jour pendant l’absence. Le solde injecté vérifie uniquement le transport de la méta.

Le bonus de cinq pièces est actuellement inscrit une seule fois dans le solde d’expédition `biome_gold` par le lot 3. La règle prévue pour le duo, trois pièces à l’hôte et deux à l’invité puis l’inverse au gain suivant, reste à raccorder et à vérifier en jeu lorsque le parcours V4 sera disponible en coop. Les récompenses des routes classiques suivent la participation de chaque joueur.

La suite hors ligne vérifie le repli à zéro pour un compteur absent ou de type inattendu et l’absence des reçus et compositions dans la méta envoyée. Le protocole réseau du dépôt reste à 10. Vérifications locales avec `git diff --check` et `bash -n tools/run_net_tests.sh`. L’exécution Godot des deux suites reste à faire sur GitHub Actions.
