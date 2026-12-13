extends SceneTree
## Recette native; le menu, la confirmation et la reprise restent ceux du jeu.

const SAFE_DISTANCE := 42.0
const EPS := 3.0
const RECOVERY_READER := "res://scripts/run/organica_block_recovery.gd"

var role := ""
var root_dir := ""
var seed := 0
var shaft := false
var state := 0
var frame := 0
var limit := 0
var pose: Dictionary = {}
var checkpoint: Dictionary = {}
var expected: Dictionary = {}
var disk_path := ""
var actual_profile_path := ""
var legacy_hash := ""
var legacy_backup_hash := ""


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb37-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb37-proof="):
			root_dir = arg.get_slice("=", 1)
		elif arg.begins_with("--cb37-seed="):
			seed = int(arg.get_slice("=", 1))
		elif arg == "--cb37-upper-shaft":
			shaft = true
	if role not in ["write", "resume", "legacy", "off", "future"] or not root_dir.begins_with("/tmp/rb-cb37-") or OS.has_feature("web"):
		quit(2)
		return
	var cfg := MainMenu.organica_block_save_dir()
	disk_path = SaveStore.recovery_path(cfg)
	if role == "write":
		var path := SaveStore.world_path(cfg)
		if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(cfg)) != OK:
			_finish(false, "le monde d'essai doit être neuf")
			return
		var world := WorldState.new()
		world.world_seed = seed
		if not SaveStore.write(path, "monde", {"world": world.to_dict()}):
			_finish(false, "création du monde jetable impossible")
			return
	elif role in ["resume", "legacy", "future"]:
		expected = _read("expected.json")
		checkpoint = SaveStore._read_one(disk_path, "reprise")
		if role == "future":
			# Version future ordinaire, dans la copie jetable du profil déjà écrit.
			var extension: Variant = checkpoint.get("organica_block_position")
			if not extension is Dictionary:
				_finish(false, "aucun checkpoint moderne à copier")
				return
			extension["version"] = 999
			if not SaveStore.write(disk_path, "reprise", checkpoint) or not SaveStore.write(disk_path + ".bak", "reprise", checkpoint):
				_finish(false, "impossible de préparer le témoin de version future")
				return
		legacy_hash = FileAccess.get_sha256(disk_path)
		legacy_backup_hash = FileAccess.get_sha256(disk_path + ".bak")
	limit = Time.get_ticks_msec() + 26000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() >= limit:
		return _finish(false, "délai de recette dépassé", {"state": state, "pose": pose})
	var a := current_scene as TestArena
	if a == null:
		var menu := current_scene as MainMenu
		if role in ["legacy", "future"] and menu != null and menu._status != null and not menu._status.text.is_empty():
			var decoded := _decode(checkpoint, int(expected.get("rooms", -1)))
			var status: String = decoded.get("status", "")
			var supported: bool = status == ("blocked" if role == "future" else "legacy")
			var message := menu._status.text
			var visible := menu._status.is_visible_in_tree()
			var correct_message: bool = role == "legacy" or message == decoded.get("reason", "")
			return _finish(supported and correct_message and _legacy_unchanged() and visible,
				"reprise incompatible : refus explicite vers menu",
				{"message": message, "visible": visible, "screen": str(menu.current_screen()),
				"source_conservee": _legacy_unchanged(), "codec": status})
		return false
	var h := a.local_hero()
	if h == null:
		return false
	if role == "write":
		return _write_case(a, h)
	if role == "off":
		return _finish(not a._is_organica_block_trial() and a.organica_block_mount == null and a.save_dir != MainMenu.organica_block_save_dir(),
			"solo OFF : aucun montage ni accès à la reprise du bloc", {"sector": str(a.encounter), "dir": a.save_dir})
	if role == "legacy":
		var decoder := _decode(checkpoint, int(expected.get("rooms", -1)))
		return _finish(decoder.get("status", "") in ["legacy", "helper_absent"] and not checkpoint.has("organica_block_position") and _legacy_unchanged()
			and a.encounter == BiomeLayout.ORGANICA_WAITING and a.organica_block_mount == null,
			"ancienne reprise : hall classique sans réécriture à l'ouverture",
			{"sector": str(a.encounter), "decoder": str(decoder.get("status", "")), "source_conservee": _legacy_unchanged()})
	if role == "future":
		if state == 0:
			state = 1
			frame = Engine.get_physics_frames()
			return false
		if Engine.get_physics_frames() - frame < 20:
			return false
		return _finish(false, "version future ouverte au lieu de rester préservée")
	return _resume_case(a, h)


