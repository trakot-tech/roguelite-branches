extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const NEXT: StringName = &"puits_passage"
const BACK: StringName = &"puits_retour"
const DETOUR: StringName = &"puits_detour"
const SHORTCUT: StringName = BiomeLayout.SHORTCUT
const CRATE: Rect2 = Rect2(312, 302, 16, 18)

var t: Node


func run(runner: Node) -> void:
	t = runner
	var bestiary_was := Bestiary.enabled
	var error_was := SaveStore.last_error
	var warning_was := SaveStore.last_warning
	var builds_were := ReachSim.builds
	Bestiary.enabled = true
	await _expedition(&"mage", false)
	await _expedition(&"sabreur", true)
	_measure_axis(MapPool.identity(MapPool.load_def(&"a1", 0)))
	_measure_axis(SectorBuilder.puits_descent_fallback()["gen"])
	ReachSim.builds = builds_were
	Bestiary.enabled = bestiary_was
	SaveStore.last_error = error_was
	SaveStore.last_warning = warning_was


func _arena(dir: String, hero_id: StringName) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"save_dir": dir, "hero": hero_id, "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _expedition(hero_id: StringName, fallback: bool) -> void:
	var dir := "user://test_gen_retours_%d_%s" % [Time.get_ticks_usec(), hero_id]
	var arena := _arena(dir, hero_id)
	arena.run["puits_descent"] = SectorBuilder.puits_descent_fallback()["gen"] if fallback \
		else MapPool.identity(MapPool.load_def(&"a1", 0))
	if _cross(arena, &"exit_a", BiomeLayout.ENTRY) and _cross(arena, NEXT, BiomeLayout.CACHOT):
		if _reserve(arena) and _descent(arena, fallback):
			arena = await _resume_at_shortcut(arena, dir, hero_id)
			_after_resume(arena)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _cross(arena: TestArena, id: StringName, target: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	if gate == null or not gate.is_open or gate.data["to"] != target:
		t.check(false, "Retours Puits : passage %s → %s par %s disponible" % [arena.encounter, target, id])
		return false
	var foot := RunGraph.gate_foot(gate.data)
	var surfaces := RunGraph.surfaces(arena.sector_def())
	var support := RunGraph.surface_at(surfaces, foot, 0.1)
	t.check(support >= 0 and not surfaces[support]["hazard"],
		"Retours Puits : appui sûr au seuil de %s, dans %s" % [id, arena.encounter])
	var entry: String = gate.data["entry"]
	var previous := arena.sector_version
	arena.hero.global_position = foot
	arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == target and arena.sector_version == previous + 1
	t.check(arrived and (target == SectorDefs.START or arena._room_entry == entry)
		and arena.hero.global_position == arena.sector_def()["entries"].get(entry),
		"Retours Puits : traversée de %s et arrivée effective en %s (%s)" % [id, target, entry])
	return arrived


func _blocked(arena: TestArena, id: StringName) -> void:
	var gate := arena.gate_by_id(id)
	if gate == null:
		t.check(false, "Retours Puits : présence de la porte verrouillée " + String(id))
		return
	var before := arena.sector_version
	arena.hero.global_position = RunGraph.gate_foot(gate.data)
	arena._process_gates(SectorGate.HOLD_TIME)
	t.check(not gate.is_open and gate.hold == 0.0 and before == arena.sector_version,
		"Retours Puits : %s est infranchissable depuis %s" % [id, arena.encounter])


func _pedestal(arena: TestArena, kind: StringName) -> RewardPedestal:
	for child: Node in arena.actors.get_children():
		var p := child as RewardPedestal
		if p != null and p.offer_kind == kind and p.active and not p.is_taken:
			return p
	return null


func _reserve(arena: TestArena) -> bool:
	if not _cross(arena, BACK, BiomeLayout.ENTRY) or not _cross(arena, NEXT, BiomeLayout.CACHOT):
		return false
	# Correctif CI 47500009740 : la caisse n'était jamais brisée avant la vérification après reprise.
	var crate := _crate(arena)
	t.check(crate != null and crate.receive_impact(99)
		and CRATE in BiomeRoomState.read(arena.run, BiomeLayout.CACHOT).get("broken", []),
		"Retours Puits : la caisse brisée est notée dans l'état du cachot")
	if not _cross(arena, DETOUR, BiomeLayout.RESERVE):
		return false
	_blocked(arena, SHORTCUT)
	var chest := _pedestal(arena, &"coffre")
	t.check(chest != null, "Retours Puits : la réserve contient un coffre à la première visite")
	if chest == null:
		return false
	var permanent_gold: int = arena.profile.progress["gold"]
	arena.hero.global_position = chest.global_position
	arena.hero.intent.interact_held = true
	chest._physics_process(RewardPedestal.TAKE_TIME * 0.5)
	t.check(not chest.is_taken and arena.run.get("biome_gold", 0) == 0,
		"Retours Puits : un demi-maintien ne vide pas le coffre")
	chest._physics_process(RewardPedestal.TAKE_TIME * 0.5)
	chest._physics_process(RewardPedestal.TAKE_TIME)
	arena.hero.intent.interact_held = false
	t.check(chest.is_taken and arena.run.get("biome_gold") == TestArena.ROOM_CHEST_GOLD
		and arena.profile.progress["gold"] == permanent_gold,
		"Retours Puits : le coffre verse une seule fois son or temporaire")
	return _cross(arena, BACK, BiomeLayout.CACHOT)


func _crate(arena: TestArena) -> Breakable:
	for child: Node in arena.actors.get_children():
		var block := child as Breakable
		if block != null and block.rect == CRATE:
			return block
	return null


func _descent(arena: TestArena, fallback: bool) -> bool:
	if not _cross(arena, NEXT, BiomeLayout.DESCENTE):
		return false
	_blocked(arena, NEXT)
	var enemies := _counted_enemies(arena)
	t.check(enemies.size() == arena._remaining and enemies.size() >= (1 if fallback else 2),
		"Retours Puits : rencontre avec assez d’occupants pour vérifier le retour")
	if enemies.is_empty():
		return false
	var total := enemies.size()
	if total > 1:
		_kill(arena, enemies[0])
		var partial_gold: int = arena.run["biome_gold"]
		if not _cross(arena, BACK, BiomeLayout.CACHOT) or not _cross(arena, NEXT, BiomeLayout.DESCENTE):
			return false
		enemies = _counted_enemies(arena)
		t.check(enemies.size() == total - 1 and arena._remaining == total - 1
			and arena.run.get("biome_gold") == partial_gold and arena.run["corruption"] == 0,
			"Retours Puits : une élimination reste acquise, la rencontre partielle reste verrouillée")
		_blocked(arena, NEXT)
	for enemy: Enemy in enemies:
		_kill(arena, enemy)
	t.check(arena._remaining == 0 and arena.run["corruption"] == TestArena.RUN_CORRUPTION_STEP
		and arena.run["biome_gold"] > TestArena.ROOM_CHEST_GOLD,
		"Retours Puits : le premier nettoyage crédite l’or des combats et un seul palier de corruption")
	var upgrade := _pedestal(arena, &"upgrade")
	t.check(upgrade != null, "Retours Puits : le nettoyage offre une amélioration d’expédition")
	if upgrade != null:
		arena.hero.global_position = upgrade.global_position
		arena.hero.intent.interact_held = true
		upgrade._physics_process(RewardPedestal.TAKE_TIME)
		arena.hero.intent.interact_held = false
		t.check(upgrade.is_taken and arena.hero.run_upgrades == [upgrade.offer_id],
			"Retours Puits : l’amélioration choisie est appliquée avant le départ")
	return _cross(arena, NEXT, BiomeLayout.BOSS)


func _counted_enemies(arena: TestArena) -> Array[Enemy]:
	var enemies: Array[Enemy] = []
	for child: Node in arena.actors.get_children():
		if child is Enemy and child != arena.biome_miniboss and child.is_alive():
			enemies.append(child)
	return enemies


func _kill(arena: TestArena, enemy: Enemy) -> void:
	enemy.last_hit_by[arena.local_slot] = enemy._clock
	enemy._die()


func _resume_at_shortcut(arena: TestArena, dir: String, hero_id: StringName) -> TestArena:
	_blocked(arena, NEXT)
	arena.hero.health.hp = 41
	arena.hero.zone_cd.remaining = 1.25
	var gold: int = arena.run["biome_gold"]
	var upgrades: Array[StringName] = arena.hero.run_upgrades.duplicate()
	if not _cross(arena, SHORTCUT, BiomeLayout.RESERVE):
		return arena
	t.check(_pedestal(arena, &"coffre") == null and arena.run["biome_gold"] == gold,
		"Retours Puits : en arrivant de l’antre, le coffre vidé reste absent")
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var pin: Dictionary = snap.get("biome_layout", {})
	t.check(pin.get("version") == BiomeLayout.MERCHANT_VERSION and pin.get("room") == String(BiomeLayout.RESERVE)
		and pin.get("entry") == "from_antre" and arena.recovery_problem(snap) == "",
		"Retours Puits : checkpoint V6 de l’arrivée par le raccourci")
	if not snap.is_empty():
		var invalid := snap.duplicate(true)
		invalid["run"][BiomeRoomState.SHORTCUT_FIELD] = "ouvert"
		t.check("état de visite" in arena.recovery_problem(invalid),
			"Retours Puits : une valeur non booléenne du raccourci est rejetée")
	await t._cleanup(arena)
	var back := _arena(dir, hero_id)
	var saved := back.recovered_from
	t.check(back.encounter == BiomeLayout.RESERVE and saved.get("entry") == "from_antre"
		and back.hero.global_position == pin.get("arrival") and back.hero.health.hp == 41
		and is_equal_approx(back.hero.zone_cd.remaining, 1.25)
		and back.run.get("biome_gold") == gold and _pedestal(back, &"coffre") == null
		and not upgrades.is_empty() and back.hero.run_upgrades == upgrades,
		"Retours Puits : reprise du raccourci avec mêmes arrivée, PV, recharge, or et coffre vidé")
	return back


func _after_resume(arena: TestArena) -> void:
	if arena.encounter != BiomeLayout.RESERVE:
		return
	var gold: int = arena.run["biome_gold"]
	if not _cross(arena, BACK, BiomeLayout.CACHOT):
		return
	t.check(_crate(arena) == null, "Retours Puits : la caisse brisée reste absente après reprise")
	if not _cross(arena, NEXT, BiomeLayout.DESCENTE):
		return
	var offer := _pedestal(arena, &"bonus")
	t.check(_counted_enemies(arena).is_empty() and arena._remaining == 0
		and arena.gate_by_id(NEXT) != null and arena.gate_by_id(NEXT).is_open and arena.biome_miniboss == null
		and offer != null and arena.run["corruption"] == TestArena.RUN_CORRUPTION_STEP
		and arena.run["biome_gold"] == gold,
		"Retours Puits : descente nettoyée après reprise et offre intacte")
	if offer == null:
		return
	arena.hero.global_position = offer.global_position
	arena.hero.intent.interact_held = true
	offer._physics_process(RewardPedestal.TAKE_TIME)
	arena.hero.intent.interact_held = false
	var reward := offer.offer_id
	if not _cross(arena, NEXT, BiomeLayout.BOSS) or not _cross(arena, BACK, BiomeLayout.DESCENTE):
		return
	t.check(_pedestal(arena, &"bonus") == null and arena.hero.stat_relics.count(reward) == 1
		and arena.run["corruption"] == TestArena.RUN_CORRUPTION_STEP and arena.run["biome_gold"] == gold,
		"Retours Puits : un aller-retour ne recrée ni le butin pris, ni l’or, ni la corruption")
	if not _cross(arena, BACK, BiomeLayout.CACHOT) or not _cross(arena, DETOUR, BiomeLayout.RESERVE) 			or not _cross(arena, SHORTCUT, BiomeLayout.BOSS):
		return
	_blocked(arena, NEXT)
	var geolier := arena.tier_boss
	t.check(geolier != null and geolier.is_alive(), "Retours Puits : le raccourci ne contourne pas le Geôlier")
	if geolier == null:
		return
	geolier._die()
	if _cross(arena, NEXT, BiomeLayout.EXIT) and _cross(arena, BACK, BiomeLayout.BOSS):
		var key := _pedestal(arena, &"bonus")
		t.check(arena.tier_boss == null and arena._remaining == 0 and arena.gate_by_id(NEXT).is_open
			and key != null and key.offer_id == &"clef_du_geolier",
			"Retours Puits : Geôlier éliminé et clef non réclamée conservés en revenant de la sortie")


## Temps simulé hors combat. Les sauts sont rejoués aux vitesses des héros,
## la marche est estimée à vitesse nominale et chaque passage ajoute son maintien.
func _measure_axis(descent: Dictionary) -> void:
	var plan := BiomeLayout.build_puits(descent, true)
	t.check(not descent.is_empty() and BiomeLayout.validate(plan).is_empty()
		and plan["rooms"].has(BiomeLayout.RESERVE),
		"Retours Puits : axe et détour accessibles même sans utiliser le raccourci")
	var forward := [0.0, 0.0]
	var reverse := [0.0, 0.0]
	var axis: Array[StringName] = [BiomeLayout.ENTRY, BiomeLayout.CACHOT, BiomeLayout.DESCENTE, BiomeLayout.BOSS, BiomeLayout.EXIT]
	var reverse_entry: Array[String] = ["", "from_descente", "from_antre", "from_sortie", "arrival"]
	for i: int in axis.size():
		var def := BiomeLayout.room_def(axis[i], descent, true)
		if def.is_empty():
			t.check(false, "Retours Puits : terrain mesurable dans " + String(axis[i]))
			return
		var grid: TerrainGrid = def.get("nav_terrain", def["terrain"])
		var nav: Dictionary = MapPool.load_nav(BiomeLayout.descent_def(descent)) if axis[i] == BiomeLayout.DESCENTE else {}
		var sim: ReachSim = nav.get("sim")
		if sim == null:
			sim = ReachSim.new(grid)
			sim.build()
		var gates: Array = def["gates"]
		for h: int in 2:
			var data: HeroData = [TestArena.SABREUR, TestArena.MAGE][h]
			for backwards: bool in [false, true]:
				if backwards and i == 0:
					continue
				var entry: String = reverse_entry[i] if backwards else "arrival"
				var from: Vector2 = def["entries"][entry]
				var to := RunGraph.gate_foot(gates[1 if backwards else 0])
				var duration := _travel_time(sim, from, to, data.run_speed)
				t.check(duration > 0.0, "Retours Puits : %s parcourt %s en %s (%s)" % [
					data.display_name, axis[i], "retour" if backwards else "aller", descent.get("index", "repli")])
				var totals: Array = reverse if backwards else forward
				totals[h] += maxf(duration, 0.0)
	print("Retours Puits (%s), trajet hors combat [Sabreur, Mage] : aller %s s, retour %s s" %
		[descent.get("index", "repli"), forward, reverse])


func _travel_time(sim: ReachSim, from: Vector2, to: Vector2, speed: float) -> float:
	var start := sim.nearest_spot(from)
	var finish := sim.nearest_spot(to)
	if not sim.spots.has(start) or not sim.spots.has(finish) 			or not sim.grid.body_clear(from) or not sim.grid.body_clear(to):
		return -1.0
	var plan: Variant = sim.human_plan(start, finish)
	if plan == null:
		return -1.0
	var duration := SectorGate.HOLD_TIME
	var cursor: Vector2 = sim.spots[start]
	for step: Dictionary in plan:
		var takeoff: Vector2 = sim.spots[step["from"]]
		var edge: Dictionary = step["e"]
		var frames: Array[Vector2] = []
		var result := sim._sim(takeoff.x, takeoff.y, float(edge["vx0"]) * speed / sim.run_speed,
			edge["moves"], edge["hold"], edge["drop"], speed, frames)
		if result.w != 1.0 or sim.runs.get(sim.nearest_spot(Vector2(result.x, result.y)), -1) != sim.runs[edge["to"]]:
			return -1.0
		duration += absf(takeoff.x - cursor.x) / speed + frames.size() * ReachSim.DT
		cursor = Vector2(result.x, result.y)
	return duration + absf(to.x - cursor.x) / speed
