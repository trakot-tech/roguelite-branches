# Biomes en coop — Lot 1

L’argument interne `--coop-biomes-trial` s’ajoute à `--host` et à `--join=ADRESSE`. Les deux pairs doivent l’utiliser. Depuis le Refuge, les deux héros se regroupent dans la sortie des Puits, des Crêtes ou de la Forêt pour charger la première salle. L’essai s’arrête à cette salle et désactive la sauvegarde. Le protocole reste à 11. Le menu public et le solo conservent leurs parcours.

Le premier instantané de la visite contient le biome, la salle, la version, la graine, les paramètres de génération, le seuil d’arrivée et les empreintes du plan, des seuils et de la géométrie. L’hôte fixe le tirage de la Descente et les variantes régionales. Si le plan et les seuils concordent mais que le terrain diffère, l’invité redemande la géométrie par le canal fiable J8. Une réponse d’une ancienne visite est ignorée. Si le plan ou les seuils divergent, l’invité reste en chargement avec un motif visible. L’hôte attend une confirmation de la visite en cours avant d’appliquer ses commandes.

Les tests ENet utilisent une graine fixe et les profils suivants.

| Profil | Scénarios |
| --- | --- |
| 80 ms par sens, 2 % de pertes | Deux robots franchissent une sortie du Refuge et confirment l’empreinte des Puits, des Crêtes ou de la Forêt, sans transfert de grille. |
| 150 ms par sens, 5 % de pertes | Grille locale divergente réparée, plan divergent bloqué, réponse d’une ancienne visite ignorée, retour au même jeton sans capacité refusé. Les cas de grille et de plan divergents injectent des commandes pour vérifier le filtrage de l’hôte. |
| Contrôle historique | Les scénarios existants 41 et 42 jouent les routes A et B sous latence avec un invité sans annonce V4. |

La suite hors ligne couvre la reconstruction des trois plans, le codec de géométrie et les valeurs par défaut de l’hébergement public. `bash -n tools/run_net_tests.sh` et `git diff --check` passent. La compilation GDScript et les scénarios Godot restent à exécuter dans GitHub Actions.

La restauration convertissait les tableaux vides non typés des plateformes et dangers des Crêtes et de la Forêt en `Array[Rect2]`, ce qui changeait leur représentation binaire et donc l’empreinte de géométrie recalculée par l’invité.

Le décodeur conserve les tableaux reçus après validation de leurs rectangles. La suite de régression couvre toutes les salles des Crêtes et de la Forêt, dont la corniche, les racines et la galerie. Les assertions d’origine restent en place. Les transitions du lot 2 et la préparation du voyage du lot 3 empruntent ce même décodeur. La revue des lots 4 et 5 n’a relevé aucune autre conversion des tableaux de géométrie.
