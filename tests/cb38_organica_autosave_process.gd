extends SceneTree
## No writes to the run by the test after creating its disposable world.
var stage := 0
var seed := 0
var folder := ""
var role := ""
var path := ""
var limit := 0
var step := 0
var origin := -1
var target := -1
var direction := 0.0
var start := Vector2.ZERO
var body_id := 0
var monster := -1
var signal_count := 0
var focus_frames := 0
var before := ""
var travel := 0.0
var before_death := ""
var target_rooms := 0
var facts: Dictionary = {}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb38-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb38-proof="):
			folder = arg.get_slice("=", 1)
		elif arg.begins_with("--cb38-seed="):
			seed = int(arg.get_slice("=", 1))
	if role not in ["write", "resume", "off"] or not folder.begins_with("/tmp/rb-cb38-") or OS.has_feature("web"):
		quit(2)
		return
	var cfg := MainMenu.organica_block_save_dir()
	path = SaveStore.recovery_path(cfg)
	if role == "write":
		var world := WorldState.new()
		world.world_seed = seed
		if FileAccess.file_exists(SaveStore.world_path(cfg)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cfg)) != OK \
				or not SaveStore.write(SaveStore.world_path(cfg), "monde", {"world": world.to_dict()}):
			_done(false, "disposable world could not be seeded")
			return
	elif role == "resume":
		var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(folder.path_join("ready.json")))
		if not data is Dictionary or data.get("seed", -1) != seed:
			_done(false, "missing writer evidence")
			return
		facts = data
		target = int(data["target"])
		monster = int(data["monster"])
		target_rooms = int(data["target_rooms"])
		before = FileAccess.get_sha256(path)
		var snap := _durable()
		if before != data["post_death_hash"] or int(snap.get("room", -1)) != target or not snap.get("chart", false) or snap.get("fate", "") != data["fate"]:
			_done(false, "killed process did not leave expected canonical checkpoint", {"durable": snap})
			return
	limit = Time.get_ticks_msec() + 18000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() >= limit:
		return _done(false, "deadline", {"stage": stage, "durable": _durable()})
	var a := current_scene as TestArena
	if a == null or a.local_hero() == null:
		return false
	var h := a.local_hero()
	if role == "off":
		return _done(a.encounter == SectorDefs.START and a.organica_block_mount == null and a.save_dir != MainMenu.organica_block_save_dir() and not FileAccess.file_exists(path),
			"ordinary OFF starts Refuge without touching trial", {"sector": str(a.encounter), "dir": a.save_dir})
	if role == "resume":
		if step == 0:
			step = Engine.get_physics_frames()
		if Engine.get_physics_frames() - step < 14:
			return false
		var m := a.organica_block_mount
		if not is_instance_valid(m):
			return _done(false, "resume did not mount native block")
		var feet := _durable_feet()
		var world_feet := m.stream.origin(target) + feet
		var durable_fate := StringName(facts["fate"])
		var chart: bool = a.organica.chart(OrganicaState.MAP_HOST_SLOT).get("rooms", {}).has(target)
		var live := _target_actor(m, monster)
		var pose_ok := feet.is_finite() and h.global_position.distance_to(world_feet) <= 3.0
		return _done(a.world.world_seed == seed and m.stream.focus() == target and m.stream.room_at(h.global_position + Vector2.UP * 2.0) == target
			and h.is_on_floor() and pose_ok and chart and a.organica.bestiary.fate(monster) == durable_fate and live == null,
			"fresh MainMenu reload after external SIGKILL", {"focus": m.stream.focus(), "chart": chart, "floor": h.is_on_floor(),
				"feet": str(h.global_position), "expected_feet": str(world_feet), "fate": str(a.organica.bestiary.fate(monster)), "live": live != null})
	return _write_case(a, h)

