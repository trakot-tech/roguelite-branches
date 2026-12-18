class_name FumeeExport
extends Node

const P04_PREVIEW := preload("res://scripts/core/production04_preview.gd")
## Fumée des exports, activée explicitement depuis MainMenu.

const SETTLE_FRAMES: int = 180
const TIMEOUT_S: float = 90.0
const ROOM_LIMIT_S: float = 150.0
const FINAL_ROOM_LIMIT_S: float = 240.0

var arena: TestArena
var puits: Dictionary = {}
var _bot: HeroBot
var _path: Array[StringName] = []
var _step: int = 0
var _boss_defeated: bool = false
var _production04_defeated_id: String = ""
var _waiting_for_cave: bool = false
var _secret: Variant = null
var _frames: int = 0
var _room_frames: int = 0
var _t0: int = 0
var _memory_start: int = 0
var _memory_peak: int = 0
var _visits: Array[Dictionary] = []
var _recorded_visit: bool = false
var _done: bool = false
var _expedition: int = -1
var _final_combat_frames: int = -1
var _carton_seen: bool = false
var _carton_dismissed: bool = false

const FINAL_BIOMES: Array[String] = ["biome_puits", "biome_cretes", "biome_foret"]
const WORLD_TRANSITIONS: Dictionary = {
	BiomeLayout.EXIT: BiomeLayout.CRETES,
	BiomeLayout.CRETES_EXIT: BiomeLayout.FORET,
	BiomeLayout.FORET_EXIT: WorldGraph.FINAL_ID,
}


static func itinerary(detour: bool, cretes: bool = false, foret: bool = false) -> Array[StringName]:
	if foret:
		var forest_rooms: Array[StringName] = [SectorDefs.START, BiomeLayout.FORET_ENTRY,
			BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_BOSS]
		if detour:
			forest_rooms.append_array([BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_ROOTS,
				BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_BOSS])
		forest_rooms.append_array([BiomeLayout.FORET_EXIT, SectorDefs.START])
		return forest_rooms
	if cretes:
		var ridge_rooms: Array[StringName] = [SectorDefs.START, BiomeLayout.CRETES_ENTRY, BiomeLayout.CRETES_RAMPARTS]
		if detour:
			ridge_rooms.append_array([BiomeLayout.CRETES_CAVE, BiomeLayout.CRETES_RAMPARTS])
		ridge_rooms.append_array([BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS, BiomeLayout.CRETES_EXIT, SectorDefs.START])
		return ridge_rooms
	var rooms: Array[StringName] = [SectorDefs.START, BiomeLayout.ENTRY, BiomeLayout.CACHOT]
	if detour:
		rooms.append_array([BiomeLayout.RESERVE, BiomeLayout.CACHOT])
	rooms.append_array([BiomeLayout.DESCENTE, BiomeLayout.BOSS, BiomeLayout.EXIT, SectorDefs.START])
	return rooms


static func final_itinerary() -> Array[StringName]:
	var rooms := itinerary(false)
	rooms.pop_back()
	rooms.append_array(itinerary(false, true).slice(1, -1))
	rooms.append_array(itinerary(false, false, true).slice(1, -1))
	rooms.append_array([BiomeLayout.FINAL_ROOM, SectorDefs.START])
	return rooms


func _ready() -> void:
	_t0 = Time.get_ticks_msec()
	if puits.is_empty():
		print("FUMEE demarree : secteur demande %s" % arena.start_encounter)
		return
	_memory_start = _memory_bytes()
	_memory_peak = _memory_start
	arena.auto_respawn = false
	var hero := arena.local_hero()
	if not is_instance_valid(hero) or not arena.biome_rooms_enabled or arena.experimental_biomes \
			or (puits.get("cretes", false) and not arena.public_cretes_enabled()) \
			or (puits.get("foret", false) and not arena.public_foret_enabled()):
		_finish("arène solo publique ou héros indisponible")
		return
	if arena.world.world_seed != int(puits.get("seed", 51803)) or hero.data.hero_id != puits.get("hero", &"sabreur"):
		_finish("graine ou héros inattendu")
		return
	if puits.get("phase", "") == "resume":
		if arena.recovered_from.is_empty() or arena.encounter != BiomeLayout.CACHOT or arena._room_entry != "from_reserve":
			_finish("reprise attendue au retour de la Réserve (restaurée : %s)" % str(arena.recovered_from))
		else:
			_finish("", _checkpoint())
		return
	if puits.get("final", false) and not (arena.public_cretes_enabled() and arena.public_foret_enabled()
			and WorldGraph.final_enabled(arena.run)):
		_finish("Retenue indisponible pour cette nouvelle expédition")
		return
	_expedition = int(arena.run.get("expedition", -1))
	_begin_route(hero)
	arena.add_child.call_deferred(_bot)


