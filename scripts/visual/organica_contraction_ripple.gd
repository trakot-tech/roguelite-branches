extends Node2D
## A short, matte tissue ripple drawn once per committed visual transition.
## Never moves the TileMap, creates a collider or changes gameplay time.
const DURATION := 0.72
const FRAME_STEP := 1.0 / 30.0
const MAX_CUES := 54

var _points := PackedVector2Array()
var _age := 0.0
var _paint_time := 0.0
var _effects := 0.0
var _first_x := 0.0
var _last_x := 0.0


func setup(points: PackedVector2Array, effects: float) -> void:
	_points = points.slice(0, MAX_CUES)
	_effects = clampf(effects, 0.0, 1.0)
	z_index = -4 # over the mounted lips, behind actors and their telegraphs
	if not _points.is_empty():
		_first_x = _points[0].x
		_last_x = _first_x
		for point: Vector2 in _points:
			_first_x = minf(_first_x, point.x)
			_last_x = maxf(_last_x, point.x)


func _process(delta: float) -> void:
	_age += delta
	if _age >= DURATION:
		hide()
		queue_free()
	elif _age - _paint_time >= FRAME_STEP:
		_paint_time = _age
		queue_redraw()


static func changed_edges(before: TerrainGrid, after: TerrainGrid, origin: Vector2) -> PackedVector2Array:
	var result := PackedVector2Array()
	if before == null or after == null or before.width != after.width or before.height != after.height:
		return result
	for x: int in range(0, after.width, 2):
		for y: int in after.height:
			var col := x
			if before.is_solid(col, y) == after.is_solid(col, y):
				col = x + 1
				if col >= after.width or before.is_solid(col, y) == after.is_solid(col, y):
					continue
			# Use the changed silhouette as a cue, not an actual terrain boundary.
			result.append(origin + Vector2(col * TerrainGrid.CELL + 4, y * TerrainGrid.CELL + 4))
			break
	return result


static func envelope(t: float) -> float:
	var q := clampf(t, 0.0, 1.0)
	return 16.0 * q * q * (1.0 - q) * (1.0 - q)


func _draw() -> void:
	if _effects <= 0.0 or _points.is_empty():
		return
	var travel := lerpf(_first_x, _last_x, clampf(_paint_time / DURATION, 0.0, 1.0))
	var extent := maxf(34.0, (_last_x - _first_x) * 0.30)
	var envelope_alpha := envelope(_paint_time / DURATION) * _effects * 0.56
	for point: Vector2 in _points:
		var passing := 1.0 - clampf(absf(point.x - travel) / extent, 0.0, 1.0)
		var strength := passing * passing * envelope_alpha
		if strength < 0.018:
			continue
		var flex := roundf(3.0 * passing)
		draw_polyline(PackedVector2Array([point + Vector2(-4, 1), point + Vector2(-1, flex),
			point + Vector2(2, flex), point + Vector2(5, 1)]), Color(0.51, 0.31, 0.43, strength), 2.0)
