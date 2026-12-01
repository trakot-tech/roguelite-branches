# Contre-expertise de `main` — `2ed2714`

Revue statique en lecture seule des fichiers versionnés à ce commit. Le dossier de travail est sur `debut-guide` et contient des changements locaux. Les références ci-dessous désignent les fichiers de **`main`**, avec leurs numéros de ligne à ce commit. Je n’ai relancé ni Godot, ni les exports, ni les tests réseau. Les résultats consignés dans la recette du 28 novembre concernent le tag `recette-v1`. Le commit audité annonce des résultats plus récents, que je n’ai pas reproduits.

Le trajet refuge → A/B → conflit → chef adverse → retour provisoire est câblé. Les écarts V1 les plus nets sont la maîtrise par l’usage absente, la progression permanente réservée à l’hôte, la mémoire de faction réduite à des compteurs et les lacunes du HUD. La parité solo, la lisibilité et la coop sur Internet restent à valider en conditions réelles.

**Légende.** **A** = V1 du cahier ou décision joueur ultérieure explicitement indiquée. **B** = après V1. **C** = arbitrage joueur. **S/M/L** = taille relative du correctif, du contenu ou de la validation. `[T]` est conservé lorsqu’il accompagne un statut du cahier. Les références `01`, `04`, etc. désignent les documents numérotés de `docs/cahier/`.

## Boucle de jeu et méta-progression

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V] | **Maîtrise temporaire par l’usage absente.** Le cahier demande que l’usage fasse progresser les compétences pendant la run. Le compteur `echo_count` sert aux frappes différées. L’équipement et l’instantané du héros contiennent reliques, technique, PV et délais, sans niveau de maîtrise. `01:32`, `04:20` ↔ `scripts/progression/loadout.gd:7`, `scripts/progression/relic_effects.gd:36`, `scripts/arena/test_arena.gd:1571`. | **Majeure · M** · Faire progresser au moins une capacité par héros selon son usage, avec reset entre runs et restauration à l’entrée du secteur. |
| A · [V]/[P] | **Progression permanente incomplète en duo.** Les deux slots sont crédités de la victoire et peuvent recevoir un piédestal. L’invité ne charge ni n’écrit de profil, et ses offres de techniques sont tirées dans le catalogue du monde hôte. `01:56,63`, `03:68–75` ↔ `scripts/arena/test_arena.gd:244–246,1407–1433,1460–1473,1515–1519`. Limite explicitée dans `docs/JOURNAL_DECISIONS.md:112`. | **Majeure · M** · Attribuer les déblocages au profil du joueur concerné et vérifier leur conservation après reconnexion et retour en solo. |

## Monde, cycles, empreintes et mystères

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V]/[P] | **Mystères et conséquences d’exploration partiels.** L’indice, l’empreinte, les dialogues contextuels et les trouvailles existent. Une trouvaille mémorise une position et propose du butin. Je n’ai pas trouvé de chaîne jouable reliant plusieurs indices à une expérimentation ou à un accès durablement modifié. `01:69–73`, `04:71–75`, `09:55–57` ↔ `scripts/arena/test_arena.gd:898–917,995–1006,1164–1195`. | **Majeure · L** · Relier au moins deux pistes indépendantes à des découvertes jouables et donner une conséquence concrète à l’une d’elles. |
| A · [V] | **Cycles tardifs limités à la géométrie.** Le plan choisit une disposition par secteur parmi A et B. L’empreinte fait varier les appuis et collisions. Les habitants ne changent pas sous l’effet du cycle et plusieurs phénomènes ne se superposent pas localement. `01:70`, `04:71`, `05:66` ↔ `scripts/world/world_state.gd:140–153`, `scripts/world/phenomena_defs.gd:18–60`, `scripts/world/imprint.gd:144–197`. | **Majeure · L** · Ajouter une variation ayant un effet observable sur une rencontre, puis vérifier les combinaisons et l’accès au chef. |
| A · [V] | **Introduction présente sur les deux routes, garantie de perception partielle.** Dès l’entrée dans la zone, le délai se lance. Le code crédite ensuite l’introduction sans revérifier la présence au moment où elle affleure. Les tests cités vérifient l’armement sur A/B puis l’affleurement en attendant dans la zone. Je n’ai pas reproduit de trajet où le joueur manque effectivement la scène. `03:50`, `11:20–22` ↔ `scripts/world/imprint.gd:149–173`, `tests/suite_j6.gd:251–276`. | **Majeure · S** · Tester une traversée rapide et un duo séparé, puis lier la validation à une exposition réelle. |
| B · [V] | **Cycles durables et simulation hors région reportés.** Le monde prépare les phénomènes pour la run courante et met à jour les deux communautés. La simulation des régions inactives attend leur ajout. `01:40,70–71` ↔ `scripts/world/world_state.gd:125–153,256`, `docs/JOURNAL_DECISIONS.md:28`. | **Différée · L** · Traiter avec les régions suivantes et la persistance inter-runs. |