func _begin_route(hero: Hero) -> void:
	var cretes: bool = puits.get("cretes", false)
	var foret: bool = puits.get("foret", false)
	var full: bool = puits.get("final", false)
	_path = final_itinerary() if full else itinerary(puits.get("detour", false), cretes, foret)
	_bot = HeroBot.new()
	_bot.hero = hero
	_bot.nav_arena = arena
	_bot.use_techniques = true
	_bot.collect_rewards = true
	_bot.approach_locked_gate_enemies = not puits.get("release", false)
	if cretes or foret or full:
		arena.smoke_gate_filter = _allows_gate
	arena.sector_travel_measured.connect(_on_travel)
	_plan_room()


func _allows_gate(id: StringName) -> bool:
	return not _done and is_instance_valid(_bot) and id == _bot.nav_gate


func _physics_process(_delta: float) -> void:
	if not puits.is_empty():
		_frames += 1
		_room_frames += 1
		if _frames % Engine.physics_ticks_per_second == 0:
			_memory_peak = maxi(_memory_peak, _memory_bytes())
		if not is_instance_valid(_bot) or not is_instance_valid(_bot.hero) or _bot.hero.is_dead():
			_finish("héros à terre ou indisponible")
		elif puits.get("final", false) and _path[_step] == BiomeLayout.FINAL_ROOM:
			_follow_final()
		elif not puits.get("release", false) and _seconds(_room_frames) >= ROOM_LIMIT_S:
			_finish("délai dans la salle")
		elif Time.get_ticks_msec() - _t0 > 420000 and puits.get("release", false):
			_finish("délai global de la fumée de publication")
		elif _waiting_for_cave and WorldGraph.has_secret_victory(arena.run, WorldGraph.CRETES_SECRET_BOSS):
			_waiting_for_cave = false
			_plan_room()
		return
	var hero: Hero = arena.local_hero()
	if is_instance_valid(hero) and arena.encounter == SectorDefs.START and not hero.is_dead():
		_frames += 1
		if _frames >= SETTLE_FRAMES:
			print("FUMEE OK : secteur=%s heros=%s pv=%d position=(%d,%d) terrain=%s images=%d" % [arena.encounter, hero.data.hero_id,
				hero.health.hp, hero.global_position.x, hero.global_position.y, "creuse" if arena.generated_routes else "classique", _frames])
			get_tree().quit(0)
		return
	if (Time.get_ticks_msec() - _t0) / 1000.0 > TIMEOUT_S:
		print("FUMEE ECHEC : refuge non atteint en %d s (secteur=%s, heros=%s)" % [int(TIMEOUT_S), arena.encounter, hero != null])
		get_tree().quit(1)


