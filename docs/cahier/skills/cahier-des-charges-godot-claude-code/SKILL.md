---
name: cahier-des-charges-godot-claude-code
description: "Transformer un long historique de choix de game design en cahier des charges Godot 4 exhaustif, traçable et exploitable par Claude Code sans inventer de validations. Activer pour GDD, cahier des charges, préparation d'implémentation, audit de projet Godot, plan de tests, pack de transmission à Claude Code."
---

# Mission
Produire **un cahier des charges réellement implémentable** à partir du travail de conception, **pas un prompt vague ni une liste de souhaits**. Conserver l'intention originale et rendre explicites les inconnues.

# Activation
Quand l'utilisateur demande un cahier des charges, GDD complet, dossier de spécification, pack de transmission ou prompt final Claude Code pour ce jeu. Peut aussi servir de méthode de vérification *avant* rédaction. Ne pas écrire le dossier final ni produire des prompts de code tant que l'utilisateur ne l'a pas demandé.

# Sources et hiérarchie de fiabilité
1. Dernières corrections utilisateur en texte libre > réponses fiables QCM > contenus proposés explicitement acceptés.
2. Recommandations de l'assistant = **PROPOSÉ**, jamais CONFIRMÉ automatiquement.
3. Questions affectées par défaut d'interface = À RECONFIRMER, sauf revalidation explicite.
4. Rechercher l'historique courant et registres d'état ; le vieux `ETAT_DES_DECISIONS.md` du pack est daté.
5. Ne pas importer des personnages ou assets d'autres projets sans autorisation explicite.

# Procédure en neuf portes
1. **Inventaire des preuves** : regrouper choix fiables, corrections, propositions, contradictions, trous, sources et numéros de questions dans une table traçable.
2. **Audit de cohérence** : identifier collisions de règles (mort/extraction, boss/régions, solo/coop, cycles/événement d'introduction, persistance/génération, RNG/équité, host recovery/sauvegardes).
3. **Séparation règle / contenu** : un système générique versus les deux héros, la première région, le premier événement et le boss candidat. Pas de lore inventé comme élément validé.
4. **Boucles joueur vérifiables** : première run, seconde run, runs suivantes, solo, 2 joueurs, intervention, inaction, retraite, défaite, victoire, reconnexion.
5. **Architecture conceptuelle Godot** : scènes/nœuds/modules et contrats de données à titre indicatif, état autoritaire hôte, évènements reproductibles, sauvegarde par couches, sans inventer d'accès au projet ou de code déjà existant.
6. **Périmètre et contenu** : MVP combat, prototype systèmes, première boucle, vertical slice, version plus ambitieuse. Définir ce qui est inclus/exclu, et les dépendances.
7. **Art & UX** : bible pixel art, proportions et grille à déterminer, animation katana/grimoire, lisibilité VFX, commandes directionnelles clavier/manette, affichages et accessibilité.
8. **Plan de vérification** : critères d'acceptation concrets, tests de causalité, reprise réseau, ennemis coop, accessibilité boss, non-régression. Voir `references/verification.md`.
9. **Transmission** : créer cahier principal + annexes et inventaire des fichiers ; créer ensuite, seulement si demandé, le prompt d'implémentation Claude Code qui renvoie aux sections numérotées et ordonne les lots.

# Livrables attendus quand l'utilisateur demande le dossier
- `01_CAHIER_DES_CHARGES.md` (vision, scope, règles, boucles, UX, DA, performance, architecture cible à valider).
- `02_REGISTRE_DECISIONS.md` (ID, source Q, statut, description, conflit éventuel).
- `03_SYSTEMES_ET_CONTRATS.md` (états, entrées/sorties, interactions, diagrammes logiques textuels).
- `04_CONTENU_PROTOTYPE.md` (héros, armes, attaques, factions, premiers événements, boss, reliques ; propositions labellisées).
- `05_PLAN_IMPLANTATION_ET_TESTS.md` (phases, critères d'acceptation, jalons, tests).
- `06_ACTIFS_UI_PIXEL_ART.md` (inventaire, grille, animation, asset provenance, contraintes ; ne pas inventer d'assets produits).
- `07_POINTS_OUVERTS_ET_ARBITRAGES.md` (décisions manquantes, choix proposés, risques, questions réellement nécessaires).
- `08_INSTRUCTIONS_TRANSMISSION_CLAUDE.md` uniquement sur demande de passage à l'implémentation.

# Critères de qualité incontournables
- Chaque fonctionnalité importante : intention joueur, règles, état et persistance, contrôles, solo/coop, interactions, limites, échecs possibles, tests.
- **N'exiger ni comportement impossible ni scénario artificiel** (ex. “aider camp A” sans actes/témoins, boss impossible à atteindre, monde qui devine l'inaction hors champ).
- Le hasard libre n'implique pas des données corrompues ou des objets techniquement invalides ; si l'éligibilité reste ouverte, la noter.
- Les phénomènes de la seconde run sont un **événement d'introduction** distinct du contrôle des cycles (non manipulables).
- Ne pas affirmer « prêt à être codé » si des choix bloquants demeurent ; marquer leur statut et proposer des valeurs provisoires testables.
- Pour les estimations de coûts/temps, donner des plages conditionnelles ou l'absence de base de calcul, jamais de promesse.
- Aucun code, audit de dépôt ni prompt d'implémentation avant autorisation explicite.

Lire avant rédaction : `references/structure-cahier.md`, `references/verification.md`, `references/controle-qualite.md`.
