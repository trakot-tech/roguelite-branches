extends Node2D
## CB50: authored RGBA counterforms overlap the real solid but NEVER define it.
const GUIDE := preload("res://scripts/visual/organica_membrane_pilot.gd")
const DEEP: Texture2D = preload("res://art/environment/organica/cb49_viscera.png")
const ATLAS: Texture2D = preload("res://art/environment/organica/cb50_counterforms.png")
const DETAIL: Texture2D = preload("res://art/environment/organica/cb51_tendon_detail.png")
const DETAIL_ANCHOR := Vector2(-296, -48)
const DETAIL_SIZE := Vector2(80, 36)
const DETAIL_CYCLE := [0, 0, 1, 2, 3, 3, 3, 2, 1, 1, 0, 0]
const SHELL := Vector2(112, 64)
const CYCLE := [0, 0, 1, 2, 3, 3, 4, 5, 2, 1, 0, 0]

var _grid: TerrainGrid
var _contours: Array[Dictionary] = []
var _tendons: Array[Rect2] = []
var _crown: Array[Vector2] = []
var _far: Node2D
var _mid: Node2D
var _motion: Node2D
var _step := -1
var _clock := 0.0
var _detail_enabled := true

func setup(grid: TerrainGrid, _world_offset: Vector2) -> void:
	_grid = grid
	_contours = GUIDE.contours(grid)
	_tendons = grid.one_way_rects()
	z_index = -5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var aim := grid.origin + grid.size_px() / 2.0
	if not _tendons.is_empty():
		aim = _tendons[0].get_center()
	var roofs: Array[Vector2] = []
	for edge: Dictionary in _contours:
		var a: Vector2 = edge.start
		var b: Vector2 = edge.end
		if edge.inward == Vector2.UP and b.x - a.x >= 54.0:
			var x := clampf(aim.x, a.x + 26.0, b.x - 26.0)
			roofs.append(Vector2(x - 31.0, a.y - 8.0).round())
			if b.x - a.x >= 178.0:
				var x2 := clampf(x + (81.0 if x < a.lerp(b, 0.5).x else -81.0), a.x + 27.0, b.x - 27.0)
				if absf(x2 - x) >= 55.0:
					roofs.append(Vector2(x2 - 31.0, a.y - 8.0).round())
	roofs.sort_custom(func(a: Vector2, b: Vector2) -> bool:
		return (a + Vector2(31, 8)).distance_squared_to(aim) < (b + Vector2(31, 8)).distance_squared_to(aim))
	_crown.assign(roofs.slice(0, 3))

func _ready() -> void:
	_far = _plane(-18, 0)
	_mid = _plane(-17, 1)
	_motion = Node2D.new()
	_motion.z_as_relative = false
	_motion.z_index = -7
	_motion.draw.connect(_draw_motion)
	add_child(_motion)

func _plane(depth: int, kind: int) -> Node2D:
	var n := Node2D.new()
	n.z_as_relative = false
	n.z_index = depth
	n.draw.connect(_draw_plane.bind(n, kind))
	add_child(n)
	return n

static func _tex_rect(draw_on: CanvasItem, at: Vector2, size: Vector2, id: int, shift: Vector2, tint := Color.WHITE) -> void:
	var uv := Vector2((id % 4) * 112, (id / 4) * 64) + shift
	draw_on.draw_texture_rect_region(ATLAS, Rect2(at, size), Rect2(uv, size), tint)

func _draw() -> void:
	_draw_core()
	for edge: Dictionary in _contours:
		_draw_bank(edge.start, edge.end, edge.inward)

func _is_open(x: int, y: int) -> bool:
	# Don't draw the edge of a streamed cell as a visible gap at a seam.
	return _grid.in_bounds(x, y) and not _grid.is_solid(x, y)

func _draw_core() -> void:
	for y: int in _grid.height:
		for x: int in _grid.width:
			if not _grid.is_solid(x, y):
				continue
			# The background rectangle recedes at the exposed edge. The raster
			# counterform, not this fill, now defines the visual silhouette.
			var left := 3 if _is_open(x - 1, y) else 0
			var right := 3 if _is_open(x + 1, y) else 0
			var top := 3 if _is_open(x, y - 1) else 0
			var bottom := 3 if _is_open(x, y + 1) else 0
			var at := _grid.cell_rect(x, y).position + Vector2(left, top)
			var size := Vector2(8 - left - right, 8 - top - bottom)
			var uv := Vector2(posmod(x, 14) * 8 + left, posmod(y, 8) * 8 + top)
			_tex_rect(self, at, size, 6, uv)

