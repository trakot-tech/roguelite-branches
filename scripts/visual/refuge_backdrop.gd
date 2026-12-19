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
const DAY_FOLDER := "res://art/refuge/day/"

@export var effects_enabled := true:
	set(value):
		effects_enabled = value
		queue_redraw()

var planes: Array[Texture2D] = []
var physical: Texture2D
var elapsed := 0.0
var expedition_lumiere := 0.0  # à 0, rendu de Claude inchangé
var expedition_day_art := false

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
	if expedition_lumiere < 1.0:
		return
	var day_planes: Array[Texture2D] = []
	for i in FACTORS.size():
		var plan := load(DAY_FOLDER + "jour_%02d.png" % i) as Texture2D
		if plan == null:
			return
		day_planes.append(plan)
	planes = day_planes
	physical = _day_street(physical)
	expedition_day_art = true


## Adapter la rue déjà raccordée, sans modifier sa géométrie ni ses transparences.
func _day_street(terrain: Texture2D) -> Texture2D:
	var im := terrain.get_image()
	for y in range(im.get_height()):
		for x in range(mini(1620, im.get_width())):
			var px := im.get_pixel(x, y)
			if px.a > 0.01:
				im.set_pixel(x, y, Color(minf(1.0, 0.07 + px.r * 1.03),
					minf(1.0, 0.074 + px.g * 1.05), minf(1.0, 0.076 + px.b * 1.07), px.a))
	for mark: Vector3 in Life.LIGHTS:
		if mark.z < 0 or mark.z >= 2:
			continue # Le feu du foyer et la forge ne s'éteignent pas.
		for y in range(int(mark.y) - 13, int(mark.y) + 14):
			for x in range(int(mark.x) - 17, int(mark.x) + 18):
				var r := Vector2((x - mark.x) / 18.0, (y - mark.y) / 14.0).length()
				if r < 1.0:
					var px := im.get_pixel(x, y)
					var w := 0.71 * (1.0 - r) * clampf((px.r - px.b - 0.10) * 2.8, 0.0, 1.0)
					var cooler := Color(px.r * 0.68 + 0.10, px.g * 0.86 + 0.13, px.b * 0.92 + 0.18, px.a)
					im.set_pixel(x, y, px.lerp(cooler, w))
	return ImageTexture.create_from_image(im)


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
	draw_rect(Rect2(Vector2.ZERO, VIEW), Color("#141a2a").lerp(Color("#829eaa"), expedition_lumiere))
	if title_left >= 0.0:
		left = title_left
		var basis := Transform2D(0.0, Vector2.ONE * title_zoom, 0.0, Vector2(0, VIEW.y * (1.0 - title_zoom)))
		draw_set_transform_matrix(get_global_transform_with_canvas().affine_inverse() * basis)
	var sky_tint := Color.WHITE if expedition_day_art else DUSK_SKY.lerp(Color(1.0, 0.93, 0.83), expedition_lumiere)
	var ground_tint := Color.WHITE if expedition_day_art else DUSK_TERRAIN.lerp(Color(1.0, 0.93, 0.79), expedition_lumiere)
	for i in planes.size():
		draw_texture(planes[i], Vector2(projected_origin(i, left), 0), sky_tint)
	left = roundf(left)
	draw_texture(physical, Vector2(-left, 0), ground_tint)
	Joinery.draw_paving(self, physical, left, ground_tint)
	if effects_enabled:
		Water.draw_inlet(self, physical, left, elapsed)
		Life.draw_painted_ambiance(self, left, elapsed, expedition_day_art)
