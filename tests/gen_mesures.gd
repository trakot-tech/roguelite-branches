extends Node
## Banc privé des salles, partagé par Godot headless et l'export Chromium de mesure.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const TIMED_ARENA := preload("res://tests/gen_mesures_arena.gd")
const SEEDS: Array[int] = [1, 2, 3]
const ROOM_LIMIT := 120.0

## Dans une salle dont la sortie exige le nettoyage, rejoindre l'ennemi par le terrain
## quand HeroBot ne l'engage pas encore. Le combat et le ramassage restent ceux de HeroBot.
class PuitsBot extends HeroBot:
	func _navigate(delta: float) -> void:
		if nav_arena == null:
			return
		var gate := nav_arena.gate_by_id(nav_gate)
		if gate != null and not gate.is_open:
			var target := _nearest_enemy()
			if target != null:
				_go_to(target.global_position, delta)
				return
		super._navigate(delta)


static func itinerary(detour: bool) -> Array[StringName]:
	var rooms: Array[StringName] = [SectorDefs.START, BiomeLayout.ENTRY, BiomeLayout.CACHOT]
	if detour:
		rooms.append_array([BiomeLayout.RESERVE, BiomeLayout.CACHOT])
	rooms.append_array([BiomeLayout.DESCENTE, BiomeLayout.BOSS, BiomeLayout.EXIT, SectorDefs.START])
	return rooms


static func outside_boss(visits: Array[Dictionary]) -> float:
	var seconds := 0.0
	for visit: Dictionary in visits:
		if visit["room"] != SectorDefs.START and visit["room"] != BiomeLayout.BOSS:
			seconds += float(visit["seconds"])
	return seconds


func _ready() -> void:
	# La scène doit avoir fini d'entrer dans l'arbre avant d'y monter l'arène.
	await get_tree().process_frame
	if OS.has_feature("web"):
		await _web()
		return
	var path := "user://mesures_puits.md"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			path = arg.substr(6)
	var report := FileAccess.open(path, FileAccess.WRITE)
	if report == null:
		push_error("Rapport des Puits impossible à ouvrir.")
		get_tree().quit(1)
		return
	report.store_string("# Mesures des Puits\n\nTemps de jeu simulé en secondes. Hors boss exclut le Refuge et toute la visite de l’Antre. Les cas interrompus donnent un total partiel. Les transitions et la première résolution du graphe sont chronométrées en temps réel sur le runner. Les durées des bots ne prédisent pas celles des joueurs.\n\n")
	for detour: bool in [false, true]:
		for hero_id: StringName in [&"sabreur", &"mage"]:
			for seed_value: int in SEEDS:
				var dir := "user://mesures_puits_%d_%s_%d" % [Time.get_ticks_usec(), hero_id, seed_value]
				var result := await _run_case(dir, hero_id, seed_value, detour)
				_write_case(report, hero_id, seed_value, detour, result)
				report.flush()
				for file: String in DirAccess.get_files_at(dir):
					DirAccess.remove_absolute(dir.path_join(file))
				DirAccess.remove_absolute(dir)
	report.close()
	get_tree().quit()


func _spawn(dir: String, hero_id: StringName, seed_value: int, resume: bool) -> TestArena:
	if not resume:
		var world := WorldState.new()
		world.world_seed = seed_value
		if not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": world.to_dict()}):
			return null
	var arena := ARENA.instantiate() as TestArena
	if arena == null:
		return null
	arena.set_script(TIMED_ARENA)
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.auto_respawn = false
	arena.generated_routes = true
	arena.boss_seed = seed_value
	arena.net_config = {"save_dir": dir, "hero": hero_id, "recovery": "resume", "net_test": true}
	var h := arena.get_node_or_null("Hero") as Hero
	if h == null:
		arena.free()
		return null
	h.use_device_input = false
	add_child(arena)
	return arena


func _run_case(dir: String, hero_id: StringName, seed_value: int, detour: bool,
		web_checkpoint: bool = false) -> Dictionary:
	var visits: Array[Dictionary] = []
	var result := {"visits": visits, "issue": "terminé", "hp": 0, "gold": 0, "terrain": {}}
	var arena := _spawn(dir, hero_id, seed_value, false)
	if arena == null:
		result["issue"] = "initialisation impossible"
		return result
	var h := arena.local_hero()
	if h == null or h.health == null:
		result["issue"] = "héros indisponible"
	else:
		var rooms := itinerary(detour)
		for index: int in range(rooms.size() - 1):
			var visit := await _visit(arena, h, rooms[index + 1], seed_value)
			visits.append(visit)
			result["hp"] = visit["hp"]
			result["gold"] = visit["gold"]
			result["terrain"] = arena.run.get("puits_descent", result["terrain"])
			if visit["issue"] != "":
				result["issue"] = visit["issue"]
				break
			if web_checkpoint and index == 3:
				# Depuis la Réserve, la porte a sauvegardé l'arrivée au Cachot avec le coffre pris.
				var checkpoint := _state(arena)
				var passage: Dictionary = arena.get("passage")
				checkpoint["position"] = passage.get("arrival", [])
				result["checkpoint"] = checkpoint
				break
			if index == rooms.size() - 2 and not arena.world.prototype_content_end:
				result["issue"] = "retour sans fin de contenu"
	arena.queue_free()
	await get_tree().process_frame
	return result


