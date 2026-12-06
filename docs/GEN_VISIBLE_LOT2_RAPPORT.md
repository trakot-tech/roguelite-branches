# Génération visible, lot 2 · Puits en solo public

Dans GitHub Actions, lancer **Mesures des Puits et du Web**, choisir la branche qui contient le lot et laisser `banc=public`. Le workflow **Captures en jeu** offre aussi la case `puits_publics`, qui lance le même banc. Les deux entrées sont disponibles dans le dépôt de travail et sur la branche publique `essais-v2`. Le choix `banc=salles` garde les mesures du banc de salles et sa recette Web existante. Les parcours historiques A/B et la fumée de publication restent dans leurs flux habituels.

Les exports Linux et Web chargent le menu normal. Le robot sélectionne le Mage via le bouton de changement de héros si nécessaire, puis déclenche « Jouer en solo ». Les cartons et gestes guidés sont désactivés pour mesurer l'expédition. Chaque export joue les graines 51803 (sans Cachot secret) et 2 (avec Cachot secret), avec le Sabreur et le Mage, en direct puis avec collecte du coffre de la Réserve. La présence du passage secret est vérifiée au Cachot. Chaque parcours complet exige le Geôlier vaincu et le bilan de fin de contenu au Refuge.

Un cas Web supplémentaire s'arrête au retour de la Réserve avec le Sabreur. Chromium recharge la page et le menu déclenche « Reprendre l'expédition ». La comparaison couvre la salle, son seuil, la position d'arrivée, la graine, le héros, les PV, l'or, le coffre et les données de parcours.

## Lecture des résultats

- L'onglet **Summary** donne une ligne par graine et héros pour chaque plateforme. Les colonnes direct et Réserve donnent la réussite, la durée de jeu, le pic de mémoire et le blocage éventuel. Le résultat du rechargement Web figure sous le tableau.
- L'artifact **mesures-puits** contient un JSON et un journal par parcours. `visits` indique chaque salle, la durée en temps de jeu, la destination et le seuil d'arrivée, le coût réel de la transition jusqu'à l'écriture de la reprise, et les mouvements de navigation ratés. Un blocage indique la salle, le dernier ordre, la position et le nombre d'ennemis restants. Le délai est de 150 secondes de jeu par salle.
- Sous Linux, le pic RSS vient de GNU time. Sous Web, le pic échantillonné chaque seconde additionne les RSS des processus Chromium, avec d'éventuelles pages partagées comptées plusieurs fois. Les JSON incluent la mémoire statique Godot aux transitions quand l'export la renseigne. Un zéro indique une mesure statique indisponible dans ces exports. Les temps des robots servent de référence technique.

Vérifications locales effectuées sur le YAML, les commandes shell et le résumé Python avec des cas simulés de réussite, d’échec et de reprise. L’exécution Godot et Chromium est réservée à GitHub Actions. Aucun bug de jeu n'a été confirmé pendant l'écriture.
