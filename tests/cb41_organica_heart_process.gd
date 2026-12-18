extends SceneTree
const SEED := 51803
var role := ""
var proof := ""
var info: Dictionary = {}
var menu_called := false
var arrival: Dictionary = {}
var expect_strong := true
var checkpoint_feet := Vector2.INF
var expected_room := -1
var return_start := Vector2.ZERO
var stage := 0
var paused_at := 0
var seed := SEED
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
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cb41-role="):
			role = a.get_slice("=", 1)
		elif a == "--cb41-baseline":
			expect_strong = false
		elif a.begins_with("--cb41-proof="):
			proof = a.get_slice("=", 1)
	if role not in ["write", "resume", "legacy", "off"] or not proof.begins_with("/tmp/rb-cb41-") \
			or OS.has_feature("web") or not OS.get_environment("XDG_DATA_HOME").begins_with(proof):
		quit(2)
		return
	var dir := MainMenu.organica_block_save_dir() if role != "off" else "user://cb41_fixture_organica"
	path = SaveStore.recovery_path(dir)
	if role in ["write", "off"]:
		var world := WorldState.new()
		world.world_seed = seed
		if FileAccess.file_exists(SaveStore.world_path(dir)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK \
				or not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": world.to_dict()}):
			_end(false, "disposable world")
			return
	else:
		var old: Variant = JSON.parse_string(FileAccess.get_file_as_string(proof.path_join("expected.json")))
		if not old is Dictionary:
			_end(false, "missing writer evidence")
			return
		arrival = old
		expected_room = int(old["room"])
		if role == "legacy":
			var snapshot := SaveStore._read_one(path, "reprise")
			var model: Dictionary = snapshot.get("run", {}).get(TestArena.ORGANICA_FIELD, {})
			if model.is_empty() or not model.get("heart_wounds", {}).is_empty() or snapshot.has("organica_block_position"):
				_end(false, "legacy clone is not a genuine healthy hall point")
				return
			model.erase("heart_wounds") # model compatibility fixture: old shape, healthy state
			if not SaveStore.write(path, "reprise", snapshot) or not SaveStore.write(path + ".bak", "reprise", snapshot):
				_end(false, "could not prepare prior schema in disposable clone")
				return
		else:
			var snap := SaveStore._read_one(path, "reprise")
			var run: Dictionary = snap.get("run", {})
			var active: Dictionary = run.get(TestArena.BLOCK_ACTIVE_HEART_FIELD, {}).get("rooms", {})
			var retained := OrganicaState.from_dict(run.get(TestArena.ORGANICA_FIELD, {}))
			var codec := OrganicaBlockRecovery.inspect(snap, true, int(arrival["room_count"]))
			var slot: Dictionary = codec.get("slots", {}).get(NetSync.HOST_SLOT, {})
			if active.get(expected_room, -1) != int(arrival["retained_hp"]) or slot.get("room", -1) != expected_room \
				or retained == null or retained.heart_hp(expected_room, int(arrival["max_hp"])) != int(arrival["retained_hp"]):
				_end(false, "actual pause checkpoint did not contain exact wound/safe room",
					{"hp_on_disk": active.get(expected_room, -1), "room": slot.get("room", -1)})
				return
			checkpoint_feet = slot.get("feet", Vector2.INF)
			info["local_feet_checked"] = str(checkpoint_feet)
			info["disk_sha256"] = FileAccess.get_sha256(path)
	limit = Time.get_ticks_msec() + 23000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")

func _process(_delta: float) -> bool:
	var a := current_scene as TestArena
	if Time.get_ticks_msec() >= limit:
		return _end(false, "deadline", {"stage": stage, "room": room, "next": next, "feet": str(a.local_hero().global_position) if a != null else "", "focus": a.organica_block_mount.stream.focus() if a != null and a.organica_block_mount != null else -1})
	if a == null:
		var menu := current_scene as MainMenu
		if role == "off" and menu != null and not menu_called:
			menu_called = true
			menu._launch({"mode":"solo","dev":true,"organica_trial":true,
				"save_dir":"user://cb41_fixture","biomes":true,"biome_rooms":true,"guide":false})
		return false
	if a.local_hero() == null:
		return false
	var h := a.local_hero()
	if role == "off":
		return _old_off(a, h)
	if role in ["resume", "legacy"]:
		return _reload(a, h)
	if stage == 0:
		var gate := a.gate_by_id(&"organica_entree")
		if gate == null:
			return _end(false, "missing staging hall gate")
		if a.encounter != BiomeLayout.ORGANICA_WAITING or not _copy(path, proof.path_join("healthy_hall.sav")):
			return _end(false, "real healthy hall checkpoint absent")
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
		var healthy := _scar(heart)
		if not _scar_ok(healthy, 0, expect_strong):
			return _end(false, "healthy heart has scars", healthy)
		info["healthy"] = healthy
		heart.phase = Enemy.Phase.RECOVERY
		if not heart.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, roundi(float(max_hp) * 0.84), &"cb41_heart_qa"), h):
			return _end(false, "normal heart damage refused")
		raw = heart.health.hp
		var lost := clampi(roundi(float(max_hp - raw) * OrganicaBestiary.WOUND_SCALE / max_hp), 0, OrganicaBestiary.WOUND_SCALE - 1) / 2
		expected = maxi(1, max_hp - roundi(float(max_hp) * lost / OrganicaBestiary.WOUND_SCALE))
		var hurt := _scar(heart)
		if raw <= 0 or raw >= expected or a.organica.heart_hp(room, max_hp) != max_hp or not _scar_ok(hurt, 3, expect_strong):
			return _end(false, "actual impact did not reach tier 3 without premature retained heal", hurt)
		info["raw"] = hurt
		start = h.global_position
		h.intent.move = sign_x
		stage = 3
		return false
	if stage == 3:
		if m.stream.focus() != next:
			return false
		var distance := (h.global_position.x - start.x) * sign_x
		info["departure_dx"] = distance
		if distance < 30.0:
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
		return_start = h.global_position
		h.intent.move = -sign_x
		stage = 5
		return false
	if stage == 5:
		if m.stream.focus() != room:
			return false
		h.intent.move = 0.0
		if heart.get_instance_id() != original_heart or heart.health.hp != expected or a.organica.heart_hp(room, max_hp) != expected:
			return _end(false, "physical return produced second heal or stale raw HP")
		var back := (return_start.x - h.global_position.x) * sign_x
		var kept := _scar(heart)
		if back < 30.0 or not _scar_ok(kept, 1, expect_strong) or not h.is_on_floor():
			return _end(false, "no physical return/standing terrain or retained single scar", {"dx":back, "scar":kept, "floor":h.is_on_floor()})
		info["return_dx"] = back
		info["retained"] = kept
		paused_at = Engine.get_physics_frames()
		stage = 6
		return false
	if stage == 6:
		if Engine.get_physics_frames() - paused_at < 8:
			return false
		info["room"] = room
		info["neighbor"] = next
		info["retained_hp"] = expected
		info["room_count"] = OrganicaLayout.generate(m.model.run_seed())["rooms"].size()
		info["world_feet"] = [h.global_position.x, h.global_position.y]
		info["max_hp"] = max_hp
		_write("expected.json", info)
		a.request_quit()
		if not a.pause_menu.visible or not a.pause_menu.confirming or a.quit_is_abandon():
			return _end(false, "actual pause checkpoint button absent")
		_write("confirmed.json", {"ok":true, "button":a.pause_menu._btn_b.text})
		stage = 7
		a.pause_menu._btn_b.pressed.emit()
	return false