## Conflit et factions

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V] | **Mémoire et territoire partiels.** Eau, effectifs, dette et rancune modifient les épisodes. Chaque coup direct incrémente un compteur d’équipe, ensuite converti en rancune pour la cible et en dette pour le camp opposé, indépendamment de ce que ce dernier a pu observer. Le plan fait varier les effectifs et rôles autour des mêmes postes. Je n’ai pas trouvé de propagation d’information ni de contrôle territorial persistant. `01:73`, `03:18–25`, `04:27–38`, `09:76` ↔ `scripts/world/conflict_director.gd:50–76,95–99`, `scripts/world/world_state.gd:195–250`. | **Majeure · L** · Conditionner la mémoire aux faits connus par chaque camp et faire varier au moins un poste ou accès selon l’état du monde. |
| A · [V] | **Agressions après le pillage perdues pour la mémoire durable.** Les survivants restent en scène et les coups directs alimentent encore `team_hits`. Le monde a déjà consommé le résultat à la résolution. Le retour au refuge ne le réapplique que si le conflit était encore ouvert. `01:73`, `03:24` ↔ `scripts/world/conflict_director.gd:95–99,190–197`, `scripts/arena/test_arena.gd:1057–1065,1123–1127`. | **Moyenne · S** · Enregistrer les agressions tardives séparément, sans rejouer le pillage. |

## Héros, combat, reliques et techniques

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V] | **Parité solo à valider.** Les bots couvrent les deux héros et les chefs. La recette rapporte un écart ×1,45 face aux Crêtes. Le terrain creusé change aussi l’arène, avec davantage de PV perdus par les bots contre ce chef selon le suivi. Le ressenti, la lisibilité et la difficulté humaine restent ouverts. `01:49–55`, `04:22–23`, `05:60,87` ↔ `tests/suite_j3.gd:180–190`, `tests/chief_report.gd:94–130`, `scripts/terrain/site_dug.gd:231–251`, `docs/RECETTE_V1.md:21–22`, `docs/SUIVI_AUTONOME.md:72`. | **Majeure, validation V1 · M** · Jouer chaque héros contre chaque chef avec et sans reliques et relever les causes de dégâts et d’échec. |
| A · [V]/[P] | **Variété des builds partielle.** Les trois reliques exceptionnelles demandées sont présentes. Les huit reliques du catalogue sont universelles ou liées au héros. Le tirage n’a pas de critère régional, et le catalogue permanent propose deux techniques. Une table propre aux élites reste une proposition. `01:60–64`, `07:18` ↔ `scripts/progression/relic_defs.gd:9–35`, `scripts/progression/technique_defs.gd:7–14`, `scripts/arena/test_arena.gd:1428–1451`. | **Moyenne · M** · Donner à la région une signature de butin et arbitrer les tables d’élites avant de les produire. |
| B · [V] | **Coop systémique et prémonition à étendre.** Marque/détonation et entaille/éclats existent. Les familles fondées sur déplacement combiné ou fusion restent à développer, au-delà du minimum V1 d’une synergie exclusive. La relique de prémonition est explicitement reportée. `01:55,64`, `04:67`, `05:18–21` ↔ `scripts/progression/synergies.gd:25–54,79–125`, `scripts/progression/relic_defs.gd:9–30`. | **Différée · M** · Prototyper une interaction de déplacement et une prémonition cantonnée aux événements. |

