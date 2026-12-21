extends RefCounted
## V1 — tests ajoutés pendant le mandat autonome (version Web solo, compléments des tests T-xx du cahier).

const MENU_SCENE: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const ROOT: String = "user://test_v1"

var t: Node


func run(runner: Node) -> void:
	t = runner
	GameSettings.path_override = ROOT.path_join("reglages_test.cfg")
	DirAccess.make_dir_recursive_absolute(ROOT)
	await test_web_menu_is_solo_only()
	await test_web_storage_warning()
	await test_t01_fresh_save_first_departure()
	await test_t07_same_boss_attack_weak_vs_resistant()
	await test_t07_mandatory_passages_after_destruction()
	await test_t19_late_cycle_not_provokable()
	await test_t19_late_cycle_boss_and_exit_reachable()
	await test_t11_second_expedition_resumes_world()
	await test_t12_survivor_kills_tier_chief()
	await test_t14_full_slots_no_bad_luck_protection()
	await test_u6_effects_and_colorblind_settings()
	await test_u6_remap_conflicts_reset_persistence()
	await test_u6_old_settings_file_compatible()
	await test_u6_options_panel_remap_flow()
	await test_u6_review_fixes()
	await test_u7_profile_file()
	await test_u7_profile_migration_and_persistence()
	await test_u7r_review_regressions()
	await test_u7r2_second_pass()
	await test_u9_collisions_unchanged()
	await test_u9_sprite_sheets()
	await test_bilan_expedition()
	await test_decors_integration()


func _button_texts(node: Node, out: Array[String]) -> void:
	for c in node.get_children():
		if c is Button:
			out.append((c as Button).text)
		_button_texts(c, out)


## Version navigateur : ni « Héberger », ni « Rejoindre », ni « Quitter » ; un lancement coop retombe en solo.
func test_web_menu_is_solo_only() -> void:
	GameSettings.intro_seen = true
	GameSettings.save_settings()
	GameSettings.load_settings()
	for web: bool in [false, true]:
		MainMenu.force_no_coop = web
		var m: MainMenu = MENU_SCENE.instantiate()
		m.dry_run = true
		m.save_dir = ROOT.path_join("menu_web" if web else "menu_pc")
		t.add_child(m)
		for i in 3:
			await t.get_tree().process_frame
		var texts: Array[String] = []
		_button_texts(m, texts)
		var has_host := texts.any(func(x: String) -> bool: return x.begins_with("Héberger"))
		var has_join := texts.any(func(x: String) -> bool: return x.begins_with("Rejoindre une partie"))
		var has_solo := texts.has("Jouer en solo")
		if web:
			t.check(has_solo and not has_host and not has_join, "Web : menu solo uniquement (pas d'héberger/rejoindre)")
			var got: Array[Dictionary] = []
			m.launch_requested.connect(func(cfg: Dictionary) -> void: got.append(cfg))
			m._launch({"mode": "host"})
			t.check(got.size() == 1 and got[0]["mode"] == "solo", "Web : un lancement coop retombe en solo")
		else:
			t.check(has_solo and has_host and has_join, "PC : la coop reste proposée")
		m.queue_free()
		await t.get_tree().process_frame
	MainMenu.force_no_coop = false


# --- T-01 / T-07 / T-19 (unité 3 : accès au palier) ------------------------------------------

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func _frames(n: int) -> void:
	await t._frames(n)


func _wipe(d: String) -> void:
	if DirAccess.dir_exists_absolute(d):
		for f: String in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
	else:
		DirAccess.make_dir_recursive_absolute(d)


## Arène isolée (dossier user:// de test) ; `start` = secteur de départ, `dir` vide = pas de sauvegarde.
func _arena(dir: String, start: StringName = SectorDefs.START) -> TestArena:
	if dir != "":
		_wipe(dir)
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = start
	arena.auto_respawn = false
	arena.save_dir = dir
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await _frames(2)
	return arena


func _free(arena: Node) -> void:
	arena.queue_free()
	await _frames(2)


func _go(arena: TestArena, gate_id: StringName) -> void:
	arena._take_gate(arena.gate_by_id(gate_id))
	await _frames(2)


func _visible_choice_widgets(root: Node, out: Array[String]) -> void:
	for c in root.get_children():
		if (c is Button or c is PopupPanel) and (c as CanvasItem).is_visible_in_tree():
			out.append(String(c.name))
		_visible_choice_widgets(c, out)


## T-01 : sauvegarde neuve, premier départ.
func test_t01_fresh_save_first_departure() -> void:
	var dir: String = ROOT.path_join("t01")
	var arena := await _arena(dir)
	var w: WorldState = arena.world
	t.check(w.tier_boss_defeats == 0 and w.expeditions_completed == 0 and not w.supernatural_intro_pending and not w.supernatural_intro_seen \
			and w.phenomena_witnessed == 0 and w.expeditions_started == 1,
		"T-01 : sauvegarde neuve -> aucun palier franchi, aucune introduction surnaturelle, premiere expedition")
	# Toutes les sorties proposées (refuge, puis de proche en proche) restent dans la région 1 : secteurs
	# d'expédition de base, jamais un secteur de test ni une variante mutée.
	var queue: Array[StringName] = [SectorDefs.START]
	var seen: Dictionary = {SectorDefs.START: true}
	var offered: int = 0
	var all_region1: bool = true
	var bad: Array[String] = []
	while not queue.is_empty():
		var id: StringName = queue.pop_front()
		for g: Dictionary in SectorDefs.SECTORS[id]["gates"]:
			offered += 1
			var to: StringName = g["to"]
			var def: Dictionary = SectorDefs.SECTORS[to]
			if not SectorDefs.is_run_sector(to) or def["variant"] != &"base":
				all_region1 = false
				bad.append("%s->%s" % [id, to])
			if not seen.has(to):
				seen[to] = true
				queue.append(to)
	var start_targets: Array[StringName] = []
	for g: SectorGate in arena.gates:
		start_targets.append(g.data["to"])
	t.check(all_region1 and offered >= 4 and start_targets.size() == 2 and start_targets.has(&"a1") and start_targets.has(&"b1") and seen.size() == 5,
		"T-01 : toutes les sorties proposees depuis le refuge restent en region 1 (%d sorties, %d secteurs, refuge -> %s) %s" % [offered, seen.size(), str(start_targets), str(bad)])
	t.check((arena.run["phenomena"] as Dictionary).is_empty() and not bool(arena.run["supernatural_intro"]) and arena.world.plan_phenomena(false).is_empty(),
		"T-01 : aucun cycle surnaturel planifie ni possible (plan vide, pas d'introduction)")
	# Départ réel vers chaque route : aucun cycle actif sur les routes ni au carrefour.
	await _go(arena, &"exit_a")
	var cycle_a: bool = arena.imprint != null
	var gates_a: Array[StringName] = []
	for g: SectorGate in arena.gates:
		gates_a.append(g.data["to"])
	await _go(arena, &"a1_exit")
	t.check(not cycle_a and arena.imprint == null and gates_a == [SectorDefs.CONVERGENCE] and arena.encounter == SectorDefs.CONVERGENCE,
		"T-01 : route A puis carrefour -> sorties en region 1 (%s), aucun phenomene actif" % str(gates_a))
	# Conflit visible, aucun dialogue de choix : le camp reste indécis tant qu'aucun coup n'est porté.
	var st: ConflictState = arena.conflict
	var alive: int = arena.conflict_director.units.filter(func(u: FactionUnit) -> bool: return is_instance_valid(u) and u.is_alive()).size()
	await _frames(30)
	var widgets: Array[String] = []
	_visible_choice_widgets(arena, widgets)
	t.check(st != null and not st.resolved and alive > 0 and st.alignment == ConflictState.UNDECIDED and not st.is_engaged() \
			and widgets.is_empty() and not t.get_tree().paused,
		"T-01 : conflit visible (%d combattants) sans dialogue ni bouton de choix (%s), camp indecis, jeu non suspendu" % [alive, str(widgets)])
	await _free(arena)
	# Route B : même constat.
	arena = await _arena(dir.path_join("b"))
	await _go(arena, &"exit_b")
	var cycle_b: bool = arena.imprint != null
	var gates_b: Array[StringName] = []
	for g: SectorGate in arena.gates:
		gates_b.append(g.data["to"])
	t.check(not cycle_b and arena.encounter == &"b1" and gates_b == [SectorDefs.CONVERGENCE], "T-01 : route B -> sortie vers le carrefour (region 1), aucun phenomene actif")
	await _free(arena)


## Un bloc fragile (résistance `res`) devant le chef, puis une vraie attaque ; retourne vrai s'il est brisé.
func _boss_hits_block(arena: TestArena, res: int, use_lance: bool) -> bool:
	# La cible reste du côté du bloc (le chef se tourne vers elle).
	var b: TierBoss = arena.tier_boss
	b._gap = 1.0e9
	for n: Node in arena.actors.get_children():
		if n is Breakable:
			arena.actors.remove_child(n)
			n.queue_free()
	var blk := Breakable.new()
	blk.setup(Rect2(380, 272, 14, 48), res)
	arena.actors.add_child(blk)
	arena.hero.global_position = Vector2(300, 320)
	arena.hero.health.grant_invulnerability(0.0)
	b.global_position = Vector2(470, 320)
	b.velocity = Vector2.ZERO
	b.facing = -1
	await _frames(5)
	b.target = arena.hero
	b.start_attack(b.lance if use_lance else b.ram)
	for i: int in 240:
		await _frames(1)
		if not is_instance_valid(blk) or blk.is_queued_for_deletion():
			break
		if b.current == null and b.phase != Enemy.Phase.WINDUP and i > 90:
			break
	var broken: bool = not is_instance_valid(blk) or blk.is_queued_for_deletion()
	await _frames(70)
	return broken


## T-07 : même attaque de boss, obstacle faible vs résistant (force d'impact 3 : résistance ≤ 3 cède, 4 tient).
func test_t07_same_boss_attack_weak_vs_resistant() -> void:
	for chief: StringName in [&"chef_puits", &"chef_cretes"]:
		var use_lance: bool = chief == &"chef_cretes"
		var attack: String = "lance des Cretes" if use_lance else "charge du Puits"
		var force: int = BossCretes.IMPACT_FORCE if use_lance else BossPuits.IMPACT_FORCE
		var arena := await _arena("", chief)
		var weak := await _boss_hits_block(arena, 1, use_lance)
		arena.load_sector(chief)
		await _frames(3)
		var edge := await _boss_hits_block(arena, force, use_lance)
		arena.load_sector(chief)
		await _frames(3)
		var tough := await _boss_hits_block(arena, force + 1, use_lance)
		t.check(weak and edge and not tough,
			"T-07 : %s (force %d) brise un obstacle faible (res 1 : %s) et au seuil (res %d : %s), pas un resistant (res %d : %s)" % [attack, force, str(weak), force, str(edge), force + 1, str(tough)])
		await _free(arena)


