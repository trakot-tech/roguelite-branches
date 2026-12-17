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
const JOIN_HALF := 8
const JOIN_H := 50
const BAND_WIDTHS := [88, 112, 104]
static var _join_cache: Dictionary = {}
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
var _raccord_trial := false

func setup(grid: TerrainGrid, _world_offset: Vector2, raccord_trial: bool = false) -> void:
	_grid = grid
	_contours = GUIDE.contours(grid)
	_tendons = grid.one_way_rects()
	_raccord_trial = raccord_trial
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

## Exact CB51 pattern and starts. Prepared once per draw; no extra collisions or geometry.
static func bank_spans(world_start: Vector2, edge: Vector2, total: int, inward: Vector2) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var shift := 0
	while shift < total:
		var point := world_start + edge * shift
		var pattern := posmod(floori(point.x / 16) * 19 + floori(point.y / 8) * 13 + out.size(), 3)
		var width := mini(total - shift, BAND_WIDTHS[pattern])
		out.append({"x":shift, "w":width, "id":pattern if inward == Vector2.DOWN else 3 + pattern})
		shift += width
	return out


static func _tile_origin(id: int) -> Vector2i:
	@warning_ignore("integer_division")
	return Vector2i((id % 4) * 112, (id / 4) * 64)


static func _opaque_start(source: Image, x: int, y: int) -> int:
	for r: int in JOIN_H:
		if source.get_pixel(x, y + r).a >= 0.5:
			return r
	return JOIN_H


## Small, clipped texture bridge. End columns exactly match the old pixels.
## Interpolate the silhouette first, then the colour inside it, not two translucent edges.
static func bake_join(source: Image, left_id: int, left_width: int, right_id: int) -> Image:
	var a := _tile_origin(left_id)
	var b := _tile_origin(right_id)
	var out := Image.create_empty(JOIN_HALF * 2, JOIN_H, false, Image.FORMAT_RGBA8)
	for x: int in JOIN_HALF * 2:
		var t := smoothstep(0.0, float(JOIN_HALF * 2 - 1), float(x))
		var lx := a.x + mini(left_width - 1, left_width - JOIN_HALF + x)
		var rx := b.x + maxi(0, x - JOIN_HALF)
		var la := _opaque_start(source, lx, a.y)
		var ra := _opaque_start(source, rx, b.y)
		var first := roundi(lerpf(float(la), float(ra), t))
		for y: int in JOIN_H:
			if x == 0:
				out.set_pixel(x, y, source.get_pixel(lx, a.y + y))
				continue
			if x == JOIN_HALF * 2 - 1:
				out.set_pixel(x, y, source.get_pixel(rx, b.y + y))
				continue
			if y < first:
				continue
			var shift := y - first
			var lc := source.get_pixel(lx, a.y + mini(JOIN_H - 1, la + shift))
			var rc := source.get_pixel(rx, b.y + mini(JOIN_H - 1, ra + shift))
			if la == JOIN_H:
				lc = rc
			elif ra == JOIN_H:
				rc = lc
			var amount := lerpf(lc.a, rc.a, t)
			var col := lc.lerp(rc, t)
			if amount > 0.0:
				col = Color(
					lerpf(lc.r * lc.a, rc.r * rc.a, t) / amount,
					lerpf(lc.g * lc.a, rc.g * rc.a, t) / amount,
					lerpf(lc.b * lc.a, rc.b * rc.a, t) / amount,
					amount)
			out.set_pixel(x, y, col)
	return out


func _join_texture(left: Dictionary, right: Dictionary) -> Texture2D:
	var key := Vector3i(left.id, left.w, right.id)
	if not _join_cache.has(key):
		_join_cache[key] = ImageTexture.create_from_image(bake_join(ATLAS.get_image(), left.id, left.w, right.id))
	return _join_cache[key]


