# 01 — Cahier des charges fonctionnel — version 1.0 routes ramifiées

## 1. Promesse et portée

**[V]** Créer un jeu Godot 4 d'action-plateforme 2D de profil, roguelite d'aventure semi-persistant, entièrement original, en pixel art stylisé lisible. PC d'abord, solo ou coopération en ligne à deux (coop locale plus tard). Commandes directionnelles clavier/manette. Aucune réutilisation d'assets, de personnages ni de lore issus d'un projet antérieur.

**Piliers non négociables :** (1) combat rapide, précis et agréable ; (2) builds puissants et synergies inattendues ; (3) monde vivant où les règles et événements se combinent causalement ; (4) exploration libre et secrets non sur-guidés ; (5) vrai solo viable et synergies exclusives en coop ; (6) performances et lisibilité pendant les effets spectaculaires.

**[V]** Le jeu complet comporte plusieurs paliers et plusieurs boss. La livraison initiale vise **un seul palier**, avec **deux boss alternatifs** liés aux factions. Elle ne doit ni être présentée comme le jeu complet, ni figer l'architecture de la progression à un seul boss.

## 1 bis. Structure de progression : correction prioritaire de la dernière demande

**[V]** L'expédition complète doit fonctionner comme une **progression vers l'avant**, depuis le refuge, en rencontrant des adversaires, des événements, des récompenses, des embranchements et plusieurs boss intermédiaires, jusqu'à un véritable boss final. L'inspiration est la sensation de choisir sa route dans un roguelite d'action, **pas** la copie d'une carte, d'un monde, d'une animation, d'un système ou d'un personnage d'Absolum.

**[V]** Le refuge constitue **déjà le premier embranchement** ; chaque trajet doit être intéressant et accessible avec les deux héros en solo ainsi qu'à deux. La première région reste imposée à la toute première expédition : les sorties initiales sont des routes différentes **dans cette région**, pas une ouverture immédiate de plusieurs biomes.

