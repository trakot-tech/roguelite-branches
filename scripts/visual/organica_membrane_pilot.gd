extends Node2D
## Décor vectoriel mis en cache par CanvasItem. Pas de nouveau bitmap, aucun collider.
## Les bandes correspondent aux vrais contacts, pas à une seconde carte des collisions.
const CORE := Color("#3d132b")
const DEEP := Color("#541b39")
const RECESS := Color("#261020")
const PURPLE := Color("#682349")
const WET := Color("#8f2f47")
const MID := Color("#9c3d54")
const ROSE := Color("#c36172")
const FIBRE := Color("#6a233e")
const TENDON := Color("#ae586e")
const SHINE := Color("#d77f88")
# Motifs dessinés à la main au pixel : petits îlots de trame, pas de lissage.
const GRAIN := [
	["00100", "01210", "11000"],
	["01000", "02200", "00110"],
	["00010", "01120", "11000"],
	["00110", "01200", "01000"],
]
const CELL := TerrainGrid.CELL

var _mass: Array[Rect2] = []
var _tendons: Array[Rect2] = []
var _contours: Array[Dictionary] = []
var _origin := Vector2.ZERO
var _shine := PackedVector2Array()
var _light: Line2D
var _pulse := 0.0


func setup(grid: TerrainGrid, in_world: Vector2) -> void:
	_mass = grid.merged_rects(TerrainGrid.SOLID)
	_tendons = grid.one_way_rects()
	_origin = in_world
	_contours = contours(grid)
	for p: Dictionary in _contours:
		if p["inward"] == Vector2.UP and (p["end"] as Vector2).distance_to(p["start"]) >= 22.0:
			_shine.append((p["start"] as Vector2).lerp(p["end"], 0.37) + Vector2.UP * 5)
			if _shine.size() == 5:
				break
	z_index = -5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


func _ready() -> void:
	if _shine.is_empty():
		set_process(false)
		return
	# Une seule lueur dans un vaisseau, animée par modulation, sans invalider le dessin statique.
	_light = Line2D.new()
	_light.width = 3.0
	_light.antialiased = false
	_light.default_color = Color("#985271")
	var p := _shine[0]
	_light.points = PackedVector2Array([p + Vector2(-14, -4), p + Vector2(-4, -1), p + Vector2(6, -2), p + Vector2(16, 0)])
	add_child(_light)
	_light.modulate.a = 0.10


func _process(delta: float) -> void:
	if _light == null:
		return
	_pulse += delta
	var swell := (0.5 - 0.5 * cos(_pulse * TAU / 3.6))
	_light.modulate.a = 0.10 + 0.24 * GameSettings.effects_scale() * swell * swell


static func contours(grid: TerrainGrid) -> Array[Dictionary]:
	var lines: Array[Dictionary] = []
	for y: int in grid.height:
		for side: int in [-1, 1]:
			var first := -1
			for x: int in range(grid.width + 1):
				var open := x < grid.width and grid.is_solid(x, y) and grid.in_bounds(x, y + side) and not grid.is_solid(x, y + side)
				if open and first < 0:
					first = x
				elif not open and first >= 0:
					var height := float(y + int(side > 0)) * CELL
					lines.append({"start":grid.origin + Vector2(first * CELL, height),
						"end":grid.origin + Vector2(x * CELL, height), "inward":Vector2(0, -side)})
					first = -1
	for x: int in grid.width:
		for side: int in [-1, 1]:
			var first := -1
			for y: int in range(grid.height + 1):
				var open := y < grid.height and grid.is_solid(x, y) and grid.in_bounds(x + side, y) and not grid.is_solid(x + side, y)
				if open and first < 0:
					first = y
				elif not open and first >= 0:
					var width := float(x + int(side > 0)) * CELL
					lines.append({"start":grid.origin + Vector2(width, first * CELL),
						"end":grid.origin + Vector2(width, y * CELL), "inward":Vector2(-side, 0)})
					first = -1
	return lines


func _draw() -> void:
	for area: Rect2 in _mass:
		draw_rect(area, CORE)
	for border: Dictionary in _contours:
		_draw_lip(border.start, border.end, border.inward)
	for tendon: Rect2 in _tendons:
		_draw_tendon(tendon)


