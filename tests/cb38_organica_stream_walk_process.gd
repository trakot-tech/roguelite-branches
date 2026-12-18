extends SceneTree
## Native block, real arena + walking inputs. Run using disposable XDG_DATA_HOME:
## godot --headless --path . --script res://tests/cb38_organica_stream_walk_process.gd -- --organica-bloc --cb38-stream-seed=1

var _seed := 0
var _stage := 0
var _limit := 0
var _trail: Array[int] = []
var _cells: Array[Vector2i] = []
var _expected: Array[int] = []
var _seen: Array[int] = []
var _last_bodies: Dictionary = {}
var _evictions: Dictionary = {}
var _reloaded: Dictionary = {}
var _retained := 0
var _body := -1
var _world: World2D
var _direction := 0.0
var _starting := Vector2.ZERO
var _final_x := 0.0
var _prev_x := 0.0
var _prev_frame := 0
var _travel := 0.0
var _settle := 0
var _turns := 0
var _corridors: Dictionary = {}
var _corridors_persisted := false
var _failure := ""


func _initialize() -> void:
	var has_seed := false
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--cb38-stream-seed=") and arg.get_slice("=", 1).is_valid_int():
			_seed = int(arg.get_slice("=", 1))
			has_seed = true
	var home := OS.get_environment("XDG_DATA_HOME")
	if not has_seed or not home.begins_with("/tmp/rb-cb38-stream-") or OS.has_feature("web") \
			or not OS.get_cmdline_user_args().has("--organica-bloc"):
		_finish(false, "disposable trial flags required")
		return
	var dir := MainMenu.organica_block_save_dir()
	var fresh := WorldState.new()
	fresh.world_seed = _seed
	if FileAccess.file_exists(SaveStore.world_path(dir)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK \
			or not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": fresh.to_dict()}):
		_finish(false, "cannot seed disposable world")
		return
	_limit = Time.get_ticks_msec() + 45000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > _limit:
		return _finish(false, "deadline")
	var arena := current_scene as TestArena
	if arena == null or arena.local_hero() == null:
		return false
	var hero := arena.local_hero()
	if _stage == 0:
		if arena.encounter != BiomeLayout.ORGANICA_WAITING or arena.world.world_seed != _seed:
			return _finish(false, "wrong seeded hall")
		var gate := arena.gate_by_id(&"organica_entree")
		if gate == null:
			return _finish(false, "native hall entry absent")
		arena._take_gate(gate) # staged trial entry; not counted as a physical seam
		_stage = 1
		return false
	var mount := arena.organica_block_mount
	if not is_instance_valid(mount):
		return _finish(false, "native block absent")
	if _stage == 1:
		if not _pick_itinerary(mount):
			return _finish(false, "no straight ordinary two-edge itinerary")
		arena.load_sector(StringName("organica_%d" % _trail[0]), "arrival")
		hero = arena.local_hero()
		hero.use_device_input = false
		hero.health.grant_invulnerability(40.0)
		# Only displacement imposed by the harness. From here the game moves
		# the same body using actual intents across a live streaming world.
		_starting = Vector2(_cells[0] * OrganicaGridLayout.CELL_SIZE) + Vector2(256, 160)
		_final_x = float(_cells[-1].x * OrganicaGridLayout.CELL_SIZE.x + 256)
		hero.global_position = _starting
		hero.velocity = Vector2.ZERO
		_prev_x = _starting.x
		_prev_frame = Engine.get_physics_frames()
		_body = hero.get_instance_id()
		_world = hero.get_world_2d()
		_expected.assign([_trail[0], _trail[1], _trail[2], _trail[1], _trail[0]])
		_direction = signf(_final_x - _starting.x)
		_settle = Engine.get_physics_frames()
		_stage = 2
		return false
	if Engine.get_physics_frames() - _settle < 6:
		return false
	if hero.get_instance_id() != _body or hero.get_world_2d() != _world or absf(hero.global_position.y - _starting.y) > 2.0:
		return _finish(false, "hero body, world or walking floor lost")
	if not _observe(arena, mount):
		return _finish(false, _failure)
	var x := hero.global_position.x
	var dx := absf(_prev_x - x)
	var tick := Engine.get_physics_frames()
	# _process peut observer plusieurs pas physiques lors d'un vrai chargement.
	var elapsed_steps := maxi(0, tick - _prev_frame)
	if dx > float(elapsed_steps) * hero.data.run_speed / float(Engine.physics_ticks_per_second) + 1.0:
		return _finish(false, "hero moved discontinuously: %.2f px over %d steps" % [dx, elapsed_steps])
	_travel += dx
	_prev_x = x
	_prev_frame = tick
	if _stage == 2:
		hero.intent.move = _direction
		if (_final_x - x) * _direction <= 0.0:
			_stage = 3
			_turns += 1
	elif _stage == 3:
		hero.intent.move = -_direction
		if (x - _starting.x) * _direction <= 0.0:
			hero.intent.move = 0.0
			var saved := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
			var durable: Dictionary = saved.get("run", {}).get(TestArena.BLOCK_MAP_FIELD, {}).get("slots", {}).get(1, {})
			_corridors_persisted = not _corridors.is_empty()
			for room: int in _corridors:
				_corridors_persisted = _corridors_persisted and durable.get(room, false) == true
				if not arena._block_seen_corridors.get(1, {}).has(room):
					return _finish(false, "corridor forgotten after walking back")
			return _finish(_seen == _expected and _retained >= 4 and _turns == 1 \
				and _evictions.has(_trail[0]) and _reloaded.has(_trail[0]) and hero.is_on_floor(),
				"native four-seam round trip")
	return false


func _pick_itinerary(mount: OrganicaBlockMount) -> bool:
	var index := OrganicaGridTerrain.compile(mount.layout)
	var owners: Dictionary = index["owners"]
	var openings: Dictionary = index["openings"]
	var candidates := owners.keys()
	candidates.sort()
	var best_rank := -1
	for at: Vector2i in candidates:
		var a: int = owners[at]
		if mount.layout["rooms"][a]["corridor"] or mount.stream.footprint(a).size() != 1:
			continue
		for d: Vector2i in [Vector2i.RIGHT, Vector2i.LEFT]:
			var middle := at + d
			var last := middle + d
			if not openings[at].has(d) or not openings[middle].has(d):
				continue
			var b: int = owners[middle]
			var c: int = owners[last]
			if a == b or a == c or b == c or a in mount.stream.zone_for(c):
				continue
			var rank: int = 2 if mount.layout["rooms"][c]["corridor"] else int(mount.layout["rooms"][b]["corridor"])
			if rank > best_rank:
				best_rank = rank
				_trail.assign([a, b, c])
				_cells.assign([at, middle, last])
	return best_rank >= 0


func _observe(arena: TestArena, mount: OrganicaBlockMount) -> bool:
	var focus := mount.stream.focus()
	if not _seen.is_empty() and _seen[-1] == focus:
		return true
	_seen.append(focus)
	if arena._block_room_for_slot(1) != focus or arena.encounter != StringName("organica_%d" % focus):
		_failure = "authoritative room and encounter disagree"
		return false
	if mount.layout["rooms"][focus]["corridor"]:
		if not arena._block_seen_corridors.get(1, {}).has(focus):
			_failure = "walked corridor absent from current map"
			return false
		_corridors[focus] = true
	if _seen.size() > _expected.size() or focus != _expected[_seen.size() - 1]:
		_failure = "unexpected physical focus"
		return false
	var after: Dictionary = {}
	var ids := mount.zone_ids()
	if ids != mount.stream.zone_for(focus):
		_failure = "wrong active residency"
		return false
	for id: int in ids:
		var node := mount.zone_node(id)
		var skin := mount.primary_skin(id)
		if not is_instance_valid(node) or not is_instance_valid(skin):
			_failure = "resident terrain absent"
			return false
		var bodies: Array[int] = []
		for child: Node in skin.get_children():
			if child is StaticBody2D:
				bodies.append(child.get_instance_id())
		if bodies.is_empty():
			_failure = "resident collision absent"
			return false
		var evidence := [node.get_instance_id(), skin.get_instance_id(), bodies]
		after[id] = evidence
		if _last_bodies.has(id):
			if evidence != _last_bodies[id]:
				_failure = "retained room rebuilt its physical terrain"
				return false
			_retained += 1
		elif _evictions.has(id):
			if evidence == _evictions[id]:
				_failure = "evicted room not rebuilt"
				return false
			_reloaded[id] = true
	for id: int in _last_bodies:
		if after.has(id):
			continue
		if is_instance_valid(mount.zone_node(id)):
			_failure = "evicted zone node still resident"
			return false
		_evictions[id] = _last_bodies[id]
	_last_bodies = after
	return true


func _finish(ok: bool, label: String) -> bool:
	print("CB38STREAM ", JSON.stringify({"ok": ok, "seed": _seed, "label": label, "stage": _stage,
		"trail": _trail, "seen": _seen, "retained": _retained, "evicted": _evictions.keys(),
		"reloaded": _reloaded.keys(), "travel_px": _travel,
		"corridors": _corridors.keys(), "corridors_persisted": _corridors_persisted}))
	quit(0 if ok else 1)
	return true
