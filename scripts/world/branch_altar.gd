class_name BranchAltar
extends Node2D
## Décor posé sur le sol après le nettoyage d'une route.

const HERO := &"faucheuse"
const SPRITE := SpriteCatalog.BRANCH_ALTAR
const REACH := Vector2(26, 18)

var _caption := ""
var _sprite: Texture2D


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	_sprite = load(SPRITE["tex"]) as Texture2D


func set_caption(value: String) -> void:
	if value != _caption:
		_caption = value
		queue_redraw()


func _draw() -> void:
	if _sprite != null:
		draw_texture(_sprite, -Vector2(SPRITE["pivot"]))
	var font := GameSettings.BODY_FONT
	var size := GameSettings.FONT_NATIVE
	var width := font.get_string_size(_caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := Vector2(-width * 0.5, -float(SPRITE["frame"].y) - 5)
	draw_string_outline(font, at, _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 3, Color.BLACK)
	draw_string(font, at, _caption, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color("#eadbbd"))


func in_reach(h: Hero) -> bool:
	if h == null or h.absent or h.is_dead():
		return false
	var distance := (global_position - h.global_position).abs()
	return distance.x <= REACH.x and distance.y <= REACH.y


static func next_path(active: StringName, unlocked: Array) -> StringName:
	var order := ProgressDefs.paths_of(HERO)
	var start := order.find(active)
	for step: int in range(1, order.size() + 1):
		var path := order[(start + step) % order.size()]
		if path != active and unlocked.has(path):
			return path
	return &""


static func placement(def: Dictionary, reserved: Array) -> Vector2:
	if def.get("kind") != "route" or def["gates"].is_empty():
		return Vector2(NAN, NAN)
	var foot := RunGraph.gate_foot(def["gates"][0])
	var inward := -1.0 if foot.x > float(def["width"]) / 2.0 else 1.0
	var point := NpcPlacer.find_spot(def, foot.x + inward * 185.0, foot.y,
		foot.x - 280.0, foot.x + 280.0, reserved, 64.0, NpcPlacer.ENTRY_MARGIN, false)
	if NpcPlacer.valid(point):
		return point
	var entries: Dictionary = def["entries"]
	var entry: Vector2 = entries["from_refuge"] if entries.has("from_refuge") else entries["arrival"]
	return NpcPlacer.find_spot(def, entry.x + 100.0, entry.y, entry.x - 32.0, entry.x + 300.0,
		reserved, 64.0, 40.0, false)