func _reload(a: TestArena, h: Hero) -> bool:
	if role == "legacy" and stage == 0:
		if a.encounter != BiomeLayout.ORGANICA_WAITING or a.organica_block_mount != null:
			return _end(false, "old point did not restore the historical hall")
		var gate := a.gate_by_id(&"organica_entree")
		if gate == null:
			return _end(false, "old point lost hall entrance")
		a._take_gate(gate) # placement only, after independently verifying historical hall
		a.load_sector(StringName("organica_%d" % expected_room), "arrival")
		stage = 1
		return false
	var m := a.organica_block_mount
	if m == null or m.stream.focus() != expected_room:
		return _end(false, "new process not mounted in expected room")
	var alive := _find_heart(m, expected_room)
	if not is_instance_valid(alive):
		return _end(false, "new process absent standing heart")
	h.use_device_input = false
	h.health.grant_invulnerability(10.0)
	if stage < 2:
		paused_at = Engine.get_physics_frames()
		stage = 2
	if Engine.get_physics_frames() - paused_at < 14:
		return false
	var witness := _scar(alive)
	var expected_hp := int(arrival["retained_hp"]) if role == "resume" else alive.health.max_hp
	var spot: Array = arrival["world_feet"]
	var close := h.global_position.distance_to(Vector2(spot[0], spot[1])) <= 4.0
	var durable_spot := m.stream.origin(expected_room) + checkpoint_feet
	var durable_pose := close and h.global_position.distance_to(durable_spot) <= 3.0
	if role == "resume":
		info["world_feet_checkpoint"] = str(durable_spot)
	return _end(witness.get("hp") == expected_hp and _scar_ok(witness, 1 if role == "resume" else 0, expect_strong)
		and a.world.world_seed == seed and (role == "legacy" or (durable_pose and h.is_on_floor())),
		"fresh process recovered wound or intact historical heart", {"result":witness,"expected_hp":expected_hp,
			"room":m.stream.focus(),"position":str(h.global_position),"floor":h.is_on_floor(),"close":close,"proof":info})

