# Rapport consolidé — J6 (surnaturel, sauvegarde et reprise, première boucle complète)

Date : 2026-11-21 · Godot 4.7.2 · Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J6_2026-11-21/`.
Conception : `J6_CONCEPTION.md` · Mesures : `J6_MESURES.md` · Démo : `media_j6/` · **Aucun jalon ultérieur commencé.**

## 0. Périmètre
Le plan initial séparait J6 (sauvegarde/reprise) et J7 (surnaturel). Votre demande les réunit : J6 couvre donc les deux, plus la vérification de la boucle complète (noté au journal). Pas de sprites définitifs, pas de palier 2, pas de nouveau héros.

## 1. Fonctionnalités implémentées
**Surnaturel — phénomène « affleurement » (nom de travail).** Dans une zone, des contours pâles affleurent par intermittence : ils deviennent des appuis réels, tandis que certaines plateformes du présent perdent leur consistance. Télégraphes : 1,0 s avant, 2,0 s avant la fin. Effet de jeu réel :
- route A : le palier haut disparaît, d'autres appuis mènent à la sortie et à une **trace** (récompense individuelle) qu'on n'atteint qu'en grimpant sur l'empreinte ;
- route B : le chemin haut se rompt mais une passerelle enjambe les ronces au ras du sol.
Mécanique générique (`Imprint` + dispositions `PhenomenaDefs`), validée automatiquement : sortie toujours atteignable dans chaque état, jamais de chute forcée dans un danger, rien posé sur une plateforme qui s'efface, trace accessible seulement pendant l'affleurement. Origine jamais expliquée ; texte purement sensoriel ; nature du phénomène laissée [O].

**Calendrier.** Rien avant la 1re victoire de palier ; ensuite introduction posée sur le 1er secteur des **deux** routes (avant toute bifurcation), qui attend l'équipe dans sa zone et n'est « vue » que lorsqu'elle se produit réellement. Puis cycles ordinaires : graine du monde + n° d'expédition, tirés avant le choix de route, 30 % → 75 % max par route, deux dispositions par route.

**Sauvegarde normale** au refuge (monde, déblocages, conséquences du conflit, jalons, issues), écrite avant la préparation déterministe de l'expédition suivante. **Point de reprise technique** à chaque entrée de secteur (monde, épisode du conflit, route, état de chaque joueur), effacé au refuge. Format versionné, somme de contrôle, écriture atomique, copie de secours, lecture défensive. **Reprise** (menu « Reprendre » ou `--resume`) au début du dernier secteur ; l'invité retrouve sa place, son héros et ses reliques avec son jeton (intrus refusé). **Abandon** = échec compté avec ses conséquences. **Échec non effaçable** : équipe à terre → la reprise est refusée.

**Issues distinctes** : « palier franchi » (victoire), « fin du contenu disponible » (retour provisoire), échec, abandon ; `expeditions_completed` jamais incrémenté ; bilan explicite au refuge.

**Monde qui évolue** dans la boucle : eau/forces des communautés, rancune/reconnaissance, chef vaincu, technique débloquée, introduction programmée, puis cycles.

## 2. Tests de bout en bout (`tests/loop_report.tscn`)
12 boucles réelles jouées par des bots (navigation, combats, récompenses) : Sabreur seul, Mage seul, coop × soutien des défenseurs / des assaillants × départ route A / B. Chaque boucle : expédition 1 sans phénomène → chef adverse → récompenses → retour → **relance du jeu depuis la sauvegarde** → expédition 2 par l'autre route avec la première manifestation → chef → retour.
**Résultat : 12/12, 120 vérifications, 0 échec**, aucune équipe vaincue, 50–111 s par expédition. Introduction vue sur A (6 cas) et sur B (6 cas). Limite : en route B, le « soutien des assaillants » se fait par inaction (règle valide) — voir §6.

## 3. Tests réseau à deux vraies instances (`bash tools/run_net_tests.sh`)
**17 scénarios, 166 vérifications, tout passe** (passe finale). Dont, nouveaux :
- **15/16** — première manifestation (0 ms, puis 100 ms + 2 %) : phénomène répliqué, structures tangibles et plateformes effacées chez l'invité, même texte, compté une fois ; l'invité tient sur l'empreinte comme l'hôte (écart 0 px) puis retombe pareil ; **0 et 1 correction** de prédiction pendant l'affleurement ; brûlure (Braise captive) de l'invité appliquée par l'hôte, PV identiques des deux côtés.
- **17** — **panne de l'hôte** (processus tué) en pleine expédition, relance `--resume` : début de a1, héros des deux joueurs à l'état d'entrée, trouvaille et relique « du futur » absentes, intrus refusé (« place réservée »), invité revenu avec son jeton, reprise sans doublon, nouveau point de reprise au carrefour.
Correction d'un critère de test instable (déjà instable avant J6, vérifié sur la sauvegarde) : une moyenne en pixels échouait sur une seule correction de 5 px après un paquet perdu volontairement ; critère remplacé par « ≤ 40 corrections, toutes ≤ 12 px ».
Trafic mesuré : ~350–390 kbit/s (chefs), ~500–540 kbit/s (bataille), instantané max ~3,9 Ko.

## 4. Sauvegarde et récupération après panne (`tests/suite_j6.gd`, 41 vérifications)
Pannes simulées par disparition brutale de l'arène (aucune écriture de sortie), puis jeu relancé :
| Moment | Vérifié |
|---|---|
| Route, après trouvaille + relique | reprise à l'entrée ; monde identique ; rien « du futur » ; reprendre ne double rien |
| Carrefour, bataille engagée | épisode à l'état d'entrée, camp non fixé, aucune conséquence appliquée |
| Repaire, après victoire + relique | victoire, déblocage et relique annulés ; revaincre = 1 victoire, 1 déblocage |
| Juste après le retour au refuge | aucune reprise ; victoire comptée une fois ; introduction programmée |
| Pendant l'introduction | jamais rejouée ni comptée deux fois (reprise comme abandon) |
| Équipe à terre puis panne | « Reprendre » refusé : échec |
| Abandon | échec compté, bataille résolue hors présence une fois, monde sauvegardé |
| Coop | chaque joueur retrouve son héros, ses PV, ses reliques |
| Point de reprise périmé / illisible (3 variantes) / écriture interrompue / fichier altéré / objet sérialisé | ignoré, abandon propre, copie de secours, refus — jamais de plantage |
Plus : déblocages permanents conservés, reliques temporaires et décor remis à zéro, relations conservées, relance au refuge = même monde et même expédition.

**Ensemble hors réseau : 520 ok / 0 échec** (479 tests J1–J5 conservés, dont 3 adaptés et justifiés au journal, + 41 J6). `chief_report` : 0 échec de critère ; `conflict_report` : 120 batailles, 0 échec ; `balance_report` : conforme.

## 5. Revues indépendantes (gameplay, architecture/réseau/sauvegarde, cohérence du monde)
Aucune n'a trouvé de duplication ni de blocage de terminabilité. Constats corrigés :
- **Exploit** (signalé par deux revues) : tuer le jeu pendant « Équipe à terre » effaçait l'échec → corrigé, et raccourcis de test désactivés en expédition.
- **Introduction rejouable** après une panne puis un abandon → le constat est reporté dans le point de reprise.
- **Texte d'introduction** qui suggérait une provenance → texte sensoriel.
- **Indice de la réserve** qui reprenait la signature du phénomène (lien entre mystères) → signature propre.
- **« Fin du contenu »** marquée dès la victoire → marquée au retour seulement (cahier 03 §A).
- **Point de reprise** périmé ou invalide → ignoré, ou abandon sans plantage ; vérification stricte de l'écriture ; filtre d'objets renforcé.
- **Trace** dont l'offre pouvait doubler la récompense de nettoyage → exclue.
- **Dispositions de l'empreinte** :
  - structures à 2–4 px des plateformes effacées → écart d'au moins 16 px ;
  - grunts placés sur des plateformes effacées → plus aucun ;
  - marge de la passerelle trop juste → télégraphe de fin porté à 2,0 s.
- **Manifestation ordinaire** comptée comme « vue » hors de la présence de l'équipe → corrigé.
- **Reprise au repaire en coop** : déjà gérée, le chef se recalibre au retour de l'invité.

Point resté ouvert faute de pouvoir le trancher sans vous : fermeture normale du jeu (équipe debout) en pleine expédition, à traiter comme une panne ou comme un abandon (§8).

## 6. Vigilance héritée de J5 (mesures bots, `J6_MESURES.md`)
- **Chef des Crêtes en coop trop facile — confirmé et corrigé sur le mécanisme.** Les coups cumulés l'étourdissaient 27 % du temps : attaques interrompues, 0 dégât subi. En coop seulement, son équilibre passe à ×1,6 avec un répit de 1,5 s après chaque étourdissement. Il est désormais étourdi 11 % du temps et la coop dure 22 s au lieu de 15. Le solo est strictement inchangé.
- **Écart Mage/Sabreur contre les Crêtes : ×1,45** (38 s contre 26 s), sous le critère ×1,5. Le bot Mage passe 41 % de ses actions à se replacer face à un chef qui réduit la distance, et le chef est en bond 31 % du temps. Pas de rééquilibrage sur la foi des bots ; à juger par un humain.
- **Builds de reliques.**
  - Les builds offensif et complet raccourcissent les combats de 20 à 30 %, et tous les builds gagnent.
  - Les builds **défensifs** donnent exactement les mêmes résultats qu'« aucune relique » : leurs déclencheurs liés à l'esquive ne sont jamais activés par les bots. La mesure n'est donc **pas concluante**.
- **Réseau** : réactions et effets secondaires identiques sur l'hôte et l'invité.
- **Performance** : 2,9 ms de physique par image en médiane (3,3 ms au maximum, budget de 16,7 ms) ; pire image des boucles : 15 ms.

## 7. Points encore ouverts
**Importants (conception, à arbitrer)** — *mise à jour §9 : fermeture volontaire et camps depuis B tranchés et corrigés ; cycles durables reportés.*
- Fermeture normale du jeu en pleine expédition : la traiter comme une panne (proposé) ou comme un abandon ?
- Route B : soutenir les assaillants **par une action** est difficile. Dans la mêlée, le premier coup touche souvent un assaillant, et la règle d'égalité favorise les défenseurs. Faut-il revoir le placement ou la règle ?
- « Cycles régionaux » : l'occurrence est tirée par expédition. Il n'existe pas encore de phase qui dure plusieurs expéditions dans une région. Seules les routes A/B y sont éligibles, avec 2 dispositions chacune (carrefour et repaire exclus en attendant votre validation).
- La présence moyenne des cycles augmente avec le nombre d'expéditions, échecs compris. Elle est bornée, mais influençable à la marge.

**Mineurs**
- Builds défensifs non mesurés.
- L'invité dont l'état est perdu (reprise lancée en solo, ou réserve expirée) n'est pas prévenu.
- Le profil par joueur n'existe pas encore : le monde est celui de l'hôte.
- Noms des communautés affichés sans marque « provisoire ».
- Le bandeau d'introduction peut être remplacé par un autre bandeau.
- Le validateur échantillonne 3 points par surface.

## 8. Avant un vrai test humain
1. Trancher le cas de la fermeture normale en pleine expédition, et la question du soutien des assaillants en route B.
2. Lancer le jeu depuis le menu : la sauvegarde va dans `user://save/` ; « Reprendre » apparaît après une panne.
3. Jouer la boucle complète en solo (chaque héros), puis en coop sur réseau local, puis par Internet. Les vrais réseaux n'ont jamais été testés.
4. Points à juger (liste détaillée dans `TESTS_HUMAINS_RESTANTS.md`) :
   - lisibilité du phénomène et de ses télégraphes ;
   - envie d'aller chercher la trace ;
   - clarté du bilan au refuge ;
   - durée et rythme d'une expédition ;
   - écart Mage/Sabreur et difficulté des chefs en coop après correction.
