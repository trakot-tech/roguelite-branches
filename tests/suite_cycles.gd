extends RefCounted
## Cycles et mystères (docs/CYCLES_RAPPORT.md) : brume des filets (habitants), superposition avec l'affleurement,
## accès au chef, piste du filet d'avant, anciennes sauvegardes, coop hors ligne, déterminisme par graine.

const ARENA := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_plan_determinism()
	test_spawns()
	test_all_combinations_j7()
	test_combinations_pool()
	test_mystery_logic()
	test_old_saves()
	test_texts()
	await test_arena_superposition_and_chief()
	await test_arena_mystery_chain()


# --- Plan de la brume ----------------------------------------------------------------------------

func test_plan_determinism() -> void:
	var same: bool = true
	var only_routes: bool = true
	var none_early: bool = true
	var seen_mist: int = 0
	var seen_clear: int = 0
	var seen_both: int = 0
	var differs: bool = false
	for seed_value: int in [0, 1, 77, 123456, 987654321]:
		for ex: int in range(1, 60):
			var p1: Array[String] = MistDefs.plan(seed_value, ex, 1)
			var p2: Array[String] = MistDefs.plan(seed_value, ex, 1)
			same = same and p1 == p2
			if p1 != MistDefs.plan(seed_value + 1, ex, 1):
				differs = true
			for s: String in p1:
				only_routes = only_routes and MistDefs.SECTORS.has(StringName(s))
			if ex < MistDefs.FIRST_EXPEDITION:
				none_early = none_early and p1.is_empty()
			none_early = none_early and MistDefs.plan(seed_value, ex, 0).is_empty()
			if p1.is_empty():
				seen_clear += 1
			else:
				seen_mist += 1
			if p1.size() == 2:
				seen_both += 1
	t.check(same and differs, "Brume : plan identique pour une même graine et un même départ, variable d'une graine à l'autre")
	t.check(only_routes, "Brume : jamais au Refuge, au Carrefour ni au repaire")
	t.check(none_early, "Brume : rien à la première expédition ni avant une victoire de palier (cycle tardif)")
	t.check(seen_mist > 20 and seen_clear > 20 and seen_both > 0,
		"Brume : présente et absente selon les départs (%d / %d, %d doubles)" % [seen_mist, seen_clear, seen_both])
	# Garantie de la piste : indices réunis -> jamais deux départs pairs sans brume.
	var forced_ok: bool = true
	for seed_value: int in range(0, 40):
		for ex: int in range(2, 30, 2):
			forced_ok = forced_ok and not MistDefs.plan(seed_value, ex, 1, true).is_empty()
	t.check(forced_ok, "Brume : expérience du filet en attente -> brume garantie à chaque départ pair")
	# Superposition réelle : un même départ peut porter brume ET affleurement sur un même secteur.
	var overlap: int = 0
	for seed_value: int in range(0, 30):
		var w := WorldState.new()
		w.world_seed = seed_value
		w.supernatural_intro_seen = true
		w.tier_boss_defeats = 1
		for ex: int in range(2, 12):
			w.expeditions_started = ex
			var ph: Dictionary = w.plan_phenomena(false)
			for s: String in MistDefs.plan(seed_value, ex, 1):
				if ph.has(StringName(s)):
					overlap += 1
	t.check(overlap > 0, "Brume + affleurement : superposition tirée sur un même secteur (%d cas)" % overlap)
	t.check(not MistDefs.in_run({}, &"a1") and not MistDefs.in_run({"brume": 5}, &"a1")
		and not MistDefs.in_run({"brume": ["repaire", "carrefour"]}, &"repaire") and MistDefs.in_run({"brume": ["b1"]}, &"b1"),
		"Brume : plan absent ou invalide (ancienne reprise, donnée altérée) lu sans erreur")