func _draw_bank(a: Vector2, b: Vector2, inward: Vector2) -> void:
	var total := floori(a.distance_to(b))
	if total <= 0:
		return
	var edge := (b - a).normalized()
	draw_set_transform_matrix(Transform2D(edge, inward, a))
	var spans := bank_spans(to_global(a), edge, total, inward)
	var tint := Color.WHITE if inward == Vector2.DOWN else Color(0.82, 0.84, 0.90)
	for si: int in spans.size():
		var span := spans[si]
		var offset := 0
		while offset < int(span.w):
			var segment := mini(8, int(span.w) - offset)
			var sample := a + edge * (float(int(span.x) + offset) + 1.0)
			var depth := 0
			for i: int in range(34):
				var tile := _grid.to_cell(sample + inward * (float(i) + 0.5))
				if not _grid.in_bounds(tile.x, tile.y) or not _grid.is_solid(tile.x, tile.y):
					break
				depth += 1
			if depth > 0:
				var at := Vector2(int(span.x) + offset, -16)
				var extent := Vector2(segment, 16 + depth)
				if _raccord_trial and offset == 0 and si > 0:
					draw_texture_rect_region(_join_texture(spans[si - 1], span), Rect2(at, extent),
						Rect2(Vector2(JOIN_HALF, 0), extent), tint)
				elif _raccord_trial and offset + JOIN_HALF == int(span.w) and si + 1 < spans.size():
					draw_texture_rect_region(_join_texture(span, spans[si + 1]), Rect2(at, extent),
						Rect2(Vector2.ZERO, extent), tint)
				else:
					_tex_rect(self, at, extent, int(span.id), Vector2(offset, 0), tint)
			offset += segment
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
			if _raccord_trial:
				_draw_tendon_roots(tablier.position)
			_motion.draw_texture_rect_region(DETAIL, Rect2(tablier.position, DETAIL_SIZE), src)
			continue
		var width := floori(tablier.size.x)
		var offset := 0
		while offset < width:
			var segment := mini(width - offset, 80)
			var phase := _phase(_step, i + offset / 80)
			_tex_rect(_motion, tablier.position + Vector2(offset, 0), Vector2(segment, 40), 8 + phase, Vector2.ZERO)
			offset += segment


## Exact non-mirrored shadow collars. Drawn under the moving lobe; y=0 is unchanged.
func _draw_tendon_roots(at: Vector2) -> void:
	_motion.draw_set_transform(at)
	_motion.draw_colored_polygon(PackedVector2Array([
		Vector2(-7, 0), Vector2(6, 0), Vector2(4, 5), Vector2(0, 9),
		Vector2(-2, 13), Vector2(-4, 11), Vector2(-6, 6)]), Color("#412233"))
	_motion.draw_colored_polygon(PackedVector2Array([
		Vector2(-6, 1), Vector2(4, 1), Vector2(1, 4), Vector2(-2, 7),
		Vector2(-4, 10), Vector2(-5, 6)]), Color("#754355"))
	_motion.draw_polyline(PackedVector2Array([
		Vector2(-6, 3), Vector2(-3, 3), Vector2(0, 2), Vector2(2, 2)]), Color("#945b65"), 1.0)
	_motion.draw_colored_polygon(PackedVector2Array([
		Vector2(74, 0), Vector2(88, 0), Vector2(87, 7), Vector2(84, 12),
		Vector2(81, 11), Vector2(81, 8), Vector2(77, 5)]), Color("#3d2031"))
	_motion.draw_colored_polygon(PackedVector2Array([
		Vector2(76, 1), Vector2(87, 1), Vector2(86, 5), Vector2(83, 8),
		Vector2(81, 6), Vector2(79, 4)]), Color("#6a394c"))
	_motion.draw_polyline(PackedVector2Array([
		Vector2(79, 2), Vector2(83, 3), Vector2(86, 3)]), Color("#935666"), 1.0)
	_motion.draw_set_transform(Vector2.ZERO)
