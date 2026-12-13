# Recette GitHub en parallèle

- **Élevée** · Trois runners exécutent en parallèle la suite hors ligne et les deux groupes réseau. Le contrôle `suites` exige leur réussite et publie `journaux-tests` à partir des fragments de la même tentative et du même SHA.
- **Élevée** · Le contrat combat P04 exige un code de sortie nul et un bilan non vide sans erreur. Le verdict réseau est écrit après le dernier scénario du groupe.
- **Couverture** · Le groupe A inclut le scénario 76 et ses modes `hero_lock` (24821) et `menu` (24822). Le groupe B garde ensemble les scénarios Organica 66 à 75 et leurs sauvegardes. La répartition 51/27 est à chronométrer en CI.
- **Dépôt** · Les gardes ciblent `trakot-tech/roguelite-branches-dev` sur v2. Le script d’envoi les réécrit pour la branche publique de test.

## Vérification

En local, lancer `bash -n tools/run_net_tests.sh` puis `bash tools/run_net_tests.sh --check-groups`. Le second contrôle doit annoncer 78 scénarios, répartis en 51 et 27. Ces commandes ne démarrent pas Godot.

Dans GitHub Actions, lancer le workflow **Tests (hors ligne + réseau)** sur v2. Vérifier les trois recettes, le contrôle **suites** et l’artefact `journaux-tests`. L’archive doit contenir `hors_ligne.log`, `p04_contrat.log` et `reseau.log`, dont la dernière ligne est `RÉSULTAT RÉSEAU : TOUT PASSE`. Pour une nouvelle tentative, relancer tous les jobs afin de recréer les trois fragments.

## Non vérifié

- Durées réelles des groupes A et B sur GitHub Actions (équilibre estimé).
- Passage des 3 recettes et du contrôle `suites` : à prouver sur un vrai run.
