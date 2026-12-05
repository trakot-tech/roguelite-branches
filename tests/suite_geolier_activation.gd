extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const KEY: StringName = &"clef_du_geolier"


func run(t: Node) -> void:
	var dir := "user://test_geolier_activation_%d" % Time.get_ticks_usec()
	var arena := _arena(t, dir)
	arena.load_sector(SectorDefs.CONVERGENCE)
	arena._travel_to_sector(SectorDefs.LAIR, "from_carrefour")
	var boss := arena.tier_boss as Geolier
	t.check(boss != null and not boss.coop and boss.faction == WorldState.PUITS
		and boss.show_banner and boss.health.max_hp == Geolier.SOLO_HP
		and arena.hud.encounter_name.contains("Geôlier"),
		"Activation : le repaire des Puits accueille le Geôlier en solo sous l’étendard des Puits")
	var recovery_path := SaveStore.recovery_path(dir)
	var old := SaveStore.read(recovery_path, "reprise")
	t.check(not old.is_empty(), "Activation : point de reprise écrit à l’entrée du repaire")
	if old.is_empty():
		await t._cleanup(arena)
		_clean(dir)
		return
	# Une reprise communautaire antérieure au sélecteur de parcours n'avait pas de champ flow.
	old.erase("flow")
	old["heroes"][NetSync.HOST_SLOT]["hp"] = 37
	t.check(SaveStore.write(recovery_path, "reprise", old), "Activation : reprise au format historique écrite")
	await t._cleanup(arena)

	arena = _arena(t, dir)
	boss = arena.tier_boss as Geolier
	var gate := arena.gate_by_id(&"lair_return")
	t.check(arena.recovered_from.get("sector", &"") == SectorDefs.LAIR
		and arena.hero.health.hp == 37 and boss != null and boss.is_alive()
		and gate != null and not gate.is_open,
		"Activation : l’ancienne expédition reprend avec ses PV, le Geôlier vivant et la sortie fermée")
	if boss != null and gate != null:
		_victory(t, arena, boss, gate)
		t.check(not FileAccess.file_exists(recovery_path), "Activation : reprise clôturée au Refuge")
	await t._cleanup(arena)
	_clean(dir)


func _victory(t: Node, arena: TestArena, boss: Geolier, gate: SectorGate) -> void:
	var xp_before := _xp(arena)
	boss.phase = Enemy.Phase.RECOVERY
	boss.health.hp = 1
	boss.receive_hit(DamageInfo.from_player(NetSync.HOST_SLOT, 10, &"test"), arena.hero)
	boss._die()
	var offers: Array[RewardPedestal] = []
	for n: Node in arena.actors.get_children():
		var p := n as RewardPedestal
		if p != null and p.offer_kind == &"bonus":
			offers.append(p)
	t.check(offers.size() == 1 and offers[0].owner_slot == NetSync.HOST_SLOT and offers[0].offer_id == KEY,
		"Activation : une seule Clef du Geôlier offerte au héros")
	t.check(gate.is_open and _xp(arena) > xp_before and arena.world.tier_boss_defeats == 1
		and arena.run.get("chief_defeated", "") == String(WorldState.PUITS),
		"Activation : la victoire donne de l’XP, franchit le palier et ouvre la sortie")
	if gate.is_open:
		arena.hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
	t.check(arena.encounter == SectorDefs.START and arena.world.prototype_content_end
		and arena.world.expeditions_completed == 0,
		"Activation : retour au Refuge après le franchissement du palier")


func _arena(t: Node, dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.net_config = {"save_dir": dir, "hero": "sabreur", "recovery": "resume", "net_test": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _xp(arena: TestArena) -> int:
	return int(ProgressBook.hero(arena.profile.progress, arena.hero.data.hero_id).get("xp", 0))


func _clean(dir: String) -> void:
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