## Contenu des paliers, régions et boss

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V] | **Le repaire est signalé explicitement.** La porte publique est libellée « ↑ Repaire » en terrain classique et creusé, et le texte est rendu dans le monde. Le cahier demande de découvrir le repaire par exploration. `01:33,72`, `06:57` ↔ `scripts/run/sector_defs.gd:90–91`, `scripts/terrain/site_dug.gd:223–224`, `scripts/world/sector_gate.gd:59–64`. | **Moyenne · S** · Employer un repère du décor ou un libellé de passage qui préserve la découverte. |
| A · [V], décision du 29/11 | **Terrain creusé livré en essai.** Au lancement normal, le menu sélectionne le classique, dont le refuge et les routes contiennent des plateformes flottantes. `01:30`, `docs/JOURNAL_DECISIONS.md:122,127` ↔ `scripts/ui/main_menu.gd:34–35,322,447`, `scripts/run/sector_defs.gd:23–28,41–50`. | **Majeure · M** · Terminer la recette J8 des deux routes et des deux chefs, puis activer le défaut décidé. |
| B · [P]/[V] | **Un seul accès après le conflit et un seul palier.** Le Carrefour mène directement au repaire. Après le chef, la seule porte ramène au refuge. Le détour post-conflit est conditionnel. Régions suivantes, nouveaux héros, quêtes, successeurs et vrai boss final sont prévus à terme. `04:5,88`, `05:91`, `01:38–40`, `11:27–28` ↔ `scripts/run/sector_defs.gd:83–110`, `scripts/arena/test_arena.gd:1379–1392`, `scripts/core/player_profile.gd:17–21`. | **Différée · M** pour le détour, **L** pour le jeu étendu · Préserver le repaire commun et distinguer l’ouverture du palier suivant de la victoire finale. |

## Coopération et réseau

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V], connexion [O] | **Coop Internet non vérifiée ici.** Les entrées sont ENet direct par adresse et port. Le menu annonce le besoin d’un port ouvert et les scénarios tournent en boucle locale. Reconnexion et crash ont des scénarios automatisés. La fiabilité via NAT, les corrections visibles et la réactivité des attaques restent à mesurer sur deux machines. `01:55,87,91`, `07:23` ↔ `scripts/net/net_sync.gd:190,211`, `scripts/arena/test_arena.gd:273–282`, `tools/run_net_tests.sh:2,125–138`, `docs/TESTS_HUMAINS_RESTANTS.md:17–24,39–48`. | **Majeure, validation V1 · M** · Jouer une boucle complète sur LAN puis Internet avec coupure et reprise, et relever le temps jusqu’au résultat visible des attaques. |
| B · [V]/[O] | **Coop locale et plus de deux joueurs.** Le jeu public expose le solo et le couple hôte/invité. La coop locale est prévue plus tard. Quatre joueurs et la run « génocide » restent ouverts. `01:91`, `07:27` ↔ `scripts/ui/main_menu.gd:374`, `scripts/arena/test_arena.gd:234–238,1635–1646`. | **Différée · L** · Garder ces chantiers hors de la recette V1. |

## UI, UX et accessibilité

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V], décision du 30/11 | **Début guidé absent de `main`.** Les PNJ animés et leurs conversations sont branchés. Le refuge classique commence sans dispositif d’exercice et le HUD affiche une aide temporisée. Le suivi par geste réel, le pantin et l’exercice d’esquive du guide restent à intégrer sur `main`. `06:35–40`, `docs/JOURNAL_DECISIONS.md:131`, `docs/narration/DEBUT_GUIDE.md:9–26` ↔ `scripts/arena/test_arena.gd:898–917`, `scripts/run/sector_defs.gd:17–29`, `scripts/ui/hud.gd:173–176`. | **Majeure · M** · Livrer le guide facultatif, avec validation par les gestes et essais sur les deux départs. |
| A · [P] | **HUD incomplet.** Les PV des deux joueurs sont affichés en texte. Seul le joueur local voit ses délais de recharge. Au remplacement, l’offre est décrite mais l’objet détruit est seulement nommé. `06:37–38` ↔ `scripts/ui/hud.gd:203–232,250–281`. | **Moyenne · S** · Afficher les deux états de recharge et les propriétés de l’objet sélectionné avant confirmation. |
| A · [P] | **Réduction des flashs contournée par les sprites de faction.** Le réglage désactivé vaut zéro, mais un coup éclaircit encore le sprite de faction à `Color(1.5, 1.5, 1.5)`. Le texte agrandi exclut aussi plusieurs lignes du HUD, dont statut et coop. `06:14–15,33–42`, `05:41–42` ↔ `scripts/core/game_settings.gd:8–14,97–99`, `scripts/world/faction_unit.gd:511–517`, `scripts/ui/hud.gd:45–75`. | **Moyenne · S** · Appliquer le réglage commun aux sprites de faction et vérifier la lisibilité des informations fixes avec le texte agrandi. |

