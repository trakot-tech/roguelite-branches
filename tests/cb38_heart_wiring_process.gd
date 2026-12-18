extends SceneTree
var stage := 0
var paused_at := 0
var seed := 0
var room := -1
var next := -1
var far := -1
var sign_x := 0.0
var start := Vector2.ZERO
var heart: OrganicaHeart
var original_heart := 0
var raw := 0
var expected := 0
var max_hp := 0
var limit := 0
var path := ""

func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--organica-bloc") or OS.has_feature("web") \
			or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/rb-cb38-"):
		quit(2)
		return
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--heart-seed="):
			seed = int(a.get_slice("=", 1))
	var dir := MainMenu.organica_block_save_dir()
	path = SaveStore.recovery_path(dir)
	var world := WorldState.new()
	world.world_seed = seed
	if FileAccess.file_exists(SaveStore.world_path(dir)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK \
			or not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": world.to_dict()}):
		_end(false, "disposable world")
		return
	limit = Time.get_ticks_msec() + 18000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")

func _process(_delta: float) -> bool:
	var a := current_scene as TestArena
	if Time.get_ticks_msec() >= limit:
		return _end(false, "deadline", {"stage": stage, "room": room, "next": next, "feet": str(a.local_hero().global_position) if a != null else "", "focus": a.organica_block_mount.stream.focus() if a != null and a.organica_block_mount != null else -1})
	if a == null or a.local_hero() == null:
		return false
	var h := a.local_hero()
	if stage == 0:
		var gate := a.gate_by_id(&"organica_entree")
		if gate == null:
			return _end(false, "missing staging hall gate")
		a._take_gate(gate) # staging only
		stage = 1
		return false
	var m := a.organica_block_mount
	if m == null:
		return _end(false, "no actual mount")
	if stage == 1:
		var candidate := _seam(a, m)
		if candidate.is_empty():
			return _end(false, "no reversible horizontal seam with a natural heart")
		room = candidate["from"]
		next = candidate["to"]
		sign_x = candidate["sign"]
		a.load_sector(StringName("organica_%d" % room), "arrival") # staging only
		h.use_device_input = false
		h.health.grant_invulnerability(INF)
		h.global_position = candidate["position"]
		h.velocity = Vector2.ZERO
		for i: int in m.layout["rooms"].size():
			if room not in m.stream.zone_for(i) and not m.model.room_definition(i).is_empty():
				far = i
				break
		heart = _find_heart(m, room)
		if heart == null:
			return _end(false, "authored room mounted no standing heart")
		original_heart = heart.get_instance_id()
		paused_at = Engine.get_physics_frames()
		stage = 2
		return false
	if stage == 2:
		if Engine.get_physics_frames() - paused_at < 15:
			return false
		if not h.is_on_floor() or m.stream.focus() != room:
			return _end(false, "staging feet not grounded in authored origin")
		max_hp = heart.health.max_hp
		heart.phase = Enemy.Phase.RECOVERY
		if not heart.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, 241, &"cb38_heart_wiring"), h):
			return _end(false, "normal heart damage refused")
		raw = heart.health.hp
		var lost := clampi(roundi(float(max_hp - raw) * OrganicaBestiary.WOUND_SCALE / max_hp), 0, OrganicaBestiary.WOUND_SCALE - 1) / 2
		expected = maxi(1, max_hp - roundi(float(max_hp) * lost / OrganicaBestiary.WOUND_SCALE))
		if raw <= 0 or raw >= expected or a.organica.heart_hp(room, max_hp) != max_hp or not a.write_recovery("arrival"):
			return _end(false, "before-departure checkpoint or damage")
		var disk := _snap()
		if disk.get(TestArena.BLOCK_ACTIVE_HEART_FIELD, {}).get("rooms", {}).get(room, 0) != raw \
				or a.organica.heart_hp(room, max_hp) != max_hp or heart.health.hp != raw:
			return _end(false, "inside-room checkpoint changed/omitted active raw HP", {"raw": raw, "snap": str(disk.get(TestArena.BLOCK_ACTIVE_HEART_FIELD))})
		start = h.global_position
		h.intent.move = sign_x
		stage = 3
		return false
	if stage == 3:
		if m.stream.focus() != next:
			return false
		if (h.global_position.x - start.x) * sign_x < 30.0:
			return _end(false, "seam without measured movement")
		if not is_instance_valid(heart) or heart.get_instance_id() != original_heart or heart.health.hp != expected \
				or a.organica.heart_hp(room, max_hp) != expected:
			return _end(false, "real departure failed immediate retained actor/model healing", {"raw": raw, "expected": expected, "model": a.organica.heart_hp(room, max_hp), "actor": heart.health.hp if is_instance_valid(heart) else -1})
		paused_at = Engine.get_physics_frames()
		stage = 4
		return false
	if stage == 4:
		if Engine.get_physics_frames() - paused_at < 8:
			return false
		h.intent.move = -sign_x
		stage = 5
		return false
	if stage == 5:
		if m.stream.focus() != room:
			return false
		h.intent.move = 0.0
		if heart.get_instance_id() != original_heart or heart.health.hp != expected or a.organica.heart_hp(room, max_hp) != expected:
			return _end(false, "physical return produced second heal or stale raw HP")
		if far < 0:
			return _end(true, "physical departure+return, no accessible eviction destination staged", _facts())
		a.load_sector(StringName("organica_%d" % far), "arrival") # eviction is separate, controlled staging
		if m.zone_node(room) != null:
			return _end(false, "staged distant focus did not evict source")
		a.load_sector(StringName("organica_%d" % room), "arrival")
		var again := _find_heart(m, room)
		return _end(again != null and again.get_instance_id() != original_heart and again.health.hp == expected,
			"physical seam out/back, plus controlled eviction/reload", _facts())
	return false

func _facts() -> Dictionary:
	return {"room": room, "next": next, "staged_eviction": far, "raw": raw, "heal_to": expected, "max": max_hp}

func _find_heart(m: OrganicaBlockMount, id: int) -> OrganicaHeart:
	for n: Node in m.zone_actors(id).get_children():
		if n is OrganicaHeart and n.is_alive():
			return n
	return null

func _seam(a: TestArena, m: OrganicaBlockMount) -> Dictionary:
	for link: Dictionary in m.layout["links"]:
		var p: Array = link.get("path", [])
		if p.size() != 2 or p[0].y != p[1].y or absi(p[1].x - p[0].x) != 1 or str(link["kind"]) in ["shortcut", "valve", "exit"]:
			continue
		var src: int = link["from"]
		var dst: int = link["to"]
		if m.model.standing_heart(src) == &"":
			var temp := src
			src = dst
			dst = temp
			p = [p[1], p[0]]
		if m.model.standing_heart(src) == &"" or src not in m.stream.zone_for(dst) or dst not in m.stream.zone_for(src):
			continue
		var x := float(p[1].x - p[0].x)
		return {"from": src, "to": dst, "sign": x,
			"position": OrganicaGridTerrain.cell_origin(p[0]) + Vector2(448.0 if x > 0 else 64.0, 157.0)}
	return {}

func _snap() -> Dictionary:
	return SaveStore._read_one(path, "reprise").get("run", {})

func _end(ok: bool, why: String, data: Dictionary = {}) -> bool:
	print("CB38_HEART ", JSON.stringify({"ok": ok, "why": why, "seed": seed, "data": data}))
	quit(0 if ok else 1)
	return true
