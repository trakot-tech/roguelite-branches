extends RefCounted

const MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const SEED: int = 51803
const HERO: StringName = &"sabreur"

var t: Node
var tree: SceneTree
var runner_scene: Node


func run(runner: Node) -> void:
	t = runner
	tree = runner.get_tree()
	runner_scene = tree.current_scene
	var intro_seen := GameSettings.intro_seen
	var guide_done := GameSettings.guide_done
	var auto_quit := tree.auto_accept_quit
	var old_error := SaveStore.last_error
	var old_warning := SaveStore.last_warning
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var builds := ReachSim.builds
	GameSettings.intro_seen = true
	GameSettings.guide_done = false
	_check_modes()
	for legacy: String in ["communautes", "a1"]:
		var dir := "user://test_gen_visible_%s_%d" % [legacy, Time.get_ticks_usec()]
		await _check_legacy(dir, legacy)
		_clean_dir(dir)
	var public_dir := "user://test_gen_visible_public_%d" % Time.get_ticks_usec()
	await _check_public(public_dir)
	_clean_dir(public_dir)
	GameSettings.intro_seen = intro_seen
	GameSettings.guide_done = guide_done
	tree.auto_accept_quit = auto_quit
	SaveStore.last_error = old_error
	SaveStore.last_warning = old_warning
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	ReachSim.builds = builds


func _check_modes() -> void:
	var experimental := {"mode": "solo", "save_dir": MainMenu.SAVE_DIR}
	MainMenu._configure_flow(experimental, true)
	t.check(experimental["biomes"] and experimental["biome_rooms"] and experimental["experimental_biomes"]
		and experimental["save_dir"] == MainMenu.SAVE_DIR + "_salles",
		"Lot 1 : l’invitation aux salles expérimentales isole la sauvegarde")
	for mode: String in ["host", "client"]:
		var coop := {"mode": mode, "save_dir": MainMenu.SAVE_DIR}
		MainMenu._configure_flow(coop, true)
		t.check(coop["biomes"] == (mode == "host") and coop["coop_biomes"] == (mode == "host")
			and not coop["biome_rooms"] and not coop["experimental_biomes"]
			and coop["save_dir"] == MainMenu.SAVE_DIR, "Lot 1 : la coop %s conserve le dossier public, même avec l’essai solo" % mode)


func _launch(dir: String, extra: Dictionary = {}, card_key: String = "") -> TestArena:
	var menu: MainMenu = MENU.instantiate()
	menu.save_dir = dir
	menu.guide_cards_enabled = card_key != ""
	t.add_child(menu)
	var cfg := {"mode": "solo", "hero": HERO, "no_journal": true, "guide": card_key != ""}
	if card_key != "":
		GameSettings.guide_done = false
	cfg.merge(extra, true)
	menu._launch(cfg)
	if card_key != "":
		var cards := menu.guide_cards
		t.check(is_instance_valid(cards), "Lot 1 : les cartons précèdent l’arène")
		if is_instance_valid(cards):
			cards.next()
			t.check(cards.current_text() == GuideTexts.text(card_key), "Lot 1 : carton adapté au parcours")
			# Les cartons sont testés ici, les gestes guidés dans suite_debut_guide.
			cfg["guide"] = false
			cards.skip_all()
	var arena := tree.root.get_node_or_null("TestArena") as TestArena
	if is_instance_valid(arena):
		arena.hero.use_device_input = false
		arena.auto_respawn = false
	return arena