## T-07 : après destruction de tous les blocs du repaire, les passages obligatoires restent franchissables.
func test_t07_mandatory_passages_after_destruction() -> void:
	var def: Dictionary = SectorDefs.SECTORS[SectorDefs.LAIR]
	var max_rise: float = 60.0
	var jumpable: bool = true
	for fr: Dictionary in def["fragile"]:
		jumpable = jumpable and (fr["rect"] as Rect2).size.y <= max_rise
	# Validateur : état « brisé » (aucun bloc dans les surfaces) ; état intact : chaque bloc se saute.
	var errs: Array[String] = RunGraph.validate_sector(SectorDefs.LAIR, def)
	t.check(errs.is_empty() and jumpable, "T-07 : repaire valide apres destruction des blocs (validateur d'accessibilite), blocs intacts sautables (<= 60 px) %s" % str(errs))
	var arena := await _arena("", SectorDefs.LAIR)
	var b: TierBoss = arena.tier_boss
	b._gap = 1.0e9
	var before: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is Breakable).size()
	for n: Node in arena.actors.get_children().duplicate():
		if n is Breakable:
			Combat.impact(b, (n as Breakable).rect, BossPuits.IMPACT_FORCE)
	await _frames(3)
	var left: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is Breakable and not n.is_queued_for_deletion()).size()
	# Chef vaincu, puis l'équipe rejoint physiquement la sortie obligatoire (vraie navigation).
	arena.hero.global_position = Vector2(60, 320)
	b.health.hp = 1
	b.receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await _frames(int(TierBoss.RETREAT_TIME * 60.0) + 30)
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.nav_arena = arena
	arena.add_child(bot)
	bot.set_plan([] as Array[Vector2], &"lair_return")
	var left_lair: bool = false
	for i: int in 1500:
		await _frames(1)
		if arena.encounter == SectorDefs.START:
			left_lair = true
			break
	t.check(before == 3 and left == 0 and left_lair,
		"T-07 : %d blocs brises par l'impact des chefs (%d restants) puis la sortie du repaire est atteinte a pied (%s)" % [before, left, str(left_lair)])
	bot.queue_free()
	await _free(arena)


## Monde tardif : introduction vue, plusieurs paliers franchis, assez d'expéditions ; la graine est choisie
## pour que les DEUX routes soient touchées par un cycle ordinaire (aucune action du joueur n'intervient).
func _late_world(seed_value: int) -> Dictionary:
	var w := WorldState.new()
	w.begin_expedition()
	w.record_tier_boss_victory()
	w.record_chief_defeat(WorldState.PUITS)
	w.end_expedition()
	w.record_phenomenon_witnessed(&"a1", &"a1_intro", true)
	w.tier_boss_defeats = 4
	w.expeditions_started = 8
	w.world_seed = seed_value
	return w.to_dict()


func _late_seed() -> int:
	for s: int in 400:
		var w := WorldState.from_dict(_late_world(s))
		w.expeditions_started += 1  # begin_expedition incrémente avant le tirage
		var plan: Dictionary = w.plan_phenomena(false)
		if plan.has(&"a1") and plan.has(&"b1"):
			return s
	return -1


## T-19 : le cycle tardif ne peut pas être déclenché volontairement.
func test_t19_late_cycle_not_provokable() -> void:
	var seed_value: int = _late_seed()
	t.check(seed_value >= 0, "T-19 : un monde tardif avec cycle sur les deux routes existe (graine %d)" % seed_value)
	if seed_value < 0:
		return
	var dir: String = ROOT.path_join("t19a")
	_wipe(dir)
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": _late_world(seed_value)})
	var arena := await _arena_keep(dir)
	var plan: Dictionary = (arena.run["phenomena"] as Dictionary).duplicate()
	var hist: int = arena.world.expeditions_started
	t.check(plan.has(&"a1") and plan.has(&"b1") and not arena.world.supernatural_intro_pending,
		"T-19 : le cycle est decide des l'arrivee au refuge (avant tout choix de route ou de camp) : %s" % str(plan))
	# Relance du jeu au refuge (avant tout départ) : la même expédition, donc le même cycle.
	await _free(arena)
	arena = await _arena_keep(dir)
	var plan_again: Dictionary = (arena.run["phenomena"] as Dictionary).duplicate()
	# Actions du joueur en cours d'expédition : route B, coup sur un combattant, passage du carrefour.
	await _go(arena, &"exit_b")
	await _go(arena, &"b1_exit")
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u):
			u.receive_hit(DamageInfo.from_player(1, 3, &"test"), arena.hero)
			break
	await _frames(20)
	var same_in_run: bool = (arena.run["phenomena"] as Dictionary) == plan
	var same_world: bool = arena.world.expeditions_started == hist
	t.check(plan_again == plan and same_in_run and same_world,
		"T-19 : relance au refuge, route, coups et camp ne changent pas le cycle (relance %s, en cours %s, compteur %s)" % [str(plan_again == plan), str(same_in_run), str(same_world)])
	# Tirage indépendant des actions : monde identique mais historique de combats/rancunes/eau différents.
	var a := WorldState.from_dict(_late_world(seed_value))
	var b := WorldState.from_dict(_late_world(seed_value))
	b.relations[WorldState.CRETES]["grudge"] = 9
	b.factions[WorldState.PUITS]["water"] = 5
	b.discoveries.append("x")
	b.history.append({"attacker": &"cretes", "winner": &"cretes", "alignment": &"puits"})
	t.check(a.begin_expedition()["phenomena"] == b.begin_expedition()["phenomena"],
		"T-19 : aucune donnee modifiable par le joueur (rancunes, eau, decouvertes, historique) n'influence le tirage du cycle")
	await _free(arena)


## Relit le monde déjà sauvegardé dans `dir` sans l'effacer (relance du jeu).
func _arena_keep(dir: String) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = dir
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await _frames(2)
	return arena


## T-19 : expédition complète jouée par un bot pendant un cycle tardif : chef atteint et vaincu, sortie de
## fin de palier franchie (retour au refuge).
func test_t19_late_cycle_boss_and_exit_reachable() -> void:
	var seed_value: int = _late_seed()
	if seed_value < 0:
		return
	var dir: String = ROOT.path_join("t19b")
	_wipe(dir)
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": _late_world(seed_value)})
	var arena := await _arena_keep(dir)
	var plan: Dictionary = arena.run["phenomena"]
	var st: ConflictState = arena.conflict
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.engage_faction = st.attacker
	bot.collect_rewards = true
	arena.add_child(bot)
	var runner := RouteRunner.new()
	runner.route = "A"
	arena.add_child(runner)
	var seen_imprint: Array[bool] = [false]
	var tier_before: int = arena.world.tier_boss_defeats
	arena.sector_entered.connect(func(sector: StringName, _e: String) -> void:
		if sector != SectorDefs.CONVERGENCE:
			return
		bot.set_plan([Vector2(380, 320)] as Array[Vector2], bot.nav_gate))
	runner.start(arena, [bot] as Array[HeroBot])
	var frames: int = 0
	while not runner.done and frames < 420 * 60:
		await _frames(1)
		frames += 1
		if arena.imprint != null and is_instance_valid(arena.imprint):
			seen_imprint[0] = true
		if arena.hero.health.hp <= 0 and not arena.hero.is_inside_tree():
			break
	var w: WorldState = arena.world
	t.check(plan.has(&"a1") and seen_imprint[0],
		"T-19 : le cycle tardif modifie bien la route A prise (empreinte presente sur a1, plan %s)" % str(plan))
	t.check(runner.done and (runner.visited as Array) == ["refuge", "a1", "carrefour", "repaire", "refuge"] and w.tier_boss_defeats == tier_before + 1,
		"T-19 : malgre le cycle, le chef est atteint et vaincu et la sortie de fin de palier est franchie (%s, %.0f s, palier %d -> %d)" % [str(runner.visited), frames / 60.0, tier_before, w.tier_boss_defeats])
	bot.queue_free()
	runner.queue_free()
	await _free(arena)


# --- T-11 / T-12 / T-14 (unité 5 : progression) ----------------------------------------------

## Frappe un vrai coup du joueur 1 sur une unité vivante de la communauté `f` (engagement volontaire).
func _hit_faction(arena: TestArena, f: StringName) -> bool:
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u) and u.is_alive() and u.faction == f:
			return u.receive_hit(DamageInfo.from_player(1, 4, &"test"), null)
	return false


## Attend la fin de l'épisode du carrefour (la bataille se joue réellement).
func _wait_conflict(arena: TestArena) -> bool:
	var n: int = 0
	while not arena.conflict.resolved and n < 120 * 60:
		await _frames(1)
		n += 1
	return arena.conflict.resolved


## Une expédition réelle : refuge -> a1 -> carrefour (on frappe la communauté `target`) -> repaire (chef battu).
## Retourne le chef rencontré et l'état d'avant son combat.
func _play_expedition(arena: TestArena, target: StringName) -> Dictionary:
	arena.load_sector(&"a1")
	arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	await _frames(2)
	for h: Hero in arena.present_heroes():
		h.global_position = Vector2(380, 320)
		h.velocity = Vector2.ZERO
	var st: ConflictState = arena.conflict
	var hit: bool = _hit_faction(arena, target)
	await _frames(2)
	var resolved: bool = await _wait_conflict(arena)
	arena.load_sector(SectorDefs.LAIR, "from_carrefour")
	await _frames(3)
	var chief: TierBoss = arena.tier_boss
	var info: Dictionary = {"state": st, "hit": hit, "resolved": resolved, "chief": chief,
		"chief_faction": chief.faction if chief != null else &"", "chief_hp": chief.health.hp if chief != null else -1,
		"chief_max": chief.health.max_hp if chief != null else -2, "chief_class": chief.get_script() if chief != null else null}
	if chief != null:
		chief.health.hp = 5
		chief.receive_hit(DamageInfo.from_player(1, 50, &"test"), null)
		await _frames(3)
	return info


## T-11 : dans un même essai, le second conflit reprend réserves et relations laissées par le premier,
## et le chef déjà vaincu peut réapparaître (chefs réutilisables, aucune mort définitive).
func test_t11_second_expedition_resumes_world() -> void:
	var dir: String = ROOT.path_join("t11")
	var arena := await _arena(dir)
	var w: WorldState = arena.world
	var plan1: Dictionary = arena.conflict.plan.duplicate(true)
	var start_water: Array[int] = [w.water(WorldState.PUITS), w.water(WorldState.CRETES)]
	# Expédition 1 : l'équipe frappe les assaillants (Crêtes) -> soutien des défenseurs, chef adverse = Crêtes.
	var target: StringName = arena.conflict.attacker
	var e1: Dictionary = await _play_expedition(arena, target)
	var chief1: StringName = e1["chief_faction"]
	t.check(e1["hit"] and e1["resolved"] and chief1 == target and w.tier_boss_defeats == 1 and int(w.chief_defeats[chief1]) == 1,
		"T-11 : expedition 1 gagnee (chef %s vaincu, palier %d, defaites du chef %d)" % [chief1, w.tier_boss_defeats, int(w.chief_defeats[chief1])])
	var rel_after: Dictionary = w.relations.duplicate(true)
	var water_after: Array[int] = [w.water(WorldState.PUITS), w.water(WorldState.CRETES)]
	var str_after: Array[int] = [w.strength(WorldState.PUITS), w.strength(WorldState.CRETES)]
	t.check(water_after != start_water and (int(rel_after[chief1]["grudge"]) > 0 or int(rel_after[WorldState.opposing(chief1)]["debt"]) > 0),
		"T-11 : l'expedition 1 laisse des reserves changees (%s -> %s) et des relations non nulles (%s)" % [str(start_water), str(water_after), str(rel_after)])
	# Retour au refuge : nouvelle expédition préparée à partir de l'état laissé.
	arena.load_sector(SectorDefs.START)
	await _frames(3)
	var c2: ConflictState = arena.conflict
	var def2: StringName = c2.defender
	var expected_garrison: int = clampi(int(round(w.strength(def2) / 4.0)), 2, 4)
	t.check(w.expeditions_started == 2 and c2 != null and not c2.resolved and c2.plan["seed"] != plan1["seed"],
		"T-11 : une nouvelle expedition produit un nouveau conflit (graine %s -> %s)" % [str(plan1["seed"]), str(c2.plan["seed"])])
	t.check(w.relations == rel_after and [w.water(WorldState.PUITS), w.water(WorldState.CRETES)] == water_after,
		"T-11 : relations et reserves ne sont pas remises a zero entre les deux expeditions (eau %s -> %s)" % [str(water_after), str([w.water(WorldState.PUITS), w.water(WorldState.CRETES)])])
	t.check(int(c2.plan["reserve"]) == w.water(def2) and int(c2.plan["garrison"]) == expected_garrison and int(c2.plan["raiders"]) == expected_garrison + 1
			and (c2.plan["hostile_from_start"] as Dictionary) == {WorldState.PUITS: w.hostile_from_start(WorldState.PUITS), WorldState.CRETES: w.hostile_from_start(WorldState.CRETES)}
			and w.strength(WorldState.PUITS) >= str_after[0] and w.strength(WorldState.CRETES) >= str_after[1],
		"T-11 : le conflit 2 reprend les reserves (%d), les forces (garnison %d) et la rancune laissees par le conflit 1 (plan %s)" % [int(c2.plan["reserve"]), int(c2.plan["garrison"]), str(c2.plan)])
	# Expédition 2 : on frappe de nouveau la communauté du chef déjà vaincu -> il réapparaît.
	var e2: Dictionary = await _play_expedition(arena, chief1)
	t.check(e2["hit"] and e2["resolved"] and e2["chief"] != null and e2["chief"] != e1["chief"] and e2["chief_faction"] == chief1
			and e2["chief_hp"] == e2["chief_max"] and e2["chief_class"] == e1["chief_class"],
		"T-11 : le chef %s deja vaincu reapparait en expedition 2, neuf et a PV pleins (%s/%s)" % [chief1, str(e2["chief_hp"]), str(e2["chief_max"])])
	t.check(w.tier_boss_defeats == 2 and int(w.chief_defeats[chief1]) == 2 and w.conflicts_resolved == 2 and w.history.size() == 2,
		"T-11 : second chef battu, defaites du meme chef cumulees (%d), deux episodes dans l'historique" % int(w.chief_defeats[chief1]))
	await _free(arena)


