# Suivi du chantier Roguelite Branches

Ouvrir `statut.html` directement dans un navigateur. Le fichier fonctionne localement avec le JSON intégré. Le bloc `statut-initial` contient un état vide prêt à être rempli. Pour essayer la page avec des données, remplacer le contenu de ce bloc par le contenu d’`exemple.json`, enregistrer puis recharger. Pour intégrer des données réelles, encoder les caractères `<` des chaînes JSON sous la forme `\u003c` afin que le navigateur les interprète comme des données.

Les dates de l’exemple sont calées sur le 30 novembre 2026 à 14 h 53 UTC. Pour reproduire les compteurs à une autre date, décaler tous les horodatages positifs du même écart. Par exemple, définir `maj` à l’heure actuelle, placer le début de la première tâche 10 min plus tôt et celui de la deuxième 27 min plus tôt. Vérifier que le premier compteur baisse chaque seconde, que la deuxième tâche porte un badge de dépassement et que « Fini récemment » s’ouvre au toucher. Réduire la largeur à environ 375 px pour contrôler la présentation en portrait. Pour vérifier le bandeau, placer l’expiration d’une alerte quelques secondes dans le futur, puis attendre qu’elle disparaisse.

## Données

Tous les horodatages sont des nombres en millisecondes depuis l’époque Unix (UTC). La valeur `0` signifie qu’une date est non renseignée, ou qu’une alerte reste affichée sans échéance. Les heures affichées suivent le fuseau de l’appareil. Les estimations sont des nombres positifs ou nuls, en minutes.

| Champ | Contenu |
| --- | --- |
| `maj` | Horodatage de la dernière mise à jour de l’état. Au-delà de 75 min, un message ocre signale un état ancien. |
| `taches` | Liste d’objets contenant `id`, `libelle`, `ou`, `debut`, `estimation_min`, `etat` et `detail`. |
| `a_venir` | Liste ordonnée d’objets contenant `libelle`, `estimation_min` et `qui`. |
| `faits` | Liste d’objets contenant `libelle`, `fin` et `resultat`. L’affichage commence par les fins les plus récentes. |
| `alertes` | Liste d’objets contenant `niveau`, `texte` et `jusqu_a`. |

- `ou` accepte `chatgpt`, `github`, `serveur`, `claude` et `attente`.
- `etat` accepte `en_cours`, `attente`, `fini` et `echec`. Renseigner `faits` pour publier les résultats dans « Fini récemment ».
- `niveau` accepte `info`, `attention` et `grave`.
- Le reste total additionne les temps restants des tâches en cours, ramenés à zéro en cas de dépassement, et les estimations des tâches à venir. Reporter une tâche en attente dans `a_venir` pour inclure sa durée dans le total. La fin probable suppose que les durées s’additionnent.

## Artifact privé

Publier `statut.html` comme artifact privé et fournir le document `statut/courant` via la base de la plateforme. La page affiche immédiatement le JSON intégré et attend la réponse de `window.claude.use("db")` pendant 10 secondes au maximum. Elle écoute ensuite `onSnapshot` et affiche les états valides reçus. En cas d’erreur signalée par l’abonnement après réception d’un état, la page conserve le dernier état reçu et l’indique.

Dans l’artifact, modifier un libellé ou une estimation dans le document et vérifier que la page se met à jour sans rechargement.