func _plan_room() -> void:
	var room := arena.encounter
	if room != _path[_step]:
		_finish("arrivée inattendue %s (attendu %s)" % [room, _path[_step]])
		return
	if room == BiomeLayout.CACHOT:
		_secret = is_instance_valid(arena.gate_by_id(BiomeLayout.SECRET_GATE))
		if _secret != BiomeLayout.has_secret(arena.world.world_seed):
			_finish("présence inattendue du passage secret")
			return
	if room == BiomeLayout.BOSS and (not is_instance_valid(arena.tier_boss) or not arena.tier_boss is Geolier):
		_finish("Geôlier absent")
		return
	if room == BiomeLayout.CRETES_CAVE and not WorldGraph.has_secret_victory(arena.run, WorldGraph.CRETES_SECRET_BOSS):
		for actor: Node in arena.actors.get_children():
			if is_instance_valid(actor) and actor is Beast and actor.species == &"mini_boss_puits":
				_waiting_for_cave = true
				_bot.set_plan([actor.global_position], &"")
				return
		_finish("gardien de la cave absent")
		return
	if room == BiomeLayout.CRETES_BOSS and not is_instance_valid(arena.tier_boss):
		_finish("Souverain absent")
		return
	if room == BiomeLayout.FORET_BOSS and not is_instance_valid(arena.tier_boss) \
			and arena.run.get("biome_boss_defeated", "") != "boss_esprit":
		_finish("Esprit absent")
		return
	if room == BiomeLayout.FORET_EXIT:
		_boss_defeated = arena.run.get("biome_boss_defeated", "") == "boss_esprit"
	elif room == BiomeLayout.EXIT:
		_production04_defeated_id = String(arena.run.get("biome_boss_defeated", ""))
		_boss_defeated = _production04_defeated_id == "boss_geolier"
	elif room == BiomeLayout.CRETES_EXIT:
		_boss_defeated = arena.run.get("biome_boss_defeated", "") == "boss_souverain"
		if not puits.get("final", false):
			_secret = arena.can_travel_world_map(BiomeLayout.PUITS)
			if _secret != puits.get("detour", false):
				_finish("liaison secrète vers les Puits inattendue à la sortie des Crêtes")
				return
	if puits.get("final", false):
		if WORLD_TRANSITIONS.has(room):
			if not _boss_defeated:
				_finish("victoire régionale manquante")
				return
			_bot.set_plan([], &"")
			_cross_world_map.call_deferred(WORLD_TRANSITIONS[room])
			return
		if room == BiomeLayout.FINAL_ROOM:
			if not is_instance_valid(arena.tier_boss) or not arena.tier_boss is BossVeilleur:
				_finish("Veilleur absent")
				return
			_bot.set_plan([Vector2(240, 280)], BiomeLayout.FINAL_EXIT)
			return
	var destination := _path[_step + 1]
	for gate: SectorGate in arena.gates:
		if gate.data.get("to", &"") == destination:
			_bot.set_plan([], gate.id())
			return
	_finish("porte introuvable vers %s" % destination)


func _cross_world_map(biome: StringName) -> void:
	if _done:
		return
	var travelled := arena.travel_world_map(biome)
	if not travelled and not _done:
		_finish("liaison de la carte refusée vers %s" % biome)


func _follow_final() -> void:
	if arena.encounter == SectorDefs.START:
		_record_visit(BiomeLayout.FINAL_ROOM, SectorDefs.START, arena._room_entry, null)
		var entries := arena.world.expedition_log
		var last: Dictionary = entries[-1] if not entries.is_empty() else {}
		var report: ExpeditionReport = arena.hud.report_panel
		if _carton_dismissed and _final_combat_frames > 0 and last.get("expedition", -2) == _expedition \
				and last.get("outcome", "") == WorldState.HAUTCREUX_TRAVERSE \
				and last.get("completed_biomes", []) == FINAL_BIOMES \
				and is_instance_valid(report) and report.visible and report.data.get("title", "") == "Hautcreux traversé":
			_finish("")
		else:
			_finish("retour sans carton passé ou bilan de l’expédition complète")
		return
	if _seconds(_room_frames) >= FINAL_ROOM_LIMIT_S:
		_finish("délai dans la Retenue")
		return
	if _final_combat_frames < 0 and (arena._final_pending or arena._final_confirmed(arena.run)):
		_final_combat_frames = _room_frames
	var carton: ExpeditionReport = arena.hud.final_carton
	if _carton_seen or not is_instance_valid(carton):
		return
	_carton_seen = true
	carton.closed.connect(func() -> void: _carton_dismissed = true, CONNECT_ONE_SHOT)
	# Exercer la validation du carton par le circuit d’entrée du jeu.
	if puits.get("hero", &"sabreur") == &"mage":
		var pad := InputEventJoypadButton.new()
		pad.button_index = JOY_BUTTON_A
		_press_carton.call_deferred(pad)
	else:
		var key := InputEventKey.new()
		key.physical_keycode = KEY_ENTER
		_press_carton.call_deferred(key)


func _press_carton(event: InputEvent) -> void:
	event.set("pressed", true)
	get_viewport().push_input(event)
	var released := event.duplicate() as InputEvent
	released.set("pressed", false)
	get_viewport().push_input(released)


