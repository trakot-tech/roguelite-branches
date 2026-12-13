extends RefCounted
## Sans argument : libère l'arène sans quitter volontairement, puis rejoue la reprise.
## Deux processus : ajouter --cb13-write=/tmp/dossier au premier, attendre CB13 READY,
## tuer le processus (SIGKILL), puis --cb13-read=/tmp/dossier au second, même XDG.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const HERO := &"faucheuse"
const FIRST := &"necromancienne"
const CHOSEN := &"revenante"
const POI := &"rb2_poi_07"
const XP := 23
const ESSENCE := 3

var t: Node
var live: TestArena


func run(runner: Node) -> void:
	t = runner
	var root := "user://test_cb13_%d" % Time.get_ticks_usec()
	var mode := "arena"
	var case_filter := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--cb13-write="):
			mode = "write"
			root = arg.trim_prefix("--cb13-write=")
		elif arg.begins_with("--cb13-read="):
			mode = "read"
			root = arg.trim_prefix("--cb13-read=")
		elif arg.begins_with("--cb13-case="):
			case_filter = arg.trim_prefix("--cb13-case=")
	var cases: Array = [true, false] if case_filter.is_empty() else [case_filter == "altar"]
	await t.get_tree().process_frame
	if mode != "read":
		# Le placement et l'action testés appartiennent à deux expéditions indépendantes sur disque.
		for is_altar: bool in cases:
			await _prepare(root.path_join("altar" if is_altar else "landmark"), is_altar, mode == "write")
		if mode == "write":
			print("CB13 READY : seuil et profil relus ; interrompre le processus sans quitter le jeu.")
			while true:
				await t.get_tree().process_frame
			return
	for is_altar: bool in cases:
		var dir := root.path_join("altar" if is_altar else "landmark")
		for retry in range(2):
			await _resume(dir, is_altar)
	if mode == "arena":
		for sub: String in DirAccess.get_directories_at(root):
			var dir := root.path_join(sub)
			for file: String in DirAccess.get_files_at(dir):
				DirAccess.remove_absolute(dir.path_join(file))
			DirAccess.remove_absolute(dir)
		DirAccess.remove_absolute(root)


func _prepare(dir: String, is_altar: bool, keep_live: bool) -> void:
	var p := PlayerProfile.new()
	p.ensure_members()
	if is_altar:
		var quest := ReaperQuest.new()
		for biome: StringName in ReaperQuest.MINIBOSS_BY_BIOME:
			quest.record_miniboss(biome, ReaperQuest.MINIBOSS_BY_BIOME[biome])
		quest.record_secret_boss()
		p.reaper_quest = quest.to_dict()
		ProgressBook.hero(p.progress, HERO)["paths"] = [FIRST, CHOSEN]
		ProgressBook.hero(p.progress, HERO)["path"] = FIRST
	var profile_file := PlayerProfile.path_for(dir)
	var payload := p.to_dict()
	t.check(SaveStore.write(profile_file, PlayerProfile.KIND, payload), "A5 : profil initial réellement écrit")
	var arena := _arena(dir, HERO if is_altar else &"sabreur")
	var hero := arena.local_hero()
	var entered := _cross(arena, BiomeLayout.ENTRY if is_altar else BiomeLayout.CRETES_ENTRY)
	t.check(entered, "A5 : seuil de départ via porte en jeu (" + dir.get_file() + ")")
	if not entered:
		await t._cleanup(arena)
		return
	arena.award(hero.player_slot, hero.data.hero_id, XP, 0, ESSENCE, {&"elites": 1})
	var target := BiomeLayout.CACHOT if is_altar else BiomeLayout.CRETES_RAMPARTS
	t.check(_cross(arena, target), "A5 : vrai seuil après un crédit de salle")
	if arena.encounter != target:
		await t._cleanup(arena)
		return
	var recovery := SaveStore.recovery_path(dir)
	var snap := SaveStore.read(recovery, "reprise")
	var journal: Array = snap.get("run", {}).get("profile_rewards", [])
	t.check(snap.get("sector") == target and journal.size() == 1 and journal[0].get("xp") == XP
		and journal[0].get("essence") == ESSENCE and journal[0].get("stats", {}).get(&"elites") == 1,
		"A5 : un seul crédit XP/essence/élite est épinglé au seuil")
	var before := SaveStore.read(profile_file, PlayerProfile.KIND)
	# Isoler A5 des écritures de démarrage (celles-ci sont le périmètre A6).
	before["p04_g09"] = {"recette": "valeur conservée"}
	t.check(SaveStore.write(profile_file, PlayerProfile.KIND, before, false, false),
		"A5 : champ extension ajouté au vrai fichier avant l'action, sans gains du run")
	var recovery_hash := FileAccess.get_sha256(recovery)
	var interacted := false
	if is_altar:
		# Pose de la halte comme après un nettoyage : on exerce le vrai nœud, la portée
		# et l'interaction courte, sans imposer du combat ou une topologie de génération.
		arena._show_branch_altar(hero.global_position)
		await t._frames(3)
		arena.npc_talk.press(&"interact")
		arena.npc_talk.release(&"interact")
		await t._frames(2)
		interacted = ProgressBook.hero(arena.profile.progress, HERO)["path"] == CHOSEN
	else:
		if is_instance_valid(arena.poulie):
			hero.global_position = arena.poulie.spots[0]
			hero.intent.interact_held = true
			arena._step_landmarks()
			hero.intent.interact_held = false
			interacted = Carnet.state(arena.profile.carnet, POI) == Carnet.OBSERVED
	t.check(interacted, "A5 : interaction en jeu enregistrée (" + dir.get_file() + ")")
	var after := SaveStore.read(profile_file, PlayerProfile.KIND)
	t.check(after.get("p04_g09") == before.get("p04_g09") and after.has("p04_g09")
		and FileAccess.get_sha256(recovery) == recovery_hash, "A5 : extension G09 et seuil déposé inchangés")
	var expected := before.duplicate(true)
	if is_altar:
		ProgressBook.hero(expected["progress"], HERO)["path"] = CHOSEN
	else:
		expected["carnet"] = {String(POI): String(Carnet.OBSERVED)}
	t.check(after == expected and _credits(PlayerProfile.from_dict(after), hero.data.hero_id) == [0, 0, 0],
		"A5 : seuls les champs de l'action changent, aucun crédit prématuré sur disque")
	if keep_live:
		arena.process_mode = Node.PROCESS_MODE_DISABLED
		live = arena
	else:
		await t._cleanup(arena)