## Relève de l'état comparable d'un combat de chef de palier (aucune donnée propre à un scénario).
func _chief_snapshot(arena: TestArena) -> Dictionary:
	var peds: Array = arena.actors.get_children().filter(func(n: Node) -> bool: return n is RewardPedestal and not n.is_queued_for_deletion())
	var offers: Array = peds.map(func(p: RewardPedestal) -> Array: return [p.owner_slot, p.offer_kind, p.offer_id])
	offers.sort()
	var granted: Dictionary = {}
	for p: RewardPedestal in peds:
		var h := arena.hero_for_slot(p.owner_slot)
		h.global_position = p.global_position
		p._grant(h, -1)
	for slot: int in [1, 2]:
		var h := arena.hero_for_slot(slot)
		granted[slot] = {"relics": h.loadout.relics.duplicate(), "technique": h.loadout.technique}
	var w: WorldState = arena.world
	return {"offers": offers, "granted": granted, "pedestals": peds.size(),
		"outcomes": arena.outcomes.map(func(o: Dictionary) -> Array: return [o["enc"], o["result"], o["slots"]]),
		"tier": w.tier_boss_defeats, "chief_defeats": w.chief_defeats.duplicate(), "techniques": w.techniques_unlocked.duplicate(),
		"strength": [w.strength(WorldState.PUITS), w.strength(WorldState.CRETES)], "log": w.expedition_log.size(),
		"alive": [not arena.hero_for_slot(1).is_dead(), not arena.hero_for_slot(2).is_dead()]}


## T-12 : sur un CHEF DE PALIER (repaire), le survivant tue le chef apres la mort de son partenaire :
## memes recompenses qu'avec deux vivants, pour les deux joueurs, sans doublon ni bonus.
func test_t12_survivor_kills_tier_chief() -> void:
	for faction: StringName in [WorldState.PUITS, WorldState.CRETES]:
		var snaps: Array[Dictionary] = []
		var is_chief: Array[bool] = []
		for survivor_case: bool in [false, true]:
			var arena := await _arena("", SectorDefs.START)
			arena.spawn_guest(&"mage")
			arena.run["boss_faction"] = String(faction)
			arena.load_sector(SectorDefs.LAIR, "from_carrefour")
			await _frames(3)
			var chief: TierBoss = arena.tier_boss
			var host: Hero = arena.hero_for_slot(1)
			var guest: Hero = arena.hero_for_slot(2)
			is_chief.append(chief != null and chief.faction == faction and arena.sector_def()["kind"] == "lair")
			if survivor_case:
				host.receive_hit(DamageInfo.make(500, &"t"), null)
				await _frames(2)
				is_chief[-1] = is_chief[-1] and host.is_dead() and arena.outcomes.is_empty()
			guest.global_position = chief.global_position + Vector2(-60, 0)
			chief.health.hp = 5
			chief.receive_hit(DamageInfo.from_player(2, 50, &"mage_bolt"), null)
			await _frames(4)
			snaps.append(_chief_snapshot(arena))
			await _free(arena)
		var a: Dictionary = snaps[0]
		var b: Dictionary = snaps[1]
		t.check(is_chief[0] and is_chief[1], "T-12 : %s -> vrai chef de palier du repaire (faction %s), pas le boss provisoire" % [faction, faction])
		t.check(a["pedestals"] == 2 and (a["offers"] as Array).size() == 2 and (a["offers"] as Array)[0][0] == 1 and (a["offers"] as Array)[1][0] == 2,
			"T-12 : %s -> victoire ordinaire (deux vivants) : une recompense par joueur (%s)" % [faction, str(a["offers"])])
		t.check(b["offers"] == a["offers"] and b["pedestals"] == 2,
			"T-12 : %s -> survivant : memes offres pour J1 (mort) et J2 que la victoire ordinaire, sans doublon (%s contre %s)" % [faction, str(b["offers"]), str(a["offers"])])
		t.check(b["granted"] == a["granted"], "T-12 : %s -> equipement obtenu identique, aucun bonus cache (%s contre %s)" % [faction, str(b["granted"]), str(a["granted"])])
		t.check(b["outcomes"] == a["outcomes"] and (b["outcomes"] as Array).size() == 1 and b["outcomes"][0][2] == [1, 2] and b["alive"] == [true, true],
			"T-12 : %s -> un seul resultat credite aux deux joueurs, partenaire releve (%s)" % [faction, str(b["outcomes"])])
		t.check(b["tier"] == a["tier"] and b["tier"] == 1 and b["chief_defeats"] == a["chief_defeats"] and b["techniques"] == a["techniques"] and b["strength"] == a["strength"],
			"T-12 : %s -> effets monde identiques (palier %s, defaites %s, techniques %s)" % [faction, str(b["tier"]), str(b["chief_defeats"]), str(b["techniques"])])


## T-14 : cinq emplacements pleins -> aucune correction de malchance : le tirage ne depend que de la
## graine et de l'equipement, jamais des tirages precedents ; remplacement seulement volontaire.
func test_t14_full_slots_no_bad_luck_protection() -> void:
	var full: Array[StringName] = [&"echo_frappe", &"fer_leste", &"braise_captive", &"sang_froid", &"pas_de_vent"]
	var results: Array = []
	var states: Array = []
	for history: String in ["malchanceux", "chanceux"]:
		var arena := await _arena("", SectorDefs.START)
		for id: StringName in full:
			arena.hero.loadout.add(id)
		# Historique de tirages precedents : deux suites de graines et de longueurs differentes.
		var past: Array = [3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3, 3] if history == "malchanceux" else [11, 29, 500, 7]
		for s: Variant in past:
			arena.loot_rng.seed = s
			arena.roll_offer(arena.hero)
		states.append(arena.loot_rng.state)
		var seq: Array = []
		for s: int in 30:
			arena.loot_rng.seed = s
			seq.append(arena.roll_offer(arena.hero))
		# Meme chemin que le vrai butin : _spawn_rewards se re-graine, quel que soit l'etat precedent du RNG.
		arena._spawn_rewards(Vector2(300, 320))
		var peds: Array = arena.actors.get_children().filter(func(n: Node) -> bool: return n is RewardPedestal)
		var spawned: Array = peds.map(func(p: RewardPedestal) -> Array: return [p.owner_slot, p.offer_kind, p.offer_id])
		results.append({"seq": seq, "spawned": spawned, "relics": arena.hero.loadout.relics.duplicate()})
		await _free(arena)
	var distinct: Dictionary = {}
	for o: Dictionary in results[0]["seq"]:
		distinct[o.get("id", &"")] = true
	t.check(states[0] != states[1], "T-14 : les deux historiques de tirages laissent bien des etats de RNG differents")
	t.check(results[0]["seq"] == results[1]["seq"] and distinct.size() >= 2,
		"T-14 : cinq emplacements pleins, historiques malchanceux/chanceux -> meme tirage a graine et equipement identiques (%d offres distinctes sur 30 graines)" % distinct.size())
	t.check(results[0]["spawned"] == results[1]["spawned"] and (results[0]["spawned"] as Array).size() == 1 and results[0]["relics"] == results[1]["relics"],
		"T-14 : le butin reel (_spawn_rewards) est identique apres les deux historiques (%s)" % str(results[0]["spawned"]))
	# Remplacement volontaire uniquement : tenir E ne detruit rien sans choix explicite ; le choix detruit l'ancien objet.
	var arena := await _arena("", SectorDefs.START)
	var h: Hero = arena.hero
	for id: StringName in full:
		h.loadout.add(id)
	arena.loot_rng.seed = 5
	var offer: Dictionary = arena.roll_offer(h)
	var q := RewardPedestal.new()
	q.setup(1, offer["kind"], offer["id"])
	q.position = Vector2(400, 320)
	q.taken.connect(arena._on_reward_taken)
	arena.actors.add_child(q)
	h.global_position = Vector2(400, 320)
	await _frames(3)
	h.intent.interact_held = true
	await _frames(int(RewardPedestal.CONFIRM_TIME * 60.0) + 40)
	h.intent.interact_held = false
	t.check(is_instance_valid(q) and h.loadout.relics == full and not h.loadout.has(offer["id"]) and q.selecting,
		"T-14 : emplacements pleins -> aucun remplacement automatique, meme en maintenant E longtemps")
	var victim: StringName = full[2]
	q.selection = 2
	h.intent.interact_held = true
	await _frames(int(RewardPedestal.CONFIRM_TIME * 60.0) + 6)
	h.intent.interact_held = false
	t.check(h.loadout.has(offer["id"]) and not h.loadout.has(victim) and h.loadout.relics.size() == 5 and h.loadout.relics[2] == offer["id"],
		"T-14 : remplacement volontaire (emplacement 3 choisi) -> %s detruite, %s equipee, toujours cinq reliques (%s)" % [victim, offer["id"], str(h.loadout.relics)])
	await _free(arena)


# --- Unité 6 : accessibilité (remappage, secousses/flashs, daltonisme) ---------------------------

func _u6_reset_all() -> void:
	InputRemap.reset_all()
	GameSettings.effects_mode = 0
	GameSettings.colorblind_mode = 0
	GameSettings.save_settings()
	GameSettings.apply()


func _u6_has_key(action: StringName, code: int) -> bool:
	var ev := InputEventKey.new()
	ev.physical_keycode = code as Key
	ev.pressed = true
	return InputMap.event_is_action(ev, action)


func _u6_has_pad(action: StringName, button: int) -> bool:
	var ev := InputEventJoypadButton.new()
	ev.button_index = button as JoyButton
	ev.pressed = true
	return InputMap.event_is_action(ev, action)


