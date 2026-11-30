# Fonds des cavernes

## Constats

| Gravité | Observation |
|---|---|
| Moyenne | Les voûtes des routes A et B se lisent comme des aplats. Le dialogue de Lisandre traverse la même paroi brune uniforme. Voir [Route A](media_j8b/u11_a1_voute_combat.png), [Route B](media_j8b/u11_b1_corniche_combat.png) et [Lisandre](media_pnj/pnj_dialogue_manette_ps5_lisandre.png). |
| Moyenne | Les galeries du Carrefour et du Puits se distinguent difficilement derrière le combat dans les captures u11. Les panoramas de ces deux lieux étaient mélangés à 60 %. Voir [Carrefour](media_j8b/u11_carrefour_gradins_bataille.png), [Puits](media_j8b/u11_puits_martelement.png) et [rapport u11](J8B_U11_RAPPORT.md#ce-qui-est-fait). |

## Peinture et intégration

La source [ImageGen](../art/environment/_sources/cave_fonds.png) est une planche à quatre panneaux. Le prompt demandait un aqueduc en ardoise et des strates inclinées pour l’Escarpement, un réseau de canaux noyés en pierre ocre pour les Basses Terres, des galeries à arcades croisées pour le Carrefour et un réservoir voûté à conduites et éboulis pour le Repaire. Les quatre compositions sont latérales, en lumière diffuse, sans personnages ni plateformes de jeu.

Le [générateur](../tools/gen_cave_fonds.py) réduit chaque panneau au plus proche voisin, raccorde les bords sur 64 px et applique une palette de 17 valeurs au plus sans tramage, teintée d’après les cases BACK de l’atlas. La [planche de contrôle](controles/fonds_planche.png) juxtapose trois répétitions par lieu.

| Lieu | Luminance moyenne | Pic | Écart moyen au raccord |
|---|---:|---:|---:|
| Escarpement | 0,140 | 0,204 | 0,000 |
| Basses Terres | 0,140 | 0,205 | 0,000 |
| Carrefour | 0,140 | 0,204 | 0,000 |
| Repaire | 0,141 | 0,204 | 0,000 |

Valeurs calculées en RVB normalisé, avec les coefficients utilisés par `Color.get_luminance()`. Les quatre textures totalisent environ 3,52 Mio à 4 octets par pixel sans mipmaps. La source et la planche servent à la production et au contrôle.

[TerrainSkin, lignes 23–51 et 141–198](../scripts/terrain/terrain_skin.gd) mélange le panorama à 80 % avec la tuile. Les strates et les coulures modulent la paroi en coordonnées monde. La parallaxe horizontale du panorama suit 15 % du déplacement caméra, arrondie au pixel, et boucle sur 640 px. L’alpha de la tuile fait masque, y compris sur les coins rognés, et laisse le ciel visible. Le shader accepte une couche intermédiaire optionnelle à 30 %. La profondeur des panoramas suffit pour cette passe, aucun `cave_mid.png` n’est livré. La modulation du Refuge reste celle de son atlas. Les métadonnées des deux nouveaux imports reprennent le gabarit du Carrefour.

Le diff concerne l’habillage. Les indices, la grille et le protocole réseau restent identiques. `DecorDresser` est absent de `main` dans ce dépôt. Sur `dev/decor-integration`, le décor automatique utilise les plans z −3 et +1, au-dessus du plan de paroi z −21. Compatibilité des plans vérifiée par lecture.

## Vérification

**Effectué sur la VM** · Contrôle Pillow 13.0.0 sur les quatre panoramas et leur planche, inspection visuelle de la source, de la planche et des cinq captures de référence, relecture du GDScript et contrôle `git diff --check`.

```sh
python3 tools/gen_cave_fonds.py --check
```

**À vérifier sur GitHub Actions** · Après l’import des textures, lancer uniquement la suite ciblée lorsque `pgrep -x godot` est vide. La [suite u11](../tests/suite_j8b_u11.gd) couvre le chargement, le masque du ciel, la luminance, le raccord et la comparaison des cases et des instantanés de collision avec l’habillage procédural.

```sh
if ! pgrep -x godot >/dev/null; then
  timeout -k 10 900 choom -n 1000 -- godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_j8b_u11.gd
fi
```

Pour les captures, copier `tests/fonds_shots.gd` et `tests/fonds_shots.tscn` dans le checkout de référence `ff73ed5`. Exécuter avec `--phase=avant` sur cette référence, puis avec `--phase=apres` sur la version modifiée. Rassembler les PNG dans `docs/media_fonds/`. La scène cadre les sites sur des cellules de grotte praticables et fixe la graine des routes à 4242. Pour les télégraphes du Puits, rejouer également `tests/u11_shots.tscn` sur les deux versions avec des dossiers de sortie distincts.

```sh
studio-display godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy \
  --fixed-fps 60 res://tests/fonds_shots.tscn -- --phase=apres --out=res://docs/media_fonds
```

L’import, la compilation des scripts et du shader, les tests et les captures Godot restent à vérifier. Comparer la visibilité des silhouettes et des télégraphes en combat, puis la stabilité du motif pendant un déplacement de caméra.