func _resume(dir: String, is_altar: bool) -> void:
	var hero := HERO if is_altar else &"sabreur"
	var arena := _arena(dir, hero)
	var target := BiomeLayout.CACHOT if is_altar else BiomeLayout.CRETES_RAMPARTS
	t.check(arena.encounter == target and arena.recovered_from.get("sector") == target
		and arena.world.expedition_log.is_empty(), "A5 : vraie reprise de seuil, pas abandon (" + dir.get_file() + ")")
	var recovered := _credits(arena.profile, hero)
	var action_ok: bool = ProgressBook.hero(arena.profile.progress, HERO)["path"] == CHOSEN if is_altar \
		else Carnet.state(arena.profile.carnet, POI) == Carnet.OBSERVED
	t.check(recovered == [XP, ESSENCE, 1] and action_ok,
		"A5 : choix/repère durable et crédit rejoué une fois : " + str(recovered))
	await t._cleanup(arena)


func _credits(profile: PlayerProfile, hero: StringName) -> Array:
	var record := ProgressBook.hero(profile.progress, hero)
	return [record["xp"], profile.progress["essence"], record["stats"][&"elites"]]


func _arena(dir: String, hero: StringName) -> TestArena:
	var arena := ARENA.instantiate() as TestArena
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.p04_world_memory = true
	arena.p04_landmarks = true
	arena.net_config = {"mode": "solo", "save_dir": dir, "hero": hero, "recovery": "resume",
		"guide": false, "no_journal": true}
	(arena.get_node("Hero") as Hero).use_device_input = false
	t.add_child(arena)
	return arena


func _cross(arena: TestArena, want: StringName) -> bool:
	for gate: SectorGate in arena.gates:
		if gate.is_open and gate.data.get("to") == want:
			arena.local_hero().global_position = RunGraph.gate_foot(gate.data)
			arena._process_gates(SectorGate.HOLD_TIME)
			if arena.encounter != want:
				print("A5 seuil non franchi : ", arena.encounter, " → ", want, " hold=", gate.hold)
			return arena.encounter == want
	print("A5 portes / ", arena.encounter, " : ", arena.gates.map(func(g: SectorGate) -> Array: return [g.id(), g.data.get("to"), g.is_open]))
	return false
