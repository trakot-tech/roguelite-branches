extends SceneTree
## Only room/combat placement is staged. Door activation uses the real InputMap.
const SEED := 51803
var role := ""
var proof := ""
var steps: Array[Dictionary] = []
var index := 0
var state := 0
var start := 0
var limit := 0
var origin := -1
var target := -1
var staged_pos := Vector2.ZERO
var walk_start := Vector2.ZERO
var walk_entered := false
var gate: SectorGate
var source_version := -1
var menu_called := false
var heart := -1
var valve: Dictionary = {}
var shortcut: Dictionary = {}
var prior_count := -1
var rows: Array[Dictionary] = []

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb39-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb39-proof="):
			proof = arg.get_slice("=", 1)
	if role not in ["native", "legacy", "off"] or not proof.begins_with("/tmp/rb-cb39-") or OS.has_feature("web"):
		quit(2)
		return
	if role != "off":
		var dir := MainMenu.organica_block_save_dir() if role == "native" else "user://cb39_fixture_organica"
		var w := WorldState.new()
		w.world_seed = SEED
		if FileAccess.file_exists(SaveStore.world_path(dir)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK \
				or not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w.to_dict()}):
			_finish(false, "disposable seed could not be written")
			return
	limit = Time.get_ticks_msec() + 32000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() >= limit:
		return _finish(false, "deadline")
	var a := current_scene as TestArena
	if a == null:
		var menu := current_scene as MainMenu
		if role == "legacy" and menu != null and not menu_called:
			menu_called = true
			menu._launch({"mode":"solo", "dev":true, "organica_trial":true,
				"save_dir":"user://cb39_fixture", "biomes":true, "biome_rooms":true, "guide":false})
		return false
	var h := a.local_hero()
	if h == null:
		return false
	if role == "off":
		return _finish(a.encounter == SectorDefs.START and a.organica_block_mount == null and a.save_dir == "user://save" \
			and not FileAccess.file_exists(SaveStore.recovery_path(MainMenu.organica_block_save_dir())), "ordinary OFF")
	if steps.is_empty():
		if role == "legacy" and a.encounter == SectorDefs.START:
			if not _legacy_hall(a):
				return _finish(false, "historical Retenue progression fixture refused", {"sector":str(a.encounter), "seed":a.world.world_seed, "reason_detail":str(a.save_log)})
		if a.encounter != BiomeLayout.ORGANICA_WAITING or a.world.world_seed != SEED \
				or a._is_organica_block_trial() != (role == "native"):
			return _finish(false, "wrong seeded hall")
		var entry := a.gate_by_id(&"organica_entree")
		if entry == null:
			return _finish(false, "missing hall entrance")
		a._take_gate(entry) # setup; no assertion of input on this initial gate
		if a.organica == null:
			return _finish(false, "missing model")
		var data := a.organica.to_dict()
		for link: Dictionary in data["plan"]["links"]:
			if link["kind"] == &"shortcut" and shortcut.is_empty():
				shortcut = link.duplicate()
			if link["kind"] == &"valve":
				valve = link.duplicate()
		if shortcut.is_empty() or valve.is_empty():
			return _finish(false, "generated plan has no portal pair")
		var s1: int = shortcut["from"]
		var s2: int = shortcut["to"]
		var v1: int = valve["from"]
		var v2: int = valve["to"]
		for room: int in data["plan"]["rooms"].size():
			if room in [v1, v2] and a.organica.standing_heart(room) != &"":
				heart = room
				break
		if heart < 0:
			for room: int in data["plan"]["rooms"].size():
				if a.organica.standing_heart(room) != &"":
					heart = room
					break
		steps = [{"label":"shortcut_A_B", "from":s1, "to":s2}, {"label":"shortcut_B_A", "from":s2, "to":s1, "no_reload":true},
			{"label":"valve_wrong_before", "from":v2, "to":v1, "closed":true},
			{"label":"valve_forward", "from":v1, "to":v2}]
		if role == "native":
			steps.append({"label":"heart_defeat", "from":heart})
			steps.append({"label":"valve_contract_commit", "from":v1, "to":v2, "contraction":true})
			steps.append({"label":"valve_reverse", "from":v2, "to":v1, "no_reload":true})
			steps.append({"label":"valve_wrong_after", "from":v1, "to":v2, "closed":true, "no_reload":true})
		steps.append({"label":"exit", "from":int(data["plan"]["exit"]), "to":-1})
		return false
	if index >= steps.size():
		return _finish(true, "all expected portals")
	var action := steps[index]
	if state == 0:
		origin = action["from"]
		target = action.get("to", -1)
		if not action.get("no_reload", false):
			a.load_sector(_name(origin), "arrival")
		if a.encounter != _name(origin):
			return _finish(false, "could not stage source")
		h = a.local_hero()
		h.health.grant_invulnerability(10.0)
		h.use_device_input = true
		if action["label"] == "heart_defeat":
			return _damage_heart(a, h)
		gate = a.gate_by_id(_name(target) if target >= 0 else &"sortie")
		if action.get("closed", false):
			var closed: Array = a.organica.room_definition(origin).get("organica_closed_valves", [])
			if gate != null or closed.size() != 1:
				return _finish(false, "closed side does not have exactly one label and no trigger")
			var offset := a.organica_block_mount.stream.origin(origin) if a.organica_block_mount != null else Vector2.ZERO
			staged_pos = offset + closed[0]
		else:
			if gate == null or not gate.is_open or not gate.visible:
				return _finish(false, "expected open portal absent")
			staged_pos = Vector2(gate.rect().get_center().x, gate.rect().end.y)
		var walk_test: bool = action["label"] == "shortcut_A_B"
		h.global_position = staged_pos - Vector2(34.0 if walk_test else 0.0, 3.0)
		h.velocity = Vector2.ZERO
		source_version = a.sector_version
		start = Engine.get_physics_frames()
		state = 6 if walk_test else 1
		return false
	var ticks := Engine.get_physics_frames() - start
	var changed := a.sector_version != source_version or a.encounter != _name(origin)
	if state in [6, 7]:
		if changed:
			return _finish(false, "physical walking without interact activated a shortcut")
		if state == 6:
			if ticks < 10:
				return false
			if not h.is_on_floor() or gate.contains(h):
				return _finish(false, "walk control did not start outside trigger, grounded")
			walk_start = h.global_position
			walk_entered = false
			Input.action_press("move_right")
			start = Engine.get_physics_frames()
			state = 7
			return false
		walk_entered = walk_entered or gate.contains(h)
		if h.global_position.x <= staged_pos.x + 24.0 or gate.contains(h):
			if ticks > 30:
				return _finish(false, "walk control did not cross trigger region")
			return false
		Input.action_release("move_right")
		if not walk_entered or h.global_position.x - walk_start.x < 52.0 or gate.hold != 0.0:
			return _finish(false, "no physical pass through the trigger")
		rows.append({"portal":"walking_control", "travel":h.global_position.x - walk_start.x, "same_room":not changed, "hold":gate.hold})
		h.global_position = staged_pos - Vector2(0, 3)
		h.velocity = Vector2.ZERO
		start = Engine.get_physics_frames()
		state = 1
		return false
	if state == 1:
		if changed:
			return _finish(false, "no-action occupancy triggered portal")
		if ticks < 42:
			return false
		if not h.is_on_floor() or h.global_position.distance_to(staged_pos) > 3.0 or (gate != null and not gate.contains(h)):
			return _finish(false, "not standing on intended portal", {"foot": str(h.global_position), "target_foot": str(staged_pos)})
		if gate != null and gate.hold != 0:
			return _finish(false, "holding progress without action")
		Input.action_press("interact")
		start = Engine.get_physics_frames()
		state = 2 if not action.get("closed", false) else 5
		return false
	if state == 5:
		if changed:
			return _finish(false, "closed valve accepted true interact")
		if ticks < 45:
			return false
		rows.append({"portal":action["label"], "blocked_ticks":ticks, "from":origin, "to":target})
		_advance()
		return false
	if state == 2:
		if changed:
			return _finish(false, "partial action activated portal")
		if ticks < 18:
			return false
		if gate.hold < 0.30 or gate.hold > 0.70:
			return _finish(false, "partial action did not accumulate approximately half a hold", {"hold": gate.hold})
		Input.action_release("interact")
		start = Engine.get_physics_frames()
		state = 3
		return false
	if state == 3:
		if changed:
			return _finish(false, "release activated portal")
		if ticks < 4:
			return false
		if gate.hold != 0.0:
			return _finish(false, "release did not clear partial hold")
		Input.action_press("interact")
		start = Engine.get_physics_frames()
		state = 4
		return false
	if state == 4:
		if not changed:
			if ticks > 44:
				return _finish(false, "continuous input did not activate portal", {"last_hold": gate.hold if is_instance_valid(gate) else -1, "hint":a.gate_hint})
			return false
		Input.action_release("interact")
		var expected := _name(target) if target >= 0 else BiomeLayout.ORGANICA_WAITING
		if a.encounter != expected or ticks < 35 or ticks > 44:
			return _finish(false, "wrong destination or activation time", {"actual":str(a.encounter), "expected":str(expected), "ticks":ticks})
		if action.get("contraction", false):
			var data := a.organica.to_dict()
			var reversed := false
			for record: Dictionary in data["plan"]["links"]:
				if record["kind"] == &"valve":
					reversed = record["from"] == valve["to"] and record["to"] == valve["from"]
			if not reversed or a.organica.pending_contraction() != -1 or data["applied"].size() != prior_count + 1:
				return _finish(false, "gate did not commit actual contraction and reverse valve",
					{"reversed":reversed, "pending":a.organica.pending_contraction(), "prior":prior_count, "now":data["applied"].size()})
		if target < 0 and a.organica_block_mount != null:
			return _finish(false, "exit kept block mounted")
		rows.append({"portal":action["label"], "hold_ticks":ticks, "from":origin, "to":target,
			"result":str(a.encounter), "block":a.organica_block_mount != null,
			"run_live":a.expedition_live(), "biome":str(a.run.get("biome", ""))})
		_advance()
	return false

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

