extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_world()
	test_decors_and_texts()
	await test_finish_without_examining()
	await test_chain_with_save()


func test_world() -> void:
	var w := WorldState.from_dict({"expeditions_started": 1})
	t.check(w.amber_progress == 0 and w.techniques_unlocked.is_empty(), "Ambre : ancien monde lisible")
	t.check(w.amber_site(&"a1") == 0 and not w.examine_amber(&"a1") and not w.examine_amber(&"refuge"),
		"Ambre : relevé indisponible avant l’empreinte et niche fermée")
	w.begin_expedition()
	w.record_phenomenon_witnessed(&"a1", &"a1_intro", true)
	t.check(w.examine_amber(&"a1") and not w.examine_amber(&"refuge"),
		"Ambre : le relevé peut précéder la conduite, insuffisant seul")
	w.end_expedition()
	w = WorldState.from_dict(w.to_dict())
	w.begin_expedition()
	t.check(w.examine_amber(&"b1") and w.amber_niche_ready(), "Ambre : pistes indépendantes réunies sur deux expéditions")
	t.check(w.examine_amber(&"refuge") and not w.examine_amber(&"refuge"), "Ambre : la Pierre s’ouvre une seule fois")
	w = WorldState.from_dict(w.to_dict())
	w.begin_expedition()
	t.check(w.techniques_unlocked.count(TechniqueDefs.AMBER) == 1 and not w.can_examine_amber(WorldState.AMBER_STONE),
		"Ambre : technique et niche conservées après relecture")


func test_decors_and_texts() -> void:
	var missing: Array[String] = []
	for id: StringName in [&"a1", &"b1", SectorDefs.START]:
		var legacy: Dictionary = SectorDefs.SECTORS[id]
		if not NpcPlacer.valid(AmberMarker.placement(id, legacy)):
			missing.append("%s J7" % id)
		if id == SectorDefs.START:
			continue
		var count := MapPool.size(id)
		if count == 0:
			missing.append("%s réservoir vide" % id)
		for i: int in count:
			var d := MapPool.load_def(id, i)
			if d.is_empty() or not NpcPlacer.valid(AmberMarker.placement(id, d)):
				missing.append("%s/%d" % [id, i])
	t.check(missing.is_empty(), "Ambre : appui et dégagement pour chaque décor J7 et carte du réservoir J8 %s" % str(missing))
	var texts: Array[String] = []
	for key: String in ["examiner", "conduite", "releve", "niche"]:
		texts.append(GuideTexts.text("mystere." + key))
	for id: String in ["vernelle.ambre.niche_prete", "vernelle.ambre.niche_ouverte"]:
		texts.append_array(NpcLines.boxes(id))
	var combined := "\n".join(texts).to_lower()
	t.check(texts.size() == 6 and not combined.contains("mystere.") and not combined.contains("repaire")
		and not combined.contains("boss") and not combined.contains("chef") and not combined.contains("→"),
		"Ambre : libellés présents, aucune indication vers le chef")


func new_arena(dir: String = "") -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.generated_routes = false
	arena.dug_sites_enabled = false
	arena.save_dir = dir
	arena.net_config = {"recovery": "resume"}
	var hero: Hero = arena.get_node("Hero")
	hero.use_device_input = false
	t.add_child(arena)
	arena.npc_talk.read_device = false
	await t._frames(2)
	return arena


func test_finish_without_examining() -> void:
	var arena := await new_arena()
	var both_open: bool = arena.gate_by_id(&"exit_a").is_open and arena.gate_by_id(&"exit_b").is_open
	arena._take_gate(arena.gate_by_id(&"exit_b"))
	var route_open: bool = arena.gate_by_id(&"b1_exit").is_open
	arena._take_gate(arena.gate_by_id(&"b1_exit"))
	var access_open: bool = arena.gate_by_id(&"to_lair").is_open
	arena._take_gate(arena.gate_by_id(&"to_lair"))
	var result := arena.gate_by_id(&"lair_return")
	var initially_closed: bool = not result.is_open
	# Isoler le contrat de progression en simulant le signal de défaite du chef.
	arena._on_enemy_defeated(arena.tier_boss)
	var return_open: bool = result.is_open
	arena._take_gate(result)
	t.check(both_open and route_open and access_open and initially_closed and return_open
		and arena.encounter == SectorDefs.START and arena.world.prototype_content_end and arena.world.amber_progress == 0,
		"Ambre : portes et fin de démo franchissables sans examiner")
	arena.queue_free()
	await t._frames(2)


