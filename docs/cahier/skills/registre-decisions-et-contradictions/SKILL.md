---
name: registre-decisions-et-contradictions
description: "Audit de décisions de game design, révision de QCM historiques, corrections et arbitrages. Activer pour consolider un projet, comparer choix anciens et nouveaux, ou éviter les fausses validations."
---

# Mission
Tenir un registre des décisions sans confondre hypothèse de travail, proposition de l'assistant et accord utilisateur.

## Statuts
- **CONFIRMÉ** : décision explicitement exprimée et non invalidée.
- **PRÉFÉRENCE/IDÉE** : idée proposée par le joueur, à convertir en décision précise si nécessaire.
- **À RECONFIRMER** : réponse faussée, notamment par un défaut d'interface.
- **PROPOSÉ** : suggestion de l'assistant jamais acceptée.
- **REMPLACÉ** : ancien choix annulé par une correction explicite.
- **OUVERT** : non décidé.

## Procédure
1. Extraire numéro, question originale, lettres et textes libres ; ne pas traiter les lettres comme indépendantes de leurs libellés originaux.
2. Classer les sources : correction utilisateur explicite > précision utilisateur explicite > réponse QCM fiable > recommandation assistant.
3. En cas d'aveu de défaut d'affichage, invalider toutes les sélections de la plage concernée en conservant séparément les précisions libres.
4. Repérer incohérences en citant les numéros précis et expliquer s'il s'agit de conflit, priorité, complément ou simple incertitude.
5. Recommander une résolution **sans l'inscrire comme validée**.
6. Faire un court récapitulatif des changements à chaque série.

## Règles du projet courant
- Jeu Godot original, pas un remake ni un recyclage d'un ancien jeu.
- 2D de profil ; solo réellement jouable, coop en ligne prioritaire ; armes propres à chaque héros ; déplacements précis.
- Cycles imprévisibles et impossibles à déclencher volontairement ; seuls leurs effets se prêtent à l'expérimentation.
- Narration causale émergente, événements observés et conséquences plutôt que boîtes de dialogue A/B.
- Référence exacte à consulter : `../../ETAT_DES_DECISIONS.md` dans le pack. Ce document est daté ; tenir compte des décisions ultérieures.
