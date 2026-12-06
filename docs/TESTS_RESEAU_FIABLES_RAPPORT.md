# Fiabilisation des tests réseau

## Chefs des Puits et des Crêtes

Les journaux CI montrent 1 à 4 corrections douces en connexion propre et jusqu’à 10 avec 100 ms par sens et 3 % de pertes. Deux coups reçus donnaient un plafond de 9, même quand davantage d’intentions s’étaient perdues ou avaient été fusionnées. Le résultat dépendait de l’ordonnancement des deux processus. Quand les intentions arrivent en rafale, l’hôte peut fusionner les plus anciennes. Quand une séquence manque, il prolonge les maintiens connus et récupère les fronts cumulés dans un paquet ultérieur. Ces pas peuvent différer de ceux prédits par l’invité. Les anciens journaux donnent seulement les totaux et ne permettent pas d’attribuer chacune des dix corrections à un incident précis.

Le scénario mesure désormais les deltas de chaque combat. Un champ facultatif réservé à cette recette associe à l’instantané le compteur des trous et fusions constatés par l’hôte. Même si des instantanés sont perdus ou groupés, le premier état réconcilié qui porte un nouvel incident peut expliquer au plus une correction douce. Un instantané sans correction consomme aussi le marqueur. L’hôte utilise toujours la même simulation et le protocole reste à 5.

Le scénario exige au moins 30 réconciliations avec accusé en progression sans nouvel incident. Le plafond de deux corrections douces par coup plus cinq couvre les corrections hors incident. En connexion propre il couvre toutes les corrections douces. Tous les recalages francs restent soumis au plafond d’un par coup plus un. Une divergence persistante sur les collisions des piliers ou un excès de recalages francs continue donc de faire échouer le scénario.

## Rond au refuge (J7 et J8)

Le pilote écrivait `net.use_device_input = true` avant chaque geste. Sur Rond, cela annulait le verrou du dialogue juste avant l’injection d’un événement également associé à l’esquive. Selon le placement de l’événement et de la lecture dans les pas physiques de l’invité, le pilote pouvait produire un front que le jeu normal aurait filtré. Le journal d’échec ne distinguait pas une esquive côté hôte d’un autre échec de l’assertion composée. Aucun déclenchement parasite en jeu normal n’a été établi.

Le pilote laisse le dialogue gérer les commandes. Il injecte le vrai appui, vérifie la fermeture avec Rond encore tenu et les commandes verrouillées, puis injecte le relâchement. L’hôte attend d’avoir appliqué des intentions émises après chacune de ces confirmations. Le test exige une esquive disponible au départ et l’absence de tout signal de départ d’esquive du héros contrôlé par l’hôte. Il conserve le contrôle du déplacement horizontal. Une esquive brève ou bloquée par un obstacle est enregistrée par son signal.

## Vérification

La suite hors ligne couvre la fusion d’instantanés, l’expiration du marqueur dès sa première réconciliation, le comptage des recalages francs et la lecture d’un instantané sans le champ facultatif. Vérification statique locale avec `git diff --check`. Les suites Godot et les scénarios à deux processus restent à exécuter sur GitHub Actions.
