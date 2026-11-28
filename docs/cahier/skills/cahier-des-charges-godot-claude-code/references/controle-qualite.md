# Revue qualité avant remise à Claude Code

## Provenance et complétude
- Aucun nom d'espèce, de lieu, d'arme, de boss ou de technique inventé sans étiquette de proposition.
- Tableau de correspondance question -> exigence ; précisions libres prioritaires.
- Liste des points ouverts priorisés et décisions effectivement prises.

## Causalité
- Distinguer victoire de faction, rôle joué par chaque héros, connaissance des témoins, hostilité et boss accessible.
- Sans intervention : scénario nominal crédible et simulable.
- Avec repli : pas de blocage de victoire ni de téléportation arbitraire dans une faction.

## Technique et performance
- L'autorité du serveur/hôte sur états critiques est explicitée, même si implémentation déléguée.
- Sync de données sans supposer réplication des propriétés de type Resource.
- Les capacités à effets récursifs ont limites sûres ; combat 2 joueurs lisible ; perf sur cible matériel à définir.
- Sauvegardes : état monde/joueur/run et retour refuge / récupération exceptionnelle distingués.

## DA et pipeline
- Armes emblématiques fixes, réalisabilité spritesheet et états animation : face/déplacements/attaques et version du design au moment de produire un sprite.
- Rien n'affirme que des sprites ou fichiers ont été générés sans validation et vérification.

## Gestion des changements
- Mise en œuvre par lots ; tests à chaque lot ; compatibilité avec décisions numérotées.
- Plan d'annulation / sauvegarde avant modifications de fichiers projet par Claude Code.
- Aucun contenu non validé transmis comme instruction obligatoire.
