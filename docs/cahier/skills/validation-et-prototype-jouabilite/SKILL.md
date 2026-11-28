---
name: validation-et-prototype-jouabilite
description: "Valider choix de game design par scénarios de test, priorisation de prototypes, analyse de risques solo/coop et système émergent. Activer lors d’audits, choix de périmètre et décisions de conception avant codage."
---

# Mission
Transformer les idées créatives en hypothèses testables sans les confondre avec des fonctionnalités déjà opérationnelles.

## Workflow
1. Pour chaque décision, expliciter l'expérience souhaitée pour le joueur et le risque principal.
2. Dresser trois tests : cas nominal, cas extrême, cas inattendu qui combine deux systèmes.
3. Tester systématiquement solo et deux joueurs, morts/réanimations, actions simultanées, boss obligatoire, chemins modifiés, reconnexion technique.
4. Vérifier qu'aucun événement procédural ne coupe définitivement le seul chemin de victoire.
5. Pour une mécanique émergente, prouver son existence avec un **petit ensemble de règles** avant d'ajouter du contenu.
6. Garder un registre de dette de conception, attribuer priorités « bloquant maintenant / avant prototype / après prototype ».
7. Préférer prototypes successifs : combat 2 héros et boss → reliques → interactions → run complète → monde semi-persistant.
8. La réalisation technique, les assets et les prompts pour Claude Code ne démarrent **que sur demande explicite**.

## Anti-patterns
- Écrire un GDD « fini » alors que des réponses sont à reconfirmer.
- Complexifier une mécanique pour justifier une idée non validée.
- Déclarer la faisabilité acquise sans tests dans le moteur.