func _visit(arena: TestArena, h: Hero, destination: StringName, seed_value: int) -> Dictionary:
	var room := arena.encounter
	var version := arena.sector_version
	var gate: SectorGate
	for candidate: SectorGate in arena.gates:
		if candidate.data.get("to") == destination:
			gate = candidate
			break
	var row := {"room": room, "seconds": 0.0, "hp": h.health.hp, "gold": int(arena.run.get("biome_gold", 0)),
		"ms": 0.0, "nav_ms": 0.0, "nav_hits": 0, "misses": 0, "issue": ""}
	if gate == null:
		row["issue"] = "porte introuvable vers %s" % destination
		return row
	var bot := PuitsBot.new()
	bot.hero = h
	bot.nav_arena = arena
	bot.noise_seed = seed_value
	bot.collect_rewards = room == BiomeLayout.RESERVE
	bot.set_plan([], gate.id())
	arena.set("passage", {})
	arena.add_child(bot)
	var ticks := 0
	var rate := Engine.physics_ticks_per_second
	while ticks < int(ROOM_LIMIT * rate) and arena.sector_version == version and not h.is_dead() \
			and (arena.get("passage") as Dictionary).get("ok", true):
		await get_tree().physics_frame
		ticks += 1
	row["seconds"] = float(ticks) / rate
	row["misses"] = bot.nav_misses.size()
	var action := bot.last_action
	bot.process_mode = Node.PROCESS_MODE_DISABLED
	bot.queue_free()
	var passage: Dictionary = arena.get("passage")
	row["hp"] = passage.get("hp", h.health.hp)
	row["gold"] = passage.get("gold", int(arena.run.get("biome_gold", 0)))
	row["ms"] = passage.get("ms", 0.0)
	row["nav_ms"] = passage.get("nav_ms", arena.get("nav_first_ms"))
	row["nav_hits"] = passage.get("nav_hits", arena.get("nav_hits"))
	if h.is_dead():
		row["issue"] = "héros à terre (%s)" % room
	elif passage.get("ok", true) == false:
		row["issue"] = "transition refusée depuis %s" % room
	elif arena.sector_version == version:
		row["issue"] = "délai dans %s vers %s (%s, %d ennemis, position %s)" % [
			room, destination, action, arena._remaining, h.global_position]
	elif arena.encounter != destination:
		row["issue"] = "arrivée inattendue %s (attendu %s)" % [arena.encounter, destination]
	elif room == BiomeLayout.RESERVE and not BiomeRoomState.read(arena.run, room).get("chest_taken", false):
		row["issue"] = "coffre de la Réserve manqué"
	return row


func _write_case(report: FileAccess, hero_id: StringName, seed_value: int, detour: bool, result: Dictionary) -> void:
	var visits: Array[Dictionary] = result["visits"]
	var terrain: Dictionary = result["terrain"]
	report.store_string("## %s · graine %d · %s\n\n" % [hero_id, seed_value, "détour" if detour else "direct"])
	report.store_string("**%s** · Hors boss %.2f s · %d PV · %d or · descente %s\n\n" % [
		result["issue"], outside_boss(visits), result["hp"], result["gold"],
		str(terrain.get("index", terrain.get("p", "non tirée")))])
	report.store_string("| Visite | Jeu (s) | PV | Or cumulé | Transition (ms) | Premier graphe (ms) | Réemplois du graphe | Mouvements ratés |\n|---|---:|---:|---:|---:|---:|---:|---:|\n")
	for v: Dictionary in visits:
		report.store_string("| %s | %.2f | %d | %d | %.2f | %.2f | %d | %d |\n" % [
			v["room"], v["seconds"], v["hp"], v["gold"], v["ms"], v["nav_ms"], v["nav_hits"], v["misses"]])
	report.store_string("\n")


func _state(arena: TestArena) -> Dictionary:
	var h := arena.local_hero()
	if h == null or h.health == null or h.data == null:
		return {}
	return {"room": String(arena.encounter), "entry": arena._room_entry, "seed": arena.world.world_seed,
		"hero": String(h.data.hero_id), "hp": h.health.hp, "gold": int(arena.run.get("biome_gold", 0)),
		"chest_taken": BiomeRoomState.read(arena.run, BiomeLayout.RESERVE).get("chest_taken", false),
		"visits": arena.run.get("rooms_visited", {}), "terrain": arena.run.get("puits_descent", {}),
		"position": [h.global_position.x, h.global_position.y]}


func _web() -> void:
	var dir := "user://mesures_puits_web"
	var outcome: Dictionary
	if not OS.is_userfs_persistent():
		outcome = {"issue": "stockage Web non persistant"}
	elif ParcoursWeb.url_param("reprise") == "1":
		var start := Time.get_ticks_usec()
		var arena := _spawn(dir, &"mage", SEEDS[0], true)
		if arena == null:
			outcome = {"issue": "initialisation de la reprise impossible"}
		else:
			outcome = {"issue": "reprise", "checkpoint": _state(arena),
				"restored": not arena.recovered_from.is_empty(), "ms": (Time.get_ticks_usec() - start) / 1000.0}
			arena.process_mode = Node.PROCESS_MODE_DISABLED
	else:
		outcome = await _run_case(dir, &"sabreur", SEEDS[0], true, true)
	JavaScriptBridge.eval("window.__mesures_puits = " + JSON.stringify(outcome), true)
