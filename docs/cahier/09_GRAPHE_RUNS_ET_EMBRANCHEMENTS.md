# 09 — SPECIFICATION PRIORITAIRE : GRAPHE D'EXPÉDITION, REFUGE-EMBRANCHEMENT ET PROGRESSION VERS LE BOSS FINAL

Ce document est la correction **la plus récente** du game design. S'il existe une ancienne formulation contradictoire (« première région comme vaste hub entièrement libre », « tuer le premier boss termine la run »), **appliquer cette specification**.

## 1. Intentions du joueur [V]

1. S'inspirer de la **structure** des runs d'*Absolum* : on avance par des secteurs, on rencontre ennemis/rencontres/événements/boss, on prend des bifurcations, on progresse à terme jusqu'au boss final.
2. **Le refuge doit constituer un embranchement dès le début de la run.**
3. Les itinéraires doivent être différents, explorables et susceptibles d'être modifiés par les événements, sans copier la carte du jeu de référence.
4. Les régions conservent une géographie générale reconnaissable, avec destructions ordinaires remises à zéro au prochain départ.
5. Les boss du premier palier sont **deux alternatives** correspondant aux camps adverses, un boss par run ordinaire. Le vrai boss final intervient **plus loin** dans le jeu complet.
6. La première version livrable s'arrête au palier 1, avec un retour provisoire au refuge et aucun faux drapeau « expédition complète gagnée ».
7. La première région est obligatoire à la première run, aucun compte à rebours général, et le conflit pédagogique doit être découvert quelle que soit la sortie initiale.

## 2. Positionnement et originalité

**À adopter :** rythme de progression, branches qui affectent la run, itinéraires avec choix de risques, boss jalonnant le parcours, anticipation d'une vraie conclusion. **À NE PAS copier :** carte/biomes/ordre des secteurs/UI/noms/classes/narration/art/progression matérielle d'Absolum. Notre jeu privilégie la vue de profil, la mobilité de plateforme, le conflit de factions par les actes et les réalités superposées.

## 3. Graphe recommandé pour la première version [P] — diagramme non contractuel sur le contenu précis

```mermaid
flowchart TD
    H[Refuge vivant et persistant] --> A[Sortie A : parcours de la région 1]
    H --> B[Sortie B : autre parcours de la région 1]
    A --> A1[Rencontre et détour facultatif A]
    B --> B1[Rencontre et détour facultatif B]
    A1 --> C[Conflit des deux communautés : rencontre obligatoire]
    B1 --> C
    C --> D{Choix d'itinéraire après conflit ?}
    D --> E[Approche directe du repaire]
    D --> F[Détour à risque ou découverte]
    F --> E
    E --> G[Repaire fixe : chef du camp opposé]
    G --> J[Palier 1 franchi]
    J --> K[Première version : retour provisoire au refuge]
    J -. jeu étendu .-> L[Palier suivant : nouvelles routes et boss]
    L -. progression future .-> Z[Véritable boss final : victoire complète]
```

Les titres de routes et des rencontres sont des **placeholders**. La bifurcation après le conflit est facultative pour un premier MVP [P]. **L'embranchement au refuge, lui, est indispensable [V].**

### Comment faire du refuge un embranchement sans contredire la région 1 obligatoire

**[P]** Deux vraies sorties (portes, chemins naturels ou ouvertures physiques) depuis des zones différentes du refuge ; les deux mènent à la **même grande région 1** via deux itinéraires. On ne choisit pas entre « région 1 » et « région 2 » au lancement, car cette deuxième région n'est pas encore conçue/ouverte.

- **Route A [P]** : dangers davantage rapprochés et verticaux, rencontre pédagogique d'un protecteur, détour possible vers un secret.
- **Route B [P]** : dangers de portée/terrain, démonstration d'un acteur à objectif propre (transporteur/éclaireur), détour possible vers des indices de rivalité.
- **Convergence [P]** : les routes rejoignent un secteur où le conflit initial est **impossible à manquer** et observable depuis plusieurs accès ; aucune boîte de dialogue de choix.
- **Repaire fixe [V]** : une destination topologique unique, dont le chef présent varie selon camp de l'équipe. Les routes doivent toujours l'atteindre.

**Différence entre « risque de route » et « RNG » :** un chemin peut offrir plus d'élites, une meilleure chance de découvrir un secret ou une situation spécifique, mais il ne doit pas secrètement garantir une relique parfaite ou corriger la malchance des tirages (Q109A).

## 4. Géographie persistante versus composition variable

**[V]** La grande forme de la région demeure reconnaissable. Des destructions ordinaires, ouvertures physiques temporaires, portes brisées et obstacles modifiés ne persistent pas d'une run à l'autre. Les relations, chefs, indices, accès durablement débloqués et conséquences majeures de monde peuvent évoluer.

**[P]** Définir un graphe topologique de base stable, puis instancier des **variantes de secteurs** et des événements/obstacles locaux selon l'état du monde et une graine hôte. Certaines connexions facultatives peuvent être ouvertes ou fermées pendant la run, mais le générateur et le validateur garantissent les chemins obligatoires.

