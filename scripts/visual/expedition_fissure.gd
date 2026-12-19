extends Node2D
## Décor de l'arrivée solo. Le parent place zéro sur l'axe de la corde au niveau du sentier.
## Le gameplay fournit les bords réels ; ce nœud ne crée aucune collision.
const FOREST := "res://art/expedition/lisiere_nuit.webp"
const ROOT_LIP := "res://art/expedition/lisiere_racine.png"
const LIP_TOP := -30
const CAVE_ORIGIN := Vector2(2231,196)
const FOREST_ORIGIN_X := 116.0
const GROUND := "res://art/expedition/lisiere_sol.webp"
const TREE := "res://art/expedition/lisiere_tronc.png"
const SHAFT_ROCK := preload("res://art/decor/puits_cloisons/roche_ouvrage.webp")

var puits_preview := false
var _sky: Sprite2D
var _sky_left: Sprite2D
var _root_lip: Texture2D
var _ground: Texture2D
var _tree: Texture2D
var _cabane: ExpeditionCloche
var _camera: Camera2D
var _light := 0.0

func _ready() -> void:
	name = "LisiereFissure"
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	z_index = -3 # Avant le rocher de TerrainSkin ; derrière héros et cabane.
	_camera = get_viewport().get_camera_2d()
	_cabane = get_parent().get_node_or_null("ExpeditionCloche") as ExpeditionCloche
	if puits_preview:
		var outer := ExpeditionCloche.new()
		outer.decor_only = true
		outer.z_as_relative = false
		outer.position = Vector2(ExpeditionCloche.CABANE_SHIFT-FOREST_ORIGIN_X, -ExpeditionCloche.FLOOR_Y)
		add_child(outer)
	if ResourceLoader.exists(GROUND):
		_ground = load(GROUND) as Texture2D
	if ResourceLoader.exists(TREE):
		_tree = load(TREE) as Texture2D
	if ResourceLoader.exists(ROOT_LIP):
		_root_lip = load(ROOT_LIP) as Texture2D
	if ResourceLoader.exists(FOREST):
		_sky = Sprite2D.new()
		_sky.name = "PlansForetNuit"
		_sky.texture = load(FOREST) as Texture2D
		_sky.centered = false
		_sky.z_as_relative = false
		_sky.z_index = -8 if puits_preview else -19
		_sky.region_enabled = true
		_sky.region_rect = Rect2(0, _sky.texture.get_height() - 420, 1184, 420)
		add_child(_sky)
		# Volet de décor non jouable : visible le temps du raccord de caméra.
		_sky_left = _sky.duplicate() as Sprite2D
		_sky_left.name = "PlansForetProlongement"
		_sky_left.flip_h = true
		add_child(_sky_left)
	_update_art()

func _process(_delta: float) -> void:
	_update_art()

func _update_art() -> void:
	if _sky == null:
		return
	var origin_delta := global_position.x - FOREST_ORIGIN_X
	var camera_x := _camera.get_screen_center_position().x - origin_delta if is_instance_valid(_camera) else 320.0
	# Même position des plans dans les deux repères.
	_sky.global_position = Vector2(origin_delta-104.0 + roundf((camera_x - 320.0) * 0.28), global_position.y - 367.0)
	_sky_left.global_position = _sky.global_position - Vector2(1184.0, 0.0)
	if is_instance_valid(_cabane):
		_light = clampf(_cabane.elapsed / ExpeditionCloche.SUNRISE_SECONDS, 0.0, 1.0)
	_sky.modulate = Color(0.82, 0.87, 0.93).lerp(Color(1.0, 1.0, 0.96), _light)
	_sky_left.modulate = _sky.modulate

func _draw() -> void:

	var left := -FOREST_ORIGIN_X
	# Même sol à l'écran des deux côtés, mais son sous-sol se mêle aux
	# strates des Puits. Pas de bord de texture horizontal au milieu du conduit.
	if _ground != null:
		var w := float(_ground.get_width())
		_draw_ground_into_rock(left, 0.0, w)
		_draw_ground_into_rock(left-416.0, 237.0, 416.0)
	# La tranche latérale d'origine ne doit pas ressortir, même pendant le glissement.
	draw_colored_polygon(PackedVector2Array([Vector2(left-9,-420),Vector2(left+18,-420),
		Vector2(left+20,-225),Vector2(left+23,-115),Vector2(left+24,-45),
		Vector2(left+34,0),Vector2(left-12,7)]), Color("#15202b"))
	if _tree != null:
		draw_texture(_tree, Vector2(left-15, -_tree.get_height()+1))
		draw_texture(_tree, Vector2(left-174,-_tree.get_height()+1),Color("#667b90"))
	if _root_lip != null:
		draw_texture(_root_lip, Vector2(left-42,-_root_lip.get_height()+2), Color("#738171"))
	_draw_shared_chimney()
	if _root_lip != null:
		draw_texture(_root_lip, Vector2(-18, -_root_lip.get_height() - 18))
	draw_rect(Rect2(-1,LIP_TOP,3,303), Color("#35302a"))
	draw_rect(Rect2(0,LIP_TOP,1,303), Color("#9b895d"))
	for y: int in range(LIP_TOP+2,273,8):
		draw_rect(Rect2(-1,y,2,1), Color("#c1a06e"))
	draw_rect(Rect2(-4,LIP_TOP,7,4), Color("#a38958"))
	draw_rect(Rect2(-3,LIP_TOP+2,5,1), Color("#e0c58b"))
	# Le plan de marche passe devant la faille ; la lèvre s'ancre au terrain.
	draw_colored_polygon(PackedVector2Array([Vector2(-20,0),Vector2(-10,-2),
		Vector2(9,0),Vector2(15,1),Vector2(12,5),Vector2(8,6),
		Vector2(-1,4),Vector2(-6,6),Vector2(-15,3)]),Color("#383b2d"))
	draw_line(Vector2(-17,0),Vector2(14,0),Color("#7d7154"))


