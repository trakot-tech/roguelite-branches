# Blocage de la Descente des Puits

**Diagnostic. La navigation du robot est en défaut.** Les données de la carte ne montrent aucun poste obligatoire inaccessible ni de verrou indépendant du combat. La vérification locale porte sur la géométrie et les règles. La réussite en jeu après correction reste à confirmer par la fumée Linux et Web.

## Graine 51803

À la première expédition, `SectorBuilder.draw_puits_descent` demande à `MapPool` la carte `a1_17`. `BiomeLayout` conserve sa grille et ses collisions, reprend l’arrivée en (44, 264) et place la porte vers l’Antre en (2284, −536). La graine impaire ne crée pas de salle secrète. La graine 2, qui réussissait la fumée, tire `a1_26` à la première expédition.

Les quatre postes de base de `a1_17` sont (1596, 16), (1236, 264), (788, 40) et (2132, −536). Aucun lanceur. La faune peut remplacer un fantassin par trois rats ou deux chauves-souris. Le contrôle a porté sur les 48 cartes et leurs graphes précalculés. L’arrivée rejoint chaque poste par des mouvements tolérants et chaque poste rejoint la porte. Deux décalages de rats commencent au-dessus d’une chute de 96 px sur `a1_27` et `a1_34`. Les appuis où ils retombent restent accessibles et reliés à la porte. La Descente publique reçoit le décompte des ennemis réellement instanciés. La dernière défaite ouvre la porte et enregistre le nettoyage. Le détour par la Réserve ne modifie aucun de ces éléments.

Les robots s’arrêtent sur des appuis praticables (bandes 6 pour le Mage et 80 pour le Sabreur). Avec la porte verrouillée, le robot traitait les coordonnées instantanées de l’ennemi comme un appui. Un volant ou un ennemi en l’air peut donner une cible hors graphe. Le repli consistait alors à marcher horizontalement vers sa coordonnée, même avec du relief entre les deux. La sélection par seule proximité horizontale pouvait aussi privilégier un autre étage. Les anciens journaux donnent le nombre d’ennemis restants et la position du héros. L’espèce et les coordonnées de la cible au moment de l’arrêt restent inconnues.

## Correctif et vérifications

Le robot de la Descente choisit désormais un appui atteignable à portée, avec ligne de vue, et se replie sur le poste d’origine si nécessaire. Il tient compte de la distance verticale, vise en hauteur avec le Mage et utilise le saut et la frappe orientée du Sabreur contre les volants. La suite couvre les 48 cartes, les postes et les décalages de meute, ainsi que deux cibles synthétiques hors graphe depuis les positions relevées. Le décodage indépendant des cartes et des graphes en Python a confirmé ces relations et les appuis de combat testés.

La fumée indique la source de `memory_bytes`. Sous Linux, c’est le RSS du processus. Sous Chromium, c’est le tas JavaScript, qui exclut le tas WebAssembly. Le pic RSS Chromium, mesuré séparément par le lanceur, reste disponible comme mesure de l’empreinte totale du navigateur pendant le test. Une mesure indisponible est représentée par `null`. La CI contrôle la présence des mesures pour les parcours réussis. En cas d’échec dans la Descente, le JSON indique aussi l’identité du terrain ainsi que les positions et les postes des survivants.

Godot n’a pas été lancé sur le serveur. La suite GDScript et le retour effectif au Refuge avec les deux héros, sur les deux exports, restent à vérifier en CI.
