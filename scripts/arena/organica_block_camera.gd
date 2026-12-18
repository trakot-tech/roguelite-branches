class_name OrganicaBlockCamera
extends RefCounted
## Caméra locale du bloc seulement. Les rectangles sont formés uniquement de
## cases résidentes; aucun "bounding box" global ne peut exposer ses trous.

const MIN_ZOOM := 2.0 # 640×360 -> vue de 320×180 dans une case de 512×208
const FOLLOW_RATE := 13.0
const MAX_SPEED := 700.0
const EPSILON := 0.05

var _camera: Camera2D
var _old_zoom := Vector2.ONE
var _old_smoothing := false
var _cells: Array[Vector2i] = []
var _view := Vector2.ZERO
var _regions: Array[Rect2] = []
var _center := Vector2.INF
var _mount_id := 0
var _mount_revision := -1


## Point d'entrée de l'arène. Prendre les nœuds effectivement montés,
## pas le plan complet ni les cases mémorisées de la minimap.
func update(camera: Camera2D, target: Vector2, mount: OrganicaBlockMount, delta: float) -> bool:
	if not is_instance_valid(mount):
		leave()
		return false
	if not is_instance_valid(camera) or not target.is_finite():
		return false
	var screen := camera.get_viewport_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return false
	var z := zoom_for(screen)
	var view := screen / z
	var identity := mount.get_instance_id()
	var revision := mount.camera_geometry_revision()
	var changed := false
	if _camera != camera or _mount_id != identity or _mount_revision != revision:
		# Le montage expose une liste triée et empruntée. Ne jamais la modifier ;
		# conserver une copie privée seulement si son contenu change effectivement.
		var resident_cells := mount.camera_geometry_cells()
		if resident_cells.is_empty():
			return false # comme follow() : l'image incomplète ne réinitialise pas le cadrage
		_attach(camera)
		changed = resident_cells != _cells
		if changed:
			_cells = resident_cells.duplicate()
		_mount_id = identity
		_mount_revision = revision
	if changed or _view != view:
		_view = view
		_regions = _cover(_cells, view)
	var center := _advance(target, delta)
	if not center.is_finite():
		return false
	camera.zoom = Vector2.ONE * z
	camera.global_position = center
	return true


## Réservé à une vraie arrivée (portail ou reprise), jamais à un bord ordinaire.
func reanchor() -> void:
	_center = Vector2.INF


## Appeler après la mise à jour des cases résidentes. desired vient du héros
## LOCAL, jamais de la salle d'autorité ni du partenaire distant.
func follow(camera: Camera2D, cells: Array[Vector2i], desired: Vector2, delta: float) -> bool:
	if not is_instance_valid(camera) or cells.is_empty() or not desired.is_finite():
		return false
	var screen := camera.get_viewport_rect().size
	if screen.x <= 0.0 or screen.y <= 0.0:
		return false
	_attach(camera)
	var z := zoom_for(screen)
	var center := step(cells, screen / z, desired, delta)
	if not center.is_finite():
		return false
	camera.zoom = Vector2.ONE * z
	camera.global_position = center
	return true


func _attach(camera: Camera2D) -> void:
	if _camera == camera:
		return
	leave()
	_camera = camera
	_old_zoom = camera.zoom
	_old_smoothing = camera.position_smoothing_enabled
	camera.position_smoothing_enabled = false # le lissage ne doit pas recouper un coin vide


## Rétablit exactement les réglages natifs à la sortie du bloc. Sans entrée,
## ne touche ni à la position ni aux options de la caméra habituelle.
func leave() -> void:
	if is_instance_valid(_camera):
		_camera.zoom = _old_zoom
		_camera.position_smoothing_enabled = _old_smoothing
	_camera = null
	_mount_id = 0
	_mount_revision = -1
	_cells.clear()
	_regions.clear()
	_view = Vector2.ZERO
	_center = Vector2.INF


static func zoom_for(screen: Vector2) -> float:
	var unit := Vector2(OrganicaGridLayout.CELL_SIZE)
	return maxf(MIN_ZOOM, ceilf(maxf(screen.x / unit.x, screen.y / unit.y)))


## Géométrie pure pour les tests. Les rectangles d'itinéraire décrivent
## les centres autorisés après retrait de la demi-taille de l'écran.
func step(cells: Array[Vector2i], view: Vector2, desired: Vector2, delta: float) -> Vector2:
	if cells.is_empty() or not desired.is_finite():
		return Vector2.INF
	# Cette entrée de test / géométrie brute ne peut pas valider le cache d'un montage.
	_mount_id = 0
	_mount_revision = -1
	var ordered := cells.duplicate()
	ordered.sort()
	if ordered != _cells or _view != view:
		_cells = ordered
		_view = view
		_regions = _cover(_cells, view)
	return _advance(desired, delta)