5. Visuels toujours provisoires (direction artistique à valider à part) ; pas de son ; pas de tutoriel ; commandes clavier/manette jamais essayées par un humain.

---

## 9. Stabilisation après validation technique (arbitrages du joueur, 2026-11-21)
Sauvegarde préalable : `../roguelite-branches_sauvegarde_avant_J6_stabilisation_2026-11-21/`.

**Fermeture volontaire = abandon.**
- *Quitter* (menu pause ou croix/Alt+F4) pendant une expédition affiche un avertissement : « abandon compté comme un échec, conséquences appliquées, reliques perdues ». « Annuler » est sélectionné par défaut.
- Si l'on confirme : l'expédition compte comme un échec, le monde est sauvegardé, le point de reprise est effacé, puis le jeu se ferme. Aucun PV ni objet n'est rendu.
- La **pause** (Échap / Start) n'est jamais un abandon. En solo, le monde s'arrête ; en coop en ligne, la partie continue et seules les commandes locales sont masquées.
- L'invité qui quitte ne fait pas abandonner l'hôte : sa place lui reste réservée.
- Une **panne** (plantage, coupure, processus tué) reste reprenable au début du dernier secteur.
- *Limite documentée* : un arrêt forcé du processus est indiscernable d'un plantage, il est donc traité comme une panne. Il n'y a rien à y gagner : l'échec reste acquis si l'équipe était à terre, et tout revient à l'entrée du secteur avec les mêmes tirages.

