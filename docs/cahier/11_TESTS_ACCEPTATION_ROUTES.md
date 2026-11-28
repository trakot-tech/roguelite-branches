# 11 — Tests de recette du refuge comme embranchement et des parcours ramifiés

Tous les tests sont des **cas prévus**, NON exécutés. Prévoir une scène de test/seed reproductible, hôte autoritaire, traces de progression et état sauvegardé avant/après.

| ID | Précondition / action | Résultat obligatoire |
|---|---|---|
| R-01 | Nouvelle sauvegarde, joueur au refuge | Plusieurs directions de départ possibles ; **deux itinéraires jouables distincts [P]** ; aucune route ne quitte prématurément la région 1. |
| R-02 | Prendre route A depuis refuge | Rencontres et/ou contraintes propres à A ; retour local possible ; progression jusqu'au conflit. |
| R-03 | Prendre route B depuis refuge | Contenu matériellement différent de A ; progression jusqu'au même conflit. |
| R-04 | Première expédition, route A | Conflit rencontré sans choix dialogué et sans surnaturel. |
| R-05 | Première expédition, route B | Même garantie que R-04 ; pas de contournement via branche. |
| R-06 | Route A/B, aucune intervention | Assaillants gagnent la bataille ; héros favorisent les assaillants ; boss choisi = chef des défenseurs. |
| R-07 | Route A/B, première attaque sur assaillants | Héros soutiennent défenseurs ; boss = chef des assaillants même si pillage gagne après retraite. |
| R-08 | Route A/B, première attaque sur défenseurs | Héros soutiennent assaillants ; boss = chef des défenseurs. |
| R-09 | Coop : joueurs tentent des sorties différentes | Aucune divergence de `RunGraph` ; pas de fantôme, joueur perdu ou duplication ; résolution d'équipe déterministe. |
| R-10 | Coop : joueur explore détour, partenaire près de sortie | Regroupement/transition non frustrants ; aucun téléportage incontrôlé ; état persistant partagé. |
| R-11 | Collision d'attaque boss avec obstacle | Destruction selon impact/résistance ; l'effet ne verrouille pas l'unique sortie. |
| R-12 | Terrain détruit, nouvelle expédition | Destruction ordinaire remise à zéro ; relations et événements persistants conservés. |
| R-13 | Première victoire du boss de palier (A ou B) | `tier_boss_defeated=true`, retour de fin de contenu V1 ; `expedition_completed=false`. |
| R-14 | Nouveau départ après première victoire de palier, route A | Manifestation surnaturelle d'introduction vue une fois sur A ; pas de cycle manipulé. |
| R-15 | Même cas, nouvelle sauvegarde test, route B | Manifestation surnaturelle d'introduction vue une fois sur B ; même loi, route distincte. |
| R-16 | Aucune victoire du premier boss, enchaîner défaites | Ne pas déclencher prématurément la première manifestation. |
| R-17 | Routes modifiées par événement/cycle ultérieur | Un chemin valide vers palier reste possible ; pas de secret facultatif requis pour solo. |
| R-18 | Crash hôte en secteur après choix de route | Reprise au début dernier secteur avec route, état, loot et progression cohérents ; pas de duplication. |
| R-19 | Client rejoint/rejoint après coupure | Même carte/secteur/route/boss/événements, inventaires propres à chacun. |
| R-20 | Choix d'un détour à haut risque | Différence observable de risque/découverte ; aucun avantage garanti sur la RNG des reliques. |
| R-21 | Jeu étendu (test futur, pas V1) | Boss palier 1 ouvre le palier suivant, pas le refuge comme conclusion définitive. |
| R-22 | Jeu étendu (test futur) | Seul vrai boss final déclare `expedition_completed=true`. |
| R-23 | Vérification originale | Aucun nom, carte, disposition de secteurs, sprite ou interface provenant d'Absolum ou de l'ancien jeu de l'utilisateur. |

## Rapport de test attendu
Pour chaque ID : version Godot/commit, héros, solo ou coop, seed, route, camp, déclencheurs, résultat réel, attendu, capture/log si disponible, sévérité, correctif et preuve de non-régression. Ne pas déclarer la recette passée sans exécution.