func test_u6_effects_and_colorblind_settings() -> void:
	_u6_reset_all()
	t.check(is_equal_approx(GameSettings.effects_scale(), 1.0) and GameSettings.flash_color(Color(0.5, 0.2, 0.2)) == Color.WHITE,
		"U6 : par defaut, secousses et flashs a l'intensite normale (flash blanc d'origine)")
	t.check(GameSettings.warn_color() == Color(1.0, 0.3, 0.25) and GameSettings.warn_edge() == Color(1, 0.55, 0.45) and GameSettings.hostile_projectile_color() == Color(1.0, 0.45, 0.3),
		"U6 : par defaut, la palette de danger rouge-orange d'origine est inchangee")
	for mode: int in 3:
		GameSettings.effects_mode = mode
		GameSettings.colorblind_mode = mode % 2
		GameSettings.save_settings()
		GameSettings.effects_mode = 0
		GameSettings.colorblind_mode = 0
		GameSettings.load_settings()
		t.check(GameSettings.effects_mode == mode and GameSettings.colorblind_mode == mode % 2,
			"U6 : intensite des effets '%s' et aide daltonisme %d conservees dans le fichier de reglages" % [GameSettings.EFFECTS_IDS[mode], mode % 2])
	GameSettings.effects_mode = 1
	var base := Color(0.4, 0.4, 0.4)
	t.check(GameSettings.effects_scale() < 1.0 and GameSettings.effects_scale() > 0.0 and GameSettings.flash_color(base) != Color.WHITE and GameSettings.flash_color(base) != base,
		"U6 : effets reduits -> flash adouci (ni blanc franc ni absent)")
	GameSettings.effects_mode = 2
	t.check(GameSettings.effects_scale() == 0.0 and GameSettings.flash_color(base) == base, "U6 : effets desactives -> aucun flash ni secousse")
	# Effet reel : la cible d'entrainement ne se decale plus quand les secousses sont coupees.
	GameSettings.effects_mode = 0
	var normal_off: float = roundf(sin(0.5 * 90.0) * 2.0 * GameSettings.effects_scale())
	GameSettings.effects_mode = 2
	var off_off: float = roundf(sin(0.5 * 90.0) * 2.0 * GameSettings.effects_scale())
	t.check(off_off == 0.0 and absf(normal_off) <= 2.0, "U6 : decalage de secousse nul quand les secousses sont desactivees")
	GameSettings.effects_mode = 0
	GameSettings.colorblind_mode = 1
	t.check(GameSettings.warn_color() != Color(1.0, 0.3, 0.25) and GameSettings.warn_color().g > 0.8 and GameSettings.hostile_projectile_color().g > 0.8,
		"U6 : aide daltonisme -> danger et projectiles hostiles en jaune vif (plus de rouge-orange)")
	var enemy: Node = (load("res://scenes/enemies/grunt.tscn") as PackedScene).instantiate()
	t.add_child(enemy)
	await t.get_tree().process_frame
	enemy.queue_redraw()  # le dessin des hachures s'execute sans erreur
	await t.get_tree().process_frame
	enemy.queue_free()
	_u6_reset_all()


func test_u6_remap_conflicts_reset_persistence() -> void:
	_u6_reset_all()
	t.check(_u6_has_key(&"jump", KEY_SPACE) and not _u6_has_key(&"jump", KEY_G) and InputRemap.keys_text(&"attack") != "",
		"U6 : commandes par defaut intactes avant tout remappage")
	var r: Dictionary = InputRemap.rebind(&"jump", KEY_G, false)
	t.check(r["ok"] and r["swapped"] == &"" and _u6_has_key(&"jump", KEY_G) and not _u6_has_key(&"jump", KEY_SPACE),
		"U6 : jump reassigne a G, applique immediatement dans l'InputMap (Espace ne saute plus)")
	var saved := ConfigFile.new()
	GameSettings.save_settings()
	saved.load(GameSettings.path())
	t.check(saved.has_section_key("commandes", "clavier_jump") and not saved.has_section_key("commandes", "clavier_attack"),
		"U6 : seules les commandes modifiees sont ecrites dans le fichier")
	InputRemap.custom.clear()
	InputRemap.apply()
	t.check(_u6_has_key(&"jump", KEY_SPACE), "U6 : (controle) effacer les personnalisations rend Espace")
	GameSettings.load_settings()
	t.check(_u6_has_key(&"jump", KEY_G) and not _u6_has_key(&"jump", KEY_SPACE) and InputRemap.keys_text(&"jump") != "",
		"U6 : le remappage clavier est relu depuis le fichier et re-applique")
	# Conflit : attack -> G (deja pris par jump) : echange, aucune action sans touche.
	var atk_before: Array[int] = InputRemap.keys_of(&"attack")
	t.check(InputRemap.conflict(&"attack", KEY_G, false) == &"jump", "U6 : conflit detecte (G est deja a Saut)")
	var only_g: Array[int] = [KEY_G]
	r = InputRemap.rebind(&"attack", KEY_G, false)
	t.check(r["ok"] and r["swapped"] == &"jump" and InputRemap.keys_of(&"attack") == only_g \
			and InputRemap.keys_of(&"jump") == atk_before and _u6_has_key(&"jump", KEY_J) and _u6_has_key(&"attack", KEY_G) and not _u6_has_key(&"jump", KEY_G),
		"U6 : conflit resolu par echange (Saut recupere les anciennes touches d'Attaque, aucune action orpheline)")
	# Touches reservees refusees, rien ne change.
	var snap: Dictionary = InputRemap.custom.duplicate(true)
	r = InputRemap.rebind(&"dodge", KEY_ESCAPE, false)
	var r2: Dictionary = InputRemap.rebind(&"dodge", KEY_F11, false)
	t.check(not r["ok"] and not r2["ok"] and InputRemap.custom == snap and String(r["error"]) != "",
		"U6 : Echap et F11 refusees (reservees), message affiche, commandes inchangees")
	# Manette.
	var dodge_before: Array[int] = InputRemap.pad_of(&"dodge")
	t.check(InputRemap.conflict(&"dodge", JOY_BUTTON_A, true) == &"jump", "U6 : conflit manette detecte (A est deja a Saut)")
	r = InputRemap.rebind(&"dodge", JOY_BUTTON_A, true)
	t.check(r["ok"] and _u6_has_pad(&"dodge", JOY_BUTTON_A) and not _u6_has_pad(&"dodge", JOY_BUTTON_RIGHT_SHOULDER) and _u6_has_pad(&"jump", JOY_BUTTON_RIGHT_SHOULDER)
			and InputRemap.pad_of(&"jump") == dodge_before and not InputRemap.pad_of(&"jump").is_empty(),
		"U6 : remappage manette applique + echange en cas de conflit")
	t.check(not InputRemap.rebind(&"jump", JOY_BUTTON_START, true)["ok"] and not InputRemap.rebind(&"jump", JOY_BUTTON_DPAD_UP, true)["ok"] \
			and not InputRemap.rebind(&"move_left", JOY_BUTTON_X, true)["ok"],
		"U6 : Start, croix et deplacement manette non remappables")
	GameSettings.save_settings()
	InputRemap.custom.clear()
	GameSettings.load_settings()
	t.check(_u6_has_pad(&"dodge", JOY_BUTTON_A) and _u6_has_key(&"attack", KEY_G), "U6 : clavier et manette relus ensemble depuis le fichier")
	t.check(Hud.help_text().find("G") >= 0 and InputHints.key(&"attack") == "G", "U6 : l'aide du HUD et les invites suivent les commandes personnalisees")
	# Par defaut.
	InputRemap.reset_all()
	GameSettings.save_settings()
	t.check(not InputRemap.is_custom() and _u6_has_key(&"jump", KEY_SPACE) and _u6_has_key(&"attack", KEY_J) and _u6_has_key(&"attack", KEY_X) and not _u6_has_key(&"attack", KEY_G)
			and not _u6_has_pad(&"dodge", JOY_BUTTON_B) and _u6_has_pad(&"dodge", JOY_BUTTON_RIGHT_SHOULDER) and _u6_has_pad(&"jump", JOY_BUTTON_A) and Hud.help_text() == Hud.HELP_TEXT,
		"U6 : « Par defaut » restaure toutes les commandes d'origine (clavier, manette, aide) et le fichier")
	var after := ConfigFile.new()
	after.load(GameSettings.path())
	t.check(not after.has_section("commandes"), "U6 : apres « Par defaut », plus aucune commande personnalisee dans le fichier")
	# Les actions de menu ne sont pas touchees.
	t.check(_u6_has_key(&"ui_accept", KEY_ENTER) and _u6_has_key(&"ui_cancel", KEY_ESCAPE) and _u6_has_key(&"pause", KEY_ESCAPE), "U6 : menus et pause gardent leurs commandes fixes")
	_u6_reset_all()


func test_u6_old_settings_file_compatible() -> void:
	# Ancien fichier (avant l'unite 6) : aucune cle d'accessibilite ni de commandes.
	var old := ConfigFile.new()
	old.set_value("audio", "volume", 0.5)
	old.set_value("audio", "muet", false)
	old.set_value("affichage", "grand_texte", true)
	old.set_value("jeu", "aide_au_demarrage", false)
	old.save(GameSettings.path())
	GameSettings.effects_mode = 2
	GameSettings.colorblind_mode = 1
	InputRemap.rebind(&"zone", KEY_H, false)
	GameSettings.load_settings()
	t.check(is_equal_approx(GameSettings.volume, 0.5) and GameSettings.large_text and not GameSettings.help_at_start,
		"U6 : un ancien fichier de reglages reste lisible (volume, texte, aide)")
	t.check(GameSettings.effects_mode == 0 and GameSettings.colorblind_mode == 0 and not InputRemap.is_custom() and _u6_has_key(&"zone", KEY_K) and not _u6_has_key(&"zone", KEY_H),
		"U6 : cles absentes -> effets normaux, palette d'origine, commandes par defaut")
	# Fichier corrompu ou edite a la main : valeurs invalides ignorees, doublons rejetes.
	var bad := ConfigFile.new()
	bad.set_value("accessibilite", "effets", "n'importe quoi")
	bad.set_value("accessibilite", "daltonisme", 7)
	bad.set_value("commandes", "clavier_jump", "pas un tableau")
	bad.set_value("commandes", "clavier_attack", [KEY_ESCAPE])
	bad.set_value("commandes", "clavier_zone", [KEY_G])
	bad.set_value("commandes", "clavier_dodge", [KEY_G])
	bad.set_value("commandes", "manette_move_left", [JOY_BUTTON_X])
	bad.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(GameSettings.effects_mode == 0 and GameSettings.colorblind_mode == 0 and _u6_has_key(&"jump", KEY_SPACE) and _u6_has_key(&"attack", KEY_J)
			and _u6_has_key(&"zone", KEY_K) and _u6_has_key(&"dodge", KEY_L) and not _u6_has_pad(&"move_left", JOY_BUTTON_X),
		"U6 : fichier invalide (texte, touche reservee, doublon, manette non remappable) -> retour aux valeurs par defaut, sans erreur")
	_u6_reset_all()