func _advance(desired: Vector2, delta: float) -> Vector2:
	if _regions.is_empty():
		return Vector2.INF
	var goal := _nearest(desired)
	var finish := _clip(_regions[goal], desired)
	# Premier montage, vrai portail, ou zone antérieure disparue : on ne
	# peut pas interpoler à travers du vide. Recadrer vers un centre sûr.
	if not _center.is_finite():
		_center = finish
		return _center
	var start := _nearest(_center)
	if not _contains(_regions[start], _center):
		_center = _clip(_regions[start], _center)
	# Ne pas traverser la diagonale vide d'un L. Suivre d'abord un point
	# de transfert appartenant à la fois au rectangle actuel et au suivant.
	var path := _route(_center, goal)
	if path.is_empty():
		_center = finish
		return _center
	var waypoint := finish
	if path.size() > 1:
		waypoint = _clip(_overlap(_regions[path[0]], _regions[path[1]]), finish)
	var distance := _center.distance_to(waypoint)
	if distance <= EPSILON:
		_center = waypoint
	else:
		var dt := maxf(delta, 0.0)
		var increment := minf(MAX_SPEED * dt, maxf(EPSILON, distance * (1.0 - exp(-FOLLOW_RATE * dt))))
		_center = _center.move_toward(waypoint, increment)
	return _center


func _nearest(point: Vector2) -> int:
	var best := 0
	var min_gap := INF
	for i: int in _regions.size():
		var gap := _clip(_regions[i], point).distance_squared_to(point)
		if gap < min_gap:
			best = i
			min_gap = gap
	return best


func _route(from: Vector2, goal: int) -> Array[int]:
	var previous: Dictionary = {}
	var queue: Array[int] = []
	for i: int in _regions.size():
		if _contains(_regions[i], from):
			previous[i] = -1
			queue.append(i)
	while not queue.is_empty():
		var cursor: int = queue.pop_front()
		if cursor == goal:
			var path: Array[int] = []
			while cursor >= 0:
				path.push_front(cursor)
				cursor = previous[cursor]
			return path
		for i: int in _regions.size():
			if not previous.has(i) and _touch(_regions[cursor], _regions[i]):
				previous[i] = cursor
				queue.append(i)
	return []


static func _clip(rect: Rect2, point: Vector2) -> Vector2:
	return point.clamp(rect.position, rect.end)


static func _contains(rect: Rect2, point: Vector2) -> bool:
	return _clip(rect, point).is_equal_approx(point)


static func _touch(a: Rect2, b: Rect2) -> bool:
	var start := a.position.max(b.position)
	var end := a.end.min(b.end)
	return (end - start).x >= 0.0 and (end - start).y >= 0.0


static func _overlap(a: Rect2, b: Rect2) -> Rect2:
	var start := a.position.max(b.position)
	return Rect2(start, a.end.min(b.end) - start)


## Une zone en L garde deux rectangles. Une zone carrée est un seul
## rectangle, pas deux rangées qui se concurrencent lors du défilement.
static func _cover(cells: Array[Vector2i], visible_size: Vector2) -> Array[Rect2]:
	var occupied: Dictionary = {}
	for cell: Vector2i in cells:
		occupied[cell] = true
	var candidates: Array[Rect2i] = []
	for first: Vector2i in cells:
		var row_width := OrganicaGridLayout.MAX_SPAN
		for dy: int in range(OrganicaGridLayout.MAX_SPAN):
			var count := 0
			while count < row_width and occupied.has(first + Vector2i(count, dy)):
				count += 1
			row_width = count
			if row_width == 0:
				break
			candidates.append(Rect2i(first, Vector2i(row_width, dy + 1)))
	var output: Array[Rect2] = []
	var unit := OrganicaGridLayout.CELL_SIZE
	for candidate: Rect2i in candidates:
		var contained := false
		for other: Rect2i in candidates:
			if candidate != other and other.encloses(candidate):
				contained = true
				break
		if contained:
			continue
		var size := Vector2(candidate.size * unit) - visible_size
		if size.x >= 0.0 and size.y >= 0.0:
			output.append(Rect2(Vector2(candidate.position * unit) + visible_size * 0.5, size))
	return output