func _old_off(a: TestArena, h: Hero) -> bool:
	if stage == 0:
		if not _legacy_hall(a):
			return _end(false, "classic native fixture failed canonical hall")
		var gate := a.gate_by_id(&"organica_entree")
		if gate == null:
			return _end(false, "missing actual classic Organica entrance")
		a._take_gate(gate)
		if a.organica == null:
			return _end(false, "classic world has no model")
		var plan: Dictionary = a.organica.to_dict()["plan"]
		for id: int in plan["rooms"].size():
			if a.organica.standing_heart(id) != &"":
				room = id
				break
		if room < 0:
			return _end(false, "classic world has no heart")
		a.load_sector(StringName("organica_%d" % room), "arrival")
		stage = 1
		return false
	if a._is_organica_block_trial() or a.organica_block_mount != null:
		return _end(false, "OFF classic mounted block")
	var old: OrganicaHeart
	for child: Node in a.actors.get_children():
		if child is OrganicaHeart and child.is_alive():
			old = child
			break
	if not is_instance_valid(old):
		return _end(false, "no genuine prior-mode living heart")
	var healthy := _scar(old)
	old.phase = Enemy.Phase.RECOVERY
	var accepted := old.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, roundi(float(old.health.max_hp) * 0.84), &"cb41_heart_qa"), h)
	var hurt := _scar(old)
	return _end(accepted and _scar_ok(healthy, 0, false) and _scar_ok(hurt, 3, false)
		and a.organica_block_mount == null, "classic OFF retained subtle scar behavior", {"healthy":healthy,"hurt":hurt,"room":room})

func _scar(c: OrganicaHeart) -> Dictionary:
	var strong: bool = c.get("block_visible_scars") == true
	var tier := OrganicaHeart.scar_tier(c.health.hp, c.health.max_hp)
	var shapes: Array = (c.get_script() as Script).get_script_constant_map().get("BLOCK_SCAR_SHAPES" if strong else "SCARS", [])
	var lengths: Array = []
	if c.is_alive() and tier <= shapes.size():
		for i: int in tier:
			if strong:
				lengths.append([shapes[i][0].size(), shapes[i][1].size()])
			else:
				lengths.append([shapes[i].size()])
	return {"hp":c.health.hp,"max":c.health.max_hp,"tier":tier,"strong":strong,"stroke_points":lengths}

func _scar_ok(witness: Dictionary, tier: int, strong: bool) -> bool:
	if witness.get("tier", -1) != tier or witness.get("strong", false) != strong:
		return false
	var lengths: Array = witness["stroke_points"]
	if lengths.size() != tier:
		return false
	for segments: Array in lengths:
		if segments != ([6,3] if strong else [3]):
			return false
	return true

func _copy(src: String, dest: String) -> bool:
	return FileAccess.file_exists(src) and DirAccess.copy_absolute(ProjectSettings.globalize_path(src), dest) == OK

func _write(name: String, data: Dictionary) -> void:
	var f := FileAccess.open(proof.path_join(name), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()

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

func _end(ok: bool, why: String, data: Dictionary = {}) -> bool:
	var result := {"ok":ok, "why":why, "seed":seed, "data":data, "role":role}
	_write(role + ".json", result)
	print("CB41_HEART ", JSON.stringify(result))
	quit(0 if ok else 1)
	return true

func _legacy_hall(a: TestArena) -> bool:
	# Bypass the long campaign, not its validation. Ordinary historical flow
	# uses a confirmed Retenue victory, never the isolated browser trial flag.
	var route := a.gate_by_id(&"exit_a")
	if route == null:
		return false
	a._take_gate(route)
	if not a.expedition_live():
		return false
	for key: String in [BiomeRoomState.FIELD, BiomeRoomState.SHORTCUT_FIELD,
		"rooms_visited", "room_rewards", "puits_descent", "puits_layout_version"]:
		a.run.erase(key)
	a.run["biome"] = String(WorldGraph.ORGANICA_ID)
	a.run["boss_id"] = String(WorldGraph.FINAL_ID)
	a.run["biome_boss_defeated"] = String(WorldGraph.FINAL_ID)
	a.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	a.run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	a.run[WorldGraph.FINAL_ACCESS] = true
	var flow := RunFlow.new()
	var id := a._final_encounter_id(a.run)
	if not flow.prepare() or not flow.explore() or not flow.enter_boss(WorldGraph.FINAL_ID, id) \
			or not flow.defeat_boss(id, true) or not flow.credit_reward(id):
		return false
	a.run["final_flow"] = flow.to_dict()
	return a._organica_waiting_valid(a.run) and a._travel_to_sector(BiomeLayout.ORGANICA_WAITING, "arrival")