func _draw_bank(a: Vector2, b: Vector2, inward: Vector2) -> void:
	var total := floori(a.distance_to(b))
	if total <= 0:
		return
	var edge := (b - a).normalized()
	draw_set_transform_matrix(Transform2D(edge, inward, a))
	var shift := 0
	var span := 0
	while shift < total:
		var point := to_global(a + edge * shift)
		var pattern := posmod(floori(point.x / 16) * 19 + floori(point.y / 8) * 13 + span, 3)
		var width := mini(total - shift, [88, 112, 104][pattern])
		var id := pattern if inward == Vector2.DOWN else 3 + pattern
		var tint := Color.WHITE if inward == Vector2.DOWN else Color(0.82, 0.84, 0.90)
		var offset := 0
		while offset < width:
			var segment := mini(8, width - offset)
			var sample := a + edge * (float(shift + offset) + 1.0)
			var depth := 0
			for i: int in range(34):
				var tile := _grid.to_cell(sample + inward * (float(i) + 0.5))
				if not _grid.in_bounds(tile.x, tile.y) or not _grid.is_solid(tile.x, tile.y):
					break
				depth += 1
			# Full outward counterform (up to 16 world px); inside only where
			# there is solid, so a thin column doesn't paint the corridor beside it.
			if depth > 0:
				_tex_rect(self, Vector2(shift + offset, -16), Vector2(segment, 16 + depth), id,
					Vector2(offset, 0), tint)
			offset += segment
		shift += width
		span += 1
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_plane(node: Node2D, kind: int) -> void:
	var span := _grid.size_px()
	for i: int in _crown.size():
		var origin := _crown[i] + Vector2(-30 if kind == 0 else 0, -19 if kind == 0 else -12)
		var scale_factor := Vector2(2, 2) if kind == 0 else Vector2.ONE
		node.draw_set_transform(origin, 0.0, scale_factor)
		var uv := Rect2(Vector2(kind * 64, 80), Vector2(64, 40))
		node.draw_texture_rect_region(DEEP, Rect2(Vector2.ZERO, uv.size), uv,
			Color(0.82, 0.81, 0.92) if kind == 0 else Color(0.79, 0.81, 0.89))
	# Existing rooms can lack a large roof section in a streamed cell; their
	# original backdrop stays active, rather than inventing a detached island.
	node.draw_set_transform_matrix(Transform2D.IDENTITY)

func _process(delta: float) -> void:
	set_living_time(_clock + delta)

func set_living_time(seconds: float) -> void:
	_clock = seconds
	var next_step := floori(maxf(0.0, seconds) * 8.0 * GameSettings.effects_scale())
	if _motion != null and next_step != _step:
		_step = next_step
		_motion.queue_redraw()
	var camera := get_viewport().get_camera_2d()
	if camera != null and _far != null:
		var world_center := to_global(_grid.origin + _grid.size_px() / 2.0)
		var dx := clampf((camera.get_screen_center_position() - world_center).x, -32.0, 32.0)
		# Voûtes droites en hauteur, racines sur la matière à chaque position.
		_far.position = Vector2(roundf(dx * 0.48), 0)
		_mid.position = Vector2(roundf(dx * 0.22), 0)

static func _phase(tick: int, i: int) -> int:
	if GameSettings.effects_scale() <= 0:
		return 0
	return CYCLE[posmod(tick + i * 4, CYCLE.size())]

func detail_world_rect() -> Rect2:
	for segment: Rect2 in _tendons:
		var anchor := to_global(segment.position)
		if segment.size == Vector2(80, 8) and anchor.is_equal_approx(DETAIL_ANCHOR):
			return Rect2(anchor, DETAIL_SIZE)
	return Rect2()

func set_detail_enabled(on: bool) -> void:
	_detail_enabled = on
	if _motion != null:
		_motion.queue_redraw()

func local_fold_phase() -> int:
	return DETAIL_CYCLE[posmod(_step, DETAIL_CYCLE.size())] if GameSettings.effects_scale() > 0 else 0

func living_fingerprint() -> String:
	var states: Array[int] = []
	for i: int in _crown.size() + _tendons.size():
		states.append(_phase(_step, i))
	if _detail_enabled and detail_world_rect().has_area():
		states.append(local_fold_phase())
	return str(states)

func _draw_motion() -> void:
	for i: int in _crown.size():
		_tex_rect(_motion, _crown[i], Vector2(64, 40), 16 + _phase(_step, i + 1), Vector2.ZERO,
			Color(0.82, 0.83, 0.93))
	for i: int in _tendons.size():
		var tablier := _tendons[i]
		if _detail_enabled and tablier.size == Vector2(80, 8) and to_global(tablier.position).is_equal_approx(DETAIL_ANCHOR):
			var src := Rect2(Vector2(local_fold_phase() * 80, 0), DETAIL_SIZE)
			_motion.draw_texture_rect_region(DETAIL, Rect2(tablier.position, DETAIL_SIZE), src)
			continue
		var width := floori(tablier.size.x)
		var offset := 0
		while offset < width:
			var segment := mini(width - offset, 80)
			var phase := _phase(_step, i + offset / 80)
			_tex_rect(_motion, tablier.position + Vector2(offset, 0), Vector2(segment, 40), 8 + phase, Vector2.ZERO)
			offset += segment