func _write_case(a: TestArena, h: Hero) -> bool:
	if state == 0:
		if not a._is_organica_block_trial() or a.encounter != BiomeLayout.ORGANICA_WAITING or a.world.world_seed != seed:
			return _finish(false, "le lancement solo natif ne part pas au hall de la bonne graine")
		if not _copy(disk_path, root_dir.path_join("legacy.sav")):
			return _finish(false, "ancien seuil nominal absent au hall")
		_copy(disk_path + ".bak", root_dir.path_join("legacy.sav.bak"))
		var enter := a.gate_by_id(&"organica_entree")
		if enter == null:
			return _finish(false, "porte d'entrée absente du vrai hall")
		a._take_gate(enter) # mise en place, pas assertion de traversée au bouton
		state = 1
		return false
	var mount := a.organica_block_mount
	if not is_instance_valid(mount):
		return _finish(false, "bloc non monté après la vraie entrée")
	if state == 1:
		pose = _choose(a, shaft)
		if pose.is_empty():
			return _finish(false, "aucun appui du type demandé dans le plan réel", {"shaft": shaft})
		var target := StringName("organica_%d" % int(pose["room"]))
		a.load_sector(target, "arrival") # fixture de position uniquement
		if not is_instance_valid(a.organica_block_mount) or a.organica_block_mount.stream.focus() != pose["room"]:
			return _finish(false, "la salle de préparation n'a pas été montée")
		h = a.local_hero()
		h.use_device_input = false
		h.health.grant_invulnerability(10.0)
		h.global_position = pose["world"] - Vector2(0, 3.0)
		h.velocity = Vector2.ZERO
		actual_profile_path = a.profile_path
		state = 2
		frame = Engine.get_physics_frames()
		return false
	if state == 2:
		if Engine.get_physics_frames() - frame < 14:
			return false
		var p := h.global_position
		var room_count: int = OrganicaLayout.generate(mount.model.run_seed())["rooms"].size()
		if not h.is_on_floor() or p.distance_to(pose["world"]) > EPS or not _no_enemy(mount, pose["room"], p):
			return _finish(false, "la pose n'est pas sûre dans la physique réelle",
				{"room": pose["room"], "foot": str(p), "target": str(pose["world"]), "floor": h.is_on_floor()})
		var room_origin := mount.stream.origin(pose["room"])
		expected = {"room": pose["room"], "rooms": room_count, "world": [p.x, p.y],
			"local": [p.x - room_origin.x, p.y - room_origin.y], "shaft": shaft, "seed": seed,
			"profile_hash": FileAccess.get_sha256(actual_profile_path)}
		_mark("expected.json", expected)
		a.request_quit()
		if not a.pause_menu.visible or not a.pause_menu.confirming or a.quit_is_abandon():
			return _finish(false, "fermeture non présentée comme une reprise")
		state = 3
		_mark("confirmed.json", {"ok": true, "effect": str(a.quit_effect()), "label": a.pause_menu._btn_b.text})
		a.pause_menu._btn_b.pressed.emit() # vrai bouton de confirmation ; le jeu termine le processus
	return false


func _choose(a: TestArena, upper: bool) -> Dictionary:
	var mount := a.organica_block_mount
	var layout := mount.layout
	var index := OrganicaGridTerrain.compile(layout)
	var focus := mount.stream.focus()
	var cells: Array[Vector2i] = []
	if upper:
		for seam: Dictionary in index.get("seams", []):
			var x: Vector2i = seam["a"]
			var y: Vector2i = seam["b"]
			if x.x == y.x and x.y != y.y:
				var top := x if x.y < y.y else y
				if not cells.has(top):
					cells.append(top)
	else:
		for rec: Dictionary in layout["rooms"]:
			if rec["id"] != focus and not rec["corridor"]:
				cells.append(rec["cells"][0])
	var answer: Dictionary = {}
	for cell: Vector2i in cells:
		var id: int = index["owners"][cell]
		var def := mount.model.room_definition(id)
		if def.is_empty():
			continue
		var variant := int(def.get("room_terrain", {}).get("passage", 0))
		var grid: TerrainGrid = OrganicaGridTerrain.cell_grid(index, cell, variant)
		if grid == null:
			continue
		for point: Vector2 in grid.standing_spots():
			if upper:
				var at := grid.to_cell(point + Vector2(0, 0.1))
				if at.x < OrganicaGridTerrain.SHAFT_LEFT or at.x >= OrganicaGridTerrain.SHAFT_RIGHT 						or at.y != OrganicaGridTerrain.UPPER_PLATFORMS[0] or grid.get_cell(at.x, at.y) != TerrainGrid.ONE_WAY:
					continue
			elif absf(point.y - OrganicaGridTerrain.SAFE_FEET.y) > 0.1 or point.x < 140 or point.x > 340:
				continue
			var world := OrganicaGridTerrain.cell_origin(cell) + point
			answer = {"room": id, "world": world, "cell": cell}
			return answer
	return answer


