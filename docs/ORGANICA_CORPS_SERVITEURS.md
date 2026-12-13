# Organica · B : corps, relève et consommation

Base 72d10c6cf5c17f9c13b1f54f007774f0d2cdf751. Lot source autonome. Les planches **CB44 faune** sont requises pour voir les nouvelles silhouettes, mais rien de nouveau n'est à générer sous art/ pour ce lot.

- Le cadavre emprunte le dessin exact de l'espèce et de son stade, en pose aplatie et désaturée, aux mêmes pieds. Pas de collision. Le délai de huit secondes, le jeton et le registre restent inchangés.
- Le serviteur utilise la vraie silhouette et le stade réellement transmis par le cadavre local, teintés par son rendu spectral. L’invité garde la silhouette de secours si l’espèce/stade ne sont pas dans l’instantané existant. Ne pas déduire d’identité absente et ne pas changer le protocole dans ce lot.
- Un repas réellement accepté laisse brièvement la silhouette s’affaisser et s’effacer, uniquement en local avec atlas et effets actifs. Cette trace n’est pas un cadavre : pas de groupe de consommation, de possibilité de relève ou de corps de collision.
- Relève et repas conservent leur exclusivité. Aucune nouvelle attente, animation bloquante ou modification de sauvegarde. Avec art désactivé ou atlas non disponible, dessins de secours.

## Vérifié

Godot 4.7.2 Linux ; 10/10 contrôles sur vrai cycle mort / repas / relève / expiration, fixture visuelle et dix atlas finaux résolus lors de la recette combinée. Aucune collision de cadavre, aucune identité fabriquée côté invité. Modèle natif headless, pas de PNG de combat.

## Non vérifié

Rendu des silhouettes à taille réelle et perception de l’affaissement, invité avec rendu historique actif, Web/Windows. Pas d’altération de la simulation pour obtenir les futures captures.