**Deux camps accessibles depuis A et B.**
- Ajout d'un **guetteur des défenseurs** sur la passerelle est du carrefour, au-dessus de la sortie des porteurs et près de l'arrivée de la route B.
- Il observe et ne se bat qu'en légitime défense. Il ne garde pas la réserve et ne compte pas dans le rapport de forces : l'issue naturelle de la bataille ne change pas (`conflict_report` : 120 batailles conformes).
- Le frapper est un acte hostile envers les défenseurs. Le camp est toujours fixé par le premier engagement volontaire, et l'issue de la bataille reste une donnée distincte.

**Cycles durables** : reportés (piste conservée) ; règles du surnaturel inchangées.

**Tests relancés après stabilisation**
| Suite | Résultat |
|---|---|
| Hors réseau (`test_runner`) | **539 ok / 0 échec** (dont 19 nouveaux : les 12 cas camps × routes × solo/coop, neutralité du guetteur, pause, annuler/confirmer, croix de fenêtre, quitter hors expédition) |
| 3 comportements × 2 routes × solo/coop | **12/12** : soutien des défenseurs, soutien des assaillants (depuis B : premier coup sur le guetteur), et sans intervention (les assaillants gagnent) |
| Boucles complètes (`loop_report`) | **12/12, 120 vérifications** ; le camp vient désormais d'un VRAI premier coup dans les 12 cas (y compris assaillants depuis B) |
| Réseau, 2 vraies instances (17 scénarios) | **166 ok / 0 échec** (le guetteur est répliqué chez l'invité) |
| Version PC exportée | lancement réel vérifié (sauvegarde écrite) ; scénario coop principal à 2 instances de la version PC : 27 ok |
| `conflict_report` / `chief_report` / `balance_report` | conformes |

**Livrables** :
- `../roguelite-branches_build_PC/` : version PC lançable (double-clic), avec `LISEZMOI.txt`, raccourcis Solo / Héberger / Rejoindre et la démo compacte ;
- `media_j6/demo_compacte_j6.mp4` (1 min 50, 10,6 Mo) ;
- `media_j6/demo_boucle_complete_j6.mp4` (2 min 30, 23,1 Mo).

Plan des jalons réévalué : `PLAN_JALONS_APRES_J6.md`.

## 10. Version PC autonome (2026-11-22)
- **Modèles d'export** : ceux de Godot 4.7.2 pour Windows x86_64 uniquement, pris dans le paquet officiel (GitHub `godotengine/godot-builds`).
  - Téléchargement partiel : 68,8 Mo au lieu de 1,22 Go.
  - Intégrité vérifiée par CRC32 sur chaque fichier ; ils ne sont pas signés numériquement, comme d'habitude pour Godot.
- **Export** : `roguelite-branches_build_PC/RogueliteBranches.exe`, 110 Mo, jeu intégré, **sans l'éditeur**.
- **Essais réels de l'exécutable livré** :
  - Solo : démarrage et sauvegarde écrite ;
  - Héberger + Rejoindre avec deux instances : scénario coop principal, 27/27 ;
  - expédition complète en coop avec deux instances (refuge → A → carrefour → repaire → refuge) : 6/6 ;
  - lancement fenêtré : rendu OpenGL correct.
- **Non vérifié** : les clics dans le menu par un humain. Les modes en ligne de commande passent par la même fonction de lancement que les boutons.
- **Copie conservée** de la version J6 stabilisée (code et version provisoire) : `../J6_stabilise_2026-11-22/`.
- **Préparation aux tests humains** : `AUDIT_PREPARATION_TESTS_HUMAINS.md`.
