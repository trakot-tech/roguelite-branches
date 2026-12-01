# Contre-expertise — progression permanente de l’invité

| Gravité | Constat et correction | Référence |
| --- | --- | --- |
| Majeure | Le scénario 38 chargeait `chef_cretes`, de type `test`. La victoire y est créditée, mais l’attribution de la technique est réservée au type `lair`. Le scénario charge le repaire des Crêtes et vérifie la victoire des deux slots avec un catalogue hôte qui contient déjà la technique. | `scripts/run/sector_defs.gd:133`, `scripts/arena/test_arena.gd:1533`, `tests/net_test_driver.gd:1577` |
| Majeure | Le deuxième invité n’avait pas de branche dédiée dans le pilote. Il vérifie désormais le profil relu sur disque, oublie le gain en mémoire à l’acceptation et attend le renvoi effectif. L’hôte attend les déconnexions et le lanceur attend l’écoute puis le marqueur de reprise. Chaque attente a une limite. | `tests/net_test_driver.gd:116`, `tests/net_test_driver.gd:1618`, `tools/run_net_tests.sh:229` |
| Modérée | Deux assertions hors ligne imposaient le protocole 4. Elles vérifient désormais le protocole 5. Le scénario 37 vérifie le refus explicite des numéros 3 (sans PNJ) et 4 (sans profil invité), ainsi que l’absence de slot attribué. | `tests/suite_debut_guide.gd:814`, `tests/suite_pnj.gd:59`, `tools/run_net_tests.sh:240` |

Le client charge son profil avant `net.join()`. Lors d’une reprise, l’hôte envoie l’acceptation puis les gains sur le même canal fiable. L’acceptation fixe le slot avant le traitement du gain. Le client filtre les identifiants reçus et écrit le catalogue dans son profil par SaveStore. Le rejeu suit la réservation du jeton. Un gain qui n’a atteint aucun profil local peut être perdu si la réservation expire ou si l’hôte s’arrête avant qu’un point de reprise le contienne. Voir `scripts/arena/test_arena.gd:304`, `scripts/arena/test_arena.gd:325`, `scripts/net/net_sync.gd:359`, `scripts/net/net_sync.gd:499`.

## Vérification sur GitHub Actions

- Relancer le workflow `tests.yml` et vérifier les suites guide, PNJ et profil invité dans `out/hors_ligne.log`.
- Vérifier dans `out/net/37_invite3.log` et `out/net/37_invite4.log` le refus « Version incompatible ». Vérifier les trois codes de sortie du scénario 37 dans les verdicts du lanceur.
- Vérifier dans `out/net/38_invite1.log` l’écriture du gain après victoire et dans `out/net/38_invite2.log` les contrôles distincts de relecture et de renvoi. Vérifier la victoire des deux slots et les deux départs dans `out/net/38_hote.log`.
- Relecture statique uniquement. La compilation GDScript, les échanges ENet et les résultats des suites restent à vérifier. Le scénario 37 utilise le pilote courant avec des numéros anciens. L’interopérabilité avec d’anciens binaires reste à vérifier.
