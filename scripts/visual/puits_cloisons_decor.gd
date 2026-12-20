class_name PuitsCloisonsDecor
extends Node2D
## Fond peint et accessoires des Puits « Cloisons » (portage du dessin decor() du prototype, sans héros,
## caméra ni test). Le nœud est posé en PuitsCloisons.OFFSET : tout le dessin reste en coordonnées du
## prototype, la roche peinte tombe donc en (0,0) de la carte. Aucune collision ici.

const DIR: String = "res://art/decor/puits_cloisons/"
const GLYPH_FOND: Color = Color("#131311")
const ROPEX: float = 2135.0

var _tex: Dictionary = {}
var _t: float = 0.0
## Éclaboussure en cours (secondes restantes) : réservée à un futur branchement sur les héros.
var splash: float = 0.0
var draw_rope: bool = true
var rock_exit: bool = false


func _ready() -> void:
	name = "PuitsCloisonsDecor"
	position = PuitsCloisons.OFFSET
	z_index = -10
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	for key: String in ["roche_ouvrage.webp", "margelle.png", "lampe.png", "calcite.png", "arc.png", "seau.png"]:
		var path: String = DIR + key
		if ResourceLoader.exists(path):
			_tex[key.get_basename()] = load(path) as Texture2D


func _process(delta: float) -> void:
	_t += delta
	splash = maxf(0.0, splash - delta)
	queue_redraw()


func _img(key: String) -> Texture2D:
	return _tex.get(key) as Texture2D


func _quad(key: String, rect: Rect2, tint: Color) -> void:
	var texture: Texture2D = _img(key)
	if texture != null:
		draw_texture_rect(texture, rect, false, tint)


func _draw() -> void:
	var to_local_view: Transform2D = get_global_transform_with_canvas().affine_inverse()
	var view: Rect2 = to_local_view * get_viewport_rect()
	draw_rect(Rect2(-400, -400, PuitsCloisons.MAP_SIZE.x + 800, PuitsCloisons.MAP_SIZE.y + 800).intersection(view.grow(8.0)), GLYPH_FOND)
	var rock: Texture2D = _img("roche_ouvrage")
	if rock != null:
		draw_texture(rock, -PuitsCloisons.OFFSET)
	_thin_ledges(view)
	_decor(view)


## Cloisons de roche de 2 à 3 px (collision : sol y 822/821, plafond y 824) que la roche peinte ne montre pas : sans ce dessin, le
## héros marche en plein milieu d'une cavité. Coordonnées de la CARTE (x0, x1, y du sol, y du plafond), converties ici dans le
## repère du prototype. Le trait dépasse de 1 px au-dessus du sol et d'au plus 3 px sous le plafond (tolérance < 4 px).
const THIN_LEDGES: Array[Vector4] = [
	Vector4(886.0, 926.0, 822.0, 824.0),
	Vector4(1023.0, 1096.0, 822.0, 824.0),
	Vector4(1538.0, 1609.0, 821.0, 824.0),
]
const LEDGE_BODY: Color = Color(0.205, 0.192, 0.172)
const LEDGE_LIGHT: Color = Color(0.34, 0.32, 0.28)
const LEDGE_SHADE: Color = Color(0.07, 0.065, 0.06)


func _thin_ledges(view: Rect2) -> void:
	for ledge: Vector4 in THIN_LEDGES:
		var x0: float = ledge.x - PuitsCloisons.OFFSET.x
		var x1: float = ledge.y - PuitsCloisons.OFFSET.x
		var top: float = ledge.z - PuitsCloisons.OFFSET.y - 1.0
		var bottom: float = ledge.w - PuitsCloisons.OFFSET.y + 3.0
		if not view.intersects(Rect2(x0, top, x1 - x0, bottom - top)):
			continue
		draw_rect(Rect2(x0, top, x1 - x0, bottom - top), LEDGE_BODY)
		draw_rect(Rect2(x0, top, x1 - x0, 1.0), LEDGE_LIGHT)
		draw_rect(Rect2(x0, bottom - 1.0, x1 - x0, 1.0), LEDGE_SHADE)