**Garanties :** (a) pas de branche menant à une impasse involontaire sans extraction ; (b) pas de boss inaccessible ; (c) pas de passage exigeant obligatoirement un personnage précis ou un deuxième joueur ; (d) une mutation de cycle ne supprime pas l'unique voie vers la victoire ; (e) aucune permutation de salles qui rendrait le monde incompréhensible.

## 5. Règles de transition [P]

- Un secteur comporte un ID stable, des sorties accessibles, une population, des événements possibles, un marqueur d'arrivée, un `sector_variant_id` et un état local.
- Un passage important est matérialisé dans le décor ; le joueur **le franchit physiquement**, plutôt qu'un simple choix de carte imposé par l'UI.
- Les retours en arrière sont permis **à l'intérieur d'un secteur** et pour certains détours locaux ; à grande échelle le chemin avance vers le palier. Ce compromis ne doit pas éliminer les secrets ni l'expérimentation.
- À deux, les joueurs peuvent se séparer localement, mais une transition vers un nouveau secteur ne se résout pas par téléportation silencieuse d'un joueur hors scène. Tester regroupement / préparation commune ; l'hôte arbitre.
- Entrée validée d'un nouveau secteur = point de récupération technique cohérent. Elle ne doit pas offrir une option de chargement volontaire pour refaire une rencontre.
- Aucune entrée de branche ne doit automatiquement soigner les personnages : Q123A impose des soins rares et un enjeu d'attrition.

## 6. Conflit de factions dans un graphe à branches [V/P]

**[V]** Sur sauvegarde neuve, le conflit est découvert lors de la première expédition quelle que soit la route du refuge. Premier engagement hostile volontaire de l'équipe fixe son camp ; les actes observés et l'issue de la bataille restent deux états distincts. Sans intervention effective, les assaillants gagnent et sont favorisés. Le boss du palier est toujours le chef **adverse**.

**[P]** Les deux entrées de secteur de conflit donnent des points d'observation différents. Le combat de faction se déroule dans un espace où les PNJ poursuivent des objectifs (voler, défendre, transporter), sans pause automatique lorsque les joueurs arrivent. L'issue nominale penche vers les assaillants sans intervention, grâce à des règles explicites et des forces initiales calibrées.

**[V]** Le conflit revient à **chaque run**, avec une trame reconnaissable de rivalité mais des ressources, pertes, placements, alliances locales et conséquences mémorisées qui peuvent changer. Il ne s'agit ni d'une même cinématique ni de l'annulation des conséquences précédentes.

## 7. Boss de palier, boss final et déclenchement du surnaturel

| Événement | Ce que cela signifie |
|---|---|
| Boss de palier 1 vaincu [V] | Palier 1 franchi ; autre palier accessible quand développé ; **pas** de run complète réussie. |
| Prototype V1 après ce boss [V] | Dispositif de retour au refuge ; marquer `prototype_content_end`, conserver gain de palier et effets de monde, **ne jamais** marquer `expedition_completed`. |
| Après PREMIÈRE victoire sur boss de palier [V] | Planifier première manifestation surnaturelle garantie sur le parcours de la **prochaine expédition**, quel que soit le choix de route depuis le refuge. |
| Boss final du jeu étendu vaincu [V] | Seul événement qui valide `expedition_completed` et la victoire normale de la run complète. |
| Tous les joueurs meurent [V] | Défaite de run, retour au refuge selon règles de perte, sans récompense de victoire de boss non acquis. |

**Piège à éviter :** la première manifestation peut nécessiter une logique commune aux sorties A/B. Ne pas déplacer le point d'embranchement hors du refuge juste pour faciliter l'événement : implémenter le même événement logique sur deux secteurs d'entrée compatibles ou une autre garantie topologique, en gardant les routes distinctes.

## 8. Comment tester la nouvelle structure sans surdévelopper le jeu

- **Test G0 :** refuge avec deux sorties et deux petits trajets, un groupe ennemi différent sur chaque chemin ; même progression vers zone de convergence.
- **Test G1 :** les deux routes peuvent entraîner l'attaque pour les ressources, sans dialogue de choix ; chaque route aboutit au repaire fixe.
- **Test G2 :** alternance réelle de boss selon camp ; exemple neutralité/inaction, intervention, retraite ; pas de boss qui change arbitrairement en cours de combat.
- **Test G3 :** première victoire ouvre retour provisoire, prochaine expédition affiche première manifestation sur **les deux routes possibles**.
- **Test G4 :** 2 joueurs ; aucun choix de route ni changement de secteur ne produit un monde divergent.
- **Test G5 :** reprise du dernier secteur conserve la route, les événements et le statut du boss sans duplication.

## 9. Inconnues restantes à faire valider par tests / par le joueur

- Nombre précis de routes et de secteurs : **minimum de deux voies au refuge [P]**, pas de chiffre final validé.
- Route complète physiquement continue ou transitions visibles de secteurs ; il faut expérimenter ce qui reste fluide et fiable en ligne.
- Affichage facultatif d'une carte du parcours et signaux de risques de branche ; ne pas cacher de mécanique essentielle derrière une UI copiée.
- Fonctionnement de la répartition d'une décision de passage quand les joueurs sont séparés.
- Profondeur du retour en arrière : le compromis vers l'avant est **une recommandation**, pas une suppression de liberté sans validation.
