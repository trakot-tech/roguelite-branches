# Animations du Geôlier

Deux générations ImageGen intégrées prennent la [planche du Geôlier](../art/enemies/_sources/geolier.png) comme référence. La consigne de la [planche de combat](../art/enemies/_sources/geolier_animations.png) reprenait le gardien de profil droit en armure d’ardoise rivetée, avec treuil de bronze et verrou de pierre, en pixel art à échelle constante sur fond transparent. Elle demandait quatre pas, quatre poses de respiration, les gestes successifs des cinq coups, puis le genou à terre et le redressement. La [bande complémentaire](../art/enemies/_sources/geolier_transition.png) demandait deux gestes de décrochage du contrepoids et deux pas de retrait vivant avec la clef.

Pillow sélectionne les poses, retire le halo par seuil alpha, réduit au plus proche voisin et aligne l’axe du corps sur le pivot (32, 64). La [planche active](../art/enemies/geolier/geolier_animations.png) et son [masque](../art/enemies/geolier/geolier_animations_mask.png) contiennent 38 images en cases de 64 × 64, à environ 45 px de haut au repos.

Le repos boucle à 3 images/s et la marche à 7 images/s lorsque le Geôlier se déplace. Les annonces utilisent trois images par coup, avec deux pour la traîne. La progression suit le compte à rebours réel, y compris sous givre. La phase active affiche immédiatement la frappe et chaque récupération a sa propre pose. Le décrochage compte deux images. Après la défaite, le Geôlier met un genou à terre, se relève puis s’éloigne avant la fin du fondu. Le déplacement du retrait est visuel.

Les annonces au sol, zones, dégâts et durées de combat suivent les règles V2. L’hôte transmet déjà les phases et leurs compteurs dans le protocole 5.

Vérifications locales avec Pillow et l’inventaire des visuels. Les suites Godot, la lecture en jeu et la vérification en coop restent à exécuter en CI.

```sh
python3 tools/gen_geolier_sprites.py --check
python3 tools/gen_provenance_visuels.py --check
```
