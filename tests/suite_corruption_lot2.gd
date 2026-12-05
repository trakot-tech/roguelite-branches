extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const FIRST: StringName = &"b1"
const SECOND: StringName = &"a1"

var t: Node


func run(runner: Node) -> void:
	t = runner
	var bestiary_before := Bestiary.enabled
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	Bestiary.enabled = true
	_check_variants()
	var dir := "user://test_corruption_lot2_%d" % Time.get_ticks_usec()
	var arena := _open(dir)
	arena = await _check_route(arena, dir)
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	Bestiary.enabled = bestiary_before
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before


func _check_variants() -> void:
	var fixtures := {
		BiomeLayout.PUITS: [&"chauve_souris", [Beast.Variant.GIVRE]],  # le rat n a pas de forme de givre
		BiomeLayout.CRETES: [&"loup", [Beast.Variant.GIVRE, Beast.Variant.FOUDRE]],
		BiomeLayout.FORET: [&"loup", [Beast.Variant.FOUDRE]],
	}
	for biome: StringName in fixtures:
		var species: StringName = fixtures[biome][0]
		var allowed: Array = fixtures[biome][1]
		var normal := [
			{"kind": species, "pos": Vector2(32, 96), "variant": Beast.Variant.NORMAL},
			{"kind": species, "pos": Vector2(96, 96), "variant": Beast.Variant.NORMAL},
			{"kind": species, "pos": Vector2(160, 96), "variant": allowed[0]},
		]
		var changed := normal.duplicate(true)
		var replay := normal.duplicate(true)
		var element := BiomeFauna.convert_one(biome, changed, 42)
		var replay_element := BiomeFauna.convert_one(biome, replay, 42)
		t.check(element in allowed and replay_element == element and changed == replay
			and changed.size() == normal.size() and _marked_count(changed) == 1
			and changed[2] == normal[2], "Corruption : variante locale déterministe et unique (%s)" % biome)
		var same_posts := true
		for i: int in normal.size():
			same_posts = same_posts and changed[i]["kind"] == normal[i]["kind"] and changed[i]["pos"] == normal[i]["pos"]
		t.check(same_posts, "Corruption : espèces et postes conservés (%s)" % biome)

	var no_candidate := [
		{"kind": &"patriarche", "pos": Vector2(48, 96), "variant": Beast.Variant.NORMAL},
		{"kind": &"parasite", "pos": Vector2(96, 96), "variant": Beast.Variant.NORMAL},
		{"kind": &"rat_geant", "pos": Vector2(144, 96), "variant": Beast.Variant.GIVRE},
	]
	var unchanged := no_candidate.duplicate(true)
	t.check(BiomeFauna.convert_one(BiomeLayout.PUITS, no_candidate, 42) == Beast.Variant.NORMAL
		and no_candidate == unchanged, "Corruption : secteur sans candidat intact")


