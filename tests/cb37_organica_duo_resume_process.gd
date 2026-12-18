extends SceneTree
# CB37 recette isolée : vrai menu, vrai ENet, arrêt confirmé, puis deux nouveaux processus.
const HOST := NetSync.HOST_SLOT
const GUEST := NetSync.GUEST_SLOT
const POS_EPS := 3.0
var variant := "same"
var role := ""
var phase := ""
var out := ""
var began := 0
var stable := 0
var staged := false
var expected_sha := ""
var last := {}
var initial_rooms := {}
var previous := {}
var hops := 0
var trace_at := 0


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cb37-duo-role="):
			role = a.get_slice("=", 1)
		elif a.begins_with("--cb37-duo-variant="):
			variant = a.get_slice("=", 1)
		elif a.begins_with("--cb37-duo-phase="):
			phase = a.get_slice("=", 1)
		elif a.begins_with("--cb37-duo-out="):
			out = a.trim_prefix("--cb37-duo-out=")
		elif a.begins_with("--cb37-duo-sha="):
			expected_sha = a.get_slice("=", 1)
	if role not in ["host", "guest"] or phase not in ["first", "resume"] or out.is_empty() or OS.has_feature("web"):
		quit(2)
		return
	began = Time.get_ticks_msec()
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_dt: float) -> bool:
	if Time.get_ticks_msec() - began > 95000:
		return _finish(false, "timeout", last)
	var arena := current_scene as TestArena
	if arena == null:
		if current_scene is MainMenu and not MainMenu.last_message.is_empty():
			last["menu"] = MainMenu.last_message
		return false
	var net := arena.net
	if net == null:
		return false
	if role == "host" and net.is_host() and not FileAccess.file_exists(_path("host-ready")):
		_write("host-ready", {"s": String(arena.encounter), "p": arena.save_dir})
	if role == "host" and phase == "resume" and arena.save_dir.is_empty() and not arena.save_log.is_empty():
		var known_dir: String = _read("wanted").get("save_dir", "")
		var intended := SaveStore.read(SaveStore.recovery_path(known_dir), "reprise") if not known_dir.is_empty() else {}
		return _finish(false, "le vrai chargement a refusé la reprise", {"banner": arena.hud.banner,
			"alert": arena._save_alert, "save_log": arena.save_log,
			"header_room": arena.recovery_problem(intended) if not intended.is_empty() else "aucune reprise lue"})
	if role == "guest":
		net.use_device_input = false
	if Time.get_ticks_msec() >= trace_at:
		trace_at = Time.get_ticks_msec() + 700
		_write(role + "-live", {"peer": net._guest_peer, "gated": net._guest_gated(),
			"scene": String(arena.encounter), "slot": net.local_slot, "save_dir": arena.save_dir,
			"staged": staged, "stable": stable, "view": _view(arena)})
	if phase == "first" and role == "host" and not staged:
		if not net.guest_connected() or net._guest_gated() or arena.hero_for_slot(GUEST) == null:
			return false
		return _stage(arena)
	if phase == "first" and role == "guest" and FileAccess.file_exists(_path("host-quit")):
		# L'arrêt est celui de l'hôte. Le guest de phase 1 n'est pas réutilisé.
		return _finish(true, "arrêt de la première session demandé")
	var view := _view(arena)
	last = view
	if not view.get("ready", false):
		stable = 0
		return false
	if phase == "resume":
		var now_rooms: Dictionary = view.get("rooms", {})
		if not initial_rooms.is_empty() and now_rooms != initial_rooms:
			hops += 1
		initial_rooms = now_rooms
		var distance_ok := _expected_positions(view)
		if not distance_ok:
			stable = 0
			return false
	if not _both_on_ground(view):
		stable = 0
		return false
	if not previous.is_empty() and not _near(previous.get("positions", {}), view["positions"], 0.3):
		stable = 0
	previous = view
	stable += 1
	if stable < 18:
		return false
	_write(role + "-settled", view)
	if role == "guest":
		if phase == "resume" and FileAccess.file_exists(_path("host-result")):
			var host := _read("host-result")
			return _finish(host.get("ok", false), "vue invitée remise après reconnexion", view)
		return false
	var other := _read("guest-settled")
	if other.is_empty() or not _near(view["positions"], other.get("positions", {}), POS_EPS):
		return false
	if phase == "first":
		if arena.quit_effect() != &"checkpoint":
			return _finish(false, "la vraie fermeture ne promet pas de conserver le bloc", view)
		var same_room: bool = view["rooms"]["1"] == view["rooms"]["2"]
		if same_room != (variant == "same"):
			return _finish(false, "salles de préparation non attribuées par le véritable hôte", view)
		arena.request_quit()
		var confirm := arena.pause_menu._btn_b
		if not arena.pause_menu.confirming or not confirm.text.contains("Conserver le seuil"):
			return _finish(false, "la confirmation de sortie ne propose pas de conserver", view)
		_write("before", {"host": view, "guest": other})
		_write("host-quit", {"warning": arena.quit_warning(), "button": confirm.text, "save_dir": arena.save_dir})
		confirm.pressed.emit()
		return false
	var checkpoint := SaveStore.recovery_path(arena.save_dir)
	var sha := FileAccess.get_sha256(checkpoint)
	var snap := SaveStore.read(checkpoint, "reprise")
	var inspect := OrganicaBlockRecovery.inspect(snap, true, int(view["room_count"]))
	var axes: Dictionary = inspect.get("slots", {})
	var correct: bool = inspect.get("status", "") == "ok" and axes.size() == 2 and arena.recovered_from.has("sector")
	var saved_positions := {}
	for slot: int in [HOST, GUEST]:
		if not axes.has(slot):
			correct = false
			continue
		var mark: Dictionary = axes[slot]
		var position: Vector2 = arena.organica_block_mount.stream.origin(mark["room"]) + mark["feet"]
		saved_positions[str(slot)] = [position.x, position.y]
		correct = correct and view["rooms"][str(slot)] == mark["room"]
	var camera_ok := _cameras_personal(view, other)
	var pass_now: bool = correct and sha == expected_sha and not sha.is_empty() \
		and _near(saved_positions, view["positions"], POS_EPS) and hops <= 1 and camera_ok
	return _finish(pass_now, "positions durables, chambres et caméras concordantes" if pass_now else "reprise incohérente",
		{"host": view, "guest": other, "inspect": inspect.get("status"), "reason": inspect.get("reason"),
		 "saved_world": saved_positions, "no_write": sha == expected_sha, "oscillations": hops, "camera_personal": camera_ok})


