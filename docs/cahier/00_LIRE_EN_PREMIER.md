# DOSSIER DE TRANSMISSION CLAUDE CODE — Jeu Godot original, roguelite d'action-plateforme coopératif

**Version de conception : 1.0 / 20 novembre 2026** — Mise à jour majeure : PROGRESSION RAMIFIÉE DE LA RUN et REFUGE PREMIER EMBRANCHEMENT.

**Nature :** cahier des charges, décisions consolidées, contrats, contenu du premier palier, plan de réalisation, tests et instructions de passation. **Aucune ligne de gameplay Godot n'a été implémentée ni testée** dans cette conversation. Le dossier ne suppose pas avoir accès au dépôt ou à des assets existants.

## À lire dans cet ordre
1. `01_CAHIER_DES_CHARGES.md` — promesse, règles de jeu et portée.
2. `09_GRAPHE_RUNS_ET_EMBRANCHEMENTS.md` — **document prioritaire** sur la nouvelle structure des runs et le refuge embranchement.
3. `02_REGISTRE_DECISIONS.md` — autorité, corrections et décisions numérotées.
4. `03_SYSTEMES_ET_CONTRATS.md` — contrats d'état, causalité et interfaces techniques.
5. `04_CONTENU_PREMIERE_VERSION.md` — contenu du premier palier, avec séparation confirmé/proposé.
6. `05_PLAN_IMPLANTATION_ET_TESTS.md` et `11_TESTS_ACCEPTATION_ROUTES.md` — lots, critères, scénarios vérifiables.
7. `06_ACTIFS_UI_PIXEL_ART.md` — actifs, contrôles, lisibilité, pipeline.
8. `07_POINTS_OUVERTS_ET_ARBITRAGES.md` — inconnues à ne pas inventer comme validées.
9. `08_REFERENCES_ET_SOURCES.md` — inspirations à ne pas copier et documentation Godot.
10. `10_INSTRUCTIONS_CLAUDE_CODE.md` — règles de mission à remettre à Claude Code.
11. `12_REVUE_SPECIALISEE.md` et `13_GLOSSAIRE_DONNEES.md` — contrôles croisés et définitions de données.

## Statuts obligatoires
- **[V] VALIDÉ** : décision explicite du joueur.
- **[R] REMPLACÉ** : ancienne décision annulée ; ne doit plus guider l'implémentation.
- **[P] PROPOSÉ** : solution d'architecture ou contenu créatif recommandé, NON validé.
- **[T] À TESTER** : paramètre de prototype, révisable après essais.
- **[O] OUVERT** : condition ou détail à arbitrer, ne pas trancher en cachette.

**Priorité des preuves** : dernière correction en texte libre > revalidation des QCM après problème d'affichage > autre choix utilisateur explicite > choix anciens > suggestion d'assistant. Des Q134–153 initialement cochées « A » par défaut avaient été invalidées puis corrigées : ne pas ressusciter ces anciennes réponses. Aucun lore, nom, sprite ou niveau d'un autre projet.

## Les cinq règles à ne jamais déformer
1. **Une run complète** traverse, à terme, plusieurs embranchements, rencontres, boss de palier et un **vrai boss final**. Le palier 1 n'est pas la fin d'une expédition complète.
2. **Le refuge est déjà un choix de routes**. La forme physique recommandée est plusieurs sorties depuis le refuge vers différents trajets d'une même première région ; ce détail topologique est [P], mais le principe d'embranchement au refuge est une demande actuelle explicite.
3. **La première région** comprend deux chefs-boss alternatifs au **même palier et au même emplacement de repaire** ; l'équipe combat toujours le chef du camp opposé. La première version s'arrête au palier 1 faute de contenu ultérieur et propose un retour temporaire au refuge, sans afficher « run réussie ».
4. **Première manifestation surnaturelle :** aucune lors de la première expédition ; première introduction obligatoire sur le parcours de l'expédition suivant la première victoire de palier (pas nécessairement la deuxième tentative). Cycles ultérieurs imprévisibles et non contrôlables.
5. La réalisation doit commencer par **un prototype de combat jouable**, suivi de la démonstration d'un choix de route, du conflit causal, du boss variable et de la boucle du premier palier. Ne pas coder immédiatement le jeu entier.

## Livrables présents
Documents de conception Markdown + annexe de référence + dossier de skills personnels réutilisables. Pas de scènes Godot, pas de sprites définitifs et pas de build jouable.