func test_spawns() -> void:
	var def: Dictionary = SectorDefs.SECTORS[&"b1"]
	var clear := MistDefs.spawns(def, false)
	var misty := MistDefs.spawns(def, true)
	var all_posts: Array = (def["grunts"] as Array) + (def["lanceurs"] as Array)
	var same_posts: bool = (misty["grunts"] as Array).size() == all_posts.size()
	for p: Vector2 in all_posts:
		same_posts = same_posts and (misty["grunts"] as Array).has(p)
	t.check(clear["grunts"] == def["grunts"] and clear["lanceurs"] == def["lanceurs"] and int(clear["terres"]) == 0,
		"Brume : hors brume, habitants inchangés")
	t.check(same_posts and (misty["lanceurs"] as Array).is_empty() and int(misty["terres"]) == 2,
		"Brume : les lanceurs se terrent, des rôdeurs tiennent les mêmes postes (même nombre)")
	t.check(is_equal_approx(MistDefs.detect_scale(false), 1.0) and MistDefs.detect_scale(true) < 1.0,
		"Brume : détection des rôdeurs réduite seulement dans la brume")


func _with_mist(def: Dictionary, misty: bool) -> Dictionary:
	var d: Dictionary = def.duplicate()
	var sp := MistDefs.spawns(def, misty)
	d["grunts"] = sp["grunts"]
	d["lanceurs"] = sp["lanceurs"]
	return d


## Toutes les combinaisons J7 : {aucun phénomène, chaque disposition d'affleurement} x {sans, avec brume}, par secteur.
func test_all_combinations_j7() -> void:
	var errors: Array[String] = []
	var combos: int = 0
	for sector: StringName in MistDefs.SECTORS:
		var base: Dictionary = SectorDefs.SECTORS[sector]
		var layouts: Array = [&""]
		layouts.append_array(PhenomenaDefs.cycle_layouts(sector))
		for misty: bool in [false, true]:
			var d := _with_mist(base, misty)
			for lay: StringName in layouts:
				combos += 1
				errors.append_array(RunGraph.validate_sector(sector, d))
				if lay != &"":
					errors.append_array(RunGraph.validate_phenomenon(sector, d, PhenomenaDefs.LAYOUTS[lay]))
				var count: int = (d["grunts"] as Array).size() + (d["lanceurs"] as Array).size()
				if count != (base["grunts"] as Array).size() + (base["lanceurs"] as Array).size():
					errors.append("%s/%s : nombre d'habitants changé" % [sector, lay])
				if d["gates"] != base["gates"]:
					errors.append("%s : sorties changées" % sector)
	# Graphe complet : chaque route embrumée, le chef reste atteignable depuis le Refuge par chaque route.
	for misty_sectors: Array in [[], [&"a1"], [&"b1"], [&"a1", &"b1"]]:
		var sectors: Dictionary = SectorDefs.SECTORS.duplicate()
		for s: StringName in misty_sectors:
			sectors[s] = _with_mist(SectorDefs.SECTORS[s], true)
		errors.append_array(RunGraph.validate(sectors, SectorDefs.START, SectorDefs.CONVERGENCE, SectorDefs.LAIR))
	t.check(errors.is_empty() and combos == 2 * (2 * 3), "Combinaisons J7 (%d) : sorties, affleurements et accès au chef valides %s" % [combos, str(errors)])


## Cartes du réservoir J8 (terrain creusé par défaut) : brume et tracés d'affleurement calculés.
func test_combinations_pool() -> void:
	var problems: Array[String] = []
	var checked: int = 0
	for sector: StringName in MistDefs.SECTORS:
		for i: int in MapPool.size(sector):
			var d := MapPool.load_def(sector, i)
			if d.is_empty():
				continue
			checked += 1
			var md := _with_mist(d, true)
			if (md["grunts"] as Array).size() != (d["grunts"] as Array).size() + (d["lanceurs"] as Array).size():
				problems.append("%s/%d habitants" % [sector, i])
			if md["gates"] != d["gates"] or md.get("terrain") != d.get("terrain"):
				problems.append("%s/%d géométrie" % [sector, i])
			if not NpcPlacer.valid(MistMarker.placement(sector, d)):
				problems.append("%s/%d piquet" % [sector, i])
	t.check(problems.is_empty(), "Réservoir J8 (%d cartes) : brume sans effet sur la géométrie, piquet posé partout %s" % [checked, str(problems)])
	var missing: Array[String] = []
	for id: StringName in [&"a1", &"b1", SectorDefs.START]:
		var p := MistMarker.placement(id, SectorDefs.SECTORS[id])
		if not NpcPlacer.valid(p):
			missing.append(String(id))
			continue
		var amber := AmberMarker.placement(id, SectorDefs.SECTORS[id])
		if NpcPlacer.valid(amber) and amber.distance_to(p) < MistMarker.MIN_GAP:
			missing.append("%s trop près de l'ambre" % id)
	t.check(missing.is_empty(), "Filet : piquets et filet du Refuge posés sur un appui, à l'écart de l'ambre (J7) %s" % str(missing))