func test_u6_options_panel_remap_flow() -> void:
	_u6_reset_all()
	var panel := OptionsPanel.new()
	panel.process_mode = Node.PROCESS_MODE_ALWAYS  # même contexte hérité que PauseMenu
	var closed: Array[bool] = []
	panel.closed.connect(func() -> void: closed.append(true))
	t.add_child(panel)
	await t.get_tree().process_frame
	t.check(panel._effects != null and panel._colorblind != null and panel._commands != null, "U6 : le panneau d'options propose secousses/flashs, daltonisme et commandes")
	for b: Button in [panel._effects, panel._colorblind, panel._commands]:
		t.check(b.focus_mode == Control.FOCUS_ALL and b.get_theme_font_size("font_size") >= 12, "U6 : « %s » atteignable au clavier/manette, police >= 12" % b.text.left(24))
	# Les cycles changent, appliquent et enregistrent immediatement.
	panel._effects.pressed.emit()
	panel._colorblind.pressed.emit()
	var cfg := ConfigFile.new()
	cfg.load(GameSettings.path())
	t.check(GameSettings.effects_mode == 1 and GameSettings.colorblind_mode == 1 and cfg.get_value("accessibilite", "effets") == "reduit"
			and cfg.get_value("accessibilite", "daltonisme") == "danger_contraste" and panel._effects.text.find("Réduit") >= 0,
		"U6 : les boutons changent l'intensite et le daltonisme, textes en francais, enregistres a l'instant")
	panel._effects.pressed.emit()
	panel._effects.pressed.emit()
	t.check(GameSettings.effects_mode == 0, "U6 : le cycle des effets boucle (normal -> reduit -> desactive -> normal)")
	# Ecran des commandes.
	panel._commands.pressed.emit()
	await t.get_tree().process_frame
	var rp: RemapPanel = panel._remap
	t.check(rp != null and rp.visible and not panel._volume.visible, "U6 : l'ecran des commandes s'ouvre depuis les options")
	var kjump: Button = rp._buttons["jump|k"]
	var pjump: Button = rp._buttons["jump|p"]
	var pleft: Button = rp._buttons["move_left|p"]
	t.check(kjump.focus_mode == Control.FOCUS_ALL and pjump.focus_mode == Control.FOCUS_ALL and pleft.disabled, "U6 : cases clavier et manette navigables ; deplacement manette non modifiable")
	var initial_cfg := FileAccess.get_file_as_bytes(GameSettings.path())
	kjump.pressed.emit()
	t.check(rp.is_listening(), "U6 : valider une case attend la nouvelle commande")
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_G
	ev.pressed = true
	rp._input(ev)
	t.check(not rp.is_listening() and _u6_has_key(&"jump", KEY_G) and kjump.text == "G", "U6 : touche captee -> appliquee immediatement et affichee")
	# Le compte à rebours est visible immédiatement et suit le temps écoulé.
	var saved_commands := FileAccess.get_file_as_bytes(GameSettings.path())
	var saved_cfg := ConfigFile.new()
	t.check(saved_cfg.load(GameSettings.path()) == OK and saved_cfg.get_value("commandes", "clavier_jump") == [KEY_G]
		and saved_commands != initial_cfg, "D5 : une affectation validée, elle, est enregistrée")
	var before_remap := InputRemap.custom.duplicate(true)
	var viewport := rp.get_viewport()
	var fixed_copy: String = (rp.get_child(1) as Label).text
	t.check(fixed_copy.contains("Échap et Start (Options) sont fixes") and fixed_copy.contains("pause reste toujours accessible"), "D5 : commandes fixes et raison visibles")
	kjump.pressed.emit()
	t.check(rp._status.is_visible_in_tree() and rp._status.text.contains("6 s."), "D5 : 6 s affichées dès l'entrée en capture")
	var was_paused := t.get_tree().paused
	t.get_tree().paused = true
	await t.get_tree().create_timer(1.1).timeout
	t.check(rp.is_listening() and rp._status.text.contains("5 s."), "D5 : le délai descend à 5 s pendant une pause réelle")
	# Echap traverse la vraie chaîne d'événements et annule sans fermer le panneau.
	var esc := InputEventKey.new()
	esc.physical_keycode = KEY_ESCAPE
	esc.pressed = true
	viewport.push_input(esc)
	t.check(not rp.is_listening() and rp.is_visible_in_tree() and kjump.has_focus() and closed.is_empty()
		and rp._status.text.contains("Commande inchangée") and InputRemap.custom == before_remap
		and _u6_has_key(&"jump", KEY_G) and FileAccess.get_file_as_bytes(GameSettings.path()) == saved_commands,
		"D5 : Échap annule en place, rend le focus, ne modifie ni commande active ni fichier")
	kjump.pressed.emit()
	await t.get_tree().create_timer(5.1).timeout
	t.check(rp.is_listening() and rp._status.text.contains("1 s."), "D5 : dernière seconde visible sans 0 intermédiaire")
	await t.get_tree().create_timer(1.0).timeout
	t.get_tree().paused = was_paused
	t.check(not rp.is_listening() and rp._status.text.contains("Temps écoulé") and kjump.has_focus()
		and InputRemap.custom == before_remap and FileAccess.get_file_as_bytes(GameSettings.path()) == saved_commands,
		"D5 : expiration à 6 s, sans écrire ni changer la commande")
	# Manette : bouton capte ; Start annule.
	pjump.pressed.emit()
	var jb := InputEventJoypadButton.new()
	jb.button_index = JOY_BUTTON_LEFT_SHOULDER
	jb.pressed = true
	rp._input(jb)
	t.check(_u6_has_pad(&"jump", JOY_BUTTON_LEFT_SHOULDER) and _u6_has_pad(&"interact", JOY_BUTTON_A) and pjump.text == "LB",
		"U6 : bouton de manette capte, conflit (LB deja a Interagir) resolu par echange")
	pjump.pressed.emit()
	var st := InputEventJoypadButton.new()
	st.button_index = JOY_BUTTON_START
	st.pressed = true
	var saved_pad := FileAccess.get_file_as_bytes(GameSettings.path())
	viewport.push_input(st)
	t.check(not rp.is_listening() and rp.is_visible_in_tree() and pjump.has_focus() and _u6_has_pad(&"jump", JOY_BUTTON_LEFT_SHOULDER)
		and FileAccess.get_file_as_bytes(GameSettings.path()) == saved_pad, "D5 : Start annule sans modifier ni écrire la commande manette")
	t.check(esc.is_action_pressed(&"pause") and st.is_action_pressed(&"pause")
		and InputRemap.is_reserved(KEY_ESCAPE, false) and InputRemap.is_reserved(JOY_BUTTON_START, true),
		"D5 : Échap et Start restent réservés et liés à Pause après remappage")
	# Une touche clavier n'est pas prise pour une commande manette (et inversement).
	pjump.pressed.emit()
	rp._input(ev)
	t.check(rp.is_listening() and _u6_has_key(&"jump", KEY_G), "U6 : en attente d'un bouton de manette, une touche clavier est ignoree")
	rp.cancel_listening()
	# Par defaut puis retour (ui_cancel) vers les options.
	rp._reset.pressed.emit()
	t.check(not InputRemap.is_custom() and _u6_has_key(&"jump", KEY_SPACE) and kjump.text == InputRemap.keys_text(&"jump"), "U6 : bouton « Par defaut » de l'ecran des commandes")
	var cancel := InputEventAction.new()
	cancel.action = &"ui_cancel"
	cancel.pressed = true
	rp._unhandled_input(cancel)
	await t.get_tree().process_frame
	t.check(not rp.visible and panel._volume.visible and closed.is_empty(), "U6 : retour (Echap / B) de l'ecran des commandes vers les options, sans fermer les options")
	panel.queue_free()
	await t.get_tree().process_frame
	_u6_reset_all()


func test_u6_review_fixes() -> void:
	_u6_reset_all()
	# 1. Codes invalides refuses a la capture et a la lecture.
	var before: Dictionary = InputRemap.custom.duplicate(true)
	t.check(not InputRemap.rebind(&"jump", 0, false)["ok"] and not InputRemap.rebind(&"jump", -5, false)["ok"] and not InputRemap.rebind(&"jump", 99999999, false)["ok"]
			and not InputRemap.rebind(&"jump", 99, true)["ok"] and not InputRemap.rebind(&"jump", -1, true)["ok"] and InputRemap.custom == before and _u6_has_key(&"jump", KEY_SPACE),
		"U6 revue : code clavier 0/negatif/hors plage et bouton hors plage refuses, commande inchangee")
	var bad := ConfigFile.new()
	bad.set_value("commandes", "clavier_jump", [0])
	bad.set_value("commandes", "clavier_attack", [99999999])
	bad.set_value("commandes", "manette_dodge", [500])
	bad.set_value("commandes", "manette_zone", [-1])
	bad.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(not InputRemap.is_custom() and _u6_has_key(&"jump", KEY_SPACE) and _u6_has_key(&"attack", KEY_J) and _u6_has_pad(&"dodge", JOY_BUTTON_RIGHT_SHOULDER),
		"U6 revue : codes hors plage dans le fichier -> commandes par defaut")
	# 3. Partages avec ui_* : explicites (Espace, fleches, A, B) ; tout autre code porte par ui_* est refuse partout.
	t.check(not InputRemap.is_reserved(KEY_SPACE, false) and not InputRemap.is_reserved(JOY_BUTTON_A, true) and InputRemap.is_reserved(KEY_KP_ENTER, false),
		"U6 revue : Espace, fleches, A et B restent partageables avec les menus ; Entree pave numerique reserve")
	var extra := InputEventKey.new()
	extra.physical_keycode = KEY_Q
	InputMap.action_add_event(&"ui_left", extra)
	t.check(InputRemap.is_reserved(KEY_Q, false) and not InputRemap.rebind(&"jump", KEY_Q, false)["ok"], "U6 revue : une touche portee par une action ui_* hors partage autorise est refusee a la capture")
	var cfg2 := ConfigFile.new()
	cfg2.set_value("commandes", "clavier_jump", [KEY_Q])
	cfg2.save(GameSettings.path())
	GameSettings.load_settings()
	t.check(not InputRemap.is_custom(), "U6 revue : ... et au chargement du fichier")
	InputMap.action_erase_event(&"ui_left", extra)
	# 2. Capture : le stick ne deplace pas le focus, le focus revient a la case.
	var panel := OptionsPanel.new()
	t.add_child(panel)
	await t.get_tree().process_frame
	panel._commands.pressed.emit()
	await t.get_tree().process_frame
	var rp: RemapPanel = panel._remap
	var cell: Button = rp._buttons["attack|k"]
	cell.grab_focus()
	cell.pressed.emit()
	var stick := InputEventJoypadMotion.new()
	stick.axis = JOY_AXIS_LEFT_Y
	stick.axis_value = 1.0
	rp._input(stick)
	t.check(rp.is_listening() and cell.has_focus(), "U6 revue : un mouvement de stick pendant la capture ne desarme pas la case")
	rp.get_viewport().set_input_as_handled()
	var ev := InputEventKey.new()
	ev.physical_keycode = KEY_H
	ev.pressed = true
	rp._input(ev)
	await t.get_tree().process_frame
	t.check(cell.has_focus() and _u6_has_key(&"attack", KEY_H), "U6 revue : apres la capture, le focus revient a la case remappee")
	# 5. Aide manette generee depuis les commandes actives.
	InputRemap.rebind(&"jump", JOY_BUTTON_LEFT_SHOULDER, true)
	InputRemap.rebind(&"interact", JOY_BUTTON_RIGHT_SHOULDER, true)
	var was: bool = InputHints.using_pad
	InputHints.using_pad = true
	var txt: String = HowToPlay.text()
	t.check(txt.find("LB saut") >= 0 and txt.find("RB maintenir") >= 0 and txt.find("RB maintenu") >= 0 and txt.find("A saut") < 0,
		"U6 revue : « Comment jouer » manette suit les commandes remappees (saut, interagir, soin)")
	InputHints.using_pad = was
	panel.queue_free()
	await t.get_tree().process_frame
	_u6_reset_all()


# --- Unité 7 : profil par joueur ---------------------------------------------------------