func _resume_case(a: TestArena, h: Hero) -> bool:
	if state == 0:
		state = 1
		frame = Engine.get_physics_frames()
	if Engine.get_physics_frames() - frame < 14:
		return false
	var mount := a.organica_block_mount
	var actual := h.global_position
	var codec := _decode(checkpoint, int(expected.get("rooms", -1)))
	var slots: Dictionary = codec.get("slots", {})
	var host: Dictionary = slots.get(NetSync.HOST_SLOT, {})
	var encoded: Variant = host.get("feet")
	var room := int(expected.get("room", -1))
	var profile := FileAccess.get_sha256(a.profile_path)
	var valid: bool = (codec.get("status", "") == "ok" and _decode(checkpoint, int(expected.get("rooms", -1)), false).get("status", "") == "blocked" and host.get("room", -2) == room
		and encoded is Vector2 and encoded.distance_to(_vec(expected.get("local", []))) <= EPS
		and is_instance_valid(mount) and mount.stream.focus() == room and h.is_on_floor()
		and actual.distance_to(_vec(expected.get("world", []))) <= EPS
		and mount.stream.room_at(actual + Vector2(0, -2)) == room and _no_enemy(mount, room, actual)
		and a.world.world_seed == int(expected.get("seed", -1))
		and profile == expected.get("profile_hash", "invalid"))
	return _finish(valid, "reprise après vrai Quitter au même appui au sol",
		{"codec": str(codec.get("status", "")), "focus": mount.stream.focus() if is_instance_valid(mount) else -1,
		"room": room, "actual": str(actual), "encoded": str(encoded), "expected": expected,
		"floor": h.is_on_floor(), "profile_unchanged": profile == expected.get("profile_hash", "invalid")})


func _decode(snap: Dictionary, room_count: int, enabled: bool = true) -> Dictionary:
	if not ResourceLoader.exists(RECOVERY_READER):
		return {"status": "helper_absent"}
	var reader: Script = load(RECOVERY_READER)
	if reader == null or not reader.has_method("inspect"):
		return {"status": "helper_absent"}
	var decoded: Variant = reader.call("inspect", snap, enabled, room_count)
	return decoded if decoded is Dictionary else {}


func _no_enemy(mount: OrganicaBlockMount, room: int, p: Vector2) -> bool:
	var actors := mount.zone_actors(room)
	if actors == null:
		return false
	for node: Node in actors.get_children():
		if node is Enemy and node.is_alive() and node.global_position.distance_to(p) < SAFE_DISTANCE:
			return false
	return true


func _legacy_unchanged() -> bool:
	return (not legacy_hash.is_empty() and FileAccess.get_sha256(disk_path) == legacy_hash
		and FileAccess.get_sha256(disk_path + ".bak") == legacy_backup_hash)


func _vec(pair: Array) -> Vector2:
	return Vector2(float(pair[0]), float(pair[1])) if pair.size() == 2 else Vector2.INF


func _copy(src: String, dest: String) -> bool:
	return FileAccess.file_exists(src) and DirAccess.copy_absolute(ProjectSettings.globalize_path(src), dest) == OK


func _read(name: String) -> Dictionary:
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(root_dir.path_join(name)))
	return value if value is Dictionary else {}


func _mark(name: String, data: Dictionary) -> void:
	var f := FileAccess.open(root_dir.path_join(name), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify(data))
		f.close()


func _finish(ok: bool, why: String, facts: Dictionary = {}) -> bool:
	var result := {"ok": ok, "reason": why, "facts": facts}
	_mark(role + ".json", result)
	print("CB37 ", role, " ", JSON.stringify(result))
	quit(0 if ok else 1)
	return true