# --- Piste du filet d'avant -----------------------------------------------------------------------

func test_mystery_logic() -> void:
	var p: int = 0
	t.check(MistMystery.examinable(p, &"a1") and MistMystery.examinable(p, &"b1") and not MistMystery.examinable(p, SectorDefs.START)
		and not MistMystery.examinable(p, SectorDefs.LAIR), "Filet : deux piquets examinables, filet du Refuge jamais")
	var r := MistMystery.examine(p, &"a1", true)
	t.check(int(r["progress"]) == MistMystery.PEG_A and String(r["key"]) == "piquet_a" and not MistMystery.trial_done(int(r["progress"])),
		"Filet : un piquet seul est un indice, même dans la brume (ordre libre)")
	p = int(r["progress"])
	t.check(not MistMystery.examinable(p, &"a1") and MistMystery.examinable(p, &"b1"), "Filet : indice relevé une seule fois")
	r = MistMystery.examine(p, &"b1", false)
	p = int(r["progress"])
	t.check(MistMystery.clues_done(p) and MistMystery.awaiting_trial(p), "Filet : deux indices réunis")
	r = MistMystery.examine(p, &"b1", false)
	t.check(int(r["progress"]) == p and String(r["key"]) == "piquet_sec" and not bool(r["changed"]),
		"Filet : sans brume, la rainure reste sèche (aucune progression)")
	r = MistMystery.examine(p, &"a1", true)
	p = int(r["progress"])
	t.check(MistMystery.trial_done(p) and String(r["key"]) == "filet" and not MistMystery.examinable(p, &"a1")
		and not MistMystery.examinable(p, &"b1"), "Filet : l'expérience réussit dans la brume, une seule fois")
	# Indépendance avec la ligne d'ambre.
	var w := WorldState.new()
	w.amber_progress = WorldState.AMBER_CLUES | WorldState.AMBER_STONE
	var ctx := NpcLines.context(w)
	t.check(not bool(ctx["piquet_vu"]) and not bool(ctx["filet_ancien"]), "Filet : la ligne d'ambre complète n'avance pas le filet")
	w = WorldState.new()
	w.mist_progress = MistMystery.CLUES | MistMystery.TRIAL
	t.check(w.amber_progress == 0 and not w.amber_niche_ready() and bool(NpcLines.context(w)["filet_ancien"]),
		"Filet : le filet complet n'avance pas la ligne d'ambre")
	t.check(NpcLines.matches(NpcLines.line("neve.filet.ancien"), NpcLines.context(w))
		and NpcLines.matches(NpcLines.line("lisandre.ambiance.filet_ancien"), NpcLines.context(w))
		and not NpcLines.matches(NpcLines.line("neve.filet.ancien"), NpcLines.context(WorldState.new())),
		"Filet : répliques de Nève et Lisandre seulement après l'expérience")


func test_old_saves() -> void:
	var old := WorldState.from_dict({"expeditions_started": 4, "amber_progress": 3})
	t.check(old.mist_progress == 0 and old.amber_progress == 3, "Filet : ancien monde (sans champ) lu, piste vierge, ambre conservée")
	var bad := WorldState.from_dict({"mist_progress": "x"})
	var orphan := WorldState.from_dict({"mist_progress": MistMystery.TRIAL | MistMystery.PEG_A | 64})
	t.check(bad.mist_progress == 0 and orphan.mist_progress == MistMystery.PEG_A,
		"Filet : valeur altérée ignorée ; expérience sans ses deux indices non reconnue")
	var w := WorldState.new()
	w.mist_progress = MistMystery.CLUES | MistMystery.TRIAL
	t.check(WorldState.from_dict(w.to_dict()).mist_progress == w.mist_progress, "Filet : champ conservé par la sauvegarde")
	var saved: String = var_to_str({"brume": MistDefs.plan(3, 6, 1, true)})
	var back: Variant = str_to_var(saved)
	t.check(back is Dictionary and MistDefs.in_run(back, StringName(String((back["brume"] as Array)[0]))),
		"Brume : plan de l'expédition relu depuis un point de reprise")