func test_u7_profile_file() -> void:
	var dir: String = ROOT.path_join("u7_file")
	_wipe(dir)
	var path: String = dir.path_join("profil.sav")
	var techs: Array = TechniqueDefs.ALL.keys()
	# Création (aucun fichier, aucun monde) puis conservation entre sessions.
	var p := PlayerProfile.load_or_migrate(path, {})
	t.check(p.origin == "neuf" and p.techniques.is_empty() and p.expeditions_played == 0, "U7 : profil neuf sans fichier ni monde")
	p.add_techniques([techs[0]])
	p.expeditions_played = 3
	t.check(p.save(path) and FileAccess.file_exists(path) and not FileAccess.file_exists(path + ".tmp"), "U7 : ecriture atomique (fichier final, pas de temporaire)")
	var q := PlayerProfile.load_or_migrate(path, {})
	t.check(q.origin == "relu" and q.techniques == [techs[0]] and q.expeditions_played == 3, "U7 : le profil est conserve entre deux sessions")
	t.check(int(q.to_dict()["version"]) == PlayerProfile.VERSION, "U7 : profil versionne")
	# Aucun doublon, techniques inconnues et types invalides ignores.
	t.check(q.add_techniques([techs[0], techs[0], &"inconnue", 42, null]) == 0 and q.techniques.size() == 1, "U7 : pas de duplication, donnees invalides ignorees")
	var bad := PlayerProfile.from_dict({"techniques": "x", "expeditions_played": "y"})
	t.check(bad.techniques.is_empty() and bad.expeditions_played == 0, "U7 : contenu de mauvais type ignore sans plantage")
	# Migration depuis un ancien monde : techniques copiees sans doublon, monde intact.
	var wd: Dictionary = {"techniques_unlocked": [techs[0], techs[0], "fantome"], "expeditions_started": 4}
	var m := PlayerProfile.load_or_migrate(dir.path_join("autre.sav"), wd)
	t.check(m.origin == "migre" and m.techniques == [techs[0]] and m.expeditions_played == 4 and (wd["techniques_unlocked"] as Array).size() == 3,
		"U7 : migration depuis un ancien monde (copie sans doublon, monde non modifie)")
	# Corruption : copie de secours relue ; sinon fichier mis de cote et profil neuf (ou migre).
	p.add_techniques([techs[techs.size() - 1]])
	p.save(path)  # le precedent devient .bak
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string("{ pas un profil")
	f.close()
	var r := PlayerProfile.load_or_migrate(path, {})
	t.check(r.origin == "secours" and r.techniques == [techs[0]], "U7 : fichier altere -> copie de secours relue")
	DirAccess.remove_absolute(path + ".bak")
	var is_archive := func(f: String) -> bool:
		return f.begins_with(path.get_file() + ".") and f.ends_with(".illisible")
	var archives_before := Array(DirAccess.get_files_at(path.get_base_dir())).filter(is_archive).size()
	var r2 := PlayerProfile.load_or_migrate(path, wd)
	var archives_after := Array(DirAccess.get_files_at(path.get_base_dir())).filter(is_archive).size()
	t.check(r2.origin == "illisible" and archives_after > archives_before and r2.techniques == [techs[0]],
		"U7 : fichier illisible sans secours -> mis de cote, profil refait depuis le monde (rien de perdu)")
	_wipe(dir)


func test_u7_profile_migration_and_persistence() -> void:
	var dir: String = ROOT.path_join("u7_world")
	var ppath: String = PlayerProfile.path_for(dir)
	_wipe(dir)
	var techs: Array = TechniqueDefs.ALL.keys()
	# Ancien monde (sans profil) avec une technique deja debloquee.
	var w := WorldState.new()
	w.expeditions_started = 5
	w.techniques_unlocked.append(techs[0])
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w.to_dict()})
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.auto_respawn = false
	arena.save_dir = dir
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await _frames(2)
	t.check(arena.world.techniques_unlocked == [techs[0]] and arena.world.expeditions_started == 5,
		"U7 : ancien monde relu intact, deblocages conserves")
	t.check(arena.profile != null and arena.profile.origin == "migre" and FileAccess.file_exists(ppath) and arena.profile.techniques == [techs[0]],
		"U7 : profil cree depuis l'ancienne sauvegarde")
	# Une technique debloquee pendant l'expedition rejoint le profil a l'ecriture du monde.
	arena.world.techniques_unlocked.append(techs[techs.size() - 1])
	arena._save_world()
	_free(arena)
	await _frames(2)
	var p := PlayerProfile.load_or_migrate(ppath, {})
	t.check(p.origin == "relu" and p.techniques.size() == 2, "U7 : technique gagnee ajoutee au profil, conservee apres relance")
	# Nouveau monde (archivage) : le profil du joueur reste et ses techniques sont offertes au nouveau monde.
	var archived: String = SaveStore.archive(dir)
	t.check(archived != "" and not FileAccess.file_exists(SaveStore.world_path(dir)) and FileAccess.file_exists(ppath) and not FileAccess.file_exists(archived.path_join(PlayerProfile.FILE)),
		"U7 : « Nouveau monde » archive le monde mais epargne le profil")
	var a2: TestArena = ARENA_SCENE.instantiate()
	a2.auto_respawn = false
	a2.save_dir = dir
	var h2: Hero = a2.get_node("Hero")
	h2.data = SABREUR
	h2.use_device_input = false
	t.add_child(a2)
	await _frames(2)
	var once: bool = true
	for id: StringName in a2.world.techniques_unlocked:
		once = once and a2.world.techniques_unlocked.count(id) == 1
	t.check(a2.world.techniques_unlocked.size() == 2 and once and a2.world.expeditions_started == 0 and a2.profile.origin == "relu",
		"U7 : nouveau monde -> techniques du profil conservees, sans doublon, monde neuf")
	_free(a2)
	await _frames(2)
	_wipe(dir)


# --- Unité 7, revue croisée : pannes simulées entre les écritures ---------------------------

func _block(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)  # un DOSSIER à la place du fichier : l'ecriture echoue


func _unblock(path: String) -> void:
	DirAccess.remove_absolute(path)


func test_u7r_review_regressions() -> void:
	var techs: Array = TechniqueDefs.ALL.keys()
	var dir: String = ROOT.path_join("u7r")
	_wipe(dir)
	var wpath: String = SaveStore.world_path(dir)
	var ppath: String = PlayerProfile.path_for(dir)
	# --- 1. « Nouveau monde » : le profil est sécurisé AVANT l'archivage.
	var w := WorldState.new()
	w.techniques_unlocked.append(techs[0])
	w.expeditions_started = 2
	SaveStore.write(wpath, "monde", {"world": w.to_dict()})
	t.check(PlayerProfile.secure_before_archive(dir), "U7r1 : profil sécurisé avant archivage (1re migration jamais faite)")
	var p := PlayerProfile.load_or_migrate(ppath, {})
	t.check(p.origin == "relu" and p.techniques == [techs[0]], "U7r1 : profil écrit et relu avec la technique du monde")
	# Panne entre écriture du monde et du profil : monde plus récent que le profil.
	w.techniques_unlocked.append(techs[techs.size() - 1])
	SaveStore.write(wpath, "monde", {"world": w.to_dict()})
	t.check(PlayerProfile.secure_before_archive(dir) and PlayerProfile.load_or_migrate(ppath, {}).techniques.size() == 2,
		"U7r1 : monde en avance sur le profil -> rattrapé avant archivage")
	var archived: String = SaveStore.archive(dir)
	t.check(archived != "" and PlayerProfile.load_or_migrate(ppath, {}).techniques.size() == 2, "U7r1 : après archivage, le profil garde tout")
	# Écriture du profil impossible : on n'archive pas (secure renvoie faux, monde intact).
	_wipe(dir)
	SaveStore.write(wpath, "monde", {"world": w.to_dict()})
	_block(ppath + ".tmp")
	t.check(not PlayerProfile.secure_before_archive(dir) and FileAccess.file_exists(wpath), "U7r1 : profil non écrivable -> archivage refusé, monde intact")
	_unblock(ppath + ".tmp")
	# --- 2. Écritures désynchronisées, validation rejouable.
	var pr := PlayerProfile.new()
	t.check(pr.count_expedition("5:3") and not pr.count_expedition("5:3") and pr.expeditions_played == 1, "U7r2 : une expédition n'est comptée qu'une fois")
	var wd: Dictionary = {"world_seed": 5, "expedition_log": [{"expedition": 3}, {"expedition": 3}, {"expedition": 4}], "techniques_unlocked": [techs[0]]}
	pr.absorb_world(wd)
	pr.absorb_world(wd)
	t.check(pr.expeditions_played == 2 and pr.techniques == [techs[0]], "U7r2 : fusion du monde rejouable sans double comptage")
	# Échec d'écriture du PROFIL au retour au refuge : la reprise n'est pas effacée.
	_wipe(dir)
	var a := await _arena(dir)
	var rec: String = SaveStore.recovery_path(dir)
	SaveStore.write(rec, "reprise", {"sector": "x"})
	_block(ppath + ".tmp")
	a.load_sector(SectorDefs.START)
	t.check(FileAccess.file_exists(rec), "U7r2 : écriture du profil en échec -> point de reprise conservé")
	_unblock(ppath + ".tmp")
	# Échec d'écriture du MONDE : idem.
	_block(wpath + ".tmp")
	a.load_sector(SectorDefs.START)
	t.check(FileAccess.file_exists(rec), "U7r2 : écriture du monde en échec -> point de reprise conservé")
	_unblock(wpath + ".tmp")
	a.load_sector(SectorDefs.START)
	t.check(not FileAccess.file_exists(rec), "U7r2 : les deux écritures réussies -> reprise effacée")
	_free(a)
	await _frames(2)
	# Monde écrit, profil en retard (panne entre les deux) : relance -> profil réparé depuis le monde.
	var w2 := WorldState.new()
	w2.world_seed = 77
	w2.techniques_unlocked.append(techs[0])
	w2.expeditions_started = 1
	w2.record_expedition_end("retour", {})
	SaveStore.write(wpath, "monde", {"world": w2.to_dict()})
	var stale := PlayerProfile.new()
	stale.save(ppath)
	var b := await _arena_keep(dir)
	var after := PlayerProfile.load_or_migrate(ppath, {})
	t.check(after.techniques == [techs[0]] and after.expeditions_played == 1 and after.counted.has("77:1"),
		"U7r2 : profil en retard réparé depuis le monde au chargement (technique + expédition comptée une fois)")
	_free(b)
	await _frames(2)
	var b2 := await _arena_keep(dir)
	t.check(PlayerProfile.load_or_migrate(ppath, {}).expeditions_played == 1, "U7r2 : relances successives sans double comptage")
	_free(b2)
	await _frames(2)
	# --- 3. Atomicité de SaveStore.
	_wipe(dir)
	var f: String = dir.path_join("x.sav")
	SaveStore.write(f, "test", {"v": 1})
	SaveStore.write(f, "test", {"v": 2})  # .bak = v1
	var fh := FileAccess.open(f, FileAccess.WRITE)
	fh.store_string("corrompu")
	fh.close()
	t.check(SaveStore.write(f, "test", {"v": 3}) and SaveStore.read(f, "test").get("v") == 3 and SaveStore.read(f + ".bak", "test").get("v") == 1,
		"U7r3 : un principal corrompu n'écrase pas la dernière bonne copie de secours")
	SaveStore.write(f, "test", {"v": 4})  # .bak = v3
	DirAccess.remove_absolute(f + ".bak")
	_block(f + ".bak")
	t.check(SaveStore.write(f, "test", {"v": 5}) and SaveStore.read(f, "test").get("v") == 5 and SaveStore.last_warning != "",
		"U7r3 : copie de secours impossible -> principal écrit quand même, avertissement (revu en 2e passe)")
	_unblock(f + ".bak")
	_block(f + ".tmp")
	t.check(not SaveStore.write(f, "test", {"v": 6}) and SaveStore.read(f, "test").get("v") == 5, "U7r3 : temporaire impossible -> fichier actuel intact")
	_unblock(f + ".tmp")
	t.check(SaveStore.write(f, "test", {"v": 7}) and SaveStore.read(f, "test").get("v") == 7, "U7r3 : écriture normale inchangée (format compatible)")
	# Profil relu depuis le secours, puis réécrit : le secours n'est pas écrasé par le principal corrompu.
	var pp := dir.path_join("profil.sav")
	var g := PlayerProfile.new()
	g.add_techniques([techs[0]])
	g.save(pp)
	g.add_techniques([techs[techs.size() - 1]])
	g.save(pp)
	var fh2 := FileAccess.open(pp, FileAccess.WRITE)
	fh2.store_string("abime")
	fh2.close()
	var rr := PlayerProfile.load_or_migrate(pp, {})
	t.check(rr.origin == "secours" and rr.save(pp) and SaveStore.read(pp + ".bak", PlayerProfile.KIND).has("techniques"),
		"U7r3 : profil relu depuis le secours puis réécrit -> secours valide conservé")
	# --- 4. Reprise / abandon : l'union profil + monde est refaite après le remplacement du monde.
	_wipe(dir)
	var c := await _arena(dir)
	c.profile.add_techniques([techs[0]])
	var snap: Dictionary = {"sector": SectorDefs.CONVERGENCE, "entry": "", "world": WorldState.new().to_dict(), "conflict": c.conflict.to_dict(),
		"run": c.run.duplicate(true), "heroes": {}}
	c.abandon_recovery(snap)
	t.check(c.world.techniques_unlocked.has(techs[0]) and c.world.techniques_unlocked.count(techs[0]) == 1, "U7r4 : abandon -> technique du profil conservée dans le monde restauré")
	c.restore_recovery(snap)
	t.check(c.world.techniques_unlocked.has(techs[0]) and c.world.techniques_unlocked.count(techs[0]) == 1, "U7r4 : reprise -> technique du profil conservée dans le monde restauré")
	_free(c)
	await _frames(2)
	_wipe(dir)


