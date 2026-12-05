# Génération V4 — Téléporteurs des Puits

Le plan expérimental avec retours propose deux bornes, à l’Entrée et à la Réserve. Chacune apparaît sur la carte locale après sa première visite. Depuis l’une des deux salles, le bouton de voyage devient disponible quand les deux bornes sont connues. Il utilise la navigation habituelle de la pause.

Les deux arrivées utilisent le gradin ouest du repaire creusé. Portes et téléporteurs passent par la même transition pour conserver les PV, les recharges et l’état des salles. L’activation se déduit des visites déjà sauvegardées. Les reprises V1 et V2 conservent leur tracé et leur carte, tandis que les reprises V3 retrouvent les bornes déjà visitées. Le dossier `_salles` et le protocole réseau sont conservés.

La suite `suite_gen_teleporteurs.gd` couvre les refus, les deux sens de voyage, l’arrivée au sol, le raccourci fermé, l’or et le coffre, les PV et recharges, le parcours publié et la reprise sur disque. Exécution Godot attendue sur GitHub Actions.
