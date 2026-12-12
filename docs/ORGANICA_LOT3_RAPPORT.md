# Organica, lot 3 — Terrain et contraction

Chaque salle du plan reçoit une galerie creusée dans la roche, avec des collisions et un seuil par voisin. La valve n’ouvre son passage que dans son sens. Les seuils restent au même endroit quand le sens change.

Dans l’essai autonome, `OrganicaTerrain.build(graine)` prépare les salles. À la destruction d’un cœur, `announce_contraction(salle)` renvoie un texte à afficher avant d’appeler `apply_contraction(occupants)` avec les positions à jour. La contraction inverse la valve et modifie les parois de la salle du cœur. Si le resserrement échoue, l’essai tente une autre voûte. Si aucun terrain ne convient ou si un héros est en l’air, il reporte le changement en gardant la destruction du cœur.

Le validateur vérifie les galeries avant leur installation. ReachSim contrôle l’appui, la place du corps et l’accès à chaque sortie depuis les positions du duo, avec les paramètres des trois héros. Le passage se fait par la marche et convient donc à toutes leurs voies. Le jeu public n’appelle pas cet essai.

La suite GEN-02/03 couvre cinq graines, les seuils dans les deux sens, le changement de terrain, un héros près de la paroi et un autre dans une salle distante. Elle force aussi le rejet d’une galerie bouchée. Les vérifications locales sont statiques. Claude exécutera la suite Godot sur GitHub.

## Non vérifié
Ajouté par Claude le 07/12 (récit H-8). Depuis ce rapport, la suite GEN-02/03 passe sur GitHub Actions
(run du 07/12, 9 716 tests sans réseau verts). Reste non vérifié : le ressenti du resserrement en vraie partie
(Organica n'est pas encore jouable), et le comportement avec un héros qui saute pile au moment de la contraction.