func test_texts() -> void:
	var texts: Array[String] = [GuideTexts.text("brume.arrivee")]
	for k: String in ["piquet_a", "piquet_b", "piquet_sec", "filet"]:
		texts.append(GuideTexts.text("filet." + k))
	for id: String in ["neve.filet.ancien", "neve.ambiance.piquet", "lisandre.ambiance.filet_ancien"]:
		texts.append_array(NpcLines.boxes(id))
	var combined := "\n".join(texts).to_lower()
	var ok: bool = texts.size() == 8 and GuideTexts.has("brume.arrivee")
	for k: String in ["piquet_a", "piquet_b", "piquet_sec", "filet"]:
		ok = ok and GuideTexts.has("filet." + k)
	for word: String in ["repaire", "chef", "boss", "→", "quête"]:
		ok = ok and not combined.contains(word)
	t.check(ok, "Cycles : libellés présents, aucune indication vers le chef ni flèche de quête")


# --- En jeu -----------------------------------------------------------------------------------------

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


func _count(arena: TestArena, cls: Variant) -> int:
	var n: int = 0
	for c: Node in arena.actors.get_children():
		if is_instance_of(c, cls) and not c.is_queued_for_deletion():
			n += 1
	return n


func test_arena_superposition_and_chief() -> void:
	var arena := await new_arena()
	arena.world.supernatural_intro_seen = true
	arena.world.tier_boss_defeats = 1
	arena.run["phenomena"] = {&"b1": &"b1_alt"}
	arena.run["brume"] = ["b1"]
	arena._take_gate(arena.gate_by_id(&"exit_b"))
	var grunts: int = _count(arena, Grunt)
	var lanceurs: int = _count(arena, Lanceur)
	var scale_ok: bool = true
	for c: Node in arena.actors.get_children():
		if c is Grunt:
			scale_ok = scale_ok and is_equal_approx((c as Grunt).detect_scale, MistDefs.GRUNT_DETECT_SCALE)
	t.check(arena.encounter == &"b1" and lanceurs == 0 and grunts == 3 and scale_ok,
		"Brume en jeu : aucun lanceur, trois rôdeurs myopes aux mêmes postes (%d / %d)" % [grunts, lanceurs])
	t.check(arena.imprint != null and arena.mist_veil != null and arena.mist_veil.imprint == arena.imprint
		and arena.hud.banner == GuideTexts.text("brume.arrivee"),
		"Brume + affleurement : les deux phénomènes tiennent le même secteur, bannière lisible")
	arena.imprint._set_phase(Imprint.Phase.SURFACED, 3.0)
	t.check(arena.mist_veil.torn_zone() == arena.imprint.layout["zone"], "Brume + affleurement : la brume se déchire dans la zone qui affleure")
	var m: Dictionary = arena.meta()
	t.check(MistDefs.in_run(m["run"], &"b1"), "Coop : le plan de brume voyage dans la méta existante (protocole inchangé)")
	arena._take_gate(arena.gate_by_id(&"b1_exit"))
	var lair_open: bool = arena.gate_by_id(&"to_lair").is_open
	t.check(arena.mist_veil == null and lair_open, "Accès au chef : Carrefour sans brume, accès ouvert")
	arena._take_gate(arena.gate_by_id(&"to_lair"))
	t.check(arena.encounter == SectorDefs.LAIR and arena.tier_boss != null and arena.mist_veil == null,
		"Accès au chef : le chef est présent au repaire après une route embrumée et affleurante")
	arena.queue_free()
	await t._frames(2)
	# Même départ, sans brume : habitants d'origine (lanceurs présents), aucune bannière de brume.
	arena = await new_arena()
	arena.run["brume"] = []
	arena._take_gate(arena.gate_by_id(&"exit_b"))
	t.check(_count(arena, Lanceur) == 2 and arena.mist_veil == null, "Brume absente : les lanceurs tiennent leurs postes")
	arena.queue_free()
	await t._frames(2)


## Isole l'examen : les habitants du secteur sont retirés (ils pourraient interrompre le héros).
func _calm(arena: TestArena) -> void:
	for c: Node in arena.actors.get_children():
		if c is Enemy:
			arena.actors.remove_child(c)
			c.queue_free()
	for c: Node in arena.get_children():
		if c is EnemyProjectile:
			arena.remove_child(c)
			c.queue_free()


