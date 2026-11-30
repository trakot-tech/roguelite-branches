# Roche et décors du terrain creusé

## Constats et gravité

| Gravité | Constat et changement | Référence |
| --- | --- | --- |
| Élevée, lisibilité du volume | Le retour sur la route A décrit de grandes masses d’ardoise uniformes. Le shader accorde les strates à chaque lieu et réserve la modulation à l’intérieur des massifs, avec une version atténuée pour les crêtes de fond. Le niveau de profondeur vient de la distance à l’air. | [TerrainSkin, choix de la profondeur](../scripts/terrain/terrain_skin.gd#L273), [shader](../scripts/terrain/rock_mass.gdshader) |
| Moyenne, densité et répétition | L’Escarpement creusé passe d’une cible d’un décor par 72 px à un par 42 px. L’échantillonnage des surfaces passe de 24 à 16 px et l’écart entre décors de 14 à 9 px. La part hors-sol est plafonnée à environ 40 % de la cible. Le poids d’un motif diminue à chaque réemploi. Les cailloux existants sont admissibles au sol, derrière les acteurs. | [DecorDresser](../scripts/world/decor_dresser.gd#L80) |

Les coordonnées monde maintiennent les strates en place lorsque la caméra bouge. L’Escarpement prend une ardoise oblique, les Basses Terres des bancs de schiste, le Repaire des orgues basaltiques, le Refuge et le Carrefour un lit rocheux moins incliné. La maçonnerie reçoit des assises décalées et des joints. Veines, conduites fossiles, racines et cristaux sont dessinés dans la masse. Le shader conserve l’alpha des tuiles et utilise trois matériaux partagés par atlas en cache, sans texture supplémentaire. Le fond peint du Carrefour et du Repaire garde sa composition existante.

Les Basses Terres, le Carrefour et le Repaire gardent leurs cibles respectives de 78, 70 et 78 px. Les tests existants couvrent leurs ancrages et zones réservées. Pour l’Escarpement, les cailloux passent par les mêmes contrôles de contact et d’exclusion que les autres sprites.

## Luminance

Mesure Python sur les PNG RGBA d’origine, comme dans la suite U11. Chaque moyenne prend les pixels d’alpha supérieur à 0,5 et calcule `0,2126 R + 0,7152 G + 0,0722 B` sur les composantes normalisées. Les niveaux regroupent les trois colonnes par profondeur dans les rangées ROCK, MASONRY, ROCK_B et ROCK_C. Le liseré prend les deux premières lignes du masque supérieur.

| Lieu | Niv. 0 | Niv. 1 | Niv. 2 | Niv. 3 | Niv. 4 | Liseré |
| --- | ---: | ---: | ---: | ---: | ---: | ---: |
| Escarpement | 0,292 | 0,273 | 0,253 | 0,234 | 0,214 | 0,490 |
| Basses Terres | 0,315 | 0,295 | 0,275 | 0,256 | 0,236 | 0,490 |
| Refuge | 0,245 | 0,226 | 0,206 | 0,187 | 0,167 | 0,415 |
| Carrefour | 0,299 | 0,279 | 0,259 | 0,240 | 0,220 | 0,495 |
| Repaire | 0,206 | 0,186 | 0,166 | 0,147 | 0,127 | 0,390 |

Le shader plafonne la luminance de sortie à 0,39 ou à celle du pixel source si elle est supérieure. Les inclusions varient de trois centièmes par canal au plus environ avant modulation. Ces chiffres décrivent les sources et la borne du shader. La luminance finale des captures et le contraste des acteurs et télégraphes restent à vérifier en jeu.

## Vérification recommandée sur GitHub Actions

1. Exécuter le workflow de tests. La suite U11 vérifie le choix des matériaux, la profondeur, le liseré, la reproductibilité de la construction par tranches et la conservation des collisions. La suite décor demande au moins 12 placements et 4 variantes sur les trois cartes J8 d’a1 échantillonnées dans le réservoir.
2. Exécuter « Captures en jeu » avec `res://tests/decor_shots.tscn`. Comparer `j8_a1.png` et `j8_a1_sortie.png` à la route B, au Refuge, au Carrefour et au Repaire. Vérifier que les inclusions restent dans la roche, que les décors sont en contact et qu’aucune forme ne suggère un appui praticable.
3. Exécuter le même workflow avec `res://tests/u11_shots.tscn`. Contrôler en particulier les deux télégraphes du Puits sur le basalte. Relever la luminance sur les captures si le contraste paraît insuffisant.

Godot, les suites et les captures n’ont pas été lancés sur le serveur. La compilation du shader, les seuils réels de densité et le coût du rendu restent à confirmer sur Actions.
