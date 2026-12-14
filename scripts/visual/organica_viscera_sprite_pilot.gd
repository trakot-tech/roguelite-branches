extends Node2D
## CB49: pixels authored into an RGBA atlas. Geometry is read, never modified.
const GUIDE := preload("res://scripts/visual/organica_membrane_pilot.gd")
const ATLAS: Texture2D = preload("res://art/environment/organica/cb49_viscera.png")
const CELL := Vector2(64, 40)
static var _flesh: ImageTexture

var _grid: TerrainGrid
var _contours: Array[Dictionary] = []
var _tendons: Array[Rect2] = []
var _solid: Array[Rect2] = []
var _sutures: Array[Vector2] = []
var _far: Node2D
var _mid: Node2D
var _motion: Node2D
var _step := -1
var _clock := 0.0

func setup(grid: TerrainGrid, _world_offset: Vector2) -> void:
	_grid = grid
	_contours = GUIDE.contours(grid)
	_tendons = grid.one_way_rects()
	_solid = grid.merged_rects(TerrainGrid.SOLID)
	z_index = -5
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if _flesh == null:
		_flesh = ImageTexture.create_from_image(ATLAS.get_image().get_region(Rect2i(192, 0, 64, 40)))
	for edge: Dictionary in _contours:
		var a: Vector2 = edge.start
		var b: Vector2 = edge.end
		if edge.inward == Vector2.UP and a.distance_to(b) >= 48 and _sutures.size() < 5:
			_sutures.append((a.lerp(b, 0.52) - Vector2(32, 4)).round())
	if _sutures.size() < 2:
		var span := _grid.size_px()
		_sutures.append((_grid.origin + Vector2(span.x * 0.30 - 32, span.y * 0.18)).round())
		_sutures.append((_grid.origin + Vector2(span.x * 0.68 - 32, span.y * 0.21)).round())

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

static func _piece(where: CanvasItem, at: Vector2, width: int, id: int, tint := Color.WHITE, height := 40, shift := 0) -> void:
	var uv := Vector2((id % 4) * 64 + shift, (id / 4) * 40)
	where.draw_texture_rect_region(ATLAS, Rect2(at, Vector2(width, height)),
		Rect2(uv, Vector2(width, height)), tint)

func _draw() -> void:
	for area: Rect2 in _solid:
		draw_texture_rect(_flesh, area, true)
	for edge: Dictionary in _contours:
		_draw_bank(edge.start, edge.end, edge.inward)

func _draw_bank(a: Vector2, b: Vector2, inward: Vector2) -> void:
	var length := floori(a.distance_to(b))
	if length < 1:
		return
	var edge := (b - a).normalized()
	draw_set_transform_matrix(Transform2D(edge, inward, a))
	var shift := 0
	while shift < length:
		var point := to_global(a + edge * shift)
		var pattern := posmod(floori(point.x / 16) * 11 + floori(point.y / 8) * 17, 3)
		var width := mini(length - shift, [40, 56, 64][pattern])
		var slice := 0
		while slice < width:
			var step := mini(8, width - slice)
			var sample := a + edge * (float(shift + slice) + 1.0)
			var depth := 0
			for i: int in range(24):
				var tile := _grid.to_cell(sample + inward * (float(i) + 0.5))
				if not _grid.in_bounds(tile.x, tile.y) or not _grid.is_solid(tile.x, tile.y):
					break
				depth += 1
			if depth > 0:
				_piece(self, Vector2(shift + slice, 0), step, pattern, Color.WHITE, depth, slice)
			slice += step
		shift += width
	draw_set_transform_matrix(Transform2D.IDENTITY)

func _draw_plane(node: Node2D, kind: int) -> void:
	var span := _grid.size_px()
	var count := clampi(ceili(span.x / (94.0 if kind == 0 else 160.0)), 1, 7)
	for i: int in count:
		var p := _grid.origin + Vector2((float(i) + 0.47) * span.x / count - 30.0,
			span.y * (0.25 + 0.10 * sin(float(i) * 2.84)))
		if kind == 1:
			p.y -= span.y * 0.14
		var shade := Color(0.86, 0.82, 0.94) if kind == 0 else Color(0.90, 0.87, 0.91)
		node.draw_set_transform(p.round(), 0.0, Vector2(2, 2) if kind == 0 else Vector2.ONE)
		_piece(node, Vector2.ZERO, 64, 8 + kind, shade)
	if kind == 1:
		# Rounded shapes in the rear rise above some flat lips, without a second landing line.
		# Sparse, dark cavities; never cover the hero or borrow attack colours.
		var count_floor := 0
		for e: Dictionary in _contours:
			var a: Vector2 = e.start
			var b: Vector2 = e.end
			if e.inward != Vector2.DOWN or b.x - a.x < 52.0:
				continue
			var start := a.lerp(b, 0.22)
			node.draw_set_transform(start.round() + Vector2(0, 3), 0.0, Vector2(1, -1))
			_piece(node, Vector2.ZERO, mini(48, floori(b.x - start.x)), count_floor % 3, Color(0.52, 0.53, 0.62, 0.80))
			count_floor += 1
			if count_floor == 10:
				break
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
		var origin := to_global(_grid.origin + _grid.size_px() / 2.0)
		var offset := (camera.get_screen_center_position() - origin).clamp(Vector2(-90, -54), Vector2(90, 54))
		_far.position = (offset * 0.57).round()
		_mid.position = (offset * 0.29).round()

static func _phase(tick: int, i: int) -> int:
	# Two pauses per cycle; adjacent tissue doesn't contract on the same tick.
	const CYCLE := [0, 0, 1, 2, 2, 3, 1, 0]
	return CYCLE[posmod(tick + i * 3, CYCLE.size())]

func living_fingerprint() -> String:
	var states: Array[int] = []
	for i: int in _sutures.size() + _tendons.size():
		states.append(_phase(_step, i))
	return str(states)

func _draw_motion() -> void:
	for i: int in _sutures.size():
		var phase := _phase(_step, i)
		_piece(_motion, _sutures[i], 64, 10 + phase, Color(0.87, 0.85, 0.94))
		_piece(_motion, _sutures[i] + Vector2(0, 3), 64, 14 + int(phase >= 2), Color(0.93, 0.85, 0.92))
	for i: int in _tendons.size():
		var tablier := _tendons[i]
		var width := floori(tablier.size.x)
		var u := 0
		while u < width:
			var segment := mini(width - u, 64)
			_piece(_motion, tablier.position + Vector2(u, 0), segment, 4 + _phase(_step, i + u / 64))
			u += segment