func _on_travel(destination: StringName, entry: String, ok: bool, milliseconds: float) -> void:
	if _done:
		return
	var room := _path[_step]
	_record_visit(room, destination, entry, milliseconds)
	if not ok:
		_finish("transition refusée")
		return
	if puits.get("final", false) and int(arena.run.get("expedition", -2)) != _expedition:
		_finish("changement d’expédition en cours de parcours")
		return
	if room == BiomeLayout.RESERVE and not BiomeRoomState.read(arena.run, room).get("chest_taken", false):
		_finish("coffre de la Réserve manqué")
		return
	print("FUMEE PUITS : secteur=%s" % destination)
	_step += 1
	if _step == _path.size() - 1:
		var log_entries := arena.world.expedition_log
		if destination == SectorDefs.START and _boss_defeated and not log_entries.is_empty() \
				and log_entries[-1].get("outcome", "") == "fin_contenu":
			_finish("")
		else:
			_finish("retour sans bilan de victoire du boss")
		return
	if puits.get("phase", "") == "checkpoint" and destination == BiomeLayout.CACHOT and entry == "from_reserve":
		var checkpoint := _checkpoint()
		var saved := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
		var read_error := SaveStore.last_error
		if not read_error.is_empty() or not matches_reserve_checkpoint(saved, checkpoint):
			_finish("seuil du Cachot absent du fichier principal (%s / %s / %s)" %
				[saved.get("sector", ""), saved.get("entry", ""), read_error], checkpoint)
		else:
			_finish("", checkpoint)
		return
	_room_frames = 0
	_recorded_visit = false
	_plan_room()


func _checkpoint() -> Dictionary:
	var hero := arena.local_hero()
	return {"room": String(arena.encounter), "entry": arena._room_entry, "seed": arena.world.world_seed,
		"hero": String(hero.data.hero_id), "hp": hero.health.hp, "gold": arena.run.get("biome_gold", 0),
		"chest_taken": BiomeRoomState.read(arena.run, BiomeLayout.RESERVE).get("chest_taken", false),
		"terrain": arena.run.get("puits_descent", {}), "visits": arena.run.get("rooms_visited", {}),
		"position": [hero.position.x, hero.position.y]}


static func matches_reserve_checkpoint(saved: Dictionary, checkpoint: Dictionary) -> bool:
	var run: Dictionary = saved.get("run", {})
	var world: Dictionary = saved.get("world", {})
	var pin: Dictionary = saved.get("biome_layout", {})
	var heroes: Dictionary = saved.get("heroes", {})
	var host: Dictionary = heroes.get(NetSync.HOST_SLOT, {})
	var arrival: Vector2 = pin.get("arrival", Vector2.INF)
	return saved.get("sector", &"") == BiomeLayout.CACHOT and saved.get("entry", "") == "from_reserve" \
		and pin.get("room", "") == String(BiomeLayout.CACHOT) and pin.get("entry", "") == "from_reserve" \
		and world.get("world_seed", -1) == checkpoint.get("seed", -2) \
		and host.get("hero", "") == checkpoint.get("hero", "?") and host.get("hp", -1) == checkpoint.get("hp", -2) \
		and run.get("biome_gold", -1) == checkpoint.get("gold", -2) \
		and BiomeRoomState.read(run, BiomeLayout.RESERVE).get("chest_taken", false) \
		and run.get("puits_descent", {}) == checkpoint.get("terrain", {}) \
		and run.get("rooms_visited", {}) == checkpoint.get("visits", {}) \
		and [arrival.x, arrival.y] == checkpoint.get("position", [])


func _record_visit(room: StringName, destination: StringName, entry: String, milliseconds: Variant) -> void:
	var memory := _memory_bytes()
	_memory_peak = maxi(_memory_peak, memory)
	_visits.append({"room": room, "destination": destination, "entry": entry, "seconds": _seconds(_room_frames),
		"transition_ms": milliseconds, "memory_bytes": memory if memory > 0 else null,
		"nav_misses": _bot.nav_misses.size() if is_instance_valid(_bot) else 0})
	if is_instance_valid(_bot):
		_bot.nav_misses.clear()
	_recorded_visit = true