func _glow(p: Vector2, radius: float, base: Color) -> void:
	for i: int in range(14, 0, -1):
		var q: float = float(i) / 14.0
		draw_circle(p, radius * q, Color(base, base.a * (1.0 - q) * 0.45), true, -1.0, true)


func _decor(r: Rect2) -> void:
	var t: float = _t
	var shore := Vector2(314, 421)
	if r.grow(74.0).has_point(shore):
		_glow(Vector2(312, 412), 43.0, Color(0.27, 0.58, 0.61, 0.056))
		draw_colored_polygon(PackedVector2Array([Vector2(288, 333), Vector2(299, 333), Vector2(320, 419), Vector2(270, 419)]), Color(0.51, 0.76, 0.76, 0.041))
		var pool := PackedVector2Array([Vector2(235, 421), Vector2(249, 418), Vector2(269, 418), Vector2(283, 415), Vector2(312, 415), Vector2(324, 414), Vector2(352, 415), Vector2(372, 417), Vector2(388, 417), Vector2(400, 421)])
		draw_colored_polygon(pool, Color(0.23, 0.44, 0.47, 0.74))
		for i: int in range(24):
			var x: float = fposmod(i * 17.53 + t * (3.0 + float(i % 3)), 133.0) + 252.0
			var y: float = 418.0 + float(i % 3)
			var op: float = 0.08 + 0.24 * pow(maxf(0.0, sin(i * 0.79 + t * 0.7)), 2.0)
			draw_rect(Rect2(roundf(x), y, float(2 + i % 8), 1.0), Color(0.67, 0.83, 0.80, op))
		_quad("seau", Rect2(372, 402, 15, 18), Color(0.85, 0.84, 0.73))
		for i: int in range(3):
			var k: float = fposmod(t * 0.42 + float(i) * 0.27, 1.0)
			var y2: float = 338.0 + k * k * 73.0
			draw_rect(Rect2(roundf(328.0 + float(i % 2) * 2.0), floorf(y2), 1.0, 1.0 + floorf(4.0 * k)), Color(0.63, 0.85, 0.85, 0.23 + k * 0.38))
			if k > 0.88:
				var rad: float = float(i) + 10.0 * (1.0 - k)
				draw_line(Vector2(329.0 - rad, 414 + i), Vector2(329.0 + rad, 414 + i), Color(0.59, 0.83, 0.85, 0.37), 1.0)
		if splash > 0.0:
			var rs: float = (0.75 - splash) * 45.0
			draw_line(Vector2(300 - rs, 419), Vector2(300 + rs, 419), Color(0.66, 0.84, 0.80, splash * 0.75), 1.0)
	if r.grow(40.0).has_point(Vector2(752, 752)):
		_quad("calcite", Rect2(728, 742, 33, 16), Color(0.77, 0.78, 0.70, 0.92))
	if r.grow(65.0).has_point(Vector2(900, 720)):
		_quad("calcite", Rect2(908, 735, 51, 23), Color(0.77, 0.74, 0.66, 0.92))
	if r.grow(55.0).has_point(Vector2(1300, 752)):
		_quad("calcite", Rect2(1318, 746, 21, 12), Color(0.62, 0.85, 0.77, 0.74))
	if r.grow(60.0).has_point(Vector2(1783, 747)):
		_quad("calcite", Rect2(1776, 730, 40, 28), Color(0.65, 0.72, 0.68, 0.78))
	for p: Vector2 in [Vector2(884, 728), Vector2(1296, 729), Vector2(1960, 510), Vector2(1947, 582), Vector2(295, 704), Vector2(508, 761)]:
		if not r.grow(75.0).has_point(p):
			continue
		var flick: float = 0.93 + 0.055 * sin(t * 9.2 + p.x) + 0.022 * sin(t * 17.0 + p.x)
		_glow(p + Vector2(5, 9), 28.0, Color(0.87, 0.53, 0.22, 0.055 * flick))
		_quad("lampe", Rect2(p - Vector2(6, 7), Vector2(16, 24)), Color(flick, flick, flick, 1.0))
		for i: int in range(7):
			var k2: float = fposmod(t * (0.14 + float(i % 3) * 0.035) + i * 0.213, 1.0)
			var q: Vector2 = (p + Vector2(float((i * 17) % 47) - 21.0 + sin(i + t) * 3.0, 14.0 - k2 * 51.0)).round()
			draw_rect(Rect2(q, Vector2(1, 1)), Color(0.88, 0.68, 0.38, 0.15 + k2 * 0.14))
	if rock_exit:
		_draw_rock_exit(r)
	elif r.grow(64.0).intersects(Rect2(2095, 45, 87, 440)):
		_glow(Vector2(2150, 70), 57.0, Color(0.60, 0.78, 0.48, 0.071))
		_quad("arc", Rect2(2076, 3, 68, 124), Color(0.59, 0.63, 0.48, 0.95))
		draw_colored_polygon(PackedVector2Array([Vector2(2168, -14), Vector2(2217, -13), Vector2(2228, 62), Vector2(2186, 65)]), Color(0.61, 0.72, 0.52, 0.15))
		_quad("margelle", Rect2(2180, 70, 114, 31), Color(0.61, 0.66, 0.51))
		if draw_rope:
			draw_line(Vector2(ROPEX, 37), Vector2(ROPEX, 474), Color("#1a211b"), 4.0)
			draw_line(Vector2(ROPEX - 1.0, 38), Vector2(ROPEX - 1.0, 473), Color("#ab9766"), 1.0)
			for i: int in range(54):
				var yy: float = 46.0 + i * 8.0
				draw_line(Vector2(ROPEX - 2.0, yy), Vector2(ROPEX + 1.0, yy - 2.0), Color("#756147"), 1.0)
		draw_line(Vector2(2090, 39), Vector2(2188, 39), Color("#574938"), 6.0)
		draw_line(Vector2(2094, 36), Vector2(2177, 36), Color("#938265"), 1.0)
		draw_rect(Rect2(2090, 34, 8, 11), Color("#645b48"))
		draw_rect(Rect2(2175, 34, 8, 11), Color("#645b48"))
		for i: int in range(4):
			var x3: float = 2183.0 + float(i * 3)
			var points := PackedVector2Array([Vector2(x3, 20.0), Vector2(x3 - 4.0 + float(i), 55.0), Vector2(x3 + sin(i + t) * 1.3, 82.0 + float(i % 3) * 8.0)])
			draw_polyline(points, Color("#666748"), 1.0)

## La variante solo conserve la vraie corde, sans arche ni margelle.
func _draw_rock_exit(view: Rect2) -> void:
	var top := Vector2(PuitsCloisons.ROPE_X, PuitsCloisons.ROPE.position.y) - PuitsCloisons.OFFSET
	var foot := PuitsCloisons.ROPE.end.y - PuitsCloisons.OFFSET.y
	if draw_rope and view.grow(64.0).intersects(Rect2(top - Vector2(16, 230), Vector2(32, foot - top.y + 250))):
		# La corde continue au-delà du cadre, dans la même ouverture que la collision.
		var highest := -PuitsCloisons.OFFSET.y - 60.0
		draw_line(Vector2(top.x, highest), Vector2(top.x, foot), Color("#35302a"), 3)
		draw_line(Vector2(top.x-1, highest), Vector2(top.x-1, foot), Color("#9b895d"), 1.0)
		for y: int in range(int(highest)+2, int(foot), 8):
			draw_line(Vector2(top.x - 2, y + 2), Vector2(top.x + 1, y), Color("#796349"), 1.0)
