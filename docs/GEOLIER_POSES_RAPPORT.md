# Geôlier V4 · Lot 4

Une génération ImageGen intégrée a produit la [planche source](../art/enemies/_sources/geolier.png) de 1 448 × 1 086 px. La consigne décrivait un gardien de cachot original, massif, de profil droit, en armure d’ardoise et de fer riveté, avec un treuil de bronze et un verrou de pierre relié par câble. Le rendu demandé était du pixel art 16 bits, en aplats aux contours foncés, éclairé d’en haut et sur fond transparent. L’échelle de référence est celle du chef des Puits, dont le repos mesure 45 px de haut.

| Rangée source | Poses de gauche à droite |
| --- | --- |
| 1 | Repos, pas de marche, verrou levé à deux mains, verrou projeté vers l’avant |
| 2 | Main sur la manivelle, levier de grille tiré, deux câbles levés, deux câbles abaissés |
| 3 | Appuis calés et câble tendu, traction du poids au ras du sol, décrochage du contrepoids, genou à terre et clef tendue |

[Pillow](../tools/gen_geolier_sprites.py) extrait les 12 cases, détoure le fond semi-transparent par seuil alpha, réduit au plus proche voisin à une échelle commune et aligne le corps sur le pivot (32, 64). La planche active comporte douze cases de 64 × 64 px en colonne. Le masque blanc reprend exactement leur alpha.

Le Geôlier sélectionne l’annonce et la frappe du coup en cours. Le décrochage s’affiche jusqu’à 0,45 s pendant l’attente existante à mi-vie. La défaite conserve le retrait avec fondu. Le verrou utilise le claquement court du jeu, le treuil et le contrepoids le tintement métallique. Le contour, le remplissage et les hachures empruntent le rendu partagé des télégraphes. L’intégration du sprite est limitée au Geôlier de la salle de test.

Les vérifications locales portent sur la régénération pixel pour pixel et l’inventaire des visuels. La suite Geôlier vérifie aussi les dimensions, le contenu des cases et la sélection des poses d’attaque. Les suites Godot et les captures restent à exécuter sur GitHub Actions. Le workflow « Captures en jeu » accepte `res://tests/geolier_shots.tscn` pour produire les quatre annonces en mode normal, daltonisme, effets réduits et effets désactivés.

```sh
python3 tools/gen_geolier_sprites.py --check
python3 tools/gen_provenance_visuels.py --check
```
