# Recette V1 — 28/11/2026 (mandat autonome)

Commit de référence : `main` au tag `recette-v1`. Machine : serveur de test Linux, Godot 4.7.2 headless.

| Vérification | Résultat |
|---|---|
| Suites hors ligne (`tests/test_runner.tscn`) | **747 ok, 0 échec** (578 historiques + 169 ajoutés pendant le mandat) |
| Suite réseau à deux processus (`tools/run_net_tests.sh`) | **22 scénarios, TOUT PASSE** (19 historiques + T-06, T-15, T-16) |
| Export Web : paquet de données | OK sur la VM (`--export-pack`, 0,6 Mo) ; export complet (wasm) en CI GitHub (manque de RAM sur la VM) |
| Validation Godot | OK |

## Critère de fin de V1 (cahier 05 §5)
| Clause | Preuve | Statut |
|---|---|---|
| Sauvegarde neuve → refuge, région, pillage, soutien d'un camp | `loop_report`, `suite_j4_conflict`, T-01 (`suite_v1`) | automatisé ✔ |
| Vaincre le chef adverse en solo et en coop | `loop_report`, scénarios 11/12/20, T-12 | automatisé ✔ |
| Sortie de fin de contenu sans fausse victoire finale | `suite_j6:test_outcome_distinction` | automatisé ✔ |
| Repartir avec conséquences + surnaturel garanti | `loop_report`, T-10, T-11, T-18 | automatisé ✔ |
| Accès au palier garanti (bris, cycles tardifs) | T-07, T-19 (`suite_v1`) | automatisé ✔ |
| Réseau et sauvegardes sans perte ni duplication | T-06/15/16/17, profil + SaveStore durci (`test_u7*`) | automatisé ✔ ; LAN/Internet réels : **humain** |
| Deux héros lisibles | planche pixel art V1 [D] (`docs/media_v1/`) | **humain** |
| Deux héros réellement équilibrés | bots : `chief_report` (écart ×1,45 face aux Crêtes) | **humain** |

Audio Web : sons synthétisés au démarrage (aucun fichier) ; Godot reprend le contexte audio du navigateur au premier geste ; sourdine/volume dans Options (persistés). À confirmer dans le navigateur (unité 13).

Ce qui reste à juger par un humain : `docs/TESTS_HUMAINS_RESTANTS.md`.
