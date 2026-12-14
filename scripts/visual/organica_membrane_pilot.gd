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
func setup(grid: TerrainGrid, in_world: Vector2) -> void:
	_grid = grid
	_mass = grid.merged_rects(TerrainGrid.SOLID)
	_tendons = grid.one_way_rects()
	_origin = in_world
	_contours = contours(grid)
	_index_vessels()
	z_index = -5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST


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
		_sculpt_surface(border.start, border.end, border.inward)
	for vein: PackedVector2Array in _vessels:
		draw_polyline(vein, Color("#62243e"), 1.0)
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
	var polygon := PackedVector2Array()
	for point: Vector2 in first:
		if polygon.is_empty() or polygon[-1] != point:
			polygon.append(point)
	for i: int in range(second.size() - 1, -1, -1):
		if polygon.is_empty() or polygon[-1] != second[i]:
			polygon.append(second[i])
	if polygon.size() > 1 and polygon[0] == polygon[-1]:
		polygon.resize(polygon.size() - 1)
	if polygon.size() >= 3 and not Geometry2D.triangulate_polygon(polygon).is_empty():
		draw_colored_polygon(polygon, color)


static func _tissue_wave(at: float, phase: float) -> float:
	return 0.5 + 0.26 * sin(at * 0.105 + phase * 0.037) + 0.18 * cos(at * 0.226 + phase * 0.027)

# CB48 : les masses et les chambres arrière sont dessinées une fois.
# Seuls l'onde mate et quelques fibres changent, au maximum à 12 Hz.
var _grid: TerrainGrid
var _far: Node2D
var _middle: Node2D
var _motion: Node2D
var _vessels: Array[PackedVector2Array] = []
var _clock := 0.0
var _step := -1

func _ready() -> void:
	_far = _make_depth(-18, 0)
	_middle = _make_depth(-17, 1)
	_motion = Node2D.new()
	_motion.draw.connect(_draw_motion)
	add_child(_motion)
	set_process(true)

func _make_depth(depth: int, kind: int) -> Node2D:
	var layer := Node2D.new()
	layer.z_as_relative = false
	layer.z_index = depth
	layer.draw.connect(_draw_depth.bind(layer, kind))
	add_child(layer)
	return layer

func _process(delta: float) -> void:
	set_living_time(_clock + delta)

func set_living_time(seconds: float) -> void:
	_clock = seconds
	var next_step := floori(_clock * 12.0) if GameSettings.effects_scale() > 0 else 0
	if _motion != null and next_step != _step:
		_step = next_step
		_motion.queue_redraw()
	var camera := get_viewport().get_camera_2d()
	if camera != null and _far != null:
		var relative := (camera.get_screen_center_position() - to_global(_grid.origin + _grid.size_px() * 0.5))
		relative = relative.clamp(Vector2(-85, -58), Vector2(85, 58))
		_far.position = (relative * 0.62).round()
		_middle.position = (relative * 0.31).round()
		var breath := 0.012 * GameSettings.effects_scale() * sin(_clock * 1.65 + _origin.x * 0.033)
		_middle.scale.y = 1.0 + breath

func _draw_depth(layer: Node2D, kind: int) -> void:
	var size := _grid.size_px()
	var at := _grid.origin
	var ink := Color("#281124") if kind == 0 else Color("#431a32")
	var dark := Color("#170d20") if kind == 0 else Color("#241227")
	var seam := Color("#37172e") if kind == 0 else Color("#512139")
	for i: int in (3 if kind == 0 else 4):
		var lane := (float(i) + 0.5) / (3.0 if kind == 0 else 4.0)
		var center := at + Vector2(size.x * lane, size.y * (0.32 + 0.12 * sin(float(i) * 2.8 + kind)))
		var rx := minf(75.0, size.x * (0.11 + 0.035 * cos(float(i) * 1.7)))
		var ry := minf(81.0, size.y * (0.21 + 0.07 * sin(float(i) * 2.19 + kind)))
		layer.draw_colored_polygon(_silhouette(center + Vector2(4, 6), rx, ry, i + kind), dark)
		layer.draw_colored_polygon(_silhouette(center, rx * 0.93, ry, i + kind), ink)
		var root := center + Vector2(2, ry * 0.66)
		var twig := center + Vector2(-rx * 0.31, -ry * 0.43)
		layer.draw_polyline(PackedVector2Array([root.round(), center.round(), twig.round(), (twig - Vector2(8, 15)).round()]), dark, 6.0)
		layer.draw_polyline(PackedVector2Array([root.round(), center.round(), twig.round()]), seam, 2.0)
		for j: int in 3:
			var rib := center + Vector2(rx * (0.13 + 0.18 * j), -ry * 0.2)
			layer.draw_polyline(PackedVector2Array([rib.round(), (rib + Vector2(6, 8)).round(),
				(rib + Vector2(2, 15)).round()]), seam, 1.0)
		if kind == 1:
			var ceiling := at + Vector2(size.x * lane - 15.0, size.y * 0.09)
			layer.draw_polyline(PackedVector2Array([ceiling.round(), (ceiling + Vector2(-4, 19)).round(),
				(center - Vector2(rx * 0.43, ry * 0.64)).round()]), dark, 5.0)

