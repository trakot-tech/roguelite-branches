# CB36 — recette de séparation et de secours

Base v2 : `1d7e8cbd7292185df0a06fdbdf2480b53be81008`. Aucun changement au jeu, au protocole ou aux sauvegardes. L'assemblage 4c du bloc est absent de cette base.

## Ce que l’échec du scénario 69 montre

Le journal d'échec compte dix projectiles du vrai invité tirés vers la droite alors que le monstre est à gauche. Ce n'est pas une disparition des commandes de tir. La fixture remplissait `aim.x`, une valeur qui n'impose pas la visée horizontale du Mage ; l'entrée de visée dédiée est `shoot` (même codage que le second stick). L'ancien test essayait aussi de régler la direction directement sur l'hôte, sans attendre la réception du mouvement neutre. L'échec de l'éclat suit celui du tir : l'assertion exige que le tir touche avant de vérifier l'effet local.

Pour le maintien, l'ancien test supposait que la dernière position enregistrée de l'hôte était hors de la porte, sans le vérifier. Ce n'est pas garanti après un mouvement ou un coup ; l'arrivée est proche du seuil. Deux délais de mur n'attestaient ni un début de maintien observé ni sa remise à zéro.

## Ce que vérifie le nouveau scénario

- Attendre le neutre de déplacement du vrai client, puis préparer les positions. Isoler provisoirement le couloir des autres ennemis actifs (décor, projectile et trois cibles gardent leurs vraies collisions et leur logique de dégâts). Envoyer la direction via `HeroIntent.encode_aim` par le canal invité ; constater la direction d'un vrai projectile autoritaire et les dégâts, puis les dégâts/éclats locaux et l'absence d'effet dans l'autre salle.
- Vérifier un appui stable hors porte. Observer un maintien non abouti, sortir, observer le reset en restant dans le même contexte et la même visite. Vérifier les octets du point de reprise. Les phases de vrai secours et de reconnexion ne sont pas modifiées.
- Aucun changement au garde-fou CB33 : les commandes partent toujours avant la limitation de prédiction. Le scénario 69 conserve l'identité de la salle d'origine pendant la séparation.

La recette n'établit ni un diagnostic Windows/Web, ni un feu vert de publication ou du bloc 4c. Voir les preuves de processus jointes au ticket privé.
