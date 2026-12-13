# Pilote visuel Organica : parois de boyaux et quatre familles

Base exacte côté livraison : `72d10c6cf5c17f9c13b1f54f007774f0d2cdf751`; seul le registre de provenance diffère de `bbf046a` côté v2. Ce pilote est **séparé du lot complet CB44**. Ne pas fusionner ni publier en remplacement définitif.

## Arbitrages de Timothy (13/12 à 20 h 14, Paris)

1AB lèvres musculaires et replis mous ; 2ABC artères, poches sombres et film humide ; 3ABC mouvement longitudinal lent, petites pulsations déphasées et double battement avec repos ; 4AC sections serrées alternées avec des cavités plus profondes ; 5B voie principale lisible de loin et détour découvert de près ; 6BC matière par espèce et arêtes froides sur les corps sombres ; 7C Muté familier qui annonce son rôle, Abomination recomposée ; 8C Originels calmes au repos et stades ultérieurs agités ; 9C geste lisible en attaque ordinaire, code commun pour la grosse attaque ; 10BC première recette cœur après contraction, puis escarmouche dans un secteur à valve. Pas de modification de collision, position de seuil, timing, portée, règle ou sauvegarde.

## Ce que contient le pilote

- Deux nouveaux plans de parallaxe grenat sombre, parois exposées sur le dessus **et le dessous** à partir de la grille réelle. Les 4 banques de matière par rangée alternent par bandes cohérentes. Ancien atlas conservé en secours.
- Battement par deux, onde et petits retards dans les veines. En effets désactivés, les tracés restent visibles et immobiles. Rendu expérimental des aplats dans le corridor ; pas de flash rouge.
- Un anneau humide uniquement derrière les vraies valves du bloc, en retrait du marquage standard. Le seuil et le maintien restent inchangés. Les autres passages gardent leur fonctionnement et leur visuel.
- Quatre planches de pilotes à 512×192 : Parasite, Gardien, Sangsue et Anticorps. Originel/Muté/Abomination, 4 cellules repos et 4 cellules marche par stade. Matières propres, gris froid pour détacher les bords. Bouclier réel de l’Anticorps et arc historique de la Sangsue conservés comme dessin dynamique. Les six autres espèces conservent le repli historique sur ce pilote ; les prototypes antérieurs ne sont pas validés. Sources originales ImageGen et préparation des exports en espace de travail. Aucun changement de télémétrie de combat.

## Vérifié

Godot 4.7.2, import Linux. La recette dry-run vérifie avec un vrai héros : impact 600→0, maintien réel 37 frames, une contraction réelle, grille 3976585366→2803405911, valve inversée, puis échange de coups avec deux résidents près du vrai seuil, avec un télégraphe réellement dans le cadre. Même état d'avancement de la salle pendant le combat. Les atlas de la Sangsue et de l’Anticorps sont importables ; texture de paroi et anneau confirmés par le témoin. L'inventaire de provenance passe `--check` sur les chemins exacts de l'arbre de base plus les nouveaux assets.

## Non vérifié : rendu en jeu

Aucun PNG de rendu pour cette révision dans cet environnement. Lancer **Captures en jeu** sur une branche privée jetable et autorisée, scène `res://tests/organica_bowel_pilot.tscn`, args `--organica-bloc --hero=sabreur`, autres options désactivées. Exiger `CB44 PILOT` avec `mode=native`, `ok=true`, deux PNG 640×360 et `result.json`. Le pilote ne valide pas plusieurs architectures de salle distinctes, la lecture de toutes les attaques lourdes, l'export Web/Windows, ni le rendu duo. Revoir la lisibilité en niveaux de gris/effets OFF et les reflets d'attaque sur le vrai fond. Les maquettes esthétiques ne sont pas des captures moteur.