## Art et audio

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V]/[P] | **Finition et lisibilité visuelles partielles.** Les planches des héros, ennemis, chefs, factions et PNJ sont intégrées. Les combattants de faction utilisent quatre cases avec une pose commune pour l’attaque ou le portage selon le rôle. Le catalogue héros ne prévoit pas de pose dédiée à l’atterrissage ou au relevé, et l’inventaire affiche des noms sans icônes. La lisibilité en combat intense reste à vérifier. `06:5,11–17,23–31`, `05:67` ↔ `scripts/visual/sprite_catalog.gd:9–41`, `scripts/world/faction_unit.gd:488–510`, `scripts/ui/hud.gd:250–261`, `docs/TESTS_HUMAINS_RESTANTS.md:122–124`. | **Moyenne · M** · Prioriser les poses et contrastes qui aident à lire un coup, puis tester à l’échelle de jeu. |
| A · [P], contenu [O] | **Audio fonctionnel mais peu différencié.** Le jeu synthétise ses sons. Les héros partagent le son d’attaque avec variation de hauteur et les ennemis partagent un avertissement générique. Je n’ai pas trouvé d’ambiance sonore dédiée aux lieux. `06:31`, `05:41`, `01:93` ↔ `scripts/core/sfx.gd:14–35,81`, `scripts/heroes/hero.gd:496–529`, `scripts/enemies/enemy.gd:220,288`. | **Moyenne · M** · Différencier d’abord les signaux de danger et les familles d’attaques, puis valider le mixage en duo. |

## Export et plateformes

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V] PC | **Exports configurés, parcours des binaires à vérifier.** Windows et Linux ont des presets et un workflow de release. Je n’ai pas vérifié le démarrage des binaires du commit audité sur des machines propres, ni la manette PS5 physique en USB et Bluetooth. `01:5,91`, `06:35` ↔ `export_presets.cfg:3,85`, `.github/workflows/release.yml:32–50`, `docs/TESTS_HUMAINS_RESTANTS.md:100–107,141–145`. | **Majeure, validation PC · M** · Recetter les archives exportées sur les deux OS avec clavier, manette et coop. |
| B · Web hors exigence PC initiale | **Web solo et recette courte.** Le menu masque la coop. Le test Chromium démarre le jeu, rejoint le refuge et recherche les fichiers de sauvegarde après rechargement. Il ne joue pas jusqu’au chef et ne vérifie pas le contenu restauré après une victoire. `01:5,91` ↔ `scripts/ui/main_menu.gd:374`, `.github/workflows/pages.yml:34–54`, `tools/web_smoke.py:32–60`. | **Moyenne · M** · Ajouter une boucle solo complète avec assertion sur l’état restauré et contrôler l’audio et la manette sur navigateur réel. |

## Tests et recette

| Périmètre · statut | Constat et preuve | Gravité · taille · recommandation |
|---|---|---|
| A · [V]/[P] | **Recette du commit et traçabilité par cas incomplètes.** Il existe des assertions sur les routes, l’intro, le butin, l’accessibilité et la reprise. Plusieurs tests passent directement par une porte ou placent le héros dans la situation examinée. La recette du tag regroupe des résultats par clause. Je n’ai pas pu vérifier un relevé complet T/R par commit, seed, héros, route et camp, ni la provenance visuelle exigée par R‑23. `05:44–69,95–102`, `11:7–32` ↔ `tests/suite_v1.gd:116–129,520–560,645–685`, `tests/suite_j3.gd:155–190`, `docs/RECETTE_V1.md:3–22`. | **Majeure · M** · Produire le relevé du commit candidat, compléter les cas critiques par des parcours depuis le menu et joindre l’inventaire de provenance pour R‑23. |
| A · [V]/[P] | **T‑20 reste ouvert en conditions de jeu.** Les rapports de builds mesurent des combats automatisés et les suites vérifient l’activation des options. Je n’ai pas trouvé de recette avec seuils matériels et jugement humain des silhouettes, télégraphes et performances pendant des effets intenses en coop. `05:67,87` ↔ `tests/build_report.gd:68–98`, `tests/suite_v1.gd:645–685`, `docs/TESTS_HUMAINS_RESTANTS.md:12–15,122–124,134–138`. | **Majeure · M** · Fixer une machine cible et mesurer les temps de trame lors des deux combats en duo, avec revue visuelle. |

