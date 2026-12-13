extends RefCounted
## G08 · pilote natif du Refuge V4, sans nouvel acteur ni nouveau champ de sauvegarde.
const ARENA := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var dir := "user://test_p04_g08_accueil_%d" % Time.get_ticks_usec()
	var off := _arena(dir, false)
	var def := off.sector_def()
	var native: Vector2 = NpcPlacer.placements(SectorDefs.START, def).get(&"vernelle", Vector2.INF)
	var old := _vernelles(off)
	t.check(old.size() == 1 and old[0].position == native,
		"G08 accueil OFF : une seule Vernelle au poste natif %s" % [native])
	var native_line := old[0].main_line if old.size() == 1 else -1
	if old.size() == 1:
		off.local_hero().global_position = old[0].global_position - Vector2(40, 0)
	await t._frames(3)
	t.check(off._g08_welcome == null and old.size() == 1 and old[0].current_anim() == &"idle",
		"G08 accueil OFF : l'approche n'arme ni ne déclenche de geste supplémentaire")
	await t._cleanup(off)

	var on := _arena(dir, true)
	var actors := _vernelles(on)
	t.check(actors.size() == 1 and actors[0].position == native and actors[0].main_line == native_line
		and on._g08_welcome == actors[0],
		"G08 accueil ON : même poste, même dialogue, une seule entité prête")
	if actors.size() == 1:
		on.local_hero().global_position = actors[0].global_position - Vector2(100, 0)
	await t._frames(3)
	t.check(is_instance_valid(on._g08_welcome) and actors[0].current_anim() == &"idle",
		"G08 accueil ON : le geste attend une vraie approche")
	if actors.size() == 1:
		on.local_hero().global_position = actors[0].global_position - Vector2(40, 0)
	await t._frames(3)
	t.check(on._g08_welcome == null and actors.size() == 1 and actors[0].current_anim() == &"cane_tap"
		and not on.npc_talk.is_open(),
		"G08 accueil ON : le geste natif est déclenché une seule fois sans imposer de dialogue")
	await t._frames(45)
	t.check(on._g08_welcome == null and actors.size() == 1 and actors[0].current_anim() == &"idle",
		"G08 accueil ON : rester à portée ne relance pas le geste")
	on.world.tension = 9
	var gate := on.gate_by_id(&"exit_a")
	var hero := on.local_hero()
	t.check(gate != null and gate.is_open and hero != null and not on.npc_talk.is_open(),
		"G08 accueil : porte native ouverte, aucun dialogue imposé")
	if gate != null and hero != null:
		hero.global_position = RunGraph.gate_foot(gate.data)
		on._process_gates(SectorGate.HOLD_TIME)
		await t._frames(2)
	t.check(on.encounter == BiomeLayout.ENTRY and on.conflict == null and on.run_corruption() == 0
		and on.world.tension == 9 and _vernelles(on).is_empty(),
		"G08 accueil : départ V4 sans PNJ parasite, conflit, ni corruption")
	await t._cleanup(on)

	var resumed := _arena(dir, true)
	t.check(resumed.encounter == BiomeLayout.ENTRY and resumed.conflict == null
		and resumed.run_corruption() == 0 and _vernelles(resumed).is_empty(),
		"G08 accueil : vraie reprise depuis le dossier isolé, sans PNJ ajouté")
	resumed._arrival_reason = "abandon"
	resumed.load_sector(SectorDefs.START)
	actors = _vernelles(resumed)
	t.check(actors.size() == 1 and actors[0].position == native and actors[0].main_line == native_line
		and resumed._g08_welcome == actors[0],
		"G08 accueil : retour au Refuge, même poste et aucune duplication")
	await t._cleanup(resumed)
	var rollback := _arena(dir, false)
	actors = _vernelles(rollback)
	t.check(actors.size() == 1 and actors[0].position == native,
		"G08 accueil : OFF relit les mêmes sauvegardes et retrouve le poste natif")
	await t._cleanup(rollback)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _arena(dir: String, enabled: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.experimental_biomes = true
	arena.net_config = {"save_dir": dir, "hero": &"sabreur", "recovery": "resume",
		"net_test": true, "p04_g08_accueil": enabled}
	var hero := arena.get_node_or_null("Hero") as Hero
	if hero != null:
		hero.use_device_input = false
	t.add_child(arena)
	return arena


func _vernelles(arena: TestArena) -> Array[NpcActor]:
	var out: Array[NpcActor] = []
	for n: Node in arena.actors.get_children():
		if n is NpcActor and n.npc_id == &"vernelle" and not n.is_queued_for_deletion():
			out.append(n)
	return out