func _stage(arena: TestArena) -> bool:
	arena.run["expedition"] = arena.world.expeditions_started
	arena.run["biome"] = String(WorldGraph.ORGANICA_ID)
	arena.run["boss_id"] = String(WorldGraph.FINAL_ID)
	arena.run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	arena.run[WorldGraph.FINAL_ACCESS] = true
	arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	arena.biome_run = true
	var flow := arena._new_final_flow()
	var end_id := arena._final_encounter_id(arena.run)
	if not flow.defeat_boss(end_id, true) or not flow.credit_reward(end_id):
		return _finish(false, "état de fin de la fixture non préparé")
	arena.run["final_flow"] = flow.to_dict()
	arena.load_sector(&"organica_0", "arrival")
	var mount := arena.organica_block_mount
	if not is_instance_valid(mount):
		return _finish(false, "le vrai bloc ne se monte pas", {"s": String(arena.encounter), "hint": arena.hud.banner})
	var anchor := mount.stream.origin(0)
	var a := mount.recovery_foot(0, anchor + Vector2(102, 160))
	var guest_room := 0
	if variant == "adjacent":
		for id: int in mount.zone_ids():
			if id != 0 and not mount.model.room_definition(id).is_empty():
				guest_room = id
				break
		if guest_room == 0:
			return _finish(false, "pas de voisine authentique dans la fenêtre résidente")
	var target_x := 406.0 if guest_room == 0 else 258.0
	var b := mount.recovery_foot(guest_room, mount.stream.origin(guest_room) + Vector2(target_x, 160), a)
	if not a.is_finite() or not b.is_finite() or a.distance_to(b) < 140:
		return _finish(false, "points sûrs distincts introuvables")
	for slot: int in [HOST, GUEST]:
		var h := arena.hero_for_slot(slot)
		h.global_position = a if slot == HOST else b
		h.velocity = Vector2.ZERO
		h.use_device_input = false
	staged = true
	print("CB37 STAGED ", a, " ", b, " room guest target=", guest_room)
	return false