static func _silhouette(center: Vector2, width: float, height: float, salt: int) -> PackedVector2Array:
	var polygon := PackedVector2Array()
	for i: int in 20:
		var theta := TAU * float(i) / 20.0
		var variation := 1.0 + 0.11 * sin(theta * 3.0 + salt) + 0.08 * cos(theta * 5.0 + salt * 2)
		polygon.append((center + Vector2(cos(theta) * width, sin(theta) * height) * variation).round())
	return polygon

func _inside_solid(point: Vector2) -> bool:
	var cell := _grid.to_cell(point)
	return _grid.in_bounds(cell.x, cell.y) and _grid.is_solid(cell.x, cell.y)

func _sculpt_surface(a: Vector2, b: Vector2, normal: Vector2) -> void:
	var span := a.distance_to(b)
	if span < 27.0:
		return
	var edge := (b - a).normalized()
	var along := 11.0
	var group := 0
	while along + 9.0 < span:
		var p := a + edge * along
		var seed := p.x * 0.13 + p.y * 0.17 + _origin.x * 0.027
		var width := minf(16.0 + 5.0 * sin(seed), minf(along - 2.0, span - along - 2.0))
		var depth := 7.0 + 5.0 * (0.5 + 0.5 * cos(seed))
		var across := PackedVector2Array()
		var fold := PackedVector2Array()
		var ribs := PackedVector2Array()
		for i: int in 9:
			var ratio := float(i) / 8.0
			var arch := sin(ratio * PI)
			var sample := p + edge * lerpf(-width, width, ratio)
			across.append((sample + normal * (2.0 + arch)).round())
			fold.append((sample + normal * (2.0 + arch * depth)).round())
			ribs.append((sample + normal * (2.0 + arch * depth * 0.53)).round())
		var inside := true
		for i: int in across.size():
			inside = inside and _inside_solid(across[i]) and _inside_solid(fold[i])
		if inside:
			_band(across, fold, RECESS)
			_band(across, ribs, Color("#97405a") if group % 3 != 1 else Color("#78324f"))
			draw_polyline(fold.slice(1, 8), Color("#5b2441"), 1.0)
			if group % 3 == 0:
				draw_polyline(ribs.slice(2, 5), Color("#be6573"), 1.0)
				var pit := (p + normal * (depth + 1)).round()
				if _inside_solid(pit + Vector2.ONE) and _inside_solid(pit - Vector2.ONE):
					draw_rect(Rect2(pit - Vector2.ONE, Vector2(3, 2)), RECESS)
		along += 21.0 + 8.0 * (0.5 + 0.5 * sin(seed * 1.37))
		group += 1

func _index_vessels() -> void:
	for e: Dictionary in _contours:
		if _vessels.size() >= 14:
			break
		var a: Vector2 = e.start
		var b: Vector2 = e.end
		var n: Vector2 = e.inward
		var length := a.distance_to(b)
		if length < 32.0:
			continue
		var vein := PackedVector2Array()
		var valid := true
		for i: int in 11:
			var u := 0.20 + float(i) * 0.055
			var p := (a.lerp(b, u) + n * (4.0 + 2.0 * sin(u * 15.0 + a.x))).round()
			valid = valid and _inside_solid(p) and _inside_solid(p + n)
			vein.append(p)
		if valid:
			_vessels.append(vein)

func living_fingerprint() -> String:
	var ratios: Array[int] = []
	for i: int in _vessels.size():
		ratios.append(posmod(_step + i * 7, 45))
	return str([ratios, _step if not _tendons.is_empty() else 0])

func _draw_motion() -> void:
	var power := GameSettings.effects_scale()
	if power <= 0.0:
		return
	for i: int in _vessels.size():
		var vein := _vessels[i]
		var step := posmod(_step + 7 * i, 45)
		if step < vein.size() - 2:
			_motion.draw_polyline(vein.slice(step, step + 3), Color(0.65, 0.32, 0.42, power * 0.54), 1.0)
		if step == 7 or step == 8 or step == 9:
			var wet := vein[vein.size() - 2]
			_motion.draw_rect(Rect2(wet, Vector2(1, 2)), Color(0.58, 0.30, 0.39, power * 0.51))
	for i: int in mini(_tendons.size(), 8):
		var tendon := _tendons[i]
		var points := PackedVector2Array()
		for j: int in 9:
			var u := float(j) / 8.0
			var shift := power * 1.25 * sin(float(_step) * 0.19 + i + u * 3.9)
			points.append((tendon.position + Vector2(tendon.size.x * u, 2.0 + (4.0 + shift) * sin(PI * u))).round())
		_motion.draw_polyline(points, Color("#b05c72"), 1.0)
