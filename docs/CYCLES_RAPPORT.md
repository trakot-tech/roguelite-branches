# Cycles et mystères

Chantier « Cycles tardifs limités à la géométrie » et « Mystères et conséquences » (section Monde de `docs/RESTE_A_FAIRE_CAHIER.md`). Décision du joueur [V] du 01/12. Les valeurs nouvelles sont **[T]**, les noms sont des noms de travail **[P]**.

## A. Brume des filets : un cycle qui change les habitants

| Point | Fait | Preuve |
| --- | --- | --- |
| Variation observable sur une rencontre | Dans la brume, les lanceurs se terrent. Un rôdeur au contact (grunt) tient chacun de leurs postes, avec le même nombre d'ennemis. Les grunts du secteur avancent à tâtons : détection 190 → 104 px, alerte doublée conservée. Une bannière décrit le phénomène à l'arrivée et un voile pâle couvre le secteur. | `scripts/world/mist_defs.gd:66`, `scripts/arena/test_arena.gd:908`, `scripts/enemies/grunt.gd:68`, `scripts/world/mist_veil.gd:58` |
| Superposition avec un second phénomène | La brume ne touche que les habitants et l'affleurement que les appuis. Les deux phénomènes peuvent tenir le même secteur, a1 ou b1. Pendant un affleurement, la brume se déchire dans sa zone. | `scripts/world/mist_veil.gd:41`, `scripts/arena/test_arena.gd:1068` |
| Cycle tardif, déterministe | Le tirage dépend de la graine du monde et du numéro d'expédition. Rien n'apparaît avant la première victoire de palier ni à la première expédition. Les chances sont de 30 % par route, et de 65 % pendant la saison des brumes, une expédition sur trois. | `scripts/world/mist_defs.gd:39`, `scripts/arena/test_arena.gd:1321` |
| Combinaisons et accès au chef | Le test couvre 12 combinaisons J7 (2 routes × {aucun, intro, alt} × {sans, avec brume}) avec `RunGraph.validate_sector` et `validate_phenomenon`, ainsi que le graphe complet pour chaque route embrumée. Il vérifie aussi toutes les cartes du réservoir J8. En jeu, il fait traverser b1 avec la brume et l'affleurement, puis rejoint le Carrefour et trouve le chef au repaire. La brume n'est jamais posée au Refuge, au Carrefour ni au repaire. | `tests/suite_cycles.gd` (`test_all_combinations_j7`, `test_combinations_pool`, `test_arena_superposition_and_chief`) |
| Coop | Seul l'hôte tire le plan (`run["brume"]`) et applique les habitants. L'invité reçoit le plan par le `run` déjà présent dans la méta et pose le voile de son côté. Le **protocole 5 est conservé**. Un ancien hôte n'envoie pas de clé et l'invité n'affiche alors aucune brume. | `scripts/arena/test_arena.gd:2404` |

## B. Piste du filet d'avant (indépendante de la ligne d'ambre)

1. **Indice des Basses terres** : un piquet de pierre taillée porte une rainure polie à hauteur de genou.
2. **Indice de l'Escarpement** : un piquet jumeau présente la même usure, tournée vers l'autre rive. L'ordre est libre. Chaque indice se relève une fois, à l'appui court.
3. **Expérimentation** : une fois les deux indices réunis, le joueur examine un piquet **par temps de brume**. Sans brume, il lit « rainure sèche, rien ne s'y dépose par ce temps » et la piste n'avance pas. Aucune flèche ni consigne n'est donnée. Pour que l'essai reste possible, une brume est garantie à chaque départ pair tant que la piste attend.
4. **Conséquence durable** : le piquet garde un brin et un filet tendu apparaît au Refuge, avec un grand bol où perle l'eau. Nève et Lisandre ont des répliques propres. La piste ne donne aucune puissance et ne commande aucun passage obligatoire.

Pour la narration, les Fontainiers ont taillé l'eau et les filets à brume nourrissent encore quelques bols (`docs/narration/BIBLE.md`). Nève reprise les filets et Lisandre tient le registre (`PNJ.md`). Aucune réplique n'établit de causalité avec l'affleurement ou l'ambre.