func move_to_marker(arena: TestArena) -> bool:
	if arena.amber_marker == null:
		t.check(false, "Ambre : décor présent en %s" % arena.encounter)
		return false
	arena.hero.global_position = arena.amber_marker.global_position - Vector2(0, 1)
	arena.hero.velocity = Vector2.ZERO
	await t._frames(4)
	return true


func tap(arena: TestArena) -> void:
	arena.npc_talk.press(&"interact")
	arena.npc_talk.release(&"interact")
	await t._frames(2)


func test_chain_with_save() -> void:
	# Répertoire propre à cette exécution, distinct des données de jeu.
	var dir := "user://test_mystere/%d" % Time.get_ticks_usec()
	var arena := await new_arena(dir)
	arena._take_gate(arena.gate_by_id(&"exit_b"))
	t.check(arena.imprint == null and arena.world.amber_progress == 0, "Ambre : première expédition sans affleurement ni validation automatique")
	var at_pipe: bool = await move_to_marker(arena)
	if not at_pipe:
		arena.queue_free()
		return
	arena.npc_talk.press(&"interact")
	await t._frames(24)
	arena.npc_talk.release(&"interact")
	await t._frames(2)
	t.check(arena.world.amber_progress == 0, "Ambre : la proximité et le maintien ne valident rien")
	await tap(arena)
	t.check(arena.world.amber_progress == WorldState.AMBER_PIPE, "Ambre : la conduite est relevée à l’appui court")
	arena.queue_free()
	await t._frames(2)
	arena = await new_arena(dir)
	t.check(arena.encounter == &"b1" and arena.world.amber_progress == WorldState.AMBER_PIPE,
		"Ambre : relevé conservé après une panne en route")
	arena.world.record_tier_boss_victory()
	arena.load_sector(SectorDefs.START)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	t.check(arena.amber_marker == null, "Ambre : relevé gravé absent même après la victoire, avant l’affleurement")
	arena.hero.global_position = Vector2(170, 264)
	arena.hero.velocity = Vector2.ZERO
	for i: int in 150:
		if arena.world.supernatural_intro_seen:
			break
		await t._frames(1)
	t.check(arena.world.supernatural_intro_seen, "Ambre : exposition à l’empreinte en jeu")
	var at_rubbing: bool = await move_to_marker(arena)
	if not at_rubbing:
		arena.queue_free()
		return
	await tap(arena)
	t.check(arena.world.amber_niche_ready(), "Ambre : relevé gravé validé à l’appui court, après observation")
	arena.load_sector(SectorDefs.START)
	if is_instance_valid(arena.hud.report_panel):
		arena.hud.report_panel.queue_free()
	t.check(NpcLines.pick_main(&"vernelle", NpcLines.context(arena.world)) == "vernelle.ambre.niche_prete",
		"Ambre : Vernelle rapproche les deux relevés au Refuge")
	var at_stone: bool = await move_to_marker(arena)
	if not at_stone:
		arena.queue_free()
		return
	await tap(arena)
	await tap(arena)
	t.check(arena.amber_marker.opened and arena.world.techniques_unlocked.count(TechniqueDefs.AMBER) == 1,
		"Ambre : ouverture visible, technique accordée une seule fois")
	arena.queue_free()
	await t._frames(2)
	arena = await new_arena(dir)
	t.check(arena.amber_marker != null and arena.amber_marker.opened and not arena.amber_marker.examinable
		and arena.world.techniques_unlocked.count(TechniqueDefs.AMBER) == 1,
		"Ambre : niche ouverte et technique conservées après redémarrage immédiat au Refuge")
	arena.queue_free()
	await t._frames(2)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
