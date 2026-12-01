class_name MistVeil
extends Node2D
## Deux nappes de brume derrière les acteurs, entre le terrain et les piquets.
## Purement visuel (aucune collision, aucun effet de jeu) ; hôte et invité le posent chacun de leur côté.
## Superposition : dans la zone d'une empreinte qui affleure, la brume se déchire (bandes interrompues).
## En effets réduits, les nappes restent fixes dans le monde.

const COLOR := Color(0.80, 0.84, 0.86)
const BANDS: int = 7
const TEXTURE_PATH := "res://art/props/brume_voile.png"
const TEXTURE_SIZE := Vector2(192, 48)
const LAYER_SIZE := Vector2(192, 24)
const LAYER_ALPHA := [0.16, 0.10]
const SPEED := [6.0, 10.0]
const PARALLAX := [0.06, 0.12]

var area: Rect2 = Rect2(0, 0, 960, 360)
## Empreinte du même secteur (facultative) : la brume s'y déchire pendant un affleurement.
var imprint: Imprint
var _clock: float = 0.0
var _texture: Texture2D


func _init() -> void:
	z_index = -3


func _ready() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(TEXTURE_PATH, "Texture2D"):
		var texture := load(TEXTURE_PATH) as Texture2D
		if texture != null and texture.get_size() == TEXTURE_SIZE:
			_texture = texture


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func torn_zone() -> Rect2:
	if (imprint == null or not is_instance_valid(imprint)) and is_inside_tree():
		# Invité : l'empreinte est une entité réseau, retrouvée par son groupe.
		imprint = get_tree().get_first_node_in_group(&"imprints") as Imprint
	if imprint == null or not is_instance_valid(imprint) or imprint.layout.is_empty():
		return Rect2()
	if imprint.phase == Imprint.Phase.SURFACED or imprint.phase == Imprint.Phase.SINKING:
		return imprint.layout["zone"]
	return Rect2()


func layer_offset(layer: int, camera_x: float, drift: bool) -> float:
	if not drift:
		return 0.0
	return floorf(fposmod(_clock * SPEED[layer] + camera_x * PARALLAX[layer], LAYER_SIZE.x))


func _draw() -> void:
	var drift: bool = GameSettings.effects_mode == 0
	var torn := torn_zone()
	if _texture == null:
		_draw_fallback(drift, torn)
		return
	var camera := get_viewport().get_camera_2d()
	var camera_x: float = to_local(camera.get_screen_center_position()).x if camera != null else 0.0
	var h: float = area.size.y / float(BANDS)
	for layer: int in 2:
		var offset := layer_offset(layer, camera_x - area.position.x, drift)
		for i: int in BANDS:
			var y := floorf(area.position.y + h * (i + 0.5) - 12.0 + float(layer) * 9.0)
			var stagger := fposmod(offset + float(i * 59 + layer * 97), LAYER_SIZE.x)
			var x := area.position.x - LAYER_SIZE.x + stagger
			while x < area.end.x:
				_draw_ribbon(Rect2(Vector2(x, y), LAYER_SIZE), torn, layer)
				x += LAYER_SIZE.x


func _draw_ribbon(ribbon: Rect2, torn: Rect2, layer: int) -> void:
	var visible := ribbon.intersection(area)
	if not visible.has_area():
		return
	var hole := visible.intersection(torn)
	if not hole.has_area():
		_draw_piece(visible, ribbon.position, layer)
		return
	_draw_piece(Rect2(visible.position, Vector2(visible.size.x, hole.position.y - visible.position.y)), ribbon.position, layer)
	_draw_piece(Rect2(visible.position.x, hole.end.y, visible.size.x, visible.end.y - hole.end.y), ribbon.position, layer)
	_draw_piece(Rect2(visible.position.x, hole.position.y, hole.position.x - visible.position.x, hole.size.y), ribbon.position, layer)
	_draw_piece(Rect2(hole.end.x, hole.position.y, visible.end.x - hole.end.x, hole.size.y), ribbon.position, layer)


func _draw_piece(piece: Rect2, origin: Vector2, layer: int) -> void:
	if piece.has_area():
		var src := Rect2(piece.position - origin + Vector2(0, layer * LAYER_SIZE.y), piece.size)
		draw_texture_rect_region(_texture, piece, src, Color(1, 1, 1, LAYER_ALPHA[layer]))


func _draw_fallback(drift: bool, torn: Rect2) -> void:
	var h: float = area.size.y / float(BANDS)
	for i: int in BANDS:
		var y: float = area.position.y + h * (i + 0.5) + (sin(_clock * 0.4 + i * 1.3) * 6.0 if drift else 0.0)
		var alpha: float = 0.10 + 0.05 * float(i % 3)
		var seg: float = 120.0
		var x: float = area.position.x - seg + (fmod(_clock * (8.0 + i * 2.0), seg) if drift else 0.0)
		while x < area.end.x:
			var r := Rect2(x, y - 5.0, seg * 0.8, 10.0 + float(i % 2) * 6.0)
			if not torn.has_area() or not torn.intersects(r):
				draw_rect(r, Color(COLOR, alpha))
			x += seg
