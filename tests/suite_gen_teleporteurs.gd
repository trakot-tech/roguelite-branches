extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const ENTRY: StringName = BiomeLayout.ENTRY
const CACHOT: StringName = BiomeLayout.CACHOT
const RESERVE: StringName = BiomeLayout.RESERVE

var t: Node


func run(runner: Node) -> void:
	t = runner
	var paused_was := t.get_tree().paused
	var save_error := SaveStore.last_error
	var save_warning := SaveStore.last_warning
	var sounds_were := Sfx.played.duplicate()
	var rumble_was := [Rumble._device, Rumble._strength, Rumble._until_ms]
	var rumble_log_was: Variant = Rumble.test_log
	Rumble.test_log = []
	var dir := "user://test_gen_teleporteurs_%d_salles" % Time.get_ticks_usec()
	var original := _arena("", false)
	var original_gate := original.gate_by_id(&"exit_a")
	t.check(original_gate != null and original_gate.data["to"] == &"a1"
		and not original.teleport_in_biome(ENTRY), "Téléporteurs : l’essai publié garde sa porte vers a1")
	await t._cleanup(original)

	var arena := _arena(dir, true)
	if _visit_stations(arena):
		_round_trip(arena, dir)
	if arena.pause_menu != null and arena.pause_menu.visible:
		arena.pause_menu.close()
	await t._cleanup(arena)
	var resumed := _arena(dir, true)
	_check_recovery(resumed)
	await t._cleanup(resumed)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
	t.get_tree().paused = paused_was
	SaveStore.last_error = save_error
	SaveStore.last_warning = save_warning
	Sfx.played = sounds_were
	Rumble._device = rumble_was[0]
	Rumble._strength = rumble_was[1]
	Rumble._until_ms = rumble_was[2]
	Rumble.test_log = rumble_log_was


