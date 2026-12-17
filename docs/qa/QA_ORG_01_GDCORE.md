# QA-ORG-01 — candidat GDScript autonome
Base 65af50cd39bbfa7eb84ba76ce1b2337c43075ccc ; branche bobby/qa-organica-20261215. Sous-lot RES-QA-ORG-01-GDCORE (qa-org01-gdcore-16dec). Aucun changement de v2 ni des scripts actifs. Revue directe Bobby ; aucun sous-agent autonome. 
- Composant : docs/qa/candidates/organica_destruction_queue.gd, commit bed3e30fec2f7d0fb550979f330d0ff48efac675, blob 6d0b4fed7786161b1d93deb31b1abf9c9940a573.
- Runner : docs/qa/candidates/test_organica_destruction_queue.gd, commit 8840b6c4dfdc388fca094f09c82bb0ad8c3a5604, blob 2734bc3e2e39a028a38ef38b4f8bb7a50f1e7658.
- Modèle antérieur : 18 scénarios file + 31 scénarios mémoire, exécutés en JS, pas en Godot.

## Ce qui est écrit
Le noyau GDScript manipule des instantanés : ordre de destruction unique, reçus géométriques en préfixe et file FIFO en suffixe. Validation du type des cœurs et des variantes réelles autorisées par la base (1 - base, ou 2 + alternative), déduplication, proposition sans mutation, vérification de la proposition par recalcul, rejet d'une transaction périmée ou falsifiée, refus de scène et checkpoint sans écraser la file. Reconstruction du registre destroyed à partir du plan et migration du sous-ensemble v1 déjà validé. La fonction last_destroyed ne décide pas de l'ouverture du boss.
Le runner prépare 34 contrôles hors permutations et un contrôle pour chacun des 150 ordres (3, 4, 5 cœurs), soit 184 assertions attendues sur un parcours complet. Il vérifie notamment un roundtrip Variant (clés entières, StringName), une proposition falsifiée structurellement valide, une destruction pendant la préparation, les variantes interdites et la migration. Ce nombre est un comptage statique de contrôles, pas un score de réussite.

## Recette
Depuis une copie autorisée de la branche, utiliser Godot 4 en local hors CI payante :
godot --headless --path . --script res://docs/qa/candidates/test_organica_destruction_queue.gd
Vérifier code de sortie, absence d'erreur de parsing et ligne QA-ORG-01 core: passed=184 failed=0 permutations=150. Si le projet emploie une autre commande Godot, utiliser le binaire installé. Aucun moteur ni parseur GDScript n'est présent dans l'environnement de cette session ; le runner n'a pas été exécuté. Les deux fichiers ont été relus depuis GitHub et leurs blobs confirmés.

## Intégration : encore non réalisée
Le noyau est volontairement hors des scripts actifs. Il ne valide ni le plan géométrique, ni les positions, ni la connexion réseau, ni la durabilité du disque. L'appelant doit inclure son propre jeton de version terrain/positions dans le protocole de transaction. Ne pas interpréter accept(scene_ok,checkpoint_ok) comme autorisation suffisante pour sauvegarder ou modifier le monde ; il faut coordonner la scène et l'écriture réelle et traiter rollback sur le code existant.
1. Auditer tous les lecteurs de pending_room, pending_contraction et du schéma de reprise, notamment les échanges réseau. 
2. Brancher annonce sur état autoritaire et maintenir les effets de destruction, l'hostilité et les témoins, sans attendre la contraction.
3. Revoir les transactions stage_duo_contraction, rollback_duo_contraction et commit_contraction ; promotion FIFO seulement si la scène/position est acceptée. Ne jamais écraser une destruction intercalée.
4. Mettre à jour mémoire à deux horloges et migration complète v1 (contrat QA_ORG_01_MEMORY.md) sans perte des blessures, positions, marqueurs et bestiaire ; contrôler les anciennes sauvegardes via le lecteur v1 avant migration.
5. Tests rouges/verts en deux processus Godot (dont refus de passage, disque, reconnexion, deux morts dans le même tick et première contraction bloquée). Vérifier que le boss garde la règle validée H-11/H-18.
Aucune intégration ni fusion, aucune tâche supplémentaire demandée à Floz, aucun chevauchement avec Dot. QA-ORG-01 reste PARTIEL.