func _draw_lip(a: Vector2, b: Vector2, inward: Vector2) -> void:
	var length := a.distance_to(b)
	if length <= 0.0:
		return
	var edge := (b - a).normalized()
	var along_start := (_origin + a).dot(edge)
	var salt := (_origin + a).dot(inward)
	var count := clampi(ceili(length / 6), 2, 100)
	var fringe := PackedVector2Array()
	var outside := PackedVector2Array()
	var skin := PackedVector2Array()
	var belt := PackedVector2Array()
	var depth := PackedVector2Array()
	var roots := PackedVector2Array()
	for i: int in range(count + 1):
		var r := float(i) / float(count)
		var x := r * length
		var point := a + edge * x
		var wave := _tissue_wave(along_start + x, salt)
		var taper := minf(1.0, minf(x, length - x) / 7.0)
		var thickness := minf(16.0, length * 0.24) * (0.53 + 0.47 * wave) * (0.35 + 0.65 * taper)
		var offset := 0.0 if inward == Vector2.DOWN else (-1.0 - 3.0 * wave) * taper
		var recessed := 0.0 if inward == Vector2.DOWN else (-2.0 - 4.0 * wave) * taper
		fringe.append((point + inward * recessed).round())
		outside.append((point + inward * offset).round())
		skin.append((point + inward * (1.0 + minf(3.0, thickness * 0.35))).round())
		belt.append((point + inward * (3.0 + thickness * 0.48)).round())
		depth.append((point + inward * (5.0 + thickness)).round())
		roots.append((point + inward * (6.0 + thickness * 1.17)).round())
	_band(fringe, roots, RECESS)
	_band(outside, roots, DEEP)
	_band(outside, depth, PURPLE)
	_band(outside, belt, WET)
	_band(outside, skin, MID)
	if length < 18.0:
		return
	# Des fibres obliques et des veinules bifurquées, pas un trait continu de carreau.
	for i: int in range(2, count - 1, 2):
		var u: float = float(i) / float(count)
		var local_wave := _tissue_wave(along_start + u * length, salt)
		if local_wave > 0.45:
			draw_polyline(PackedVector2Array([skin[i - 1], skin[i], belt[i + 1], depth[i + 1]]), FIBRE, 1.5)
			var tip := skin[i].lerp(outside[i], 0.5) + inward
			var start := tip - edge * (2.0 + 2.0 * local_wave)
			draw_polyline(PackedVector2Array([start, tip, tip + edge * 2.0 + inward]), ROSE, 1.0)
		elif local_wave < 0.36:
			draw_polyline(PackedVector2Array([depth[i-1], belt[i], depth[i+1], roots[i+1]]), CORE, 2.0)
		if i % 4 == 2:
			var version := posmod(i + floori(along_start * 0.25) + floori(salt), GRAIN.size())
			_grain(belt[i].round(), edge, inward, version, local_wave > 0.55)


func _grain(at: Vector2, edge: Vector2, inward: Vector2, variant: int, warm: bool) -> void:
	var stamp: Array = GRAIN[variant]
	var ink := Color("#b9586a") if warm else Color("#4c1937")
	for y: int in stamp.size():
		var line: String = stamp[y]
		for x: int in line.length():
			var pixel := line[x]
			if pixel != "0":
				var p := at + edge * float(x - 2) + inward * float(y)
				draw_rect(Rect2(p, Vector2.ONE), ink if pixel == "2" else FIBRE)


func _draw_tendon(rect: Rect2) -> void:
	var top := rect.position.y
	var left := rect.position.x
	var width := rect.size.x
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	var heart := PackedVector2Array()
	var strand := PackedVector2Array()
	var points := clampi(ceili(width / 5.0), 4, 60)
	for i: int in range(points + 1):
		var t := float(i) / float(points)
		var x := left + t * width
		var pull := sin(t * PI)
		var phase := (x + _origin.x) * 0.21
		upper.append(Vector2(roundf(x), top))
		lower.append(Vector2(roundf(x), top + roundf(2.0 + pull * (7.0 + 1.8 * cos(phase)))))
		heart.append(Vector2(roundf(x), top + roundf(1.0 + pull * (2.5 + sin(phase)))))
		strand.append(Vector2(roundf(x), top + roundf(2.0 + pull * (2.7 + 1.7 * cos(phase)))))
	_band(upper, lower, PURPLE)
	_band(upper, heart, TENDON)
	draw_polyline(strand, FIBRE, 1.0)
	for t: float in [0.19, 0.35, 0.64, 0.79]:
		var place := Vector2(left + width * t, top + 1.0)
		draw_line(place - Vector2(2, 0), place + Vector2(3, 0), SHINE, 1.0)
	for side: float in [0.05, 0.95]:
		var at := Vector2(roundf(left + width * side), top + 3.0)
		draw_line(at + Vector2(-2, -2), at + Vector2(2, 1), ROSE, 1.0)


func _band(first: PackedVector2Array, second: PackedVector2Array, color: Color) -> void:
	var polygon := first.duplicate()
	for i: int in range(second.size() - 1, -1, -1):
		polygon.append(second[i])
	draw_colored_polygon(polygon, color)


static func _tissue_wave(at: float, phase: float) -> float:
	return 0.5 + 0.26 * sin(at * 0.105 + phase * 0.037) + 0.18 * cos(at * 0.226 + phase * 0.027)
