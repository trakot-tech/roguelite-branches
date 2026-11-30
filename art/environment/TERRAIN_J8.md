# Terrain creusé J8

L’Escarpement associe des strates d’ardoise froide à un liseré de mousse grisée. Les Basses Terres mêlent schiste, terre ocre et arches maçonnées. Le Refuge prend une pierre chaude, le Carrefour une roche gris-bleu et le Repaire un basalte violet sombre. Les voûtes et les piliers lointains du Carrefour et du Repaire laissent les accents vifs aux acteurs et aux télégraphes.

Depuis la racine du dépôt, avec Python 3 et Pillow :

```sh
python3 tools/gen_terrain_atlas.py
```

Le script prélève le grain des planches ImageGen `_sources/j8_*_matieres.png`, l’accorde aux palettes des décors existants et dessine les arêtes et les coins sur la grille native. Il régénère les cinq `terrain_j8.png` (RGBA8, 248×88, cases de 8×8), les deux `cave_far.png` (640×360) et la planche `docs/controles/atlas_j8_planche.png` au facteur 4 en nearest. Les sources des cavernes sont conservées dans `_sources/j8_*_cave.png`.

À l’intégration, afficher en nearest sans mipmaps et conserver les panoramas existants aux ouvertures. Prévoir la composition du fond de caverne avec le calque `BACK_CAVE`, dont les tuiles pleines sont opaques. Vérifier à 640×360 les liserés de collision, les voûtes et la lisibilité des combats.
