# Décors provisoires de la brume

| Gravité | Constat |
| --- | --- |
| Information | `scripts/world/mist_marker.gd:89` charge un atlas facultatif et conserve le dessin géométrique de repli. La silhouette du piquet reste à 10 × 30 px, hors brin. Le filet et le bol occupent 44 × 40 px. L'ancre au sol et le choix d'état de l'hôte sont conservés. |
| Information | `scripts/world/mist_veil.gd:24` place le voile sous les acteurs et leurs télégraphes. Deux nappes au facteur horizontal de 6 % et 12 % ont des opacités de 16 % et 10 %. Elles restent fixes en effets réduits. `scripts/world/mist_veil.gd:78` découpe les rubans aux limites du secteur et de l’affleurement. |
| À vérifier en CI | `tests/suite_brume_decors.gd:4` couvre le chargement, les variantes, l’ancrage, la méta, la profondeur et le déplacement. Compilation, suite Godot, rendu en mouvement et coût en jeu à confirmer sur GitHub Actions. |

## Sources et planche

Trois sources originales ImageGen, mode intégré, sur fond transparent, sous `art/props/_sources/`. Les demandes portent sur un piquet basaltique à rainure transversale, deux perches portant un filet à losanges au-dessus d'un bol de cuivre, et un ruban de vapeur ardoise. La palette suit `art/environment/STYLE.md`. Pillow recadre et quantifie les sources sans tramage, ajoute le reflet et le brin et produit les deux nappes à partir du même ruban. La [planche](controles/brume_planche.png) montre les états et un montage statique sur l'Escarpement.

## Vérification recommandée

- Depuis la racine, régénérer avec `python3 tools/gen_brume.py` (Pillow), puis vérifier l'inventaire avec `python3 tools/gen_provenance_visuels.py --check`.
- Exécuter le workflow **Tests (hors ligne + réseau)** sur GitHub Actions. Pour isoler le chantier après import des ressources, passer `-- --only=res://tests/suite_brume_decors.gd` au runner.
- Pour documenter la lisibilité en jeu, produire une capture automatisée comparant une même scène de combat embrumée en effets normaux et réduits, avec acteurs et télégraphes dans le cadre. La planche Pillow montre les textures et leur opacité, hors moteur.
