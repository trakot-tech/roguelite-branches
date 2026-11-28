# Audit de préparation aux tests humains (après J6 stabilisé)

Date : 2026-11-22 · Version auditée : J6 stabilisé, export autonome `roguelite-branches_build_PC/RogueliteBranches.exe`.
Méthode : relecture du cahier, du code et des mesures, plus des vérifications ciblées dans le code (les points
marqués « vérifié » ont été contrôlés dans les sources). **Rien n'est implémenté ici** ; ce document sert à
décider J7.

## 0. Ce qui est prêt
Boucle complète jouable de bout en bout, en solo (Sabreur ou Mage) et en coop à deux :
- refuge, deux routes, conflit dont le camp se choisit par un acte, chef adverse, récompenses, retour provisoire ;
- monde qui évolue entre les expéditions, première manifestation surnaturelle ;
- sauvegarde au refuge, reprise après une panne, abandon volontaire confirmé, pause.

Elle est stable dans les tests automatiques : 539 tests, 17 scénarios réseau, 12 boucles complètes, et l'export autonome a été vérifié en Solo, en Héberger/Rejoindre et sur une expédition complète en coop.

## 1. Éléments manquants du gameplay (exigences du cahier)
| Sujet | État vérifié | Effet sur un test humain | Recommandation |
|---|---|---|---|
| **Soins rares** (Q123A [V]) | **Aucune** source de soin en expédition (seulement la réanimation et la relève après victoire) | Pas de soin du tout : la difficulté perçue augmente secteur après secteur, et un joueur solo touché tôt arrive au chef très affaibli. Le jugement de difficulté est **faussé** | **P0 à arbitrer** : une source rare et lisible. Proposition [T] : la *trouvaille* (déjà placée dans un détour par route) rend 25 PV à qui la ramasse, une fois par joueur |
| **Trouvailles** | Simple compteur, **aucun effet** (vérifié : rien ne les utilise) | Le joueur fait un détour pour rien : l'exploration paraît vaine | Lié à la ligne précédente : leur donner l'effet de soin rare, ou les afficher comme « indice » sans valeur |
| **Gains conservés après une défaite** (01 §8 [V], règles jamais définies) | Les techniques débloquées et les conséquences sur le monde restent ; tout objet d'expédition est perdu | Acceptable pour un premier test, mais la règle [V] « partiellement conservables » n'est pas tranchée | **P1 à arbitrer**. Proposition minimale [P] : conserver ce qui l'est déjà (déblocages, monde) et **rien de plus** en V1, et le dire dans le bilan d'échec. Alternative : une relique choisie conservée après un échec |
| **Entraide des ennemis** (lot 1, Q146B [V]) | Les ennemis de base agissent seuls (vérifié : aucun comportement collectif dans `grunt.gd`) | Rencontres plus simples que prévu ; peu d'impact sur l'évaluation du premier contact | **P2** : comportement simple (attendre un allié, prendre à revers, le lanceur couvre le grunt) |
| **Profil par joueur** (03 §F) | Un seul monde, celui de l'hôte | Aucun pour un test | P3 |
| **Sons** | **Aucun son** (et ce poste n'a pas de sortie audio) | Impacts, télégraphes et dégâts reposent uniquement sur la vue : le ressenti du combat est **sous-évalué** | **P1** : sons provisoires (une dizaine, générés ou libres de droits, clairement provisoires) |

## 2. Fonctionnalités qui pourraient fausser l'évaluation (outils de développement exposés)
| Problème (vérifié) | Risque | Priorité |
|---|---|---|
| **Raccourcis de test 1/2/3/4** actifs au refuge : ils chargent des arènes de test **sans sortie** (mannequins, ennemis, boss brouillon) | Un testeur s'y perd, croit que c'est le jeu ou reste bloqué (il doit quitter le jeu) | **P0** : les réserver à un **mode développeur** (option de lancement + raccourci « Arène de test.bat » séparé) |
| **Changement de héros au refuge (Tab)** | Utile, mais rien ne l'indique dans le refuge | P1 : une indication au refuge (« choisissez votre héros ») |
| **Aucun « Nouveau monde »** : rien pour repartir d'une sauvegarde vierge | Impossible de rejouer la 1re expédition (sans surnaturel) ou de comparer les héros dans les mêmes conditions sans supprimer un dossier à la main | **P0** : bouton « Nouveau monde » avec confirmation (l'ancien monde est mis de côté, pas effacé) |
| Titre du menu périmé (« Prototype — coop à deux (J2) »), et rien n'explique l'objectif de la démo | Le testeur ignore que le contenu s'arrête après le 1er chef, et que c'est voulu | P1 : écran « Objectif de cette démo / ce qui est provisoire » |
| Bandeaux de texte qui peuvent se chevaucher ou se remplacer (bilan, introduction, récompense) | Messages importants manqués | P1 |