func _view(arena: TestArena) -> Dictionary:
	var mount := arena.organica_block_mount
	var wire := arena.cb35c_recipe_wire()
	var result := {"s": String(arena.encounter), "hint": arena.hud.banner, "ready": false}
	if not is_instance_valid(mount):
		return result
	var p := {}
	var floors := {}
	var rooms := {}
	for slot: int in [HOST, GUEST]:
		var h := arena.hero_for_slot(slot)
		if h == null or h.absent:
			return result
		p[str(slot)] = [h.global_position.x, h.global_position.y]
		floors[str(slot)] = h.is_on_floor()
		rooms[str(slot)] = (arena._block_room_for_slot(slot) if role == "host" or slot == GUEST
			else mount.stream.room_at(h.global_position))
	var c := arena.camera.get_screen_center_position()
	result.merge({"positions": p, "floors": floors, "rooms": rooms, "focus": mount.stream.focus(),
		"camera": [c.x, c.y], "zoom": arena.camera.zoom.x, "ready": wire.get("ready", false)
			and (arena.net.guest_connected() if role == "host" else arena.net.local_slot == GUEST)
			and not arena.organica_split_active() and not arena.organica_mirror_active(),
		"room_count": (mount.model.to_dict()["plan"]["rooms"] as Array).size() if mount.model != null else 0,
		"wire_rev": wire.get("rev", -1), "snapshots": arena.net.snapshots_received, "local": arena.local_slot}, true)
	return result


func _both_on_ground(view: Dictionary) -> bool:
	var floors: Dictionary = view.get("floors", {})
	# Only locally simulated (or predicted) heroes report CharacterBody2D.is_on_floor().
	return floors.get("1", false) and floors.get("2", false) if role == "host" else floors.get("2", false)


func _expected_positions(view: Dictionary) -> bool:
	var authored := _read("wanted")
	return not authored.is_empty() and _near(authored.get("positions", {}), view.get("positions", {}), POS_EPS) \
		and int(view.get("wire_rev", -1)) >= 0


func _cameras_personal(h: Dictionary, g: Dictionary) -> bool:
	var a := _vec(h["camera"])
	var b := _vec(g["camera"])
	var p := _vec(h["positions"]["1"])
	var q := _vec(g["positions"]["2"])
	return h["zoom"] >= 2.0 and g["zoom"] >= 2.0 and a.distance_to(b) >= 80.0 \
		and a.distance_to(p) < a.distance_to(q) and b.distance_to(q) < b.distance_to(p)


func _near(a: Dictionary, b: Dictionary, eps: float) -> bool:
	return a.has("1") and a.has("2") and b.has("1") and b.has("2") \
		and _vec(a["1"]).distance_to(_vec(b["1"])) <= eps and _vec(a["2"]).distance_to(_vec(b["2"])) <= eps


func _vec(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1]))


func _path(key: String) -> String:
	return out.path_join(phase + "-" + key)


func _write(key: String, data: Dictionary) -> void:
	var p := _path(key)
	var tmp := p + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(tmp, p)


func _read(key: String) -> Dictionary:
	if not FileAccess.file_exists(_path(key)):
		return {}
	var any: Variant = JSON.parse_string(FileAccess.get_file_as_string(_path(key)))
	return any if any is Dictionary else {}


func _finish(ok: bool, why: String, result: Dictionary = {}) -> bool:
	_write(role + "-result", {"ok": ok, "why": why, "result": result})
	print("CB37 DUO ", role, " ", phase, " ", ok, " ", why, " ", JSON.stringify(result))
	quit(0 if ok else 1)
	return true
