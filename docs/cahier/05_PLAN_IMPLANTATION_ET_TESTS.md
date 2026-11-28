# 05 — Plan de développement et matrice d'acceptation

Ce document propose l'ordre des travaux sans démarrer ni autoriser la modification d'un dépôt, l'exécution de Claude Code ou la génération de code. **Pas d'estimation de durée sans analyse du dépôt et des moyens de production.**

## 1. Étapes de mise en œuvre recommandées

### Lot 0 — Audit / préparation
- Vérifier l'état du projet réel (s'il existe), version de Godot, matériel, réseau, conventions de scènes, outils, historiques et sauvegardes.
- Définir la résolution interne, taille de tuiles, silhouettes et contrôles ; poser les budgets de performance et les objectifs de test.
- Assurer sauvegarde et retour arrière des fichiers avant toute intervention.
- **Sortie** : état initial attesté, versionnement et backlog des questions réellement bloquantes.

### Lot 1 — Sensations de combat solo
- Contrôleur 2D de profil ; Sabreur au katana, Mage au grimoire ; dash/esquive ; projectile, zone à cooldown ; collisions, PV, dégâts et télégraphes.
- Ennemis de base pédagogiques, d'abord isolés puis capables d'aide mutuelle.
- **Sortie** : chacun des deux héros réussit en solo les mêmes séquences de test ; pas de contrôle imposant au Mage d'être immobile.

### Lot 2 — Coopération à deux
- Connexion, rôles hôte/invité, caméra indépendante, personnages séparés/rejoints, deux PV indépendants, attaques, réanimation risquée, butins individuels.
- Une synergie exclusive au duo qui fonctionne de façon reproductible.
- **Sortie** : les deux clients constatent mêmes résultats de dégâts, état ennemi et réanimation ; déconnexions non destructrices.

### Lot 3 — Premier environnement systémique et graphe de routes
- Refuge minimal avec deux sorties jouables, deux chemins différenciés de la région 1, convergence, transitions coop ; obstacles dotés de résistance/impact, réaction élémentaire sur objet et ennemi.
- Un premier boss de palier destructeur ; second boss en alternative, sans forcer la création de successeurs.
- **Sortie** : destruction fonctionnelle selon propriétés générales, et non condition spéciale par nom de boss ; parcours obligatoire encore atteignable.

### Lot 4 — Factions et conflit
- Deux communautés, états de ressources, mémoire observée et attitude territoriale, trois rôles d'unités, conflit pour réserves.
- Première rencontre garantie ; sans intervention assaillants gagnent ; actes déterminent camp de l'équipe ; chef du camp adverse dans site fixe, jamais chef du propriétaire du site par défaut.
- Conflit rejoué à chaque nouvelle run et état de monde durable actualisé entre elles.
- **Sortie** : scénarios causaux de la matrice de tests passent en solo et en coop, y compris retrait après attaque.

### Lot 5 — Première boucle roguelite et progression
- Refuge persistant et préparation au départ, routes déjà réalisées, boss de palier, retour « fin du contenu disponible » ; maîtrise temporaire, techniques et catalogue ; tirages aléatoires et inventaire 5 slots provisoires ; soins limités.
- Conserver profils et monde au refuge, distinguer progression de palier d'une expédition finalisée.
- **Sortie** : deux runs successives fonctionnent sans déclarer de fausse victoire finale, et sans duplication de récompenses.

### Lot 6 — Surnaturel, sauvegarde technique, polissage
- Première expédition sans manifestation ; manifestation introductive garantie sur le chemin de la prochaine expédition après victoire de palier ; ensuite variété évolutive et cycles imprévisibles.
- Mécanisme de reprise au début du dernier secteur ; reconnexion de l'invité ; mise en scène, UX, sons, pixel art final validé, accessibilité.
- **Sortie** : restauration cohérente après panne, mystère perceptible mais non expliqué, performances jouables avec combos et attaques de zone, contrôles accessibles.

## 2. Matrice de tests obligatoires

