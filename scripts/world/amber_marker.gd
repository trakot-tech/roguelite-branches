class_name AmberMarker
extends Node2D
## Décor sans collision. L'hôte décide de la position et de l'état.

const RANGE := Vector2(28, 16)
const ATLAS_PATH := "res://art/props/ambre.png"
# Cases et cadences de art/props/AMBRE_MANIFEST.json.
const PIPE := Rect2(0, 0, 40, 22)
const RUBBING := Rect2(0, 22, 32, 24)
const STONE := Rect2(0, 46, 56, 36)
const PIPE_FRAMES := 4
const PIPE_FPS := 4.0
const OPENING_FRAMES := 3
const OPENING_FPS := 8.0

var site: int
var examinable: bool
var opened: bool:
	set(value):
		if value == opened:
			return
		opened = value
		if opened and is_node_ready():
			_opened_at = _clock
var prompt: String = ""
var _clock: float
var _opened_at := -1.0
var _atlas: Texture2D


static func _load_atlas() -> Texture2D:
	if ResourceLoader.exists(ATLAS_PATH, "Texture2D"):
		var atlas := load(ATLAS_PATH) as Texture2D
		if atlas != null and atlas.get_size() == Vector2(224, 82):
			return atlas
	return null


## La paroi reste purement décorative tant que le relevé est indisponible.
static func discreet_rubbing(point: Vector2) -> Sprite2D:
	var atlas := _load_atlas()
	if atlas == null:
		return null
	var sprite := Sprite2D.new()
	sprite.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	sprite.texture = atlas
	sprite.region_enabled = true
	sprite.region_rect = RUBBING
	sprite.region_filter_clip_enabled = true
	sprite.centered = false
	sprite.position = point - _anchor(RUBBING)
	return sprite


static func _anchor(rect: Rect2) -> Vector2:
	return Vector2(rect.size.x * 0.5, rect.size.y)


func _ready() -> void:
	_atlas = _load_atlas()
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


## Même emplacement à chaque visite d'une carte, quel que soit le trajet de Tracelin.
static func placement(id: StringName, def: Dictionary) -> Vector2:
	if id != &"a1" and id != &"b1" and id != SectorDefs.START:
		return Vector2(NAN, NAN)
	var entries: Dictionary = def.get("entries", {})
	var key := "home" if id == SectorDefs.START else "from_refuge"
	if not entries.has(key):
		return Vector2(NAN, NAN)
	var foot: Vector2 = entries[key]
	var x := foot.x + 108.0
	if id == SectorDefs.START:
		x = 420.0
	var others := NpcPlacer.placements(id, def).values()
	others.append_array(NpcPlacer.placements(id, def, id).values())
	var point := NpcPlacer.find_spot(def, x, foot.y, x - 88.0, x + 88.0, others, 48.0, 28.0, false)
	if not NpcPlacer.valid(point):
		point = NpcPlacer.find_spot(def, x, foot.y, foot.x - 100.0, foot.x + 300.0,
			others, 64.0, 18.0, false)
	return point


func in_reach(h: Hero) -> bool:
	if h == null or h.absent or h.is_dead():
		return false
	var d := (global_position - h.global_position).abs()
	return d.x <= RANGE.x and d.y <= RANGE.y


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func _draw() -> void:
	var amber := Color(0.62, 0.46, 0.28)
	if _atlas != null:
		_draw_sprite()
	else:
		_draw_fallback(amber)
	if prompt != "":
		var font := GameSettings.BODY_FONT
		var width := font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, GameSettings.FONT_NATIVE).x
		draw_string_outline(font, Vector2(-width * 0.5, -38), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1,
			GameSettings.FONT_NATIVE, 3, Color(0.12, 0.10, 0.09))
		draw_string(font, Vector2(-width * 0.5, -38), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1,
			GameSettings.FONT_NATIVE, amber.lightened(0.35))


func _draw_sprite() -> void:
	var rect: Rect2
	var frame := 0
	match site:
		WorldState.AMBER_PIPE:
			rect = PIPE
			if examinable:
				frame = 1 + int(_clock * PIPE_FPS) % PIPE_FRAMES
		WorldState.AMBER_RUBBING:
			rect = RUBBING
			frame = 1
		WorldState.AMBER_STONE:
			rect = STONE
			if opened:
				frame = OPENING_FRAMES + 1
				if _opened_at >= 0.0:
					frame = mini(frame, 1 + int((_clock - _opened_at) * OPENING_FPS))
		_:
			return
	rect.position.x += frame * rect.size.x
	draw_texture_rect_region(_atlas, Rect2(-_anchor(rect), rect.size), rect)
	if site == WorldState.AMBER_STONE and examinable and int(_clock * 4.0) % 4 == 2:
		draw_rect(Rect2(0, -17, 2, 1), Color("#91725a"))


func _draw_fallback(amber: Color) -> void:
	var slate := Color(0.32, 0.29, 0.25)
	match site:
		WorldState.AMBER_PIPE:
			draw_rect(Rect2(-16, -16, 32, 9), slate)
			draw_rect(Rect2(8, -17, 4, 11), Color(0.44, 0.39, 0.33))
			draw_line(Vector2(-12, -12), Vector2(6, -12), amber)
		WorldState.AMBER_RUBBING:
			draw_rect(Rect2(-12, -18, 24, 15), slate)
			draw_polyline(PackedVector2Array([Vector2(-8, -9), Vector2(-3, -13), Vector2(3, -13), Vector2(8, -10)]), amber)
		WorldState.AMBER_STONE:
			draw_colored_polygon(PackedVector2Array([Vector2(-27, 0), Vector2(-25, -32), Vector2(23, -33), Vector2(27, 0)]), slate)
			draw_string(GameSettings.BODY_FONT, Vector2(-25, -20), "VERNELLE", HORIZONTAL_ALIGNMENT_CENTER, 50,
				GameSettings.FONT_NATIVE, amber)
			if opened:
				draw_rect(Rect2(-11, -17, 22, 14), Color(0.13, 0.11, 0.10))
				draw_line(Vector2(-8, -5), Vector2(8, -5), amber)
	if examinable:
		var glint := Color(amber, 0.45 + 0.22 * sin(_clock * 2.4))
		draw_rect(Rect2(-1, -13, 3, 1), glint)
