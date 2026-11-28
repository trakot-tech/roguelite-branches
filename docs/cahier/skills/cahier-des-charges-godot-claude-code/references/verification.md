# Matrice de vérification minimale

| Situation | Attendu vérifiable |
|---|---|
| Première run sans intervention | Les assaillants remportent le conflit sur la base des forces initiales ; l'événement est observable sans boîte de choix |
| Première run, attaque d'assaillants | Relations et boss résultent des actions observables, pas d'une entrée de dialogue |
| Première run, retraite | Victoire du camp encore en lice et mémoire d'agression restent des états séparés |
| Deux héros aux actions divergentes | La règle d'arbitrage choisie doit donner résultat unique déterministe sans effacer les actions réelles |
| Deuxième run | Première manifestation surnaturelle sur le chemin accessible au joueur, sans activation volontaire des cycles |
| Solo | Les objectifs obligatoires et le boss sont gagnables sans coopération |
| Coop | Les joueurs voient les mêmes issues, morts, portes brisées, butins individuels et boss |
| Reconnect invité | Son identité et son état cohérent sont restaurés, sans duplicata de butin |
| Hôte plante | Le système de récupération choisi préserve l'intégrité ; aucune sauvegarde volontaire exploitante |
| Monde/persistance | Destruction ordinaire de run restaurée ; mémoires et événements retenus restent persistants |
| Boss mort | Successeur ou autre dispositif assure une issue jouable à la prochaine expédition |
| RNG libre | Tirages non corrigés ; tester l'éligibilité selon règle à décider, et l'absence de boucle d'effets infinie |
| 5 slots provisoires | UX de remplacement volontaire et perte d'ancienne relique vérifiée |

Pour chaque cas: préconditions, actions, état attendu, résultat réseau solo/2 joueurs, méthode de vérification, statut réel (non testé/validé/échec).
