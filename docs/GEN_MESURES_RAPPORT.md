# Lot 13 — Mesure des Puits et du Web

Le workflow manuel privé **Mesures des Puits et du Web** produit l’artefact `mesures-puits` et copie les rapports Markdown dans le résumé GitHub. Le parcours headless réutilise `HeroBot` et les portes du jeu. Il lance le Sabreur et le Mage sur les graines 1, 2 et 3, d’abord sur l’axe, puis avec un aller-retour du Cachot à la Réserve et prise du coffre. Chaque cas démarre dans un monde isolé, sans achat. Une mort, une arrivée imprévue, un coffre manqué ou 120 s simulées dans une visite interrompent le cas et laissent sa trace dans le rapport.

Le tableau donne le temps simulé de chaque visite, les PV et l’or cumulés à sa fin, les mouvements ratés et le temps réel de transition, écriture de la reprise comprise lorsqu’elle a lieu. Il mesure aussi le coût de la première résolution du graphe de navigation et le nombre de consultations servies par ce graphe durant la visite. Le total hors boss exclut le Refuge et l’Antre du Geôlier en entier. Les échecs de parcours sont des résultats de mesure. Leurs totaux partiels et les durées des bots ne permettent pas de valider la cible humaine de 5 à 10 min.

Un export temporaire démarre le même banc dans Chromium. Il fait traverser la Réserve au Sabreur, recharge la page au seuil de retour du Cachot et compare la salle, l’arrivée, le héros, les PV, l’or, le coffre, les visites et l’identité de la descente. Le rapport Web indique les durées du rechargement et de la restauration et signale tout échec. La scène de mesure active les salles sur sa propre arène. L’export de mesure reste sur le runner GitHub.

La suite habituelle vérifie seulement les itinéraires et le cumul des temps. Vérifications locales statiques uniquement. Les parcours Godot et Chromium restent à exécuter sur GitHub.
