class_name ArenaRoomContext
extends RefCounted
## État de la salle active d'une arène. Les nœuds restent la propriété de la
## scène ; le contexte les référence sans déplacer ni changer leur durée de vie.
## Ni état de l'expédition, ni préparation de voyage, ni paquet réseau ici.

var sector: StringName = &""
var visit: int = 0
var entry: String = ""
## Définition et identité de génération de la salle ; vide pour le chemin fixe.
var definition: Dictionary = {}
var generation: Dictionary = {}
var level: Node2D
var terrain_skin: TerrainSkin
var actors: Node2D
var gates: Array[SectorGate] = []
