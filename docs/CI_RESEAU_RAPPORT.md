# Recette GitHub en parallèle

- **Élevée** · Trois runners exécutent en parallèle la suite hors ligne et les deux groupes réseau. Le contrôle `suites` exige leur réussite et publie `journaux-tests` à partir des fragments de la même tentative et du même SHA.
- **Élevée** · Le contrat combat P04 exige un code de sortie nul et un bilan non vide sans erreur. Le verdict réseau est écrit après le dernier scénario du groupe.
- **Couverture** · Le premier run GitHub (49081992129) a pris 32 min pour A et 13 min pour B, d’après les durées communiquées par le studio. B reçoit les scénarios longs 37, 38 et 76, dont les modes `hero_lock` (24821) et `menu` (24822). Les scénarios Organica 66 à 75 restent dans B avec leurs sauvegardes communes. La nouvelle répartition 48/30 vise 22 à 23 min par groupe.
- **Dépôt** · Les gardes ciblent `trakot-tech/roguelite-branches-dev` sur v2. Le script d’envoi les réécrit pour la branche publique de test.

## Vérification

En local, lancer `bash -n tools/run_net_tests.sh` puis `bash tools/run_net_tests.sh --check-groups`. Le second contrôle doit annoncer 78 scénarios, répartis en 48 et 30. Ces commandes ne démarrent pas Godot.

Dans GitHub Actions, lancer le workflow **Tests (hors ligne + réseau)** sur v2. Vérifier les trois recettes, le contrôle **suites** et l’artefact `journaux-tests`. L’archive doit contenir `hors_ligne.log`, `p04_contrat.log` et `reseau.log`, dont la dernière ligne est `RÉSULTAT RÉSEAU : TOUT PASSE`. Pour une nouvelle tentative, relancer tous les jobs afin de recréer les trois fragments.

## Non vérifié

- Durées de la nouvelle répartition, réussite des trois recettes et contrôle `suites` à vérifier au prochain run GitHub Actions. L’API GitHub était inaccessible pour consulter les journaux du run de référence.
