class_name SectorDecor
extends RefCounted
## Habillage visuel des secteurs (purement local : aucune incidence sur collisions, réseau ni sauvegardes).
## Textures sous art/environment/<lieu>/{far,mid,tiles}.png ; règles de placement : art/environment/STYLE.md.

const ROOT := "res://art/environment/"
const PLACES: Array[StringName] = [&"refuge", &"escarpement", &"basses_terres", &"carrefour", &"repaire"]
## Secteur -> lieu. Les secteurs de test et non listés réutilisent le carrefour.
const SECTOR_PLACE: Dictionary = {
	&"refuge": &"refuge", &"a1": &"escarpement", &"b1": &"basses_terres",
	&"carrefour": &"carrefour", &"repaire": &"repaire",
	&"chef_puits": &"repaire", &"chef_cretes": &"repaire",
}
const DEFAULT_PLACE: StringName = &"carrefour"
## Assombrissement léger des couches par lieu (lisibilité de l'action) ; 1 = inchangé.
const FAR_MODULATE: Dictionary = {}
const MID_MODULATE: Dictionary = {}
const TILE: int = 16
const PLATFORM_H: int = 8

static func place_for(sector: StringName) -> StringName:
	return SECTOR_PLACE.get(sector, DEFAULT_PLACE)


## Texture d'un lieu (null si absente : l'appelant retombe sur l'ancien rendu).
static func texture(place: StringName, kind: String) -> Texture2D:
	return _load("%s%s/%s.png" % [ROOT, place, kind])


## Accessoire de art/props/ (null si absent : l'appelant garde son dessin d'origine).
## Aucun cache propre : ResourceLoader partage déjà la ressource, les nœuds gardent leurs références.
static func prop(prop_name: String) -> Texture2D:
	return _load("res://art/props/%s.png" % prop_name)


static func _load(path: String) -> Texture2D:
	return load(path) as Texture2D if ResourceLoader.exists(path) else null


static func has_place(place: StringName) -> bool:
	return texture(place, "far") != null and texture(place, "mid") != null and texture(place, "tiles") != null


## Fond en parallaxe (far 0,15 / mid 0,45) ; null si les textures manquent.
static func make_backdrop(place: StringName, camera: Camera2D) -> Node2D:
	var far := texture(place, "far")
	var mid := texture(place, "mid")
	if far == null or mid == null:
		return null
	var node := DecorBackdrop.new()
	node.setup(camera, far, mid, FAR_MODULATE.get(place, Color.WHITE), MID_MODULATE.get(place, Color.WHITE))
	return node


## Habillage d'un bloc de collision (tuiles) ; null si la texture manque.
static func make_block_skin(place: StringName, rect: Rect2, one_way: bool) -> Node2D:
	var tiles := texture(place, "tiles")
	if tiles == null:
		return null
	var skin := DecorBlockSkin.new()
	skin.setup(tiles, rect, one_way)
	return skin
