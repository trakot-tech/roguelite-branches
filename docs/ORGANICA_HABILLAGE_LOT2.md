# Organica · lot 2 : les dix bêtes et leurs mutations

Patch autonome sur `72d10c6cf5c17f9c13b1f54f007774f0d2cdf751`. **Ne pas superposer sur les GDScript du pilote boyaux** : ce dernier est une branche d’essai indépendante. Les quatre planches du pilote sont ici remplacées par leur forme finale, et les six autres familles rejoignent la scène de capture. Garder les références en branches privées jusqu’à la vraie recette et la décision de publication.

## Direction approuvée le 13/12 à 20 h 14

6BC matières propres et arêtes froides sur les corps sombres ; 7C Muté familier qui annonce son rôle, Abomination recomposée ; 8C Originels calmes au repos et stades ultérieurs plus agités ; 9C geste lisible en attaque ordinaire, signal commun pour la grosse attaque (fenêtres, zones, règles inchangées). Trois stades par silhouette plutôt que trois couleurs. Après clarification, les dix IDs et noms du registre restent inchangés (Assimilé, Génitrice et Tisseur nerveux inclus).

## Contenu

- 10 atlas PNG de 512 × 192, 3 stades × 8 cases de 64 × 64 (4 au repos, 4 en déplacement), soit 240 cellules. Certaines boucles tiennent volontairement une pose. Les planches natives sources et le générateur sont inclus : `python3 tools/gen_organica_beasts.py`.
- Exemples : le petit Parasite bas gagne des pattes de bond, puis se divise visuellement en deux masses ; le Gardien prend une armure puis quatre bras ; l’Œil développe un iris en fente puis des paupières dissociées ; la Sangsue développe un siphon puis une silhouette rayonnée ; l’Anticorps reste rapide et angulaire, puis ouvre de grosses griffes ; la Gueule gagne une seconde mâchoire ; l’Assimilé se dédouble au crâne ; la Génitrice se charge de sacs ; le Tisseur se ramifie ; le Dévoreur développe une cavité digestive.
- Repli historique si l’image est absente, invalide ou si l’art est désactivé. À l’inverse, les cadres et petits pics historiques de mutation laissent place aux nouvelles silhouettes. Repères réels conservés : bouclier présent, techniques mémorisées, liens actifs, appétit du Dévoreur et état de cadavre/serviteur. Un événement que le protocole n’envoyait pas précédemment n’est pas inféré du stade.
- Les annonces natives, la lisibilité en daltonisme, l’impact, les collisions et la vitesse restent en place. Certaines attaques usuelles ont une préparation de forme propre à l’espèce. Six attaques fortes (bond, gros coup, rayon, langue, trait et zone) reçoivent brièvement le même signe de corps au début du vrai windup existant. Ce signe ne change ni l’ouverture ni le toucher.

## Vérifié

Godot 4.7.2 Linux ; 11/11 contrôles ciblés et 106/106 contrôles historiques Organica lots 8–11 (le bruit de fin de scène de l’ancien Tisseur existe aussi sur la base). Comprend stage/identité via la vraie fabrique de réplique, dimensions des 30 corps et positions de collision, petit Parasite, et Gardien avec le même télégraphe symétrique 30×22. Galerie dry-run : 30 acteurs réels, 60 liaisons de variantes et 240 cellules d’atlas importées, zéro PNG ; ancrage constant à la ligne 58, alpha binaire, pas de débordement. Sur planches, chevauchement de silhouette Originel/Abomination compris entre 7 % et 61 % au même pivot (contrôle de forme, pas preuve de lisibilité en mouvement). Provenance vérifiée avec `--check` sur l’inventaire d’art de la base exacte et des nouveaux visuels.

## Non vérifié : rendu en jeu

Aucun rendu natif CB44 final ni export Web/Windows depuis cet environnement. Sur candidat privé autorisé, lancer **Captures en jeu**, scène `res://tests/organica_species_shots.tscn`, args vides, autres options désactivées. Exiger un `CB44 SPECIES` OK natif, le manifeste et les six PNG à 640 × 360, pas la seule conclusion verte. Pour la lecture de combat et la cohérence avec les boyaux, Claude peut ensuite produire les vrais rendus de la salle après contraction et de la valve sur une branche d’assemblage privée, en réutilisant le pilote. Assurer le contraste des petites bêtes et de la Gueule, la lisibilité de l'animation et du rouge d’attaque. Une planche d’assets n’équivaut pas à une image en combat.
