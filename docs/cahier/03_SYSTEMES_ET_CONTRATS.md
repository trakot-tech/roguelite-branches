# 03 — Contrats de simulation et états conceptuels

> Document de conception technique. Ce ne sont ni des classes Godot définitives ni du code prêt à copier. Chaque module et champ est une **proposition d'architecture** à valider lors de l'audit d'un projet réel.

## A. Niveaux de progression à ne jamais fusionner

**Compteurs distincts [P, imposés par les règles V]** :
- `expeditions_started` : chaque départ du refuge, pour sauvegardes, statistiques et diagnostic ; n'active pas à lui seul le surnaturel.
- `tier_boss_defeats` : au moins un chef du premier palier vaincu ; sert à débloquer l'introduction surnaturelle de l'expédition **suivante**, même si le jeu complet ne sera terminé que beaucoup plus tard.
- `completed_expeditions` : **seulement** victoire contre le véritable boss final (absent de la première version).
- `prototype_content_end` : retour au refuge après le boss de palier, **sans** déclencher `completed_expeditions`.
- `supernatural_intro_seen` : la manifestation d'introduction est apparue au bon moment sur le chemin ; différent d'un cycle régional ordinaire.

**Exemple de transitions :** `Refuge` → `Expédition #1` → `Conflit` → `Boss du palier 1` → (`Victoire de palier` / `Échec`) → `Retour`. Si `Victoire de palier`, programmation de l'introduction sur la **prochaine** expédition. En première version : `Fin du contenu de palier` active le retour. En version étendue : transition vers `Palier 2`.

## B. Contrat du conflit récurrent

**Entrées :** ressources et état courant de deux factions, états de leurs dirigeants, bilan d'expédition précédente, situation locale, actions observables des héros, IA des unités.  
**Sorties :** vainqueur du pillage, camp soutenu par l'équipe, hostilité de chaque faction, pertes/pénuries/états de territoire, choix du boss du palier, événements persistants pertinents.

**États indépendants :**
1. `battle_winner = attackers | defenders` : résultat du conflit **n'est pas** un indice automatique du camp du joueur.
2. `team_alignment = attackers | defenders | undecided` : engagement collectif pour la run ; lorsque l'équipe n'intervient pas au moment de l'attaque et que les assaillants gagnent, soutien de fait aux assaillants conformément au choix utilisateur. La bascule `undecided → team_alignment` doit être observée clairement, sans UI de dialogue. S'il n'y a pas de choix actif et que le conflit s'achève hors présence, la règle de déduction exacte est **[O]** ; ne pas prétendre que la faction connaît automatiquement les pensées du joueur.
3. `faction_memory` : agressions et aides constatées par témoins ou transmises ensuite ; peut différer de `team_alignment` et du vainqueur.
4. `faction_state` : ressources, force, contrôle de zones, présence/état des chefs ; état persistant compressé à la fin de la run.
5. `boss_candidate = leader_of(opposing(team_alignment))` ; ne jamais utiliser `owner_of(repaire)` comme règle prioritaire.

**Cas à couvrir :**
- Héros absents de toute intervention lors de la première run → les assaillants gagnent ; les joueurs sont de fait alignés sur assaillants ; boss = chef des défenseurs.
- Héros frappent des assaillants → alignés défenseurs ; même si leurs alliés ne gagnent pas le pillage, boss = chef assaillants.
- Héros frappent des défenseurs → alignés assaillants ; boss = chef défenseurs.
- Héros interviennent puis fuient → l'engagement d'équipe ne change pas ; l'hostilité garde trace de l'agression ; résultat du pillage se calcule indépendamment.
- Deux joueurs attaquent des camps distincts simultanément → définir une règle d'ordonnancement d'autorité hôte **[P]** et éviter un état contradictoire ; le premier engagement hostile validé par l'hôte fixe le camp pour la run, les autres attaques ne réécrivent pas l'alliance ; les conséquences physiques restent possibles selon garde-fou UX [O].
- Tous les héros meurent avant le boss → échec, mais traces majeures déjà confirmées peuvent persister selon les règles établies.

**Événement pédagogique première run [V] :** bataille garantie sur la trajectoire. Les assaillants doivent avoir un avantage de simulation qui rend probable leur victoire sans intervention et, pour le premier scénario, la règle de résultat voulu est **assaillants victorieux**. Ce n'est pas une cinématique à issues fixes sous l'action des joueurs. Runs suivantes : même rivalité centrale, ressources et circonstances variant ; pas de reset narratif absolu.

