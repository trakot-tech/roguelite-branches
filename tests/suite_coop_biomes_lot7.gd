extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const TOKEN: String = "jeton-recette-publique"
const SEED: int = 12345


func run(t: Node) -> void:
	var dir := "user://test_coop_biomes_lot7_%d" % Time.get_ticks_usec()
	var cfg := {"mode": "host", "bind": "127.0.0.1", "port": 24997, "hero": &"sabreur",
		"save_dir": dir, "net_test": true, "guide": false, "no_journal": true}
	MainMenu._configure_flow(cfg, false)
	t.check(cfg.get("coop_biomes", false) and cfg.get("biomes", false)
		and cfg.get("save_dir", "") == dir, "Lot 7 : hébergement public dans le dossier ordinaire")
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": SEED}}),
		"Lot 7 : monde de recette écrit avec une graine fixe")
	var arena := _open(t, cfg)
	_check_refuge(t, arena)
	var gate := arena.gate_by_id(&"exit_a")
	if arena.net.is_host() and is_instance_valid(gate):
		var visit: int = arena.sector_version
		arena.hero.position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
		t.check(gate.hold == 0.0 and arena.sector_version == visit, "Lot 7 : aucun départ sans partenaire")

		var partner := arena.spawn_guest(&"mage")
		arena.net.reserve_for(TOKEN)
		# L’ENet du lot joue le regroupement. Ici on prépare le seuil que la reprise doit relire.
		var crossed := arena._travel_to_sector(BiomeLayout.ENTRY, "arrival", true)
		partner.health.hp = 41
		partner.set_absent(true)
		arena.write_recovery("arrival")
		var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
		t.check(crossed and TestArena._is_coop_recovery(snap) and arena.recovery_problem(snap) == "",
			"Lot 7 : seuil V4 public lisible avec les deux places")
		await t._cleanup(arena)

		cfg["recovery"] = "resume"
		arena = _open(t, cfg)
		partner = arena.hero_for_slot(NetSync.GUEST_SLOT)
		t.check(arena.coop_biomes_active and arena.encounter == BiomeLayout.ENTRY
			and arena.recovered_from.get("entry", "") == "arrival" and arena.current_gen == snap.get("biome_layout", {})
			and is_instance_valid(partner) and partner.absent and partner.health.hp == 41 and arena.net._guest_token == TOKEN,
			"Lot 7 : reprise publique au même seuil avec le partenaire et son jeton réservés")
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _open(t: Node, cfg: Dictionary) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.net_config = cfg.duplicate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = cfg.get("biomes", false)
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _check_refuge(t: Node, arena: TestArena) -> void:
	t.check(arena.coop_biomes_active and arena.biome_run and arena.conflict == null,
		"Lot 7 : le nouvel hôte ouvre le Refuge des biomes")
	var exits: Array[StringName] = [&"exit_a", &"exit_b", &"exit_c"]
	var destinations := WorldGraph.starts()
	for i: int in exits.size():
		var gate := arena.gate_by_id(exits[i])
		t.check(is_instance_valid(gate) and gate.is_open
			and gate.data.get("to", &"") == WorldGraph.room_start(destinations[i]),
			"Lot 7 : le Refuge ouvre le départ %s" % destinations[i])