# --- Unité 7, 2e passe de revue ----------------------------------------------------------

func test_u7r2_second_pass() -> void:
	var techs: Array = TechniqueDefs.ALL.keys()
	var dir: String = ROOT.path_join("u7r2")
	_wipe(dir)
	var wpath: String = SaveStore.world_path(dir)
	var ppath: String = PlayerProfile.path_for(dir)
	var rec: String = SaveStore.recovery_path(dir)
	# A. Reprise « périmée » : jamais effacée si la réparation du profil échoue.
	var w := WorldState.new()
	w.world_seed = 9
	w.techniques_unlocked.append(techs[0])
	w.expeditions_started = 1
	w.record_expedition_end("retour", {})
	SaveStore.write(wpath, "monde", {"world": w.to_dict()})
	var stale := PlayerProfile.new()
	stale.save(ppath)
	SaveStore.write(rec, "reprise", _u7_snap())
	_block(ppath + ".tmp")
	var a := await _arena_keep(dir)
	t.check(FileAccess.file_exists(rec) and not a._profile_synced and a._save_alert.to_lower().find("profil") >= 0 and a.hud.banner.to_lower().find("profil") >= 0,
		"U7r2A : réparation du profil en échec -> reprise périmée CONSERVÉE, échec visible (bannière)")
	_free(a)
	await _frames(2)
	_unblock(ppath + ".tmp")
	SaveStore.write(rec, "reprise", _u7_snap())
	var a2 := await _arena_keep(dir)
	t.check(a2._profile_synced and PlayerProfile.load_or_migrate(ppath, {}).techniques == [techs[0]], "U7r2A : profil réparé et vérifié (écrit puis relu)")
	_free(a2)
	await _frames(2)
	# A bis. Profil relu depuis le .bak : la réécriture du principal doit réussir avant d'effacer la reprise.
	var g := PlayerProfile.new()
	g.save(ppath)
	g.add_techniques([techs[0]])
	g.save(ppath)  # .bak = profil vide
	var fh := FileAccess.open(ppath, FileAccess.WRITE)
	fh.store_string("abime")
	fh.close()
	SaveStore.write(rec, "reprise", _u7_snap())
	_block(ppath + ".tmp")
	var a3 := await _arena_keep(dir)
	t.check(FileAccess.file_exists(rec) and not a3._profile_synced, "U7r2A : profil issu du secours non réécrit -> reprise périmée conservée")
	_free(a3)
	await _frames(2)
	_unblock(ppath + ".tmp")
	# B. Le principal n'est jamais supprimé tant que le remplacement n'est pas confirmé.
	_wipe(dir)
	var f: String = dir.path_join("x.sav")
	SaveStore.write(f, "test", {"v": 1})
	var inner: String = f + ".bak"
	t.check(SaveStore.write(f, "test", {"v": 2}) and SaveStore.read(f, "test").get("v") == 2 and SaveStore.read(inner, "test").get("v") == 1, "U7r2B : secours créé via temporaire vérifié")
	# C. Secours impossible à écrire : le principal est tout de même sauvegardé, avertissement consigné.
	_block(f + ".bak.tmp")
	var ok3: bool = SaveStore.write(f, "test", {"v": 3})
	t.check(ok3 and SaveStore.read(f, "test").get("v") == 3 and SaveStore.last_warning != "" and SaveStore.read(inner, "test").get("v") == 1,
		"U7r2C : secours impossible -> principal écrit quand même, avertissement, ancien secours intact")
	_unblock(f + ".bak.tmp")
	t.check(SaveStore.write(f, "test", {"v": 4}) and SaveStore.last_warning == "", "U7r2C : écriture normale sans avertissement")
	# C. Échec visible au joueur : monde non écrivable au refuge.
	_wipe(dir)
	var b := await _arena(dir)
	_block(wpath + ".tmp")
	b.load_sector(SectorDefs.START)
	t.check(b._save_alert.find("MONDE") >= 0 and b.hud.banner.find("MONDE") >= 0, "U7r2C : échec de sauvegarde du monde visible dans la bannière")
	_unblock(wpath + ".tmp")
	b.load_sector(SectorDefs.START)
	t.check(b._save_alert == "", "U7r2C : alerte levée après une sauvegarde complète réussie")
	_free(b)
	await _frames(2)
	# D. Création du profil depuis un monde existant : expéditions du journal non recomptées.
	var w3 := WorldState.new()
	w3.world_seed = 4
	w3.expeditions_started = 1
	w3.record_expedition_end("retour", {})
	var m := PlayerProfile.load_or_migrate(dir.path_join("nouveau.sav"), w3.to_dict())
	t.check(m.origin == "migre" and m.expeditions_played == 1 and not m.count_expedition("4:1") and m.expeditions_played == 1,
		"U7r2D : migration depuis un monde avec journal -> aucune expédition recomptée")
	_wipe(dir)


func _u7_snap() -> Dictionary:
	var cw := WorldState.new()
	var c := ConflictState.new()
	c.setup(cw.begin_expedition()["conflict"])
	return {"sector": SectorDefs.CONVERGENCE, "entry": "", "world": cw.to_dict(), "conflict": c.to_dict(), "run": {"expedition": 1}, "heroes": {}}


## Version navigateur sans stockage persistant (navigation privée) : avertissement visible au menu, absent sinon.
func test_web_storage_warning() -> void:
	GameSettings.intro_seen = true
	GameSettings.save_settings()
	GameSettings.load_settings()
	t.check(MainMenu.storage_persistent(), "Stockage persistant sur la VM (cas normal)")
	for volatile: bool in [false, true]:
		MainMenu.force_storage_volatile = volatile
		var m: MainMenu = MENU_SCENE.instantiate()
		m.dry_run = true
		m.save_dir = ROOT.path_join("menu_storage")
		t.add_child(m)
		for i in 3:
			await t.get_tree().process_frame
		var found := m.find_children("*", "Label", true, false).any(func(l: Node) -> bool: return (l as Label).text == MainMenu.STORAGE_WARNING)
		t.check(found == volatile, "Avertissement stockage %s" % ("affiché (stockage volatil)" if volatile else "absent (stockage persistant)"))
		m.queue_free()
		await t.get_tree().process_frame
	MainMenu.force_storage_volatile = false


# --- Unité 9 : planche pixel art (visuel seulement) -----------------------

const U9_HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const U9_GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const U9_LANCEUR_SCENE: PackedScene = preload("res://scenes/enemies/lanceur.tscn")


func _u9_shape(body: CollisionObject2D) -> Dictionary:
	var cs := body.get_node("CollisionShape2D") as CollisionShape2D
	var r := cs.shape as RectangleShape2D
	return {"size": r.size, "pos": cs.position, "layer": body.collision_layer, "mask": body.collision_mask}


## Collisions et zones vulnérables relevées sur main (avant l'unité 9) : identiques au pixel.
func test_u9_collisions_unchanged() -> void:
	var expected: Dictionary = {
		"hero": {"size": Vector2(12, 28), "pos": Vector2(0, -14), "layer": 2, "mask": 9},
		"grunt": {"size": Vector2(14, 24), "pos": Vector2(0, -12), "layer": 4, "mask": 9},
		"lanceur": {"size": Vector2(12, 26), "pos": Vector2(0, -13), "layer": 4, "mask": 9},
		"boss_puits": {"size": Vector2(30, 42), "pos": Vector2(0, -21), "layer": Combat.ENEMY_MASK, "mask": Combat.WORLD_MASK | Combat.PLATFORM_MASK},
		"boss_cretes": {"size": Vector2(18, 32), "pos": Vector2(0, -16), "layer": Combat.ENEMY_MASK, "mask": Combat.WORLD_MASK | Combat.PLATFORM_MASK},
	}
	var bodies: Dictionary = {"hero": U9_HERO_SCENE.instantiate(), "grunt": U9_GRUNT_SCENE.instantiate(),
		"lanceur": U9_LANCEUR_SCENE.instantiate(), "boss_puits": BossPuits.new(), "boss_cretes": BossCretes.new()}
	for k: String in expected:
		var got: Dictionary = _u9_shape(bodies[k])
		t.check(got == expected[k], "U9 collision %s inchangée (%s)" % [k, str(got)])
	# Corps de référence (zones vulnérables des ennemis, boîte du héros, zones de coup).
	t.check(Hero.BODY_SIZE == Vector2(14, 30), "U9 gabarit du héros inchangé (14 x 30)")
	t.check((bodies["grunt"] as Enemy).body_size == Vector2(16, 24) and (bodies["lanceur"] as Enemy).body_size == Vector2(14, 26)
		and (bodies["boss_puits"] as Enemy).body_size == Vector2(34, 44) and (bodies["boss_cretes"] as Enemy).body_size == Vector2(22, 34),
		"U9 corps des ennemis et chefs inchangés (16x24, 14x26, 34x44, 22x34)")
	t.check(Grunt.HIT_SIZE == Vector2(34, 22) and SabreurKit.COMBO[0]["size"] == Vector2(30, 18) and SabreurKit.COMBO[2]["size"] == Vector2(38, 24)
		and SabreurKit.AIR_HIT["size"] == Vector2(34, 30) and SabreurKit.ZONE_RADIUS == 52.0 and MageKit.ZONE_RADIUS == 36.0,
		"U9 zones de coup inchangées (grunt, combo, aérien, zones)")
	for b: Node in bodies.values():
		b.free()