func _draw_ground_into_rock(x: float, source_x: float, width: float) -> void:
	var size := _ground.get_size()
	if size.y < 240.0:
		return
	# La profondeur du raccord suit les veines de chaque côté, pas la caméra.
	# La surface reste opaque : seuls les 140 derniers px s'ouvrent sur le schiste.
	const COL := 40.0
	for i: int in ceili(width / COL):
		var l := float(i) * COL
		var r := minf(l + COL, width)
		var xs := PackedFloat32Array([x + l, x + r])
		var uv_x := PackedFloat32Array([source_x + l, source_x + r])
		var yl := _soil_knots(xs[0], size.y)
		var yr := _soil_knots(xs[1], size.y)
		for j: int in range(yl.size() - 1):
			var pts := PackedVector2Array([Vector2(xs[0],yl[j]),Vector2(xs[1],yr[j]),
				Vector2(xs[1],yr[j+1]),Vector2(xs[0],yl[j+1])])
			var uv := PackedVector2Array([Vector2(uv_x[0],yl[j])/size,Vector2(uv_x[1],yr[j])/size,
				Vector2(uv_x[1],yr[j+1])/size,Vector2(uv_x[0],yl[j+1])/size])
			var shades := PackedColorArray([
				Color(1,1,1,1), Color(1,1,1,1), Color(0.82,0.82,0.77,0.71),
				Color(0.76,0.76,0.71,0.29), Color(0.73,0.72,0.68,0.0)])
			draw_polygon(pts, PackedColorArray([shades[j],shades[j],shades[j+1],shades[j+1]]), uv, _ground)


func _soil_knots(x: float, depth: float) -> PackedFloat32Array:
	var bands := sin(x * 0.015) * 20.0 + sin(x * 0.039 + 0.4) * 14.0
	var bottom := depth - 12.0 + bands * 0.24
	return PackedFloat32Array([0.0, bottom - 146.0 + bands,
		bottom - 92.0 + bands * 0.66, bottom - 48.0 + bands * 0.45, bottom])


func _draw_shared_chimney() -> void:
	# La vallée souterraine n'est pas un ton plat : même extrait de roche
	# dans les deux secteurs, avec un bord irrégulier sous la lisière.
	var rim := PackedVector2Array([Vector2(-35,0),Vector2(-23,-4),
		Vector2(-11,-1),Vector2(0,-5),Vector2(12,-2),Vector2(23,0),
		Vector2(30,18),Vector2(32,44),Vector2(44,79),Vector2(42,123),
		Vector2(50,151),Vector2(46,195),Vector2(45,235),Vector2(42,275),
		Vector2(-44,275),Vector2(-47,229),Vector2(-51,181),
		Vector2(-49,147),Vector2(-42,105),Vector2(-43,72),
		Vector2(-36,46),Vector2(-41,24)])
	var uv := PackedVector2Array()
	var shades := PackedColorArray()
	for q: Vector2 in rim:
		uv.append((CAVE_ORIGIN+q) / SHAFT_ROCK.get_size())
		var depth_fade := smoothstep(122.0, 275.0, q.y)
		shades.append(Color("#afb1ad").lerp(Color.WHITE, depth_fade))
	draw_polygon(rim,shades,uv,SHAFT_ROCK)
	_lip_stone(PackedVector2Array([Vector2(-41,24),Vector2(-36,13),
		Vector2(-28,18),Vector2(-29,45),Vector2(-36,55),Vector2(-39,77),
		Vector2(-44,72)]),Color("#81867d"))
	_lip_stone(PackedVector2Array([Vector2(23,0),Vector2(31,8),Vector2(30,26),
		Vector2(35,47),Vector2(33,52),Vector2(25,38),Vector2(21,19)]),Color("#93998a"))


func _lip_stone(vertices: PackedVector2Array, tint: Color) -> void:
	var uv := PackedVector2Array()
	for q: Vector2 in vertices:
		uv.append(Vector2(0.61,0.49) + q / Vector2(145,220))
	draw_polygon(vertices, PackedColorArray([tint]), uv, SHAFT_ROCK)
