# Taille d’Eau

Création originale pour **Roguelite Branches**, dessinée sur une grille de pixels. Le corps privilégie les ouvertures, les chiffres distincts et une chasse proportionnelle. Les titres reprennent les proportions du corps avec des empattements courts et des angles taillés, inspirés des inscriptions des Fontainiers.

| Fichier | Emploi | Tailles internes |
| --- | --- | --- |
| `taille_deau_texte.ttf` | HUD, menus, aide, répliques | 12 px en mode normal, 24 px en texte agrandi |
| `taille_deau_titres.ttf` | Titres d’écran, lieux, noms de PNJ, cartons et panneaux | 12 px pour les libellés, 24 px pour les titres et les libellés agrandis |

À **12 px** natifs, un carré vaut un pixel de l’image 640 × 360. Chaque carré occupe deux pixels par côté à **24 px**. Pour d’autres usages, choisir un multiple entier de 12 px. La fenêtre du jeu applique son propre agrandissement entier en nearest.

| Métrique | Unités TrueType | Pixels à 12 px |
| --- | ---: | ---: |
| Em | 1 200 | 12 |
| Carré de dessin | 100 | 1 |
| Hauteur de capitale sans accent | 700 | 7 |
| Hauteur des minuscules courtes | 500 | 5 |
| Ascendante / descendante | 1 000 / 200 | 10 / 2 |
| Hauteur de ligne, sans supplément | 1 200 | 12 |
| Chasse du corps (espace compris) | 200 à 800 | 2 à 8 |
| Chasse des titres (espace compris) | 200 à 800 | 2 à 8 |

Les deux polices contiennent les 95 caractères de l’ASCII imprimable, puis `àâäçéèêëîïôöùûüÿæœ` et `ÀÂÄÇÉÈÊËÎÏÔÖÙÛÜŸÆŒ`, ainsi que `« » ’ ‘ “ ” … – — · • × ° ← → ↑ ↓ ✕ ○ □ △`. L’espace insécable pointe vers le glyphe de l’espace. Les planches sources sont dans [`_sources/`](_sources/). La [planche de contrôle](../../docs/controles/polices_planche.png) reproduit la grille en 1× et 2×.

Depuis la racine, avec Python 3 et Pillow, lancer `python3 tools/gen_polices.py` pour régénérer les TTF et le PNG. Ajouter `--check` pour vérifier les fichiers existants et la largeur des dialogues.

Les polices et leurs planches sont sous [CC BY 4.0](../LICENSE.md). Crédit à indiquer **Roguelite Branches**.
