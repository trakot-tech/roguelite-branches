class_name MapPoolManifest
extends Resource
## Manifeste du réservoir de cartes prévalidées (J8-b unité 6b) : petit, versionné, stocké en .res binaire.
## `routes` : {plan: [ {index, seed, attempt, fp}, ... ]} — l'ordre des cartes est FIGÉ pour une version
## du réservoir (la permutation de sélection en dépend) ; une nouvelle liste = une nouvelle `pool_version`.

## Version du catalogue (liste ordonnée de cartes). À incrémenter à toute modification de la liste.
@export var pool_version: int = 0
## Version du schéma d'une carte sérialisée (MapPool.SCHEMA), indépendante du catalogue.
@export var schema_version: int = 0
## Version du générateur qui a produit les cartes (SectorGenerator.VERSION) : information, pas une condition.
@export var generator_version: int = 0
@export var routes: Dictionary = {}
