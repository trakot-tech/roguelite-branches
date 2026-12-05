extends RefCounted

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const WEAPON: StringName = &"autel_lame_remanente"
const SEED: int = 51803

var t: Node
var root: String


func run(runner: Node) -> void:
	t = runner
	root = "user://test_gen_reprise_%d" % Time.get_ticks_usec()
	var last_error := SaveStore.last_error
	var last_warning := SaveStore.last_warning
	await _legacy(false)
	await _legacy(true)
	await _room_resume(false)
	await _room_resume(true)
	await _room_resume(false, true)
	await _room_end("empreinte", "abandon")
	await _room_end("fermeture", "abandon")
	await _room_end("defaite", "echec")
	for folder: String in DirAccess.get_directories_at(root):
		var dir := root.path_join(folder)
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	DirAccess.remove_absolute(root)
	SaveStore.last_error = last_error
	SaveStore.last_warning = last_warning


func _arena(dir: String, biomes: bool, rooms: bool, recovery: String = "resume") -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = biomes
	arena.biome_rooms_enabled = rooms
	arena.auto_respawn = false
	arena.quit_after_abandon = false
	arena.net_config = {"save_dir": dir, "recovery": recovery, "net_test": true}
	var hero: Hero = arena.get_node("Hero")
	hero.use_device_input = false
	t.add_child(arena)
	return arena


func _legacy(biomes: bool) -> void:
	var dir := root.path_join("essai" if biomes else "historique")
	var world_path := SaveStore.world_path(dir)
	var profile_path := PlayerProfile.path_for(dir)
	var path := SaveStore.recovery_path(dir)
	t.check(SaveStore.write(world_path, "monde", {"world": {"world_seed": SEED, "expeditions_started": 3}}),
		"Reprise V4 : écriture du fichier monde sans les champs récents")
	t.check(SaveStore.write(profile_path, "profil", {"version": 1, "expeditions_played": 2, "members": {&"sabreur": 157}}),
		"Reprise V4 : écriture du fichier profil V1")
	var source := _arena(dir, biomes, false)
	t.check(source.world.world_seed == SEED and source.run["expedition"] == 4
		and source.profile.expeditions_played == 2 and source.hero.member["seed"] == 157,
		"Reprise V4 : graine, compteur et membre relus depuis les anciens fichiers")
	source._take_gate(source.gate_by_id(&"exit_a"))
	source.hero.health.hp = 41
	source.write_recovery("from_refuge")
	var snap := SaveStore.read(path, "reprise")
	t.check(snap.get("flow") == ("biomes" if biomes else "communautes") and not snap.has("biome_layout"),
		"Reprise V4 : le réglage coupé conserve le format antérieur du point de reprise")
	if not biomes:
		snap.erase("flow")
	snap["heroes"][NetSync.HOST_SLOT].erase("weapon_upgrades")
	t.check(SaveStore.write(path, "reprise", snap), "Reprise V4 : écriture de la reprise au format antérieur")
	await t._cleanup(source)
	# Même avec le réglage activé, une reprise sans plan garde son déroulé historique.
	var back := _arena(dir, false, true)
	var gate := back.gate_by_id(&"a1_exit")
	var target: StringName = SectorDefs.LAIR if biomes else SectorDefs.CONVERGENCE
	t.check(back.encounter == &"a1" and back.hero.health.hp == 41 and back.biome_run == biomes
		and (back.conflict == null) == biomes and gate != null and gate.data["to"] == target,
		"Reprise V4 : secteur, PV, conflit et destination d'origine restaurés (essai=%s)" % biomes)
	await t._cleanup(back)


func _room_checkpoint(arena: TestArena) -> Dictionary:
	arena.load_sector(BiomeLayout.CACHOT, "arrival")
	arena.run["room_rewards"] = {"puits_cachot": ["offre_test"]}
	arena.load_sector(BiomeLayout.DESCENTE, "inconnue")
	arena.hero.health.hp = 37
	arena.hero.zone_cd.remaining = 1.25
	arena.hero.loadout.add_weapon_upgrade(WEAPON, arena.hero.data.hero_id)
	arena.award(NetSync.HOST_SLOT, arena.hero.data.hero_id, 0, 29, 0, {})
	arena.write_recovery("inconnue")
	return SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")


