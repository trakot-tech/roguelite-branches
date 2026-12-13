# Organica lot 2 — Banc du grand bloc

## Périmètre

Le banc génère les expéditions des graines 51803, 91827 et 3833239174 avec le générateur et le registre actuels. Il place toutes les salles sur des cases uniques de 512 × 208 px, sur les deux axes. Le détour fait un triangle avec l'artère du générateur actuel. La grille orthogonale peut en placer deux côtés bord à bord. Le banc garde l'artère et le premier raccord du détour et inscrit l'autre raccord sous `unplaced_detour_link`. La caméra suit un Sabreur invulnérable, piloté par le banc, qui visite toutes les salles par les liens placés et revient à l'entrée.

Une grille logique reçoit les cellules des salles et laisse vides les cases inoccupées. Un seul habillage `TerrainSkin` et un fond peint réutilisent le décor existant. Les rectangles de collision sont fusionnés à l'échelle de la grille. La sonde traverse les murs actuels. Les futures ouvertures et les portails, la minimap, la sauvegarde, les combats de boss et la simulation à deux restent hors périmètre.

Chaque graine est mesurée deux fois, avec et sans bêtes. Dans le scénario peuplé, le spawner du jeu charge les bêtes de la salle traversée et de ses voisines par les liens placés. Les entrées et sorties de zone font partie de la mesure. Le banc retire le délai d'apparition des bêtes pour qu'elles puissent agir pendant le passage de la caméra.

## Rapport JSON

- **Construction** — Temps synchrone en millisecondes, de la génération à l'installation du terrain, de la caméra et de la population initiale. Les atlas et ressources déjà chargés peuvent rester en cache entre scénarios. Le coût du premier rendu et des mises à jour différées intervient pendant l'échauffement.
- **Images** — 30 images d'échauffement, puis 600 intervalles mesurés à l'horloge monotone. Moyenne et p95 par rang (570ᵉ intervalle après tri). L'intervalle inclut l'attente de l'image suivante, la cadence du moteur ou du navigateur et, selon la plateforme, la synchronisation à l'écran. Il ne donne pas un temps GPU isolé.
- **Taille** — Coordonnées des salles, taille de grille, total des cellules peintes sur les trois calques, nombre de formes de collision du terrain et pics échantillonnés de nœuds et de bêtes du banc. Les nœuds et les bêtes sont recomptés aux changements de zone, toutes les 30 images et aux extrémités de la mesure.
- **Mémoire** — Octets d'allocations statiques Godot pour le processus, avant construction, après échauffement et pic échantillonné à chaque image. `null` signifie que le compteur est indisponible. Ce compteur exclut notamment la mémoire GPU et le total du processus navigateur.

## Exécution

### GitHub Actions, lot hors ligne

Le job `hors-ligne` exécute la suite de fumée et le banc complet. Le JSON et le journal paraissent dans l'artefact du lot. Sur un runner ayant déjà importé les ressources, la commande complète est la suivante.

```sh
godot --headless --path . --max-fps 60 -- --bench-organica-bloc
```

Le banc écrit `user://organica_bloc.json` et retourne un code non nul si la construction ou l'écriture échoue. Pour exécuter uniquement la suite de fumée, sur le runner GitHub, utiliser la commande suivante.

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_organica_bloc_bench.gd
```

### Web, export de test

Sur un runner équipé des modèles d'export, importer les ressources puis exporter vers un répertoire temporaire, hors des workflows de publication.

```sh
mkdir -p out/organica-web
godot --headless --path . --export-release "Web" out/organica-web/index.html
python3 -m http.server 8000 --bind 127.0.0.1 --directory out/organica-web
```

Ouvrir `http://127.0.0.1:8000/index.html?bench-organica-bloc=1` dans le navigateur à mesurer. Garder l'onglet visible et au premier plan. Le banc écrit le même fichier sous `user://`. Le bouton affiché à la fin en télécharge une copie. Utiliser un export de débogage séparé si le compteur d'allocations est indisponible dans l'export de production.

## Seuils proposés [T]

- **Web** — p95 inférieur à 16,7 ms avec les bêtes, sur chaque graine, dans l'export de production et sur l'appareil cible. Une cadence plafonnée à 60 Hz rend ce seuil strict sensible à la synchronisation. Publier la fréquence d'affichage avec les résultats et répéter sur un écran à fréquence supérieure si les résultats oscillent autour de 16,7 ms.
- **Construction** — Moins de 1 s par bloc sur la cible Web, en distinguant le premier chargement et les ressources déjà en cache.
- **Mémoire** — Publier les écarts entre scénarios et établir un budget après le premier essai sur cible. Le compteur Godot seul ne suffit pas pour décider d'un découpage.
- **CI sans rendu** — Contrôler la présence et la structure du rapport. Les durées headless servent au diagnostic et n'ont pas de seuil bloquant.

## Non vérifié

Godot n'a pas été lancé sur la VM du studio. Restent à vérifier sur GitHub Actions la compilation, les deux scénarios de fumée, l'artefact du banc complet et les suites de jeu et de réseau. Le rendu, le téléchargement JSON, la disponibilité du compteur mémoire et les seuils de performance restent à vérifier dans un export Web de test. Aucune mesure de performance n'est revendiquée.