func _write_case(a: TestArena, h: Hero) -> bool:
	if stage == 0:
		if a.encounter != BiomeLayout.ORGANICA_WAITING or a.world.world_seed != seed:
			return _done(false, "wrong seeded hall")
		var gate := a.gate_by_id(&"organica_entree")
		if gate == null:
			return _done(false, "no native hall entry")
		a._take_gate(gate) # staging only, never counted as the seam
		stage = 1
		return false
	var m := a.organica_block_mount
	if not is_instance_valid(m):
		return _done(false, "native block absent")
	if stage == 1:
		target_rooms = OrganicaLayout.generate(m.model.run_seed())["rooms"].size()
		var chosen := _find_seam(a, m)
		if chosen.is_empty():
			return _done(false, "no eligible direct horizontal authored-room seam")
		origin = chosen["from"]
		target = chosen["to"]
		direction = chosen["direction"]
		a.load_sector(StringName("organica_%d" % origin), "arrival") # only staging before the tested movement
		h = a.local_hero()
		h.use_device_input = false
		h.health.grant_invulnerability(10.0)
		h.global_position = chosen["world"]
		h.velocity = Vector2.ZERO
		body_id = h.get_instance_id()
		step = Engine.get_physics_frames()
		stage = 2
		return false
	if stage == 2:
		if Engine.get_physics_frames() - step < 15:
			return false
		if m.stream.focus() != origin or not h.is_on_floor() or a.organica.chart(OrganicaState.MAP_HOST_SLOT)["rooms"].has(target):
			return _done(false, "fixture did not start physically grounded in source, target unseen", {"focus": m.stream.focus(), "floor": h.is_on_floor(), "target": target})
		start = h.global_position
		before = FileAccess.get_sha256(path)
		h.intent.move = direction
		stage = 3
		return false
	if stage == 3:
		if h.get_instance_id() != body_id:
			return _done(false, "body recreated during seam")
		if m.stream.focus() != target:
			return false
		focus_frames += 1
		if focus_frames < 9:
			return false
		h.intent.move = 0.0
		travel = (h.global_position.x - start.x) * direction
		var discovered: bool = a.organica.chart(OrganicaState.MAP_HOST_SLOT)["rooms"].has(target)
		if travel < 50.0 or not discovered or not h.is_on_floor():
			return _done(false, "no measured physical seam/discovery", {"travel": travel, "from": origin, "to": target, "floor": h.is_on_floor()})
		facts = {"from": origin, "target": target, "travel": travel, "direction": direction, "seed": seed,
			"start": str(start), "after": str(h.global_position), "target_rooms": target_rooms, "before_cross_hash": before}
		_mark("seam.json", facts)
		stage = 4
		return false
	if stage == 4:
		var persisted := _durable()
		if persisted.get("room", -1) != target or not persisted.get("chart", false):
			return false
		before_death = FileAccess.get_sha256(path)
		if before_death == before or before_death.is_empty():
			return _done(false, "crossing checkpoint is not a newer principal")
		var victim := _target_actor(m)
		if victim == null:
			return _done(false, "natural destination has no live beast")
		monster = victim.monster_id
		var before_hp := victim.health.hp
		victim.defeated.connect(func(_enemy: Enemy) -> void: signal_count += 1)
		var accepted := victim.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, before_hp * 10, &"cb38_qa"), h)
		var fate := a.organica.bestiary.fate(monster)
		if before_hp <= 0 or not accepted or victim.health.hp != 0 or signal_count != 1 or fate not in [OrganicaBestiary.DEAD, OrganicaBestiary.EATEN]:
			return _done(false, "canonical Enemy.receive_hit did not complete normal death", {"monster": monster, "hp": before_hp, "after": victim.health.hp, "fate": str(fate), "signals": signal_count})
		facts.merge({"before_death_hash": before_death, "monster": monster, "hp_before": before_hp, "hp_after": victim.health.hp,
			"death_signals": signal_count, "fate": str(fate)}, true)
		stage = 5
		return false
	if stage == 5:
		var saved := _durable()
		var hash := FileAccess.get_sha256(path)
		if saved.get("room", -1) != target or not saved.get("chart", false) or saved.get("fate", "") != facts["fate"] or hash == before_death:
			return false
		facts["post_death_hash"] = hash
		_mark("ready.json", facts)
		stage = 6 # wait for SIGKILL; never voluntarily quit or write
	return false

func _find_seam(a: TestArena, m: OrganicaBlockMount) -> Dictionary:
	for link: Dictionary in m.layout["links"]:
		var p: Array = link.get("path", [])
		if p.size() != 2 or p[0].y != p[1].y or absi(p[1].x - p[0].x) != 1:
			continue
		var src: int = link["from"]
		var dst: int = link["to"]
		if str(link["kind"]) in ["shortcut", "valve", "exit"] or src == dst or a.organica.chart(OrganicaState.MAP_HOST_SLOT)["rooms"].has(dst):
			continue
		var populated := false
		for id: int in a.organica.bestiary.ids():
			if a.organica.bestiary.room(id) == dst and a.organica.bestiary.fate(id) == OrganicaBestiary.ALIVE:
				populated = true
				break
		if not populated:
			continue
		var sign_x := float(p[1].x - p[0].x)
		return {"from": src, "to": dst, "direction": sign_x,
			"world": OrganicaGridTerrain.cell_origin(p[0]) + Vector2(448.0 if sign_x > 0 else 64.0, 157.0)}
	return {}

func _target_actor(m: OrganicaBlockMount, exact: int = -1) -> OrganicaBeast:
	var node := m.zone_actors(target)
	if node != null:
		for child: Node in node.get_children():
			if child is OrganicaBeast and child.is_alive() and child.monster_id > 0 and (exact < 0 or child.monster_id == exact):
				return child
	return null

func _snapshot() -> Dictionary:
	return SaveStore._read_one(path, "reprise")

func _durable() -> Dictionary:
	var snap := _snapshot()
	var codec := OrganicaBlockRecovery.inspect(snap, true, target_rooms)
	var slot: Dictionary = codec.get("slots", {}).get(NetSync.HOST_SLOT, {})
	var run: Dictionary = snap.get("run", {})
	var data: Variant = run.get(TestArena.ORGANICA_FIELD)
	var organica := OrganicaState.from_dict(data) if data is Dictionary else null
	return {"room": slot.get("room", -1), "chart": organica != null and organica.chart(OrganicaState.MAP_HOST_SLOT)["rooms"].has(target),
		"fate": str(organica.bestiary.fate(monster)) if organica != null and monster > 0 else ""}

func _durable_feet() -> Vector2:
	var codec := OrganicaBlockRecovery.inspect(_snapshot(), true, target_rooms)
	return codec.get("slots", {}).get(NetSync.HOST_SLOT, {}).get("feet", Vector2.INF)

func _mark(file: String, data: Dictionary) -> void:
	var temp := folder.path_join(file + ".tmp")
	var f := FileAccess.open(temp, FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()
		DirAccess.rename_absolute(temp, folder.path_join(file))

func _done(ok: bool, reason: String, more: Dictionary = {}) -> bool:
	var result := facts.duplicate()
	result.merge(more, true)
	result.merge({"ok": ok, "reason": reason, "seed": seed}, true)
	_mark(role + ".json", result)
	print("CB38 ", role, " ", JSON.stringify(result))
	quit(0 if ok else 1)
	return true
