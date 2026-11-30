# Taille d’Eau · rapport de contrôle

| Gravité | Constat | Vérification |
| --- | --- | --- |
| Aucune anomalie au contrôle hors moteur | Les deux fichiers couvrent les 152 caractères requis par police. Les contours sont des carrés sur la grille de 100 unités, les chasses sont entières aux tailles d’emploi et seul le glyphe espace est vide. | [Générateur et contrôle](../tools/gen_polices.py), [planche 1× et 2×](controles/polices_planche.png) |
| Aucune anomalie au contrôle des chasses | La ligne la plus large du corpus fait 59 caractères. Elle mesure 238 px en 12 px et 476 px en 24 px, soit 242 et 480 px avec les 4 px réservés au contour. La boîte offre exactement 550 px et pagine à trois lignes. | [Corpus](../data/narration/pnj.json), [boîte de dialogue](../scripts/ui/dialogue_box.gd) |
| À valider sur GitHub Actions | Le thème utilise Taille d’Eau Texte. Le lettrage gravé sert aux titres d’écran, aux cartons, aux noms de lieux et de PNJ et aux panneaux. Les imports demandent un raster monochrome sans sous-pixel, hinting ni mipmaps. | [Thème](../ui/theme_principal.tres), [tailles](../scripts/core/game_settings.gd), [suite Godot](../tests/suite_polices.gd) |
| À valider sur GitHub Actions | Les sorties affichent leurs flèches. Le Repaire garde son libellé et le calcul d’identité du Refuge réutilise les libellés historiques pour préserver les reprises. | [Libellés](../scripts/run/sector_defs.gd), [identité du site](../scripts/terrain/site_dug.gd) |

Les signes PlayStation sont livrés dans les fontes. Les invites conservent les noms seuls pour garder assez de place aux libellés en 24 px.

## Reproduction

```sh
python3 tools/gen_polices.py --check
```

Le contrôle compare les TTF à l’encodage canonique des planches et vérifie que FreeType lit les chasses et l’encre. Il compare aussi les pixels du PNG à la planche générée. L’environnement de travail était un venv local avec Pillow. La génération TrueType utilise la bibliothèque standard de Python.

Godot et les captures restent à exécuter sur GitHub Actions. Après l’import des ressources, la suite générale charge automatiquement le contrôle des polices. Pour lancer ce contrôle seul sur le runner CI :

```sh
godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_polices.gd
```

Contrôler sur les captures l’alignement des pixels en 640 × 360, le défilement au clavier et à la manette et les retours à la ligne en 24 px. Couvrir l’écran titre, la pause, les options et commandes, le bilan, le HUD, les cartons, le dialogue et les sorties.
