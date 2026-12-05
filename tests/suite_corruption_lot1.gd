extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const NEXT: StringName = &"puits_passage"
const BACK: StringName = &"puits_retour"

var t: Node


func run(runner: Node) -> void:
	t = runner
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	var builds_before := ReachSim.builds
	var dir := "user://test_corruption_lot1_%d" % Time.get_ticks_usec()
	var arena := _open(dir)
	t.check(arena.biome_run and arena.run.get("corruption", -1) == 0, "Corruption : départ à zéro")
	if _cross(arena, &"exit_a", BiomeLayout.ENTRY) \
			and _cross(arena, NEXT, BiomeLayout.CACHOT) \
			and _cross(arena, NEXT, BiomeLayout.DESCENTE):
		arena = await _check_descent(arena, dir)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before
	ReachSim.builds = builds_before


func _open(dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"save_dir": dir, "hero": &"mage", "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _cross(arena: TestArena, id: StringName, target: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	if gate != null and gate.is_open:
		arena._take_gate(gate)
	var arrived := arena.encounter == target
	t.check(arrived, "Corruption : accès à %s" % target)
	return arrived


func _clear(arena: TestArena) -> void:
	t.check(arena._remaining > 0, "Corruption : combat de route présent")
	for node: Node in arena.actors.get_children():
		var enemy := node as Enemy
		if enemy != null and enemy != arena.biome_miniboss:
			enemy._die()


func _check_descent(arena: TestArena, dir: String) -> TestArena:
	var path := SaveStore.recovery_path(dir)
	var old := SaveStore.read(path, "reprise")
	var old_run: Dictionary = old.get("run", {})
	old_run.erase("corruption")
	old_run.erase("corruption_cleared")
	old["run"] = old_run
	arena._process(0.0)
	t.check(arena.hud.corruption_text == "Corruption 0/100", "Corruption : compteur sur la route")
	_clear(arena)
	arena._process(0.0)
	t.check(arena.run_corruption() == 15 and "Corruption +15" in arena.hud.banner
		and arena.hud.corruption_text == "Corruption 15/100", "Corruption : compteur et annonce au premier nettoyage")
	await t._cleanup(arena)
	arena = _open(dir)
	t.check(arena.encounter == BiomeLayout.DESCENTE and arena.run_corruption() == 15,
		"Corruption : reprise immédiate après le nettoyage")
	if arena.encounter != BiomeLayout.DESCENTE:
		return arena
	_clear(arena)
	t.check(arena.run_corruption() == 15, "Corruption : rejouer le combat repris ne recrédite rien")
	if _cross(arena, BACK, BiomeLayout.CACHOT) \
			and _cross(arena, &"puits_detour", BiomeLayout.RESERVE) \
			and _cross(arena, BACK, BiomeLayout.CACHOT) \
			and _cross(arena, NEXT, BiomeLayout.DESCENTE):
		t.check(arena._remaining == 0 and arena.run_corruption() == 15,
			"Corruption : aller-retour et détour sans combat de route sans nouveau crédit")
		# La tranche des Puits ne contient qu'une route dans ses salles. On charge
		# une seconde rencontre de route existante comme destination de détour.
		_check_extra_routes(arena)
	await t._cleanup(arena)
	t.check(SaveStore.write(path, "reprise", old), "Corruption : ancienne reprise préparée sans score")
	arena = _open(dir)
	t.check(arena.encounter == BiomeLayout.DESCENTE and arena.run.get("corruption", -1) == 0,
		"Corruption : une ancienne reprise sans score s'ouvre à zéro")
	var legacy_meta := arena.meta()
	var legacy_run: Dictionary = legacy_meta.get("run", {})
	legacy_run.erase("corruption")
	arena._apply_meta_now(legacy_meta)
	arena._process(0.0)
	t.check(arena.hud.corruption_text == "Corruption 0/100", "Corruption : ancienne méta sans score lisible")
	return arena


func _check_extra_routes(arena: TestArena) -> void:
	var detour := arena._travel_to_sector(&"a1", SectorDefs.default_entry(&"a1"))
	t.check(detour and arena.encounter == &"a1", "Corruption : chargement de la route de détour")
	if not detour or arena.encounter != &"a1":
		return
	_clear(arena)
	t.check(arena.run_corruption() == 30, "Corruption : une nouvelle route en détour crédite 15")
	arena.run["corruption"] = 90
	var last_route := arena._travel_to_sector(&"b1", SectorDefs.default_entry(&"b1"))
	t.check(last_route and arena.encounter == &"b1", "Corruption : chargement de la route pour le test du plafond")
	if last_route and arena.encounter == &"b1":
		_clear(arena)
		t.check(arena.run_corruption() == 100 and "Corruption +10" in arena.hud.banner,
			"Corruption : le dernier gain est borné au plafond")