func _check_legacy(dir: String, legacy: String) -> void:
	var path := SaveStore.recovery_path(dir)
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde",
		{"world": {"world_seed": SEED, "expeditions_started": 3}}), "Lot 1 : ancien monde écrit")
	t.check(SaveStore.write(PlayerProfile.path_for(dir), PlayerProfile.KIND,
		{"version": 1, "members": {HERO: 157}, "expeditions_played": 2}), "Lot 1 : ancien profil écrit")
	var preview: bool = legacy == "a1"
	var source := _launch(dir, {"biomes": preview, "biome_rooms": false, "generated": false})
	if not is_instance_valid(source):
		t.check(false, "Lot 1 : création du parcours précédent")
		return
	t.check(source.world.world_seed == SEED and source.world.expeditions_started == 4
		and source.profile.expeditions_played == 2 and source.hero.member.get("seed", -1) == 157,
		"Lot 1 : monde et profil antérieurs relus depuis le dossier habituel")
	var entered := _cross(source, &"exit_a", &"a1")
	if not entered:
		await _close(source)
		return
	var position := source.hero.global_position
	source.hero.health.hp = 41
	source.write_recovery("from_refuge")
	var snap := SaveStore.read(path, "reprise")
	if snap.is_empty():
		t.check(false, "Lot 1 : seuil a1 sauvegardé")
		await _close(source)
		return
	if not preview:
		snap.erase("flow")
	snap.erase("gen")
	snap["run"].erase("map_mode")
	snap["heroes"][NetSync.HOST_SLOT].erase("ultimate")
	snap["heroes"][NetSync.HOST_SLOT].erase("weapon_upgrades")
	t.check(SaveStore.write(path, "reprise", snap), "Lot 1 : reprise ancienne sans champs facultatifs")
	await _close(source)
	var card := "guide.carton.2.biomes" if preview else "guide.carton.2"
	var resumed := _launch(dir, {"recovery": "resume"}, card)
	if not is_instance_valid(resumed):
		t.check(false, "Lot 1 : ouverture de la reprise " + legacy)
		return
	var gate := resumed.gate_by_id(&"a1_exit")
	var target: StringName = SectorDefs.LAIR if preview else SectorDefs.CONVERGENCE
	t.check(resumed.biome_rooms_enabled and resumed.biome_run == preview
		and (resumed.conflict == null) == preview and resumed.encounter == &"a1"
		and resumed.hero.health.hp == 41 and resumed.hero.global_position == position
		and is_instance_valid(gate) and gate.data.get("to", &"") == target,
		"Lot 1 : reprise %s au même seuil avec la destination d’origine" % legacy)
	resumed.load_sector(SectorDefs.START)
	_check_public_gates(resumed)
	await _close(resumed)


