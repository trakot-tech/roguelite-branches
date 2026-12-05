# Combat V4 · Lot 15a · Poses du Sabreur

La [planche source](../art/heroes/_sources/sabreur/poses_v4.png) de 1 774 × 887 px a été générée avec ImageGen intégré en prenant la planche du Sabreur pour référence. Consigne donnée à ImageGen — huit sprites détourés sur deux rangées, de profil droit, avec tenue ardoise, cheveux noirs, écharpe bleu-vert et katana clair. La rangée haute montre la lame levée, la coupe basse, la frappe en fente de sortie d’esquive et la coupe horizontale en appui. La rangée basse montre leurs reprises, sans effets dessinés dans les sprites.

[Pillow](../tools/gen_heros_v3_sabreur.py) détoure et découpe les silhouettes, applique la palette du Sabreur et les réduit au plus proche voisin. Les quatre animations occupent les rangées 16 à 19 de la [planche active](../art/heroes/sabreur/sabreur_sheet.png) dans des cases de 96 × 64 px au pivot (48, 56). Les seize rangées précédentes sont identiques pixel pour pixel, y compris dans les deux masques.

L’impact ouvre chaque animation. Le léger et le lourd sélectionnent la pose selon leur direction d’impact. Une frappe de sortie d’esquive garde sa silhouette caractéristique quelle que soit la direction tenue. La Coupe de précision utilise sa pose dès l’activation. Les animations jouent une seule fois puis cèdent à la locomotion à la fin du verrou existant. Les rectangles des quatre coups suivent le réglage des effets et les silhouettes restent visibles en mode désactivé. Les commandes, zones, dégâts et durées de verrou sont conservés. La pose est facultative dans les instantanés et dans l’état utilisé pour le rejeu, avec le protocole actuel.

La régénération pixel pour pixel, les pivots des huit cases et la provenance ont été vérifiés localement. La [suite Godot](../tests/suite_poses_sabreur.gd) couvre les tailles, les appuis, la sélection des poses, les états reçus et le retour au repos. Son exécution et la vérification en jeu restent à faire en CI.

```sh
python3 tools/gen_heros_v3_sabreur.py --check
python3 tools/gen_provenance_visuels.py --check
```

Le commit reste à créer. Les métadonnées Git du worktree sont montées en lecture seule et Git ne peut pas créer le verrou de l’index.