func _finish(issue: String, checkpoint: Dictionary = {}) -> void:
	_done = true
	var blockage := ""
	if issue != "":
		var action := _bot.last_action if is_instance_valid(_bot) else ""
		var hero := arena.local_hero()
		var position_text := str(hero.global_position) if is_instance_valid(hero) else "?"
		blockage = "%s (%s, %s, %d ennemis, position %s)" % [issue, arena.encounter, action, arena._remaining, position_text]
		if not _recorded_visit:
			_record_visit(arena.encounter, &"", "", null)
		# La salle source figure dans la dernière visite, même si une transition a déjà abouti.
		if not _visits.is_empty() and _visits[-1].get("room", &"") != arena.encounter:
			blockage += " depuis %s" % _visits[-1].get("room", "")
	set_physics_process(false)
	var result := {"ok": issue == "", "issue": blockage, "seed": puits.get("seed", 51803),
		"biome": "foret" if puits.get("foret", false) else ("cretes" if puits.get("cretes", false) else "puits"),
		"hero": puits.get("hero", &"sabreur"), "detour": puits.get("detour", false), "secret": _secret,
		"seconds": _seconds(_frames), "wall_seconds": (Time.get_ticks_msec() - _t0) / 1000.0,
		"memory_source": _memory_source(), "visits": _visits,
		"memory_start_bytes": _memory_start if _memory_start > 0 else null,
		"memory_peak_bytes": _memory_peak if _memory_peak > 0 else null,
		"checkpoint": checkpoint}
	if arena.production04_profile_active:
		result["profile_active"] = true
		result["profile_flags"] = P04_PREVIEW.applied_flags(arena)
		result["boss_id"] = _production04_defeated_id
		var log_entries := arena.world.expedition_log
		result["outcome"] = log_entries[-1].get("outcome", "") if not log_entries.is_empty() else ""
		if is_instance_valid(_bot):
			result["bot_actions"] = _bot.action_frames
	if puits.get("final", false):
		result["biome"] = "final"
		result["final_combat_seconds"] = _seconds(_final_combat_frames) if _final_combat_frames >= 0 else null
		result["carton_dismissed"] = _carton_dismissed
		# Aucun repositionnement forcé. Un blocage produit un échec, même avec des ratés de navigation.
		result["pilot_rescue_moves"] = 0
		result["robot_victory"] = issue == ""
	if issue != "" and arena.encounter == BiomeLayout.DESCENTE:
		result["terrain"] = arena.sector_def().get("room_terrain", {})
		result["physics_ticks_per_second"] = Engine.physics_ticks_per_second
		if is_instance_valid(_bot):
			result["bot_actions"] = _bot.action_frames
			result["nav_goal"] = str(_bot._steps_goal)
		var enemies: Array[Dictionary] = []
		for node: Node in get_tree().get_nodes_in_group(&"enemies"):
			if not is_instance_valid(node) or not node is Enemy:
				continue
			var enemy := node as Enemy
			if enemy.is_alive():
				enemies.append({"name": String(enemy.name), "position": str(enemy.global_position),
					"post": str(enemy.get_meta(TestArena.ROOM_POST, Vector2.INF))})
		result["enemies"] = enemies
	if OS.has_feature("web") and issue == "" and puits.get("phase", "") == "checkpoint":
		var path := SaveStore.recovery_path(arena.save_dir)
		result["storage"] = {"path": ProjectSettings.globalize_path(path), "sha256": FileAccess.get_sha256(path)}
	print("FUMEE PUITS JSON " + JSON.stringify(result))
	if OS.has_feature("web"):
		arena.set_deferred("process_mode", Node.PROCESS_MODE_DISABLED)
		JavaScriptBridge.eval("window.__fumee_puits = " + JSON.stringify(result), true)
	else:
		if issue == "":
			var boss_title := "Souverain" if puits.get("cretes", false) else "Geôlier"
			if puits.get("foret", false):
				boss_title = "Esprit"
			if puits.get("final", false):
				boss_title = "Veilleur"
			print("FUMEE PUITS OK : %s vaincu, retour au Refuge" % boss_title)
		else:
			print("FUMEE PUITS ECHEC : " + blockage)
		get_tree().quit(0 if issue == "" else 1)


static func _memory_bytes() -> int:
	if OS.has_feature("web"):
		var bytes: Variant = JavaScriptBridge.eval("Number(performance.memory?.usedJSHeapSize || 0)", true)
		return int(bytes) if bytes is float or bytes is int else 0
	if OS.get_name() == "Linux":
		var status := FileAccess.open("/proc/self/status", FileAccess.READ)
		if status != null:
			while not status.eof_reached():
				var line := status.get_line()
				if line.begins_with("VmRSS:"):
					return line.trim_prefix("VmRSS:").strip_edges().get_slice(" ", 0).to_int() * 1024
		return 0
	return OS.get_static_memory_usage()


static func _memory_source() -> String:
	if OS.has_feature("web"):
		return "javascript_heap"
	return "process_rss" if OS.get_name() == "Linux" else "godot_static"


static func _seconds(frames: int) -> float:
	return float(frames) / Engine.physics_ticks_per_second