func _move_to(arena: TestArena, h: Hero) -> bool:
	_calm(arena)
	if arena.mist_marker == null:
		t.check(false, "Filet : piquet présent en %s" % arena.encounter)
		return false
	# Un tir parti avant le retrait peut avoir projeté le héros : il se remet, puis rejoint le piquet.
	await t._frames(60)
	h.global_position = arena.mist_marker.global_position - Vector2(0, 1)
	h.velocity = Vector2.ZERO
	await t._frames(12)
	return true


func _tap(arena: TestArena) -> void:
	arena.npc_talk.press(&"interact")
	arena.npc_talk.release(&"interact")
	await t._frames(2)


func test_arena_mystery_chain() -> void:
	var dir := "user://test_cycles/%d" % Time.get_ticks_usec()
	var arena := await new_arena(dir)
	arena._take_gate(arena.gate_by_id(&"exit_b"))
	if not await _move_to(arena, arena.hero):
		arena.queue_free()
		return
	t.check(arena.world.mist_progress == 0 and arena.mist_marker.examinable, "Filet : la proximité ne valide rien")
	var h: Hero = arena.hero
	var diag: String = "invite=%s sol=%s etat=%d bloque=%s pnj=%s verrou=%s piquet=%s heros=%s" % [arena.amber_invite(h) != "",
		h.is_on_floor(), h.state, arena.npc_talk._blocked(), arena.npc_talk.nearest_npc(h) != null, arena.npc_talk._unlock_pending,
		arena.mist_marker.global_position, h.global_position]
	await _tap(arena)
	t.check(arena.world.mist_progress == MistMystery.PEG_B and arena.hud.banner == GuideTexts.text("filet.piquet_b")
		and not arena.mist_marker.examinable, "Filet : premier piquet relevé à l'appui court (%s)" % diag)
	arena.queue_free()
	await t._frames(2)
	arena = await new_arena(dir)
	t.check(arena.encounter == &"b1" and arena.world.mist_progress == MistMystery.PEG_B,
		"Filet : indice conservé après une panne en route (reprise)")
	arena.load_sector(SectorDefs.START)
	if is_instance_valid(arena.hud.report_panel):
		arena.hud.report_panel.queue_free()
	t.check(arena.mist_marker == null, "Filet : aucun filet au Refuge avant l'expérience")
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	# Coop hors ligne : l'invité examine ; l'hôte arbitre (même chemin que le paquet réseau).
	var guest: Hero = arena.spawn_guest(&"mage")
	await t._frames(4)
	if not await _move_to(arena, guest):
		arena.queue_free()
		return
	t.check(arena.examine_amber(guest) and arena.world.mist_progress == MistMystery.CLUES,
		"Coop : l'invité relève le second piquet, l'hôte l'enregistre")
	t.check(arena.meta().get("piquet") is Dictionary and bool(arena.meta()["piquet"]["ready"]),
		"Coop : état du piquet transmis à l'invité par une clé facultative")
	arena.run["brume"] = []
	t.check(arena.examine_amber(guest) and arena.world.mist_progress == MistMystery.CLUES
		and arena.hud.banner == GuideTexts.text("filet.piquet_sec"), "Filet : par temps clair, rainure sèche, rien ne change")
	arena.run["brume"] = ["a1"]
	t.check(arena.misty_here() and arena.examine_amber(guest) and MistMystery.trial_done(arena.world.mist_progress)
		and arena.mist_marker.done and not arena.mist_marker.examinable, "Filet : dans la brume, l'expérience réussit et le piquet garde un brin")
	arena.remove_guest()
	arena.load_sector(SectorDefs.START)
	if is_instance_valid(arena.hud.report_panel):
		arena.hud.report_panel.queue_free()
	t.check(arena.mist_marker != null and arena.mist_marker.site == MistMystery.NET and not arena.mist_marker.examinable,
		"Filet : conséquence durable, le filet est tendu au Refuge")
	arena.queue_free()
	await t._frames(2)
	arena = await new_arena(dir)
	t.check(arena.encounter == SectorDefs.START and MistMystery.trial_done(arena.world.mist_progress)
		and arena.mist_marker != null and arena.mist_marker.site == MistMystery.NET,
		"Filet : piste et décor conservés après redémarrage")
	arena.queue_free()
	await t._frames(2)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