## 3. Difficulté et équilibrage des deux héros
- **Toutes les mesures viennent de bots** (réflexe 0,25 s, esquive rare). Aucune valeur n'est validée par un humain.
- Écart **Mage/Sabreur contre le chef des Crêtes : ×1,45** (38 s contre 26 s), sous le critère ×1,5. Le bot Mage passe 41 % de ses actions à se replacer. Un humain peut faire mieux ou moins bien ; c'est **à mesurer en premier**.
- Coop contre les chefs : corrigée en J6 (le chef n'est plus étourdi en continu) ; à confirmer en jeu.
- Reliques défensives : effet **non mesuré**, car les bots n'esquivent presque jamais.
- **Attrition sans soin** (§1) : principal risque de mauvaise lecture de la difficulté.
- Pas d'option de difficulté : acceptable pour un premier test, mais il faut **relever les morts par secteur**.
- **Recommandation P1** : un journal local et anonyme de session, enregistré dans le dossier des sauvegardes et jamais envoyé, avec :
  - le temps passé par secteur ;
  - les dégâts subis, par source ;
  - les morts, les relèves, les reliques prises ;
  - le camp choisi.

  Il rendrait les essais humains comparables entre eux et aux bots.

## 4. Interface, commandes, accessibilité
| Point (vérifié) | Priorité |
|---|---|
| **Menu principal non navigable à la manette** (aucun bouton ne prend le focus) : un joueur à la manette seule ne peut pas lancer une partie | **P0** |
| Invites de piédestal en clavier seulement (« Maintenir E »), même à la manette | P1 : invites selon l'appareil utilisé |
| Pas de remappage des touches ; disposition [P] jamais auditée (J/K/L + Espace) | P1 (remappage simple) ou au minimum une seconde disposition |
| Pas d'écran d'options : plein écran seulement par F11, pas de taille de texte ni de volume | P1 : options minimales (plein écran, taille du texte, volume quand il y aura du son) |
| Lisibilité : texte de 9 à 12 px en 640×360 agrandi, aide F1 dense | P1 : vérifier sur grand écran et TV |
| Couleurs : rouge/vert des attitudes doublés par la forme (chevron / fanion) ; factions sarcelle / orange | Correct ; à vérifier avec un testeur daltonien (P2) |
| Le bilan au refuge et le texte d'introduction disparaissent quand un autre bandeau les remplace | P1 |

## 5. Limites des tests réseau et vérifications humaines indispensables
**Ce qui a réellement été testé** : deux processus séparés sur la **même machine** (boucle locale), latence et pertes **simulées** (jusqu'à 100 ms et 5 %), panne réelle de l'hôte, reconnexion, intrus refusé, export autonome en Héberger/Rejoindre.

**Ce qui ne l'a jamais été** :
- **deux PC sur un vrai réseau local** (pare-feu, découverte de l'adresse) ;
- **Internet** : aucune traversée de NAT ni de relais. L'hôte doit ouvrir le port UDP 24570 sur son routeur, ou utiliser un réseau privé virtuel. L'adresse IP de l'hôte n'est pas affichée dans le jeu ;
- la gigue réelle, le Wi-Fi, un vrai décrochage de connexion ;
- deux manettes, une par PC.

**Vérifications humaines indispensables, par ordre** :
1. Solo Sabreur puis solo Mage : boucle complète, difficulté, lisibilité.
2. Coop sur un même PC (deux fenêtres), puis sur deux PC en réseau local.
3. Coop par Internet (port ouvert ou VPN), avec mesure de la latence ressentie.
4. Les trois comportements au carrefour, depuis chaque route.
5. Pause, abandon volontaire, reprise après fermeture forcée.
6. Première manifestation : remarquée, comprise dans ses effets, intrigante.

**Recommandations P1** : afficher l'adresse IP locale de l'hôte dans son bandeau ; une fiche de test d'une page (questionnaire) ; un protocole de session.

## 6. Problèmes connus (non bloquants)
- Exécutable non signé : un avertissement SmartScreen est possible (indiqué dans `LISEZMOI.txt`).
- Pas de sortie audio sur le poste de développement : le jeu bascule proprement sur un pilote muet (vérifié dans le journal de l'export).
- Coop en ligne : la pause n'arrête pas la partie (voulu).
- Un arrêt forcé du processus est traité comme une panne (limite documentée).
- Le bandeau d'introduction peut être écrasé par un autre bandeau.
- Noms des communautés affichés sans marque « provisoire ».
- Le validateur du phénomène échantillonne 3 points par surface.
- Cycles durables reportés (décision).
- Visuels géométriques provisoires : la direction artistique n'est pas validée.

## 7. Recommandations classées
**P0 — avant le premier test humain**
1. Mode développeur : raccourcis de test et arènes réservés à une option de lancement.
2. « Nouveau monde » dans le menu (avec confirmation, ancien monde mis de côté).
3. Menu entièrement navigable à la manette (focus, validation, retour).
4. **Soins rares** — règle à arbitrer (proposition : trouvaille = +25 PV, une fois par joueur et par trouvaille).

**P1 — pendant J7, pour une évaluation fiable**
5. Écran « Objectif de la démo / ce qui est provisoire » et titre du menu à jour.
6. Invites selon l'appareil (clavier / manette), indication du choix de héros au refuge, bandeaux importants qui ne s'écrasent plus.
7. Sons provisoires (impacts, télégraphes, dégâts subis, affleurement, menus).
8. Options minimales (plein écran, taille du texte, volume) et remappage simple, ou une seconde disposition.
9. Journal local de session (anonyme, jamais envoyé) et fiche de test.
10. Adresse IP de l'hôte affichée ; guide réseau local / Internet.
11. **Gains après défaite** — règle à arbitrer (proposition minimale : rien de plus que l'existant, dit dans le bilan).

**P2 — après les premiers retours**
12. Entraide simple des ennemis de base.
13. Rééquilibrage Mage/Sabreur et réglages de difficulté **d'après les mesures humaines**.
14. Accessibilité étendue (daltonisme vérifié, réduction des clignotements de l'affleurement).

**P3 / hors J7** : profil par joueur, sprites définitifs (validation de la direction artistique à part), cycles durables, nouveaux contenus.

## 8. Périmètre proposé pour J7 — « Version testable par un humain »
**Objectif** : qu'un humain puisse lancer, comprendre et terminer la boucle en solo et en coop, et que ses retours soient exploitables. Pas de nouveau grand système, pas de sprites définitifs.
- **J7-a, préparation (sans arbitrage)** : points 1, 2, 3, 5, 6, 8 et 10.
- **J7-b, gameplay (après vos arbitrages)** : point 4 (soins rares) et point 11 (règle des gains après défaite).
- **J7-c, mesure et ressenti** : points 7 et 9, plus un protocole de test humain et une nouvelle version autonome.
- **Hors J7, sauf avis contraire** : entraide des ennemis (P2, à décider après les premiers retours), rééquilibrage (sur données humaines seulement), direction artistique.

**Décisions attendues avant J7** :
1. la règle des soins rares (la proposition sur les trouvailles, ou une autre) ;
2. la règle des gains après une défaite ;
3. si l'entraide des ennemis entre dans J7 ;
4. si des sons provisoires générés sont acceptables d'ici une direction sonore.