func _room_resume(legacy: bool, fallback: bool = false) -> void:
	var dir := root.path_join("salle_repli" if fallback else ("salle_v1" if legacy else "salle"))
	var path := SaveStore.recovery_path(dir)
	var source := _arena(dir, true, true)
	if legacy:
		source.run["puits_descent"] = MapPool.identity(MapPool.load_def(&"a1", 0))
	if fallback:
		source.run["puits_descent"] = SectorBuilder.draw_puits_descent(
			source.world.world_seed, int(source.run["expedition"]),
			func(_id: StringName, _index: int) -> Dictionary: return {})
	var snap := _room_checkpoint(source)
	var descent: Dictionary = snap["run"]["puits_descent"]
	if legacy:
		snap["run"].erase("puits_descent")
		snap["biome_layout"] = BiomeLayout.checkpoint(source.world.world_seed, BiomeLayout.DESCENTE,
			"arrival", source.sector_def(), {})
		t.check(SaveStore.write(path, "reprise", snap), "Reprise V4 : écriture du format des salles V1")
	var pin: Dictionary = snap.get("biome_layout", {})
	var card := BiomeLayout.descent_def(descent)
	var terrain_id: Dictionary = card.get("gen", {}) if fallback else MapPool.identity(card)
	t.check(not terrain_id.is_empty() and pin.get("terrain") == terrain_id
		and pin.get("version") == (BiomeLayout.LEGACY_VERSION if legacy else BiomeLayout.VERSION)
		and pin.get("seed") == source.world.world_seed
		and pin.get("room") == String(BiomeLayout.DESCENTE) and snap.get("entry") == "arrival",
		"Reprise V4 : version, graine, salle, arrivée effective et identité du terrain écrites")
	var plan := BiomeLayout.build_puits({} if legacy else descent)
	plan["connections"].reverse()
	plan["connections"][0].reverse()
	t.check(pin.get("fingerprint") == BiomeLayout.fingerprint(plan)
		and String(pin.get("fingerprint", "")).length() == 64,
		"Reprise V4 : empreinte indépendante de l'ordre et du sens des connexions")
	for key: String in ["version", "seed", "fingerprint", "entry", "terrain", "arrival"]:
		var altered := snap.duplicate(true)
		altered["biome_layout"][key] = "intrus"
		t.check(source.recovery_problem(altered) != "", "Reprise V4 : épingle altérée refusée (%s)" % key)
	if not legacy:
		var missing := snap.duplicate(true)
		var unavailable: Dictionary = missing["run"]["puits_descent"]
		unavailable["c" if fallback else "fp"] = "introuvable"
		missing["biome_layout"]["fingerprint"] = BiomeLayout.fingerprint(BiomeLayout.build_puits(unavailable))
		t.check("terrain" in source.recovery_problem(missing),
			"Reprise V4 : une empreinte de plan cohérente ne remplace pas un terrain introuvable")
	var original := FileAccess.get_file_as_string(path)
	var permanent_gold: Variant = source.profile.progress.get("gold")
	await t._cleanup(source)

	var disabled := _arena(dir, true, false)
	t.check(disabled.encounter == SectorDefs.START and "Reprise conservée" in disabled.hud.banner
		and FileAccess.get_file_as_string(path) == original,
		"Reprise V4 : les salles désactivées laissent le point de reprise intact")
	await t._cleanup(disabled)

	var newer := snap.duplicate(true)
	newer["run"]["biome_gold"] = 99
	t.check(SaveStore.write(path, "reprise", newer), "Reprise V4 : un second point crée le secours")
	t.check(_corrupt(path), "Reprise V4 : fichier principal rendu illisible")
	var back := _arena(dir, false, true)
	var terrain: TerrainGrid = back.sector_def().get("terrain")
	var expected: TerrainGrid = card["terrain"]
	t.check(back.encounter == BiomeLayout.DESCENTE and back.hero.global_position == pin.get("arrival")
		and terrain != null and terrain.checksum() == expected.checksum()
		and back.sector_version == snap["sector_version"] and back.conflict == null
		and back.run.get("puits_descent") == descent,
		"Reprise V4 : le secours recharge la même salle, la même arrivée et la même visite")
	t.check(back.hero.health.hp == 37 and is_equal_approx(back.hero.zone_cd.remaining, 1.25)
		and back.hero.loadout.weapon_upgrades.count(WEAPON) == 1
		and back.run.get("biome_gold") == 29 and back.profile.progress.get("gold") == permanent_gold
		and back.run.get("rooms_visited") == {"puits_cachot": true, "puits_descente": true}
		and back.run.get("room_rewards") == {"puits_cachot": ["offre_test"]},
		"Reprise V4 : PV, recharge, amélioration unique, or temporaire, visites et gains du secours")
	await t._cleanup(back)