| Élément | Preuve |
| --- | --- |
| Logique pure, champ `mist_progress` séparé de `amber_progress` | `scripts/world/mist_mystery.gd:58`, `scripts/world/world_state.gd:85`, `:359`, `:421` |
| Décors, placement sur appui à 96 px au moins de l'ambre et des PNJ, hors de portée ennemie si possible | `scripts/world/mist_marker.gd:20`, `:53` |
| Examen par le chemin de l'ambre : même appui court, même paquet réseau, l'hôte arbitre | `scripts/arena/test_arena.gd:998`, `:1026`, `:1111` |
| Sauvegarde du monde et point de reprise, fusion monotone à la reprise | `scripts/arena/test_arena.gd:1128`, `_world_from_recovery` |
| État du piquet chez l'invité : clé de méta facultative `piquet` | `scripts/arena/test_arena.gd:2395`, `meta()` |
| Répliques et textes | `data/narration/pnj.json:1021` (`neve.filet.ancien`, `neve.ambiance.piquet`, `lisandre.ambiance.filet_ancien`), `data/narration/guide.json:36`, `scripts/npc/npc_lines.gd:124` |

## Compatibilité et équilibrage

- Les anciennes sauvegardes, sans `mist_progress`, sont lues comme une piste vierge. Une valeur altérée est ignorée et une expérience sans ses deux indices n'est pas reconnue. Une ancienne reprise sans `run["brume"]` est lue sans brume.
- Aucune valeur existante n'a été modifiée. `Grunt.DETECT_RANGE` reste à 190 et le multiplicateur nouveau vaut 1,0 hors brume. Dans la brume, le remplacement à nombre égal garde les sorties, le décompte et les récompenses identiques. La difficulté change de nature, du tir vers le contact. Elle n'est pas mesurée.

## Tests

`tests/suite_cycles.gd` est branchée à la fin de `tests/test_runner.gd`. Elle couvre :

- le déterminisme par graine et les fenêtres d'apparition ;
- les combinaisons et l'accès au chef ;
- le réservoir J8 ;
- la logique et l'indépendance de la piste ;
- les anciennes sauvegardes ;
- les textes ;
- la chaîne en jeu avec panne et reprise ;
- la coop hors ligne : l'invité examine et l'hôte arbitre ;
- le redémarrage.

Dernière exécution GitHub du code (`claude/cycles`, commit « Test cycles : retirer aussi les tirs en vol… ») : hors ligne `RESULTAT : 4425 ok, 0 echec(s)` (dont la suite cycles) et `RÉSULTAT RÉSEAU : TOUT PASSE` — run 46625632377 du dépôt de développement. Rien n'a été exécuté localement.

## Décors provisoires

- Le piquet de pierre (10 × 30 px) a trois états. Le filet du Refuge (44 × 40 px) comporte deux perches, des mailles et un bol de cuivre sous la goutte animée.
- Deux nappes de brume se déplacent à des vitesses différentes, avec une légère parallaxe horizontale. Elles sont dessinées sous les acteurs et leurs télégraphes. La déchirure de l'affleurement découpe les deux nappes et l'option « effets réduits » les fige.
- [Planche de contrôle](controles/brume_planche.png) et [rapport du chantier](brume_decors_RAPPORT.md).

## Preuves automatiques prévues

- La suite `suite_brume_decors.gd` vérifie le chargement des textures, les états du piquet, l'ancre et les données de l'hôte, l'ordre de rendu et les offsets de parallaxe.
- `suite_cycles.gd` couvre déjà les combinaisons brume et affleurement, l'examen par l'invité, les anciennes sauvegardes et la reprise.
- La perception de la météo et la lisibilité en situation restent à documenter par des captures automatisées sur une carte avec rôdeurs et télégraphes. Le ressenti d'équilibre, la découverte spontanée du lien entre brume et rainure, et le ton du texte restent des appréciations. Les suites vérifient les règles et les répliques déclenchées.
