extends RefCounted
## Adaptateur dessin uniquement. Le PNG optionnel est celui de la bête vivante.
## Un invité sans espèce/stade avéré ne peut pas inventer un dessin de destin.

const FOLDER := "res://art/enemies/organica/"
const CELL := Vector2(64, 64)
const PIVOT := Vector2(32, 58)
const ATLAS_SIZE := Vector2(512, 192)
static var _sheets: Dictionary = {}


static func canonical_kind(species: StringName) -> StringName:
	var key := &"parasite" if species == &"rampant" else species
	return key if OrganicaBestiary.SPECIES.has(key) else &""


static func texture(species: StringName, stage: int) -> Texture2D:
	if not SpriteArt.enabled or stage < OrganicaBestiary.ORIGINEL or stage > OrganicaBestiary.ABOMINATION:
		return null
	var key := canonical_kind(species)
	if key == &"":
		return null
	if not _sheets.has(key):
		var path := "%s%s.png" % [FOLDER, key]
		_sheets[key] = ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path) else null
	var atlas := _sheets[key] as Texture2D
	return atlas if atlas != null and atlas.get_size() == ATLAS_SIZE else null


static func frame(stage: int, column: int) -> Rect2:
	return Rect2(Vector2(column, stage) * CELL, CELL)


static func destination(scale: Vector2, look_left: bool) -> Rect2:
	return Rect2(-PIVOT * scale, Vector2(-CELL.x if look_left else CELL.x, CELL.y) * scale)


static func draw_pose(item: CanvasItem, atlas: Texture2D, stage: int, column: int,
		scale: Vector2, look_left: bool = false, tint: Color = Color.WHITE) -> void:
	item.draw_texture_rect_region(atlas, destination(scale, look_left), frame(stage, column),
		tint, false, true)