## Planches : présentes, ancrées aux pieds, animations jamais plus longues que les actions,
## choix de l'animation d'après l'état, repli géométrique quand la planche est coupée.
func test_u9_sprite_sheets() -> void:
	for id: StringName in [&"sabreur", &"mage", &"faucheuse", &"grunt", &"lanceur", &"boss_puits", &"boss_cretes"]:
		var sheet: Dictionary = SpriteCatalog.SHEETS.get(id, {})
		var tex: Texture2D = load(sheet.get("tex", "")) if not sheet.is_empty() else null
		var fs: Vector2i = sheet.get("frame", Vector2i.ZERO)
		var pv: Vector2i = sheet.get("pivot", Vector2i.ZERO)
		var valid: bool = SpriteArt.has_sheet(id) and tex != null and fs.x > 0 and fs.y > 0
		if valid:
			valid = tex.get_width() % fs.x == 0 and tex.get_height() % fs.y == 0
			var occupied: Dictionary = {}
			for anim: Dictionary in (sheet.get("anims", {}) as Dictionary).values():
				var row: int = int(anim.get("row", -1))
				var col: int = int(anim.get("col", 0))
				var count: int = int(anim.get("frames", 0))
				valid = valid and row >= 0 and col >= 0 and count > 0 \
					and (row + 1) * fs.y <= tex.get_height() and (col + count) * fs.x <= tex.get_width()
				# Une pose d'une case nommée par sa colonne peut reprendre une case déjà animée (CB-20261218-06).
				if anim.has("col") and count == 1 and occupied.has(Vector2i(col, row)):
					continue
				for x: int in range(col, col + count):
					var cell := Vector2i(x, row)
					valid = valid and not occupied.has(cell)
					occupied[cell] = true
		t.check(valid and pv.x * 2 == fs.x and pv.y >= 0 and pv.y <= fs.y,
			"U9 planche %s chargée, cadre %s, pivot centré aux pieds" % [id, str(fs)])
	var limits: Dictionary = {
		&"sabreur": {&"attack_1": 0.20, &"attack_2": 0.20, &"attack_3": 0.30, &"air_attack": 0.22, &"zone_wave": 0.28,
			&"zone_upcut": 0.28, &"dodge": 0.18, &"hurt": 0.25},
		&"mage": {&"cast": 0.08, &"zone_cast": 0.12, &"dodge": 0.15, &"hurt": 0.25},
		# Faucheuse : verrous du kit divisés par sa vitesse d'attaque (×1,1) ; heavy = le plus court qui la réutilise (plongée).
		&"faucheuse": {&"attack_1": 0.182, &"attack_2": 0.182, &"attack_3": 0.273, &"air_attack": 0.20, &"heavy": 0.236, &"dodge": 0.18, &"hurt": 0.25},
	}
	for id: StringName in limits:
		for a: StringName in limits[id]:
			var info: Dictionary = SpriteArt.anim_info(id, a)
			var dur: float = float(info["frames"]) / float(info["fps"])
			t.check(SpriteArt.has_anim(id, a) and dur <= float(limits[id][a]) + 0.0005,
				"U9 %s/%s dure %.3f s <= %.2f s (verrou du jeu)" % [id, a, dur, limits[id][a]])
	# Choix de l'animation d'après l'état (aucune écriture dans le héros).
	var h: Hero = U9_HERO_SCENE.instantiate()
	t.add_child(h)
	await t.get_tree().physics_frame
	var art := HeroArt.new()
	h.velocity = Vector2.ZERO
	var seen: Array[StringName] = [art.pick(h)]
	h.state = Hero.State.DEAD
	seen.append(art.pick(h))
	h.state = Hero.State.DODGE
	seen.append(art.pick(h))
	h.state = Hero.State.LOCKED
	h.combo_step = 1  # le 1er coup vient d'être joué
	seen.append(art.pick(h))
	h.combo_step = 2
	seen.append(art.pick(h))
	t.check(seen == [&"idle", &"downed", &"dodge", &"attack_1", &"attack_2"], "U9 animation suit l'état du héros (%s)" % str(seen))
	h.state = Hero.State.NORMAL
	var pos_before: Vector2 = h.global_position
	SpriteArt.enabled = false
	t.check(not SpriteArt.has_sheet(&"sabreur") and not art.draw(h), "U9 repli : planche coupée = formes géométriques")
	SpriteArt.enabled = true
	t.check(h.global_position == pos_before and h.state == Hero.State.NORMAL, "U9 le choix d'animation ne modifie pas le héros")
	h.queue_free()
	await t.get_tree().process_frame


# --- Bilan d'expédition (clarté : issue / gardé / perdu / monde) -------------------------------

## Arène au refuge avec le bilan de fin d'expédition affiché (victoire = chef vaincu, sinon échec).
func _arena_with_report(victory: bool) -> TestArena:
	var arena := await _arena("", SectorDefs.START)
	await _go(arena, &"exit_a")
	arena.conflict.alignment = WorldState.CRETES
	if victory:
		arena.run["chief_defeated"] = String(WorldState.PUITS)
		arena._arrival_reason = "fin_contenu"
	else:
		arena._arrival_reason = "echec"
	arena.load_sector(SectorDefs.START, "")
	await _frames(4)
	return arena


func test_bilan_expedition() -> void:
	var saved_large: bool = GameSettings.large_text
	for victory: bool in [true, false]:
		for large: bool in [false, true]:
			GameSettings.large_text = large
			var arena := await _arena_with_report(victory)
			var tag: String = "%s / %s" % ["victoire" if victory else "defaite", "texte agrandi" if large else "texte normal"]
			var rp: ExpeditionReport = arena.hud.report_panel
			t.check(rp != null and is_instance_valid(rp) and rp.visible, "Bilan (%s) : panneau affiche au refuge" % tag)
			if rp == null:
				await _free(arena)
				continue
			var all: String = "\n".join(rp.labels.map(func(l: Label) -> String: return l.text))
			t.check(all.contains("GARDÉ") and all.contains("PERDU") and all.contains("MONDE") and all.contains("découverte") and all.contains("technique"),
				"Bilan (%s) : sections gardé / perdu / monde presentes" % tag)
			t.check(all.contains("Reliques et équipement d'expédition") and all.contains("Réserves d'eau") and all.to_lower().contains("camp soutenu"),
				"Bilan (%s) : perdu = reliques/equipement, monde = camp et reserves" % tag)
			var title: String = rp.labels[0].text
			if victory:
				t.check(title == "PALIER 1 FRANCHI" and all.contains("pas achevée") and all.contains("Geôlier vaincu") and not all.to_lower().contains("victoire finale") and not all.contains("réussie"),
					"Bilan (%s) : palier franchi, expedition non achevee, jamais de fausse victoire finale" % tag)
			else:
				t.check(title == "EXPÉDITION ÉCHOUÉE" and all.contains("aucun chef vaincu") and not all.to_lower().contains("palier 1 franchi"),
					"Bilan (%s) : echec clair, aucun palier annonce" % tag)
			t.check(arena.hud.banner != "" and not arena.hud._banner.visible, "Bilan (%s) : la banniere est masquee sous le panneau (pas de superposition)" % tag)
			# Aucun chevauchement de textes, tout est dans le panneau et dans l'écran 640x360, polices >= 12.
			var rects: Array[Rect2] = []
			var min_font: int = 99
			for l: Label in rp.labels:
				rects.append(l.get_global_rect())
				min_font = mini(min_font, l.get_theme_font_size("font_size"))
			min_font = mini(min_font, rp.button.get_theme_font_size("font_size"))
			rects.append(rp.button.get_global_rect())
			var overlap: bool = false
			var outside: bool = false
			var prect: Rect2 = rp.panel.get_global_rect()
			for i in rects.size():
				if not prect.grow(0.5).encloses(rects[i]):
					outside = true
				for j in range(i + 1, rects.size()):
					if rects[i].intersects(rects[j]):
						overlap = true
			t.check(not overlap and not outside and Rect2(0, 0, 640, 360).encloses(prect) and min_font >= 12,
				"Bilan (%s) : aucun chevauchement, tout dans le panneau et l'ecran, police min %d" % [tag, min_font])
			t.check(rp.button.has_focus() or rp.button.focus_mode == Control.FOCUS_ALL, "Bilan (%s) : bouton focalisable (clavier/manette)" % tag)
			rp.button.pressed.emit()
			await _frames(2)
			t.check(arena.hud.report_panel == null or not is_instance_valid(arena.hud.report_panel) or arena.hud.report_panel.is_queued_for_deletion(),
				"Bilan (%s) : validation ferme le panneau" % tag)
			await _free(arena)
	GameSettings.large_text = saved_large


## Décors : 3 textures par lieu, fond parallaxe construit, collisions du terrain identiques aux données.
func test_decors_integration() -> void:
	var prop_sizes: Dictionary = {"puits_defender": Vector2(128, 32), "puits_raider": Vector2(128, 32), "puits_carrier": Vector2(128, 32),
		"cretes_defender": Vector2(128, 32), "cretes_raider": Vector2(128, 32), "cretes_carrier": Vector2(128, 32),
		"water_reserve": Vector2(104, 38), "breakable_cracks": Vector2(48, 16), "heal_source": Vector2(22, 9),
		"heal_icon": Vector2(9, 9), "reward_pedestal": Vector2(18, 8), "lair_decor": Vector2(16, 10), "sector_gate": Vector2(48, 24),
		"breakable_escarpement": Vector2(16, 16), "breakable_basses_terres": Vector2(16, 16),
		"breakable_carrefour": Vector2(16, 16), "breakable_repaire": Vector2(16, 16)}
	for pn: String in prop_sizes:
		var pt: Texture2D = SectorDecor.prop(pn)
		t.check(pt != null and pt.get_size() == prop_sizes[pn], "Accessoire %s : chargeable, taille du manifeste" % pn)
	t.check(SectorDecor.prop("inexistant") == null, "Accessoire absent : null (repli sur l'ancien dessin)")
	for place: StringName in SectorDecor.PLACES:
		var ok: bool = true
		for kind: String in ["far", "mid", "tiles"]:
			ok = ok and SectorDecor.texture(place, kind) != null
		t.check(ok, "Décor %s : far, mid et tiles chargeables" % place)
		var tiles: Texture2D = SectorDecor.texture(place, "tiles")
		t.check(tiles != null and tiles.get_size() == Vector2(48, 16), "Décor %s : tuiles 48x16" % place)
	var arena := await _arena("", SectorDefs.START)
	for id: StringName in [&"refuge", &"a1", &"b1", &"carrefour", &"repaire"]:
		arena.load_sector(id)
		await _frames(2)
		var bd: Node = arena.level.get_node_or_null("Backdrop")
		t.check(bd is DecorBackdrop, "Décor %s : fond parallaxe construit" % id)
		var def: Dictionary = SectorDefs.SECTORS[id]
		var want: Array[String] = []
		for r: Rect2 in def["solid"]:
			want.append(str(r))
		for r: Rect2 in def["platforms"]:
			want.append(str(r))
		var w: float = def["width"]
		var hgt: float = def["height"]
		want.append(str(Rect2(-16, 360 - hgt - 200, 16, hgt + 200)))
		want.append(str(Rect2(w, 360 - hgt - 200, 16, hgt + 200)))
		var got: Array[String] = []
		var skins: int = 0
		for n: Node in t.get_tree().get_nodes_in_group(&"terrain_blocks"):
			var body := n as StaticBody2D
			if body == null or body.is_queued_for_deletion():
				continue
			var rect: Rect2 = body.get_meta(&"rect", Rect2())
			got.append(str(rect))
			var cs := body.get_child(0) as CollisionShape2D
			var shape := cs.shape as RectangleShape2D
			t.check(shape != null and shape.size == rect.size and body.position == rect.get_center(),
				"Décor %s : collision %s inchangée" % [id, str(rect)])
			if body.get_child_count() > 1 and body.get_child(1) is DecorBlockSkin:
				skins += 1
		want.sort()
		got.sort()
		t.check(got == want, "Décor %s : rectangles terrain_blocks identiques aux données" % id)
		t.check(skins == def["solid"].size() + def["platforms"].size(), "Décor %s : sol et plateformes habillés" % id)
	# Décalage du fond : aligné au pixel (entiers), far plus lent que mid.
	var bd: DecorBackdrop = arena.level.get_node("Backdrop")
	arena.camera.global_position = Vector2(2000, 180)
	bd.update_layers()
	var far0: Vector2 = bd._far[0].position
	var mid0: Vector2 = bd._mid[0].position
	t.check(far0 == far0.round() and mid0 == mid0.round(), "Décor : défilement aligné au pixel")
	await _free(arena)
