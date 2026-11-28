---
name: questionnaire-conception-accessible
description: "Conception de QCM de jeu vidéo, questions de brainstorming à cinq par série, oral/mobile. Activer pour toute série de questions ou révision de réponses. Montrer intégralement les options en texte simple et préserver les corrections utilisateur."
---

# Objectif
Produire des questions de conception fécondes, lisibles sur téléphone et à l'oral, avec les implications réelles de chaque réponse.

## Procédure obligatoire
1. Identifier les décisions déjà **confirmées**, les propositions et les incertitudes. Ne jamais poser à nouveau une question déjà tranchée sauf contradiction vraie.
2. Définir cinq décisions indépendantes réellement utiles par défaut. Si l’utilisateur demande explicitement davantage, proposer jusqu’à **10 questions** par série, jamais plus. Si une question n’a pas d’effet sur le game design, la remplacer.
3. Pour chaque question afficher **intégralement en Markdown ordinaire** : numéro, question, contexte et toutes les options A/B/C/D(/E), chacune sur une ligne distincte. Pas de formulaire interactif, case ou radio personnalisée par défaut. Ne jamais mettre la seule option A en évidence.
4. Vérifier symétrie des réponses : A n'est pas systématiquement la plus simple ou la seule raisonnable ; inclure alternatives fortes et option créative lorsque pertinent.
5. Autoriser réponses combinées, réponse libre, ou « aucun » ; ne pas déduire qu'un choix multiple est contradictoire si les composants sont compatibles.
6. À réception, consolider **la précision en texte libre en priorité** sur une lettre de QCM ambiguë.
7. Si l'utilisateur indique qu'il n'a pas vu les choix, **suspendre toutes les lettres concernées** et les classer « à reconfirmer », sans essayer de déduire une préférence des seules A répétées.
8. Avant de continuer, analyser les contradictions sans inventer de validations. Après révision du lot affecté, réouvrir la série suivante.

## Format de réponse
- Résumé 3–5 lignes ; tableau « confirmé / à reconfirmer / simple suggestion ».
- 5 questions par défaut, jusqu’à 10 à la demande explicite de l’utilisateur, numérotées en continu, avec options complètes en Markdown.
- Consigne de réponse vocale simple : `134C, 135E… + précision`.
- Pas de code ni prompt d'implémentation sauf demande expresse.

## Tests de qualité
- Toutes les options sont-elles visibles même si l'interface n'affiche aucune interaction ?
- Chaque question entraîne-t-elle une décision concrète ?
- Le premier choix n'est-il pas indûment favorisé ?
- Les contraintes solo/coop, lisibilité, monde autonome sont-elles préservées ?

## Règles additionnelles du projet (à partir de Q169)
- L’utilisateur a explicitement autorisé **jusqu’à 10 questions visibles à la fois** pour aller plus vite. Toujours toutes les options en Markdown, pas de cases ni de widgets.
- Pour chaque QCM, équilibrer options : le choix A ne doit pas être un réflexe, E peut être libre. Ne pas multiplier les questions de préférence mineures si un prototype pourrait trancher.
- Avant le cahier des charges, n’interroger que les choix réellement bloquants pour le scénario jouable, le solo/coop, l’architecture et les contraintes de production.