func _arena(dir: String, enabled: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = enabled
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume", "net_test": true}
	var h := arena.get_node_or_null("Hero") as Hero
	if h != null:
		h.use_device_input = false
	t.add_child(arena)
	return arena


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	var before := arena.sector_version
	if gate != null and gate.is_open and gate.data["to"] == destination:
		arena._take_gate(gate)
	var arrived := arena.encounter == destination and arena.sector_version == before + 1
	t.check(arrived, "Téléporteurs : la porte %s mène à %s" % [id, destination])
	return arrived


func _visit_stations(arena: TestArena) -> bool:
	arena.run["puits_descent"] = SectorBuilder.puits_descent_fallback()["gen"]
	if not _cross(arena, &"exit_a", ENTRY):
		return false
	var before := arena.sector_version
	t.check(arena.biome_teleport_stations() == [ENTRY] and arena.biome_teleport_destination() == &""
		and not arena.teleport_in_biome(RESERVE) and arena.sector_version == before,
		"Téléporteurs : la Réserve inconnue est masquée et le voyage est refusé")
	return _cross(arena, &"puits_passage", CACHOT) and _cross(arena, &"puits_detour", RESERVE)


func _round_trip(arena: TestArena, dir: String) -> void:
	var h := arena.local_hero()
	var chest := _chest(arena)
	t.check(h != null and chest != null, "Téléporteurs : la première visite donne accès au coffre")
	if h == null or chest == null:
		return
	var normal_arrival := h.global_position
	h.global_position = chest.global_position
	h.intent.interact_held = true
	chest._physics_process(RewardPedestal.TAKE_TIME)
	h.intent.interact_held = false
	t.check(chest.is_taken and arena.run.get("biome_gold") == TestArena.ROOM_CHEST_GOLD,
		"Téléporteurs : le coffre verse son or avant de quitter la Réserve")
	h.health.hp = 41
	h.zone_cd.remaining = 1.25
	h.dodge_cd.remaining = 0.4
	var before := arena.sector_version
	var original_run := arena.run.duplicate(true)
	arena.biome_rooms_enabled = false
	t.check(arena.biome_teleport_stations().is_empty() and not arena.teleport_in_biome(ENTRY)
		and arena.sector_version == before, "Téléporteurs : le drapeau désactive même les bornes déjà connues")
	arena.biome_rooms_enabled = true
	if arena.net != null:
		var net_mode := arena.net.mode
		arena.net.mode = NetSync.Mode.HOST
		t.check(not arena.teleport_in_biome(ENTRY) and arena.sector_version == before,
			"Téléporteurs : le mode hôte refuse une destination normalement atteignable")
		arena.net.mode = net_mode
	t.check(not arena.teleport_in_biome(&"cretes_entree")
		and not arena.teleport_in_biome(BiomeLayout.BOSS)
		and not arena.teleport_in_biome(BiomeLayout.EXIT)
		and arena.sector_version == before and arena.run == original_run,
		"Téléporteurs : autre biome, antre et sortie sont refusés sans modifier l’expédition")
	t.check(arena.biome_teleport_destination() == ENTRY and arena.teleport_in_biome(ENTRY)
		and arena.encounter == ENTRY and arena.sector_version == before + 1 and _safe_arrival(arena),
		"Téléporteurs : Réserve vers Entrée, sur un appui libre")
	if arena.encounter != ENTRY:
		return
	var menu := arena.pause_menu
	t.check(menu != null, "Téléporteurs : la pause est disponible pour voyager")
	if menu == null:
		return
	arena.toggle_pause()
	menu._show_biome_map()
	var button := menu._btn_teleport
	t.check(button != null and button.is_visible_in_tree() and menu._btn_a.has_focus()
		and arena.biome_teleport_destination() == RESERVE,
		"Téléporteurs : la carte propose la Réserve et laisse le focus initial sur Retour")
	if button == null:
		return
	button.pressed.emit()
	var shortcut := arena.gate_by_id(BiomeLayout.SHORTCUT)
	t.check(arena.encounter == RESERVE and arena.sector_version == before + 2 and not menu.visible
		and h.global_position == normal_arrival and _safe_arrival(arena) and _chest(arena) == null
		and shortcut != null and not shortcut.is_open and _state_preserved(arena, h),
		"Téléporteurs : le bouton rejoint l’arrivée de la porte, garde les gains et laisse le raccourci fermé")
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(snap.get("sector") == RESERVE and snap.get("entry") == "arrival"
		and arena.recovery_problem(snap) == "",
		"Téléporteurs : le trajet écrit une reprise valide à l’arrivée")


func _safe_arrival(arena: TestArena) -> bool:
	var terrain: TerrainGrid = arena.sector_def().get("terrain")
	var h := arena.local_hero()
	if terrain == null or h == null:
		return false
	var feet := h.global_position
	var body := Rect2(feet - Vector2(6, 28), Vector2(12, 28))
	for hazard: Rect2 in arena.sector_def()["hazards"]:
		if body.intersects(hazard, true):
			return false
	return terrain.body_clear(feet) and terrain.box_hits_solid(Rect2(feet - Vector2(6, 0), Vector2(12, 1)))


func _chest(arena: TestArena) -> RewardPedestal:
	for child: Node in arena.actors.get_children():
		var p := child as RewardPedestal
		if p != null and p.offer_kind == &"coffre" and not p.is_taken:
			return p
	return null


func _state_preserved(arena: TestArena, h: Hero) -> bool:
	return h.health.hp == 41 and is_equal_approx(h.zone_cd.remaining, 1.25) \
		and is_equal_approx(h.dodge_cd.remaining, 0.4) \
		and arena.run.get("biome_gold") == TestArena.ROOM_CHEST_GOLD \
		and arena.run.get("corruption") == 0


func _check_recovery(arena: TestArena) -> void:
	var h := arena.local_hero()
	t.check(h != null and arena.recovered_from.get("sector") == RESERVE
		and arena.encounter == RESERVE and _safe_arrival(arena) and _chest(arena) == null
		and _state_preserved(arena, h) and arena.biome_teleport_destination() == ENTRY,
		"Téléporteurs : la reprise restaure l’arrivée, les bornes, le coffre vidé, les PV et les recharges")