func _check_public(dir: String) -> void:
	var path := SaveStore.recovery_path(dir)
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": SEED}}),
		"Lot 1 : graine de test des salles enregistrée")
	var arena := _launch(dir, {}, "guide.carton.2.biomes")
	if not is_instance_valid(arena):
		t.check(false, "Lot 1 : ouverture du solo public")
		return
	t.check(arena.save_dir == dir and arena.biome_rooms_enabled and not arena.experimental_biomes,
		"Lot 1 : le lancement normal ouvre les salles dans le dossier habituel")
	_check_public_gates(arena)
	if not (_cross(arena, &"exit_a", BiomeLayout.ENTRY)
			and _cross(arena, &"puits_passage", BiomeLayout.CACHOT)
			and _cross(arena, &"puits_passage", BiomeLayout.DESCENTE)):
		await _close(arena)
		return
	var snap := SaveStore.read(path, "reprise")
	var pin: Dictionary = snap.get("biome_layout", {})
	var terrain: TerrainGrid = arena.sector_def().get("terrain", null)
	var checksum: String = terrain.checksum() if terrain != null else ""
	var threshold := arena.gate_by_id(&"puits_passage")
	if not is_instance_valid(threshold):
		t.check(false, "Lot 1 : seuil de la descente présent")
		await _close(arena)
		return
	var foot := RunGraph.gate_foot(threshold.data)
	t.check(not pin.is_empty() and arena.recovery_problem(snap).is_empty(),
		"Lot 1 : le seuil réel a enregistré un plan compatible")
	var xp_before := _xp(arena.profile)
	var souls_before := arena.profile.souls_count()
	arena.award(NetSync.HOST_SLOT, HERO, 20, 17, 0, {})
	_kill_miniboss(arena)
	var persisted := PlayerProfile.from_dict(SaveStore.read(PlayerProfile.path_for(dir), PlayerProfile.KIND))
	t.check(persisted.souls_count() == souls_before + 1 and _xp(persisted) == xp_before,
		"Lot 1 : l’âme est conservée et les XP du secteur restent rejouables une seule fois")
	# Le secours reproduit une reprise publique des Puits antérieure aux Crêtes.
	snap["run"].erase("public_cretes")
	snap["run"].erase("public_foret")
	# La deuxième écriture copie le principal précédent (déjà ancien) dans le secours.
	var old_backup_ready := SaveStore.write(path, "reprise", snap) \
		and SaveStore.write(path, "reprise", snap) and _corrupt(path) \
		and SaveStore.read(path, "reprise") == snap
	t.check(old_backup_ready,
		"Lot 1 : panne simulée du principal avec un secours relisible")
	await _close(arena)
	if not old_backup_ready:
		return

	arena = _launch(dir, {"recovery": "resume"})
	if not is_instance_valid(arena):
		t.check(false, "Lot 1 : ouverture du secours des Puits")
		return
	terrain = arena.sector_def().get("terrain", null)
	threshold = arena.gate_by_id(&"puits_passage")
	var arrival: Variant = pin.get("arrival", null)
	var saved := SaveStore.read(path, "reprise")
	t.check(arena.encounter == BiomeLayout.DESCENTE and saved.get("biome_layout", {}) == pin
		and terrain != null and terrain.checksum() == checksum
		and arrival is Vector2 and arena.hero.global_position == arrival
		and is_instance_valid(threshold) and RunGraph.gate_foot(threshold.data) == foot,
		"Lot 1 : secours au même plan, terrain, point d’arrivée et seuil")
	var victory := {"biome_id": BiomeLayout.PUITS, "defeated_boss_id": &"boss_geolier"}
	t.check(not arena.recovered_from.is_empty() and not arena.run.has("public_cretes")
		and not arena.public_cretes_enabled() and not arena.public_foret_enabled()
		and WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.CRETES, victory, false, true)
		and not WorldGraph.can_travel(BiomeLayout.PUITS, BiomeLayout.CRETES, victory,
			arena.experimental_biomes, arena.public_cretes_enabled()),
		"Lot 1 : la reprise publique antérieure garde les destinations de son expédition")
	var gold: Variant = arena.run.get("biome_gold", 0)
	t.check(gold is int and gold == 0 and _xp(arena.profile) == xp_before,
		"Lot 1 : les gains postérieurs au seuil ne sont pas réinjectés")
	arena.award(NetSync.HOST_SLOT, HERO, 20, 17, 0, {})
	_kill_miniboss(arena)
	t.check(arena.profile.souls_count() == souls_before + 1 and _xp(arena.profile) == xp_before + 20,
		"Lot 1 : rejouer le secteur ne duplique ni âme ni XP")
	arena.hero.state = Hero.State.DEAD
	arena.hero.died.emit()
	var failed := SaveStore.read(path, "reprise")
	t.check(bool(failed.get("failed", false)) and _corrupt(path),
		"Lot 1 : panne après une défaite réelle, reprise principale illisible")
	await _close(arena)

	arena = _launch(dir, {"recovery": "resume"})
	if not is_instance_valid(arena):
		t.check(false, "Lot 1 : traitement de la défaite par le menu")
		return
	t.check(arena.encounter == SectorDefs.START and arena.world.expedition_log.size() == 1
		and arena.world.expedition_log[0].get("outcome", "") == "echec"
		and arena.profile.expeditions_played == 1 and arena.profile.souls_count() == souls_before + 1
		and _xp(arena.profile) == xp_before, "Lot 1 : défaite relue une seule fois via le secours")
	await _close(arena)
	t.check(SaveStore.write(path, "reprise", failed), "Lot 1 : point périmé remis sur disque")
	arena = _launch(dir, {"recovery": "resume"})
	if is_instance_valid(arena):
		t.check(arena.world.expedition_log.size() == 1 and arena.profile.expeditions_played == 1
			and arena.profile.souls_count() == souls_before + 1 and _xp(arena.profile) == xp_before
			and not FileAccess.file_exists(path), "Lot 1 : clôture de la défaite idempotente")
		_check_map_at_exit(arena)
		await _close(arena)
	else:
		t.check(false, "Lot 1 : ouverture après clôture")