| ID | Préconditions et action | Résultat attendu |
|---|---|---|
| T-01 | Nouvelle sauvegarde, premier départ | Région 1 imposée ; aucun cycle surnaturel actif ; conflit visible sans dialogue de choix |
| T-02 | Premier conflit, joueurs n'attaquent personne | Assaillants remportent le pillage ; chef des défenseurs devient boss adverse selon règle d'engagement |
| T-03 | Joueurs attaquent assaillants | Alignement défenseurs, chef assaillants comme boss, indépendamment du résultat final du pillage |
| T-04 | Joueurs attaquent défenseurs | Alignement assaillants, chef défenseurs comme boss |
| T-05 | Joueurs attaquent assaillants puis fuient | Camp engagé reste défenseurs ; si les assaillants gagnent quand même, ce résultat n'efface pas la mémoire de l'agression |
| T-06 | Deux joueurs attaquent quasi simultanément factions opposées | Arbitrage déterministe de l'hôte, un seul camp et un seul boss, actions physiques cohérentes |
| T-07 | Attaques d'un boss contre obstacle résistant/faible | Bris suivant propriétés d'impact/résistance ; aucune entrée impossible après destruction |
| T-08 | Défaite avant premier boss, nouveau départ | Pas de manifestation surnaturelle prématurée ; échec comptabilisé séparément |
| T-09 | Premier boss battu, version limitée | Activation retour refuge ; `palier franchi` oui ; `expédition complète réussie` non |
| T-10 | Première victoire de palier puis prochain départ | Manifestation d'introduction garantie sur route, indépendamment du camp/boss choisi |
| T-11 | Nouvelle expédition après première victoire | Nouveau conflit entre factions avec états de ressources/relations et chefs réutilisables |
| T-12 | Le survivant tue le boss après mort de son partenaire | Victoire et récompenses collectives complètes, sans double attribution ni bonus caché |
| T-13 | Solo Sabreur / solo Mage | Chacun peut atteindre et vaincre l'un ou l'autre boss et franchir tous obstacles essentiels |
| T-14 | Récompense RNG et cinq slots pleins | Aucun antimalchance ; remplacement uniquement volontaire ; ancien objet effectivement supprimé |
| T-15 | Coopération à deux, combo élémentaire et attaques simultanées | Réaction identique sur hôte/invité ; pas de cascade infinie ni divergence de dégâts |
| T-16 | Perte temporaire de connexion de l'invité | Reconnexion à la session active et récupération identité/inventaire cohérents |
| T-17 | Crash hôte pendant un secteur | Reprise au début du dernier secteur sauvegardé ; pas d'objets du futur ni de progression dupliquée |
| T-18 | Fin de run et nouveau départ | Destructions ordinaires restaurées ; mémoire et conséquences majeures du conflit conservées |
| T-19 | Cycle régional tardif modifie routes/ennemis | Ne rend pas le boss ou la conclusion de palier inaccessibles ; ne peut pas être provoqué volontairement |
| T-20 | Boss avec VFX intenses en coop | Silhouettes, PV, esquives et télégraphes lisibles ; performance conforme à la cible matériel à décider |

Tous les tests sont **à effectuer**, aucun n'est présenté comme exécuté. Pour chaque cas archiver : version du jeu, entrée/seed si pertinente, préconditions, enregistrement observable, captures/logs, résultat, bug éventuel.

## 3. Priorités de non-régression

**P0 bloquant** : incohérence boss adverse, faux compteur de victoire finale, manifestations actives première run, absence d'accès au boss, désynchronisation hôte/invité, duplication de butin après crash, Mage injouable seul.  
**P1 majeur** : conflit inchangé malgré conséquences, réanimation défaillante, relique remplacée sans confirmation, mauvaise lisibilité des télégraphes, zone à cooldown non équilibrée.  
**P2 polissage** : variété de bruitages, animations secondaires, journal facultatif, effets décoratifs.

## 4. Risques et garde-fous

- **Réseau :** hôte autoritaire, tests multijoueur dès lot 2. Une seule autorité valide l'état persistant.
- **Architecture événementielle :** limiter enchaînements et déclencheurs ; logs de causalité lisibles.
- **Animation :** ne pas produire des spritesheets avant décisions sur taille/grille, séquences et pivot.
- **Portée :** ne pas engager les autres paliers, successeurs, 4 joueurs, run « génocide » ou réseau dédié avant version 1 stabilisée.
- **Exploration :** la difficulté doit venir du combat et du secret, pas de cartes mathématiquement impossibles.

## 5. Critère de fin de première version

Une sauvegarde neuve permet de jouer au refuge, d'explorer la région, d'assister à un pillage, de soutenir un camp par des actes, de vaincre en solo/coop le chef adverse, de rejoindre le refuge via la sortie de fin de contenu **sans fausse victoire finale**, puis de repartir dans un monde qui a gardé des conséquences et découvre un surnaturel garanti sur son prochain chemin après la première victoire de palier. Les deux héros sont lisibles et réellement équilibrés ; le réseau et les sauvegardes ne perdent pas ni ne dupliquent l'état.

## 6. Extension du plan de développement — embranchements dès le refuge

**[P] Nouveau jalon G1 (après sensation de combat, avant système narratif complet) :** depuis le refuge, deux sorties physiques mènent à des secteurs réellement différents de la première région ; chacune permet de combattre, explorer un détour, rejoindre la scène de conflit et atteindre le même site de boss. Ajouter plus tard le choix de route post-conflit seulement si G1 tient.

**Ordre d'intégration conseillé :** (a) contrôleurs et hitboxes ; (b) une arène simple ; (c) deux sorties du refuge et un graphe de secteurs ; (d) sector transitions + checkpoints techniques ; (e) conflit causal commun aux deux parcours ; (f) deux boss alternatifs ; (g) reliques/techniques et réactions coop ; (h) monde persistant/manifestation ; (i) polissage 2 joueurs et reconnect.

**Nouveaux tests P0 :**
- Deux sorties du refuge fonctionnent en solo et coop ; chacune propose au moins une différence de gameplay vérifiable, pas uniquement un décor différent.
- Une nouvelle sauvegarde ne permet pas de contourner le premier conflit et le palier 1 avec l'une des sorties.
- Les sorties initiales ne donnent pas accès à un deuxième biome non réalisé, car la première région reste imposée.
- Les chemins locaux modifiés par impacts ou événement restent atteignables et ne suppriment pas l'unique progression.
- Après la première victoire de palier, la manifestation d'introduction suivante est accessible et vue **quelle que soit la sortie initiale du refuge**.
- Une équipe de deux qui choisit une route ne se retrouve pas séparée dans deux `SectorInstance` incompatibles ; l'hôte arbitre la transition.
- Une récupération technique rétablit la route choisie, la variante de secteur et le butin au début du dernier secteur sans duplication.

Voir `11_TESTS_ACCEPTATION_ROUTES.md` pour les cas exhaustifs.
