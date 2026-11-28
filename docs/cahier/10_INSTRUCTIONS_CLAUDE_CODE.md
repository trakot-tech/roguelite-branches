# 10 — Consignes de transmission à Claude Code / agent principal

## Mission à donner à Claude (copiable comme brief de pilotage)

Tu dois travailler sur le jeu Godot 4 **original** défini dans ce dossier. Lis l'intégralité des fichiers dans l'ordre de `00_LIRE_EN_PREMIER.md` AVANT de modifier quoi que ce soit, notamment `09_GRAPHE_RUNS_ET_EMBRANCHEMENTS.md`, qui corrige la structure des runs après le dernier retour du joueur.

**Ne code pas le jeu entier d'un coup.** Commence par inspecter le répertoire réel fourni (si présent) : version Godot, scènes, scripts, assets, paramètres, architecture et état des sauvegardes. Ne prétends pas avoir inspecté un projet qui n'a pas été transmis. Remets un inventaire factuel, les risques et un plan par jalons avec critères d'acceptation. Mets en place une copie de sauvegarde/versioning avant toute modification. Ne supprime ni ne réécris de données utilisateur sans autorisation.

**Priorité des règles :** [V] validé > [P] proposé > [T] à tester > [O] ouvert. Une suggestion n'est pas une consigne irrévocable. Lorsque le choix exact est [O], propose une solution de prototype réversible, marque-la explicitement et teste-la. Ne pose des questions que pour un véritable blocage, en les groupant.

**Périmètre visé :** PC, Godot 4, pixel art 2D de profil, solo et coop online deux joueurs. Deux héros (Sabreur katana, Mage grimoire) aux chances raisonnables de victoire solo comparables. Refuge qui constitue **le premier embranchement physique recommandé** : deux sorties vers deux routes de la **première région obligatoire**. Progression avec combats, rencontres, détours, embranchements et **un boss alternatif du premier palier**, selon les actes du groupe dans un conflit récurrent de deux communautés. Les deux boss sont des chefs de faction ; repaire fixe, boss variable, magie élémentaire et attaque détruisant des obstacles suivant propriétés génériques. Aucun menu « choisissez votre camp ». Une route choisie ne doit pas supprimer l'accès au conflit pédagogique ou au boss. Les capacités/reliques temporaires s'obtiennent surtout au combat et par tirage libre, slots fixes, remplacements volontaires. Première apparition surnaturelle après première victoire de palier, lors de la prochaine expédition et sur les chemins effectivement empruntables. En première version, victoire du palier débloque **retour provisoire** et non fin de run réussie ; architecture conçue pour d'autres paliers et un vrai boss final plus tard.

**Ordre impératif de réalisation** :
1. Audit factuel du dépôt et preuve que Godot peut ouvrir le projet sans erreur (si dépôt fourni).
2. Prototype ressenti de combat Sabreur/Mage + 1 ennemi + 1 boss brouillon, test solo et manette/clavier.
3. Prototype graphe : refuge à embranchements, deux trajets différenciés, convergence et transitions coop sans pertes d'état.
4. Première rencontre de faction, victoire assaillante sans intervention, première attaque de l'équipe qui détermine le camp, boss chef adverse, mémoire des conséquences.
5. Deux vrais boss du palier, destruction générique d'obstacles, reliques/techniques, récompenses individuelles et victoire collective.
6. Sauvegarde au refuge, récupération hôte au début dernier secteur, reconnexion invité ; tests automatisés de non-régression.
7. Deuxième run surnaturelle garantie sur toute route, système événementiel borné, variantes et polissage.

**Obligations de contrôle** : pour chaque jalon décrire fichiers modifiés, choix de conception [P], tests réellement lancés, captures ou résultats vérifiables et bugs restants. Ne jamais écrire « testé » si Godot n'a pas été exécuté. Vérifier solo, duo, déconnexion, passage A/B, mort, boss adverse, reconnexion, rollback, inventaire, lisibilité pixel art. Laisse un inventaire clair des assets nécessaires sans générer des sprites mal alignés ou inventer des droits d'usage.

**Hors périmètre initial** : régions 2+, vrai boss final, successeurs, run génocide, 4 joueurs, coop locale, systèmes de serveur persistant, grande collection de héros, lore détaillé définitif.

## Agents / sous-tâches à utiliser si disponibles dans l'environnement Claude

**Il n'y a aucune affirmation ici que ces agents ont été exécutés dans ChatGPT.** Claude peut s'appuyer sur les sous-agents réellement disponibles dans son installation, ou mener les revues séquentiellement. Utiliser des rôles, pas des agents inventés :
- **Explore / code explorer** : cartographier scènes, entrée/transition, signaux, sauvegardes, animations et réseau ; lecture seule.
- **Planner / architect** : vérifier dépendances RunGraph / Network / WorldState / Relic / Sector et proposer composants remplaçables.
- **Gameplay designer / combat reviewer** : égalité de jouabilité Sabreur/Mage, boucle de combat, télégraphes, coop.
- **Narrative systems reviewer** : causalité des factions, choix implicite, états observés, conséquences et rejouabilité.
- **Test reviewer** : construire et lancer les tests G0–G5, T-01–T-20 et extension route ; rapport factuel.
- **Pixel art reviewer** : vérifier sprites, pivots, grille, VFX et lisibilité après accord sur résolution.

Le dossier inclut un pack `skills/` utilisable comme **méthode de revue**, pas comme preuve d'installation dans Claude. Tous les prompts d'implémentation ultérieurs doivent citer les contrats et tests existants plutôt que réécrire leur propre vérité.

## Livrable attendu du PREMIER échange avec Claude Code

1. État factuel du projet (ou déclaration honnête d'absence de dépôt).
2. Matrice de traçabilité exigences ↔ fichiers/scènes envisagés ↔ tests.
3. Plan de travail incrémental et risques de P0.
4. Première tâche ciblée et testable **après** audit ; ne pas tout implémenter instantanément.
5. Liste courte des décisions ouvertes réellement bloquantes, sans demander de choisir les paramètres d'équilibrage avant essai.