## Arbitrages du joueur — C

Les choix par défaut décidés le 01/12 sont consignés dans [Arbitrages délégués](ARBITRAGES_DELEGUES.md). Les constats ci-dessus datent de la revue initiale.

### Relevé initial

| Statut | Décision à prendre et valeur déjà en jeu | Gravité · taille |
|---|---|---|
| [O] | **Graphe et orientation.** Nombre de secteurs et bifurcations, profondeur du retour global, visibilité des sorties et carte consultable. Le prototype a deux portes visibles et une convergence à sortie unique. `01:19,103`, `06:60`, `07:14–17,32–36` ↔ `scripts/run/sector_defs.gd:17–25,83–110`. Arbitrer après observation des parcours. | Moyenne · M |
| [O] | **Passage en duo et connexion.** Aujourd’hui toute l’équipe présente doit être debout dans la même porte pendant 0,6 s. L’accès en ligne passe par IP directe. Décider du regroupement ou du vote et du besoin d’une autre méthode de connexion après essai réel. `01:103`, `07:17,23` ↔ `scripts/arena/test_arena.gd:1302–1326`, `scripts/world/sector_gate.gd:8`, `scripts/net/net_sync.gd:190,211`. | Majeure · M |
| [O]/[T] | **Économie, Mage, soin et relève.** Éligibilité des objets, tables d’élites, paramètres du Mage et limites de soin/réanimation restent à arbitrer. Le prototype filtre les objets, fixe cinq slots et propose un soin à 25 %. `01:60–63`, `07:18–21` ↔ `scripts/arena/test_arena.gd:1428–1451`, `scripts/progression/relic_defs.gd:7`, `scripts/world/heal_source.gd:37`, `scripts/ui/hud.gd:283–292`. | Moyenne · M |
| [O] | **Canon, rendu et règles de connaissance.** Ressource et installation définitives, noms, identités des chefs et héros, forme des mystères, grille, palette, son et budget matériel. L’eau, le retrait des chefs et le viewport 640×360 fournissent déjà des valeurs jouables. Restent aussi à trancher les cas d’inaction hors présence et d’historiques coop distincts. `01:77–81,93`, `03:23,33,54`, `04:7,18,47,52,73`, `06:7` ↔ `scripts/world/world_state.gd:14–35`, `scripts/world/conflict_state.gd:117–126`, `scripts/arena/test_arena.gd:1389–1391`, `project.godot:20–21`. | Moyenne · M pour l’arbitrage, L si reprise artistique |

## Les 10 manques les plus importants pour le joueur

1. **Valider la parité solo** des deux héros face aux deux chefs, sur les deux géométries.
2. **Valider la coop sur Internet**, notamment la réponse aux commandes, la reconnexion et la reprise.
3. **Rendre les déblocages permanents à l’invité** lorsqu’il repart jouer de son côté.
4. **Livrer le début guidé par l’action** dès la première partie.
5. **Ajouter la maîtrise temporaire par l’usage** pour que les capacités évoluent au cours d’une expédition.
6. **Finaliser la bascule vers le terrain creusé**, avec vérification des traversées et des combats.
7. **Donner des conséquences jouables aux mystères et aux cycles**, au-delà du butin et des appuis temporaires.
8. **Faire réagir les factions à des faits qu’elles peuvent connaître**, y compris après le pillage.
9. **Rendre les signaux de combat et de butin plus lisibles**, notamment les délais du partenaire, les flashs et le remplacement de relique.
10. **Garantir que le joueur perçoit l’introduction surnaturelle** sur les deux routes, y compris en traversée rapide ou en duo séparé.