func _damage_heart(a: TestArena, h: Hero) -> bool:
	if a.organica_block_mount == null or heart < 0:
		return _finish(false, "actual contraction fixture lacks a block/heart")
	var zone := a.organica_block_mount.zone_actors(heart)
	var target_heart: OrganicaHeart
	for child: Node in zone.get_children():
		if child is OrganicaHeart and child.is_alive():
			target_heart = child
			break
	if not is_instance_valid(target_heart):
		return _finish(false, "no living heart at fixture source")
	prior_count = a.organica.to_dict()["applied"].size()
	var hp: int = target_heart.health.hp
	if not target_heart.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, hp * 10, &"cb39_qa"), h) \
			or target_heart.health.hp != 0 or a.organica.pending_contraction() != heart:
		return _finish(false, "real damage did not schedule contraction", {"heart":heart, "pending":a.organica.pending_contraction()})
	rows.append({"portal":"heart_defeat", "heart":heart, "hp_before":hp, "pending":a.organica.pending_contraction()})
	_advance()
	return false

func _advance() -> void:
	Input.action_release("interact")
	index += 1
	state = 0

func _name(room: int) -> StringName:
	return StringName("organica_%d" % room)

func _finish(ok: bool, why: String, more: Dictionary = {}) -> bool:
	Input.action_release("interact")
	Input.action_release("move_right")
	var result := {"role":role, "ok":ok, "reason":why, "rows":rows, "index":index, "stage":state, "origin":origin, "target":target}
	if index < steps.size():
		result["current"] = steps[index]["label"]
	result.merge(more, true)
	var file := FileAccess.open(proof.path_join(role + ".json"), FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(result))
		file.close()
	print("CB39 ", JSON.stringify(result))
	quit(0 if ok else 1)
	return true