## C. Boss du palier, repaire et répétition

- Un site de repaire spatial fixe est présent dans la région et toujours atteignable.
- Deux boss alternatifs sont implémentés ; **un seul** est actif dans le repaire pour le palier de la run, sélectionné via le camp adverse.
- Les deux boss sont **réutilisables entre runs** ; la mort définitive et les successeurs ne font pas partie du premier périmètre.
- **[P]** Pour éviter une incohérence narrative, décrire leur défaite comme mise hors combat, retrait ou défaite non canonique ; détails visuels/système ouverts. La mort permanente de boss futurs demeure possible.
- Destruction de décors pendant le combat mais reset physique entre les runs.
- En version 1 : boss battu → palier franchi → activation du retour de fin de contenu → retour refuge. Ne jamais déclencher fin de jeu ou compteur d'expéditions complètes.
- En version étendue : boss battu → accès à la région/palier suivant ; la fin de la run dépend du véritable boss final.

## D. Intro surnaturelle garantie mais cycles imprévisibles

**Conditions [V]** : la première expédition commence sans phénomène surnaturel actif ; une première victoire de boss de palier est requise ; la **prochaine expédition** reçoit une unique manifestation d'introduction inratable sur le chemin, avant toute option de bifurcation qui pourrait la masquer. Les événements passifs mystérieux déjà visibles dans les réserves ne doivent pas produire d'effets actifs dans la première run.

**[P]** Un système d'introduction narrativo-ludique planifie un événement spécifique une seule fois ; le système ordinaire de cycles conserve ensuite ses tirages imprévisibles indépendants. Aucun joueur ne peut provoquer un cycle pour la progression.

**À tester** : défaite avant boss → pas de révélation ; boss tué + retour prototype → intro à la sortie suivante ; boss tué puis héros mort avant fin de run (jeu étendu) → intro seulement sur expédition suivante ; retour au refuge par panne → pas de consommation prématurée de l'intro ; coop deux joueurs avec histoires personnelles distinctes → état de monde partagé cohérent [O].

## E. Capacités, reliques et éléments

**[P] Modèle générique minimal :** capacité = source/héros, déclencheur, délai, empreinte de collision, dégâts/impact, propriétés élémentaires, durée, cooldown éventuel, état appliqué, réactions génériques, VFX/SFX. Les propriétés doivent être déterministes du point de vue de l'hôte.

- Deux héros possèdent attaques de base utilisables librement, attaque de zone à cooldown, esquive ; pas de mana imposé au Mage sans contrainte comparable du Sabreur.
- Les reliques changent cadence, nombre de touches, portée, trajectoire, élément, réactions et capacités conditionnelles. Les techniques apparaissent dans un catalogue après déblocage et dans les récompenses de run selon les règles aléatoires.
- Emplacements fixes : 5 **[T]** ; confirmation de remplacement et destruction de l'ancien objet. Butin par joueur. La propriété/relique ne doit jamais déclencher une chaîne infinie : limites sûres de déclenchements et de profondeur **[P]**.
- Catégories d'effets : feu/glace/foudre et autres non fixées précisément ; réactions élémentaires et environnementales ; ne pas inventer une table complète validée.
- Une capacité coop peut appliquer puis déclencher un état ; solo doit posséder des solutions indépendantes.

## F. Secteurs, sauvegarde et autorité

**Persistance distincte [P] :**
- `profile` : héros et possibilités débloquées par joueur.
- `world_state` : état des factions, mémoire, événements durables, indices de progression surnaturelle, lieux accessibles.
- `run_state` : niveaux/secteurs, héros, PV, builds, objets individuels, morts, états temporaires de créatures, obstacles et boss.

**[V]** Sauvegarde normale du monde/profil au refuge. Aucun bouton « sauvegarder puis recharger cette run ». Reconnexion invité pendant session active. Après crash de l'hôte : secours technique basé sur **l'entrée du dernier secteur** ; l'état restauré doit être complet et cohérent, pas un inventaire d'après-secteur posé dans un monde d'avant-secteur.

