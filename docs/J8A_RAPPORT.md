# J8-a — Audit et prototype : rapport (2026-11-23)

Statut : **prototype terminé et mesuré ; verdict partiel, généralisation déconseillée en l'état pour la route A.**
Conception et audit : `J8_CONCEPTION.md`. Captures : `media_j8/` (`a1_comparaison.png`, `b1_comparaison.png`, vues ×2).
Sauvegarde : `../roguelite-branches_sauvegarde_avant_J8_2026-11-22/`. Référence J7 : `../roguelite-branches_build_PC_J7_reference_2026-11-22/`.

## Résultats (code final)
| Mesure | Route A | Route B |
|---|---|---|
| Graines valides (30 par route) | 30/30 | 30/30 |
| Tentatives en moyenne | 4,5 | 1,0 |
| Génération + validation, moyenne | 2,8 s | 2,3 s |
| Itinéraire alternatif | 30/30 (case contournable) | 30/30 (voie parallèle) |
| Accord avec la vraie physique (4 graines) | Sabreur 97,4 %, Mage 98,2 % | Sabreur 100 %, Mage 99,5 % |

- Génération la plus longue, toutes routes : 6,2 s. Trop lent pour un changement de secteur sans tâche de fond.
- Modules : 52/52 variantes valides au banc d'essai (miroirs compris, côtés fermés compris).
- Reproductibilité : mêmes empreintes dans deux processus séparés, et reconstruction identique (3 graines par route).
- Physique : 836 mouvements rejoués, dont 446 du chemin principal. 11 écarts (7 sur le chemin principal) : le héros atterrit sur un autre appui, d'où le graphe mène à la sortie. 10 contacts d'angle se posent sur la corniche prévue ; ils sont comptés comme conformes après stabilisation et poussée.
  Mesure faite avant la correction d'un fond visuel de jointure (collisions inchangées).
- Tests historiques : 578 ok / 0 échec. **Scénarios réseau non relancés depuis J7.**

## Traversées par bot (route A, sans combat, 4 expéditions)
Mage 3/4, Sabreur 3/4. La graine 2085228705 bloque les deux héros, à deux endroits différents. **Cause non établie** : défaut du bot ou du niveau. Tant que ce n'est pas tranché, « validé par le simulateur » ne veut pas dire « traversé ».

## Défaut du simulateur trouvé et corrigé
Godot déplace X et Y ensemble ; le simulateur avançait X puis Y et évitait des angles de plafond (trop optimiste). L'espace balayé est maintenant testé. Une marge de sol de 0,08 px, essayée entre-temps, créait de faux appuis dans les murs : retirée.

## Revues spécialisées : ce qui est traité et ce qui ne l'est pas
Les deux revues concluaient « corriger d'abord ».
- **Traité** : cavités fusionnées aux jointures latérales ; filtre de placement des grunts (avec repli s'il manque de place) ; piles d'arrière-plan assombries ; récompense au fond du ravin ; poches sur-approximées ; ronces en vol ; empreinte SHA-256 après scellement ; budget de temps et repli.
- **Non traité** : grille encore visible (silhouette en escalier, murs droits) ; grande salle de combat par secteur ; plafonds d'au moins 72 px en combat ; modules en cheminée trop ressemblants ; tunnel B plat ; graines B trop proches ; parapets contre le tir du Mage ; absence de lanceur en A (choix : effectifs J7 conservés). La sortie d'une poche peut encore reposer sur un saut non robuste.

## Verdict
- **Route B : amélioration nette** (relief, sous-sol, ouvrages porteurs), mais peu de variété entre graines.
- **Route A : amélioration réelle mais insuffisante** au regard du critère majeur : plus de plateformes flottantes, mais on lit encore un assemblage de cases.

## J8-b
Commencé pendant la session (adaptateur, synchronisation, reprise, navigation des bots, surnaturel généré) mais **non validé**. Désactivé par défaut dans le menu (`--generated` pour essayer). Dernier essai de boucles complètes : 19 échecs (bots bloqués en solo, introduction surnaturelle absente en B).