**[P]** Faire du refuge un lieu physique doté de deux sorties distinctes, lisibles et utilisables par déplacement réel (plutôt qu'un menu abstrait de choix de niveau). Chaque sortie mène à un parcours avec un ensemble différencié de dangers, secrets, rencontres et opportunités, puis les deux chemins rejoignent une scène de conflit obligatoire dans la première run. Ajouter éventuellement un autre embranchement local après cet événement avant le repaire fixe.

**[P]** Construire la progression avec un graphe de secteurs dirigé majoritairement vers l'avant, tout en gardant des détours, secrets et retours locaux. Il n'y a pas de minuterie mondiale ; la difficulté vient des choix de route, des rencontres, du risque et de la maîtrise du combat. Le graphe conserve une géographie reconnaissable et permet des modifications de chemins au cours des runs. Ce choix résout la tension entre exploration libre (Q90, Q115) et progression avancée inspirée des parcours ramifiés ; **la quantité de retour en arrière global reste [O]**.

**[P]** En coop, chacun peut explorer localement, mais les transitions structurantes vers les secteurs suivants valident **un seul itinéraire commun**, sans bloquer l'autre joueur ni perdre son état. Les règles d'attente et de regroupement devront être testées.

**[V]** Le boss de premier palier est nécessaire pour **accéder à la suite** dans la vision du jeu complet. Il ne valide pas la réussite d'une expédition finale. Dans la première version, il active provisoirement un retour au refuge, clairement identifié comme fin du contenu actuellement disponible.

**Référence technique et graphe détaillé :** `09_GRAPHE_RUNS_ET_EMBRANCHEMENTS.md`. **Tests :** `11_TESTS_ACCEPTATION_ROUTES.md`.

## 2. Boucle jouable : première version

1. **[V]** Démarrer dans un refuge persistant, normalement sûr mais mystérieux et exceptionnellement vulnérable. Le refuge central sert de hub ; pas de deuxième hub obligatoire dans chaque expédition.
2. **[V]** Première région imposée au démarrage ; **le refuge offre déjà plusieurs départs distincts vers cette première région**. Progression majoritairement vers l’avant par des secteurs et embranchements, géographie reconnaissable, secrets, obstacles et passages modifiables pendant la run. Combat, exploration et découvertes sans chronomètre général.
3. **[V]** À la première expédition, **quelle que soit la sortie de refuge choisie**, découverte garantie du conflit entre deux communautés ; bataille pour une ressource de survie. **Aucun menu de dialogue « choisissez votre camp »**. Sans intervention, les assaillants gagnent. Le premier engagement hostile de l'équipe fixe le camp soutenu pour cette expédition ; la non-intervention effective favorise les assaillants. L'issue de la bataille et l'hostilité des factions sont deux informations différentes.
4. **[V]** Les combats importants offrent des capacités et reliques selon tirage aléatoire **sans correction de malchance**. Reliques à emplacements fixes (cible **cinq [T]**), ancienne relique perdue lors d'un remplacement volontaire. Techniques déblocables dans le catalogue permanent, à retrouver pendant les runs. Compétences progressant temporairement par leur usage ; cette maîtrise est remise à zéro entre expéditions.
5. **[V]** Une fois le conflit engagé/résolu, le boss de premier palier est **le chef du camp opposé à l'équipe**, et non automatiquement celui qui contrôle le lieu. Le repaire garde le **même emplacement topologique**, son occupant varie. Les routes peuvent modifier le contexte de son approche mais jamais le rendre inaccessible. Le boss est à découvrir par l'exploration (pas de guidage explicite). Deux boss alternatifs seront développés dès la première version ; l'un seul est combattu au cours d'une run normale.
6. **[V]** À sa défaite, la première version active un dispositif de retour au refuge **en lieu et place de la transition vers le palier suivant** **parce que les paliers suivants ne sont pas encore développés**. Cela inscrit « palier 1 franchi » mais **jamais « expédition complète réussie »**. Dans le jeu étendu, la victoire donne accès à la suite de l'expédition ; seul le boss final la conclut normalement.
7. **[V]** Après la première victoire contre l'un des deux boss de palier, **la prochaine expédition** comporte la première manifestation surnaturelle garantie, obligatoirement rencontrée sur **toute route choisie au refuge** ; cette introduction est différente des cycles imprévisibles ordinaires. Une première tentative avortée avant le boss ne doit pas faire passer prématurément à cette introduction.
8. **[V]** Les runs suivantes comportent chacune un nouvel épisode du conflit, dont les circonstances changent selon ressources, état des communautés et événements passés. La première forme pédagogique de l'attaque est une exception de mise en scène ; ensuite, le monde devient plus autonome.

## 3. Jeu complet à long terme (hors premier périmètre)

**[V, ambition de long terme]** Plusieurs régions, plusieurs paliers, boss final véritable, héros nombreux et déblocables, quêtes contextuelles, événements émergents, cycles surnaturels régionaux, transformations spéciales, secrets profonds, conséquences persistantes et successeurs de boss lorsque leur mort est définitive. **Ne pas fabriquer ces contenus tant que le premier palier n'est pas validé.**

## 4. Héros et combat

### Sabreur
- **[V]** Arme emblématique : katana. Classe liée au héros. Style : vitesse, combos, attaques aériennes, mouvements offensifs. Mobilité forte, attaques directionnelles.
- **[P]** Kit minimal : combo au katana libre, une attaque de zone/onde tranchante à cooldown, dash/esquive, attaque aérienne ; identité graphique sobre et lisible. Les valeurs exactes sont **[T]**.

### Mage
- **[V]** Arme emblématique : grimoire ; doit être aussi mobile et **aussi viable en solo** que le Sabreur. Aucune pénalité systématique d'efficacité. **[V]** choix de départ privilégié : projectile, sort de zone à cooldown, esquive magique. Grimoire polyvalent limité à des commandes accessibles.
- **[P]** Ni mana pénalisant ni navigation de pages en plein combat pour le kit initial. Capacités ordinaires gratuites pour les deux héros ; attaques spéciales contrôlées par engagement/cooldown comparables.
- **[V]** La magie élémentaire, ses réactions entre éléments et avec l'environnement doivent participer au gameplay, tout en maintenant une prise en main simple.

### Équilibre et coop
- **[V]** Même chance raisonnable de succès en solo, mais forces complémentaires. Les tests doivent comparer réussite, DPS utile, mobilité, survie, difficulté d'exécution, lisibilité et intérêt en coop ; ne pas équilibrer seulement par des PV ennemis exagérés.
- **[V]** La coop permet l'exploration parfois séparée, une caméra propre à chaque joueur et des interactions exclusives. Plusieurs types de combos sont souhaités (marques/réactions, forces, déplacements et fusions), mais aucun obstacle essentiel ne doit bloquer le solo.
- **[V]** Un allié à terre peut être réanimé au prix d'un risque. Si le survivant bat le boss, **les deux reçoivent intégralement la victoire et les récompenses correspondantes**, même si l'un est mort pendant le combat. En cas de mort de tous, échec et conséquences de run.

## 5. Reliques, capacités et progression

- **[V]** Reliques majoritairement universelles, mais aussi spécifiques aux héros et régions ; sélection selon un catalogue hybride. Aucune protection contre les mauvaises séries aléatoires. L'éligibilité technique exacte des objets non utilisables est **[O]**.
- **[V]** Emplacements fixes ; **5 [T]** pour la première version. Remplacer une relique détruit définitivement l'ancienne dans la run ; exiger une confirmation explicite de l'interface.
- **[V]** Transformations par amélioration de combos/rythmes, formes/portées et propriétés élémentaires ; effets conditionnels et transformations exceptionnelles déjà prévues au niveau des systèmes futurs. Ne pas réduire toutes les reliques à « +X % dégâts ».
- **[V]** Techniques déblocables pour les prochains tirages, mais non systématiquement conservées dans le kit de départ. **[P]** Récompenses de combat aléatoires en général et tables spécifiques pour certains élites, selon la question 190 A/B non tranchée.
- **[V]** Trois reliques exceptionnelles à conceptualiser : lames rémanentes, grimoire des réactions, sceau de synergie. Une relique de prémonition d'événements reste une idée déjà retenue ; ses visions ne permettent pas de prédire les cycles.
- **[V]** Soins rares ; difficulté maîtrisée, sans farming obligatoire ; progression permanente axée sur nouveaux héros, reliques, capacités, secrets et possibilités plutôt que bonus permanents sans limite.

## 6. Monde, régions, causalité et mystères

- **[V]** Univers de réalités superposées et d'empreintes du passé. Lois dominantes : temps/causalité et liens entre êtres, lieux et phénomènes. Traces dans les lieux, mémoire des créatures et nouvelles opportunités liées à des événements antérieurs. Plusieurs mystères profonds et longtemps sans lien apparent.
- **[V]** Cycles régionaux imprévisibles, localement superposables, non déclenchables ni manipulables volontairement par les joueurs. Peuvent modifier routes, physique, habitants et événements. **Aucun phénomène actif de ce type durant la toute première expédition** ; première manifestation de découverte garantie à l'expédition suivant la première victoire de palier. Présence et variété augmentent ensuite avec l'évolution du monde, sans rendre leur occurrence calculable.
- **[V]** Grandes structures et géographie des régions majoritairement persistantes. Destructions physiques ordinaires réinitialisées à l'expédition suivante ; mémoires, relations, déblocages et événements majeurs peuvent persister. Les autres régions progressent par simulation abstraite **principalement entre les expéditions** ; la région active reste simulée pendant la run.
- **[V]** Secrets facultatifs pouvant offrir puissance, déblocages, avantages tactiques et changements du monde. Le repaire du boss se découvre par exploration pure (pas de flèche de quête ni système explicite de pistes), **mais se trouve toujours en aval des routes atteignables du premier palier**. La carte générée doit **toujours préserver un chemin vers le boss obligatoire**, quelle que soit la combinaison de cycles et destructions.
- **[V]** Préférence pour événements observables et réactions causales : les personnages et factions possèdent objectifs, territoire, mémoire et connaissances imparfaites. Ne jamais attribuer une action invisible à un joueur sans information crédible.

## 7. Conflit récurrent / boss

**[V]** Deux communautés aux intérêts matériels sérieux (ressource exacte **[O]**, proposition : réserve d'eau potable). Sans intervention lors de la première rencontre, les assaillants remportent le pillage. L'équipe prend parti par ses actes ; la première agression volontaire fixe son camp, et l'inaction au moment pertinent soutient de fait les assaillants. Ce n'est jamais un choix de dialogue. Si les héros attaquent puis se retirent, le vainqueur du pillage peut rester différent de leur camp soutenu.

**[V]** À chaque run un affrontement revient, même après plusieurs victoires ; les besoins, pertes et relations changent. Deux chefs boss du même palier, combattus en alternative selon le camp adverse. Le repaire garde le même emplacement ; son apparence et sa propriété peuvent varier **[P]**. Les boss ont des attaques élémentaires et des attaques suffisamment puissantes pour détruire des obstacles. La destruction repose sur des propriétés génériques de résistance/impact **[P]**, pas un déclencheur spécial codé uniquement pour le boss.

**[O]** Les deux chefs doivent être disponibles à répétition sans contredire les morts définitives possibles de futurs boss : **[P]** considérer leur défaite comme neutralisation/retraite, pas décès canonique. Les successeurs appartiennent à un développement ultérieur, **exclus de la première version**. Leurs noms, silhouettes, armes secondaires, attaques détaillées, repaires et phases sont à créer et valider.

## 8. Mort, extraction, sauvegarde

- **[V]** Aucun bouton d'extraction libre. **Les embranchements ne doivent pas devenir des sorties gratuites vers le refuge en cours de run.** Les abandons anticipés sont rares et situationnels, pas un moyen facile d'esquiver les risques. Après la première victoire de palier, un **retour de fin de contenu** apparaît uniquement dans la première version ; le jeu étendu conduira au palier suivant.
- **[V]** Réanimation risquée, défaite quand tous les héros meurent, gains partiellement conservables suivant les règles définies, sans transformer la défaite en victoire. Retour normal au refuge et sauvegarde permanente **entre expéditions**.
- **[V]** Reconnexion possible de l'invité si la session de l'hôte subsiste. En cas de crash de l'hôte, reprise technique exceptionnelle **au début du dernier secteur** **[T]**. Pas de sauvegarde volontaire en pleine run. À l'entrée d'un secteur, prendre un état restaurable cohérent ; les acquisitions ultérieures de ce secteur ne sont pas réinjectées en double.

## 9. Technologie / contraintes

- **[V]** Godot 4, PC, solo ou deux joueurs en ligne d'abord. Le jeu doit être pensé pour un hôte autoritaire sur résultats de gameplay ; la méthode de connexion simple et fiable reste **[O]**. Coop locale plus tard (hors périmètre).
- **[P]** Modules isolés et testables : contrôleurs, attaques, capacités, reliques, combat, factions, récit causal, événements de monde, persistance, secteurs, réseau, UI et effets. Chaque changement doit être testable dans le solo et en réseau.
- **[O]** Résolution interne, dimension des sprites, palettes, tailles de tuiles, contrôles physiques précis, contenu sonore et budget performance à déterminer lors de la bible des assets. Aucun sprite n'est considéré comme final.

## 9 bis. Exigences vérifiables propres aux routes ramifiées

- **[V]** Le refuge est le premier nœud de décision ; la sortie empruntée affecte le chemin de la run, sans annuler le verrouillage initial de la première région.
- **[P]** Dans la première version, au moins **deux routes jouables physiquement distinctes** dès le refuge ; elles présentent des profils de risque/découverte différents, sans garantir de meilleurs tirages de reliques.
- **[P]** À chaque traversée d'un embranchement important : montrer la différence par le décor, les adversaires, la signalétique naturelle ou les conséquences observables — jamais uniquement par une couleur de porte sans contenu distinct.
- **[V]** Les deux itinéraires de départ donnent accès au conflit, au repaire fixe et au boss adverse. Pas de contournement accidentel du palier obligatoire.
- **[P]** Les choix de routes ne doivent pas transformer le monde en labyrinthes à retours sans fin : progression principalement vers l'avant, avec exploration facultative locale.
- **[P]** Réutiliser des « secteurs » comme unités de scène, de simulation, de connexion réseau et de sauvegarde technique à leur entrée. Les concevoir comme des modules, pas comme une succession de salles arène copiées de références.
- **[O]** Taille exacte du graphe, nombre de bifurcations post-conflit, présence d'une carte consultable et règles de vote coop.

## 10. Critères d'acceptation à haut niveau

La première expérience est livrable uniquement si : **(0) le refuge présente un véritable embranchement avec deux trajets suffisamment distincts qui rejoignent une progression de palier cohérente ;** (1) les deux héros sont réellement jouables solo ; (2) le jeu à deux affiche le même boss, les mêmes résultats et les mêmes effets physiques déterminants ; (3) l'attaque initiale se produit sans choix de dialogue et aboutit à une victoire des assaillants sans intervention ; (4) l'intervention choisit causalement le boss adverse ; (5) le repaire fixe demeure atteignable ; (6) la victoire du premier palier permet le retour de démonstration **sans** attribuer une vraie victoire finale ; (7) le surnaturel apparaît à l'expédition suivante après première victoire de palier, mais jamais sur la première expédition ; (8) les reliques, combats, sauvegardes et reconnexions respectent les invariants ; (9) la présentation pixel art et les effets restent lisibles. Voir les cas détaillés du plan de tests.