func _open(dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.generated_routes = false
	arena.net_config = {"save_dir": dir, "hero": &"mage", "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _check_route(arena: TestArena, dir: String) -> TestArena:
	# Sélectionne une graine qui donne une cible compatible au deuxième secteur.
	var expedition: int = arena.run["expedition"]
	var spots: Array = SectorDefs.SECTORS[SECOND]["grunts"].duplicate()
	spots.pop_back()  # le poste du Ferrailleur est réservé avant la faune
	var compatible_seed_found := false
	for seed_value: int in range(128):
		var fauna_seed: int = hash([seed_value, expedition, 2, String(SECOND)])
		var base := BiomeFauna.compose(BiomeLayout.PUITS, spots, 2, fauna_seed)
		if BiomeFauna.convert_one(BiomeLayout.PUITS, base["beasts"], fauna_seed) != Beast.Variant.NORMAL:
			arena.world.world_seed = seed_value
			compatible_seed_found = true
			break
	t.check(compatible_seed_found, "Corruption : graine d'essai avec cible compatible")
	if not compatible_seed_found:
		return arena

	arena._travel_to_sector(FIRST, SectorDefs.default_entry(FIRST))
	var baseline := arena.last_fauna.duplicate(true)
	var zero_seed: int = hash([arena.world.world_seed, expedition, 1, String(FIRST)])
	t.check(arena.encounter == FIRST and arena.run_corruption() == 0
		and baseline == BiomeFauna.compose(BiomeLayout.PUITS, [], 1, zero_seed),
		"Corruption : composition à zéro conforme au tirage normal")
	arena.run["corruption"] = 15
	arena._travel_to_sector(SECOND, SectorDefs.default_entry(SECOND))
	var converted := arena.last_fauna.duplicate(true)
	t.check(arena.encounter == SECOND and _marked_count(converted.get("beasts", [])) == 1
		and "Givre" in arena.hud.banner, "Corruption : dès 15, cible unique annoncée à l'entrée")
	_check_replica(arena)

	arena.run["corruption"] = 100
	arena._travel_to_sector(FIRST, SectorDefs.default_entry(FIRST))
	t.check(arena.last_fauna == baseline, "Corruption : une rencontre visitée à zéro reste intacte au plafond")
	arena._travel_to_sector(SECOND, SectorDefs.default_entry(SECOND))
	t.check(arena.last_fauna == converted, "Corruption : la revisite réinstancie la même rencontre")
	await t._cleanup(arena)
	arena = _open(dir)
	t.check(arena.encounter == SECOND and arena.run_corruption() == 100
		and arena.last_fauna == converted and "Givre" in arena.hud.banner,
		"Corruption : le point d'entrée restitue la même rencontre et son annonce")

	var recovery_path := SaveStore.recovery_path(dir)
	var old := SaveStore.read(recovery_path, "reprise")
	var old_run: Dictionary = old.get("run", {})
	old_run.erase("route_encounters")
	old["run"] = old_run
	await t._cleanup(arena)
	t.check(SaveStore.write(recovery_path, "reprise", old), "Corruption : ancienne reprise préparée")
	arena = _open(dir)
	t.check(arena.encounter == SECOND and arena.run_corruption() == 100 and not arena.last_fauna.is_empty()
		and _marked_count(arena.last_fauna.get("beasts", [])) == 0,
		"Corruption : une ancienne reprise garde le tirage normal de son secteur courant")
	return arena


func _check_replica(arena: TestArena) -> void:
	var snapshot := arena.net.build_snapshot()
	var entries: Array = snapshot.get("n", [])
	var replicas := Node2D.new()
	t.add_child(replicas)
	for entry: Array in entries:
		var state: Dictionary = entry[2]
		if not bool(state.get("ct", false)):
			continue
		var carried := entry.duplicate(true)
		arena.net.client_apply_entities([carried], replicas)
		var replica: Beast = null
		if replicas.get_child_count() == 1:
			replica = replicas.get_child(0) as Beast
		t.check(is_instance_valid(replica) and replica.corruption_target
			and replica.variant == Beast.Variant.GIVRE and replica.corruption_element_label() == "Givre"
			and replica.position == state.get("p", Vector2.INF),
			"Corruption : l'invité reçoit la cible et l'élément du secteur")
		var legacy: Dictionary = carried[2]
		legacy.erase("ct")
		arena.net.client_apply_entities([carried], replicas)
		t.check(is_instance_valid(replica) and not replica.corruption_target
			and replica.variant == Beast.Variant.GIVRE, "Corruption : ancien instantané sans marque lisible")
		arena.net.client_clear_entities()
		replicas.queue_free()
		return
	t.check(false, "Corruption : l'instantané contient la cible de l'hôte")
	replicas.queue_free()


func _marked_count(beasts: Array) -> int:
	return beasts.filter(func(entry: Dictionary) -> bool: return bool(entry.get("corruption_target", false))).size()