func _corrupt(path: String) -> bool:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		return false
	file.store_string("reprise corrompue")
	file.close()
	return true


func _room_end(case_id: String, reason: String) -> void:
	var dir := root.path_join(case_id)
	var path := SaveStore.recovery_path(dir)
	var source := _arena(dir, true, true)
	var snap := _room_checkpoint(source)
	var terminal := snap.duplicate(true)
	if case_id == "empreinte":
		terminal["biome_layout"]["fingerprint"] = "erronée"
		t.check(SaveStore.write(path, "reprise", terminal), "Reprise V4 : enveloppe valide, empreinte erronée")
	elif case_id == "defaite":
		source.hero.state = Hero.State.DEAD
		source.hero.died.emit()
		terminal = SaveStore.read(path, "reprise")
		t.check(terminal.get("failed") == true and not terminal.get("fallen_this_run", []).is_empty(),
			"Reprise V4 : la chute réelle de l'équipe marque la reprise de salle")
		t.check(_corrupt(path), "Reprise V4 : perte du principal après enregistrement de la défaite")
	else:
		t.check(source.quit_is_abandon(), "Reprise V4 : fermer depuis une salle compte comme un abandon")
		var was_paused := t.get_tree().paused
		source.confirm_voluntary_quit()
		t.get_tree().paused = was_paused
	await t._cleanup(source)

	var back := _arena(dir, true, true)
	var log_entries: Array[Dictionary] = back.world.expedition_log
	t.check(back.encounter == SectorDefs.START and log_entries.size() == 1
		and log_entries[0]["outcome"] == reason and log_entries[0]["expedition"] == snap["run"]["expedition"]
		and back.profile.expeditions_played == 1,
		"Reprise V4 : issue %s comptée au refuge, jamais reprise dans une autre salle (%s)" % [reason, case_id])
	if case_id == "defaite":
		t.check(back.world.fallen_members.size() == 1, "Reprise V4 : la chute reste acquise via le secours")
	if case_id == "empreinte":
		t.check("empreinte" in back.hud.banner and "abandonnée" in back.hud.banner,
			"Reprise V4 : le refus d'une empreinte erronée est signalé")
	await t._cleanup(back)

	t.check(SaveStore.write(path, "reprise", terminal),
		"Reprise V4 : simulation d'une panne avant le nettoyage de la reprise")
	var again := _arena(dir, true, true)
	t.check(again.encounter == SectorDefs.START and again.world.expedition_log.size() == 1
		and again.world.expedition_log[0]["outcome"] == reason and again.profile.expeditions_played == 1
		and not FileAccess.file_exists(path),
		"Reprise V4 : une reprise périmée ne compte pas l'issue deux fois (%s)" % case_id)
	await t._cleanup(again)
