extends Node2D
## Décor autonome dans le même canevas que la Camera2D, en 640 × 360 à zoom 1.

const Joinery := preload("res://scripts/visual/refuge_joinery.gd")
const Water := preload("res://scripts/visual/refuge_water.gd")
const Life := preload("res://scripts/visual/refuge_life.gd")
const VIEW := Vector2(640, 360)
const WIDTH := 2560.0
const PAINTED_CAMERA_LEFT := 80.0
const FACTORS := [0.02, 0.06, 0.10, 0.16, 0.23, 0.30, 0.37, 0.45, 0.54, 0.64, 0.77, 0.89]
const DUSK_SKY := Color(.62, .67, .80)
const DUSK_TERRAIN := Color(.59, .65, .79)
const STREET: Texture2D = preload("res://art/refuge/physical.png")

@export var effects_enabled := true:
	set(value):
		effects_enabled = value
		queue_redraw()

var planes: Array[Texture2D] = []
var physical: Texture2D
var elapsed := 0.0

# Cadrage local du menu. En jeu, seule la caméra du monde fait foi.
var title_left := -1.0
var title_zoom := 1.0


func _init() -> void:
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = -1
	for i in FACTORS.size():
		planes.append(load("res://art/refuge/plane_%02d.png" % i))


func _ready() -> void:
	physical = Joinery.compose(STREET)


func camera_origin_for(x: float) -> float:
	return clampf(x - VIEW.x * 0.5, PAINTED_CAMERA_LEFT, WIDTH - VIEW.x)


func projected_origin(i: int, camera: float) -> int:
	return -roundi(clampf(camera, 0.0, WIDTH - VIEW.x) * float(FACTORS[i]))


func _process(delta: float) -> void:
	if effects_enabled:
		elapsed += delta
	# La caméra peut encore bouger quand les animations sont coupées.
	queue_redraw()


func _draw() -> void:
	var camera := get_viewport().get_camera_2d()
	var center := camera.get_screen_center_position() if camera else VIEW * 0.5
	var left := camera_origin_for(center.x)
	# Repère écran pour ne pas appliquer deux fois le déplacement de caméra.
	draw_set_transform_matrix(get_global_transform_with_canvas().affine_inverse())
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#141a2a"))
	if title_left >= 0.0:
		left = title_left
		var basis := Transform2D(0.0, Vector2.ONE * title_zoom, 0.0, Vector2(0, VIEW.y * (1.0 - title_zoom)))
		draw_set_transform_matrix(get_global_transform_with_canvas().affine_inverse() * basis)
	for i in planes.size():
		draw_texture(planes[i], Vector2(projected_origin(i, left), 0), DUSK_SKY)
	left = roundf(left)
	draw_texture(physical, Vector2(-left, 0), DUSK_TERRAIN)
	Joinery.draw_paving(self, physical, left, DUSK_TERRAIN)
	if effects_enabled:
		Water.draw_inlet(self, physical, left, elapsed)
		Life.draw_painted_ambiance(self, left, elapsed)