func _check_public_gates(arena: TestArena) -> void:
	var puits := arena.gate_by_id(&"exit_a")
	t.check(arena.biome_run and arena.conflict == null and arena.can_view_world_map()
		and is_instance_valid(puits) and puits.is_open and puits.data.get("to", &"") == BiomeLayout.ENTRY,
		"Lot 1 : nouvelle expédition publique vers la première salle des Puits")
	var cretes := arena.gate_by_id(&"exit_b")
	var foret := arena.gate_by_id(&"exit_c")
	t.check(is_instance_valid(cretes) and cretes.is_open and cretes.data.get("to", &"") == BiomeLayout.CRETES_ENTRY,
		"Lot 1 : seuil public des Crêtes ouvert au lot 3")
	t.check(is_instance_valid(foret) and foret.is_open and foret.data.get("to", &"") == BiomeLayout.FORET_ENTRY,
		"Lot 1 : départ public de la Forêt ouvert au lot 4")


func _check_map_at_exit(arena: TestArena) -> void:
	if not _cross(arena, &"exit_a", BiomeLayout.ENTRY):
		return
	arena.load_sector(BiomeLayout.BOSS, "arrival")
	var boss := arena.tier_boss
	t.check(is_instance_valid(boss), "Lot 1 : le Geôlier verrouille la sortie")
	if not is_instance_valid(boss):
		return
	boss._die()
	if not _cross(arena, &"puits_passage", BiomeLayout.EXIT):
		return
	var menu := arena.pause_menu
	menu.open(false)
	menu._show_world_map()
	var map := menu._world_map
	t.check(is_instance_valid(map) and map.visible and map._choices.get_child_count() == 2
		and arena.can_travel_world_map(BiomeLayout.CRETES) and arena.can_travel_world_map(BiomeLayout.FORET)
		and arena.encounter == BiomeLayout.EXIT, "Lot 1 : la carte de la sortie propose les Crêtes et la Forêt")
	menu.close()


func _cross(arena: TestArena, id: StringName, destination: StringName) -> bool:
	var gate := arena.gate_by_id(id)
	if is_instance_valid(gate) and gate.is_open:
		arena.hero.global_position = RunGraph.gate_foot(gate.data)
		arena._process_gates(SectorGate.HOLD_TIME)
	var arrived := arena.encounter == destination
	t.check(arrived, "Lot 1 : passage réel vers " + String(destination))
	return arrived


## Graine impaire (SEED) : pas de cachot secret, donc pas de Ferrailleur dans la descente
## (décision « Premier secret des Puits », vérifiée par suite_gen_secret). Ces tests portent sur
## la sauvegarde de l'âme et des gains : on fait apparaître le Ferrailleur ici, comme dans le jeu.
func _kill_miniboss(arena: TestArena) -> void:
	if not is_instance_valid(arena.biome_miniboss):
		arena._spawn_biome_miniboss(arena.hero.global_position + Vector2(48, 0))
	var enemy := arena.biome_miniboss
	t.check(is_instance_valid(enemy), "Lot 1 : le Ferrailleur est présent dans la descente")
	if is_instance_valid(enemy):
		enemy._die()


func _xp(profile: PlayerProfile) -> int:
	return int(ProgressBook.hero(profile.progress, HERO).get("xp", 0))


func _corrupt(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string("reprise illisible")
	file.close()
	return true


func _close(arena: TestArena) -> void:
	tree.current_scene = runner_scene
	await t._cleanup(arena)


func _clean_dir(dir: String) -> void:
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