**[P]** Hôte autoritaire sur dégâts, collisions déterminantes, attaques ennemies, RNG et état du monde ; clients reçoivent un état validé. Des effets graphiques peuvent être locaux s'ils n'altèrent pas les résultats. Les états de reliques et de factions doivent être transportés sous forme de données/identifiants compatibles, pas comme objets complexes supposés se répliquer automatiquement.

**Dépendance [O] :** la notion de « secteur » et le moment exact des points de récupération doivent être fixés avant l'implémentation de cette fonction.

## G. Invariants absolus

1. Aucun boss de premier palier ne signifie « expédition complète réussie ».
2. La première manifestation n'a pas lieu lors d'une expédition précédant la première victoire de palier ; elle apparaît à l'expédition suivante après cette victoire.
3. Le boss du palier appartient au camp opposé ; la propriété du repaire ne gouverne pas son identité.
4. L'événement de conflit survient à chaque run, mais les états persistants ne sont pas effacés arbitrairement.
5. La première run ne déclenche aucun phénomène surnaturel actif.
6. Le solo reste terminable ; la coop ajoute des interactions exclusives.
7. Un tirage libre peut être mauvais, mais un objet/état invalide ne doit pas faire planter le jeu.
8. Pas de duplication d'objet ni de succès persistant après rollback d'un secteur.
9. Le terrain essentiel et le boss restent accessibles malgré événements et destructions.
10. Les suggestions documentées [P] ne deviennent pas [V] parce qu'elles sont écrites dans ce dossier.

## H. Contrat NOUVEAU : RunGraph, transitions et progression vers l'avant

**[P] Architecture logique :** `RunGraph` (graphe des secteurs et connexions), `RouteGate` (sortie physique), `SectorInstance` (scène/état local), `RunProgress` (palier, chemin, boss franchis), `EncounterDirector` (apparition et issue du conflit), `RouteMutation` (chemins altérables), `TravelCoordinator` (transition solo/coop), `RecoverySnapshot` (sauvegarde technique par secteur). Les noms sont conceptuels, pas une obligation de classes GDScript.

**Entrées :** état persistant du monde, progression déverrouillée, personnage(s), seed RNG hôte, route empruntée au refuge, cycles admissibles, statut de chaque secteur.

**Sorties :** secteur accessible suivant, transitions validées, nouvelles rencontres ou récompenses, conflits influencés, boss adverse accessible, état enregistré à l'entrée du secteur.

**Invariants :**
1. Chaque run part du refuge et propose réellement plusieurs chemins pertinents, dès la première région de démonstration.
2. Sur sauvegarde neuve, toutes les sorties initiales autorisées restent **dans la région 1**, sans contourner l'événement pédagogique ni le boss du premier palier.
3. Les embranchements offrent des différences jouables mais ne permettent pas un retour gratuit au refuge ; extraction rare séparée du graphe principal.
4. Chaque chemin autorisé conserve une possibilité d'atteindre le prochain boss obligatoire. Les effets de terrain et les cycles ne peuvent pas déconnecter toutes les routes ; résoudre avant le départ ou offrir une alternative systémique valide.
5. Le combat final du palier est l'un des **deux chefs** selon le camp adverse ; l'identité ne se déduit pas du détenteur physique du site.
6. Le graphe du jeu complet accepte plusieurs paliers, leurs boss, et un terminus final explicite ; le prototype peut arrêter le contenu après le palier 1 **sans** signaler la run complète réussie.
7. Les décisions de routes partagées en coop viennent du serveur hôte ; aucune transition ne duplique, abandonne ou désynchronise un joueur.

**[P] Gestion du choix de route en coop :** les joueurs peuvent se séparer dans un secteur, mais franchir la frontière du prochain secteur exige une synchronisation de groupe ; l'interface de confirmation est à tester (point de rassemblement, attente, déclenchement seulement avec tous joueurs concernés). Aucune sélection de camp par dialogue n'est ajoutée.

**[P] Contrat de graphes :** chaque nœud possède `sector_id` stable et version de variante, chaque arête `route_id`, un verrou d'accessibilité, un motif de destination, des règles de transition, et un identifiant persistant au besoin. Identité de run et `path_history` sauvegardées à chaque entrée de secteur ; à la restauration, le graphe et les états de loot reviennent à un instant cohérent.

**IMPORTANT :** Le fichier `09_GRAPHE_RUNS_ET_EMBRANCHEMENTS.md` a priorité en cas de description plus ancienne ambiguë.
