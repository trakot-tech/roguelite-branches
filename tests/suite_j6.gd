extends RefCounted
## J6 : introduction du surnaturel (phénomène « affleurement »), sauvegarde normale au refuge,
## reprise technique au début du dernier secteur après une panne, distinction des issues.
## Les pannes sont simulées par la DISPARITION BRUTALE de l'arène (aucune sauvegarde de sortie :
## rien n'est écrit à la fermeture), puis une nouvelle arène relit les fichiers comme un jeu relancé.
## Les mécaniques du phénomène sont éprouvées par la vraie physique (chutes, sauts, appuis).

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const ROOT: String = "user://test_j6"

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_validator_layouts()
	test_validator_detects_unsafe_layout()
	test_cycle_rules()
	await test_first_expedition_has_no_phenomenon()
	await test_no_intro_after_defeats_only()
	await test_intro_planned_on_both_routes(&"a1", WorldState.PUITS)
	await test_intro_planned_on_both_routes(&"b1", WorldState.CRETES)
	await test_intro_waits_for_the_team()
	await test_imprint_changes_terrain_physically()
	await test_trace_reached_only_through_imprint()
	await test_bridge_over_brambles_is_fair()
	await test_world_save_roundtrip_and_determinism()
	await test_permanent_unlocks_and_temporary_reset()
	await test_crash_in_route_sector_no_duplication()
	await test_crash_mid_conflict()
	await test_crash_after_boss_victory()
	await test_crash_after_return_to_refuge()
	await test_crash_during_intro_not_consumed_twice()
	await test_abandon_counts_as_failure()
	await test_coop_recovery_keeps_each_player_state()
	test_corrupted_and_invalid_saves()
	await test_outcome_distinction()
	await test_defeat_then_crash_is_still_a_failure()
	await test_defeat_receipt_after_world_rollback()
	await test_stale_recovery_ignored()
	await test_invalid_recovery_does_not_crash()
	test_crash_during_write()
	await test_trace_offer_never_duplicated()
	await test_test_shortcuts_disabled_in_run()
	await test_route_b_can_engage_defenders()


# --- Aides ----------------------------------------------------------------------

func frames(n: int) -> void:
	await t._frames(n)


func dir_for(test_name: String) -> String:
	var d: String = ROOT.path_join(test_name)
	wipe(d)
	return d


func wipe(d: String) -> void:
	if not DirAccess.dir_exists_absolute(d):
		return
	for f: String in DirAccess.get_files_at(d):
		DirAccess.remove_absolute(d.path_join(f))


func new_arena(save_dir: String, data: HeroData = SABREUR, cfg: Dictionary = {}, coop: bool = false) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = save_dir
	arena.net_config = cfg
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	if coop and arena.hero_for_slot(2) == null:
		arena.spawn_guest(&"mage")
		await frames(1)
	return arena


## Panne brutale : l'arène disparaît sans aucune sauvegarde de sortie.
func crash(arena: TestArena) -> void:
	arena.queue_free()
	await frames(2)


func place(h: Hero, pos: Vector2) -> void:
	h.global_position = pos
	h.velocity = Vector2.ZERO


## Passage réel d'une sortie (même chemin que le jeu : PV gardés, point de reprise écrit).
func go(arena: TestArena, gate_id: StringName) -> void:
	var g := arena.gate_by_id(gate_id)
	arena._take_gate(g)
	await frames(2)


func kill_all(arena: TestArena) -> void:
	for n: Node in arena.actors.get_children():
		if n is Enemy and (n as Enemy).is_alive() and not (n is FactionUnit):
			for i: int in 60:
				if not (n as Enemy).is_alive():
					break
				(n as Enemy).receive_hit(DamageInfo.from_player(1, 9999, &"sabreur_slash"), arena.hero)
				await frames(2)
	await frames(2)


## Prend son piédestal avec l'action réelle « interagir » maintenue.
func take_reward(arena: TestArena, h: Hero) -> bool:
	for n: Node in arena.actors.get_children():
		var p := n as RewardPedestal
		if p != null and p.owner_slot == h.player_slot and not p.is_taken:
			var before: int = h.loadout.relics.size() + h.stat_relics.size() + (1 if h.loadout.technique != &"" else 0)
			place(h, p.global_position)
			await frames(3)
			h.intent.interact_held = true
			await frames(40)
			h.intent.interact_held = false
			# Un piédestal pris disparaît : on juge sur l'équipement réellement obtenu.
			return h.loadout.relics.size() + h.stat_relics.size() + (1 if h.loadout.technique != &"" else 0) == before + 1
	return false


## Monde qui a déjà franchi le palier une fois (introduction programmée).
func world_after_victory(chief: StringName) -> Dictionary:
	var w := WorldState.new()
	w.begin_expedition()
	w.record_tier_boss_victory()
	w.record_chief_defeat(chief)
	w.end_expedition()
	return w.to_dict()


func write_world(dir: String, w: Dictionary) -> void:
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w})


func imprints(arena: TestArena) -> Array:
	return arena.actors.get_children().filter(func(n: Node) -> bool: return n is Imprint and not n.is_queued_for_deletion())


func wait_phase(imp: Imprint, phase: int, max_frames: int) -> bool:
	for i: int in max_frames:
		if imp.phase == phase:
			return true
		await frames(1)
	return imp.phase == phase


# --- Règles et validateur -----------------------------------------------------------

func test_validator_layouts() -> void:
	var all_ok: bool = true
	var msgs: Array[String] = []
	for id: StringName in PhenomenaDefs.LAYOUTS:
		var lay: Dictionary = PhenomenaDefs.LAYOUTS[id]
		var errs := RunGraph.validate_phenomenon(lay["sector"], SectorDefs.SECTORS[lay["sector"]], lay)
		all_ok = all_ok and errs.is_empty()
		msgs.append_array(errs)
	t.check(all_ok and PhenomenaDefs.LAYOUTS.size() >= 4,
		"Affleurement : %d dispositions valides (sorties accessibles dans chaque etat, aucune chute forcee dans un danger, trace seulement pendant l'affleurement) %s" % [PhenomenaDefs.LAYOUTS.size(), str(msgs)])


func test_validator_detects_unsafe_layout() -> void:
	var def: Dictionary = SectorDefs.SECTORS[&"a1"]
	var bad := {"sector": &"a1", "zone": Rect2(0, -200, 900, 520), "ghosts": [], "fading": [Rect2(460, 40, 120, 8)], "trace": null}
	var errs := RunGraph.validate_phenomenon(&"a1", def, bad)
	t.check(errs.any(func(e: String) -> bool: return e.contains("sortie")), "Affleurement : une disposition qui couperait l'unique acces a la sortie est refusee par le validateur")
	var def_b: Dictionary = SectorDefs.SECTORS[&"b1"]
	var bad_b := {"sector": &"b1", "zone": Rect2(0, 0, 1600, 330), "ghosts": [Rect2(770, 292, 60, 8)], "fading": [], "trace": null}
	var errs_b := RunGraph.validate_phenomenon(&"b1", def_b, bad_b)
	t.check(errs_b.any(func(e: String) -> bool: return e.contains("danger")), "Affleurement : une passerelle d'ou l'on retomberait forcement dans les ronces est refusee")


func test_cycle_rules() -> void:
	var w := WorldState.new()
	var none: bool = true
	for i: int in 5:
		w.begin_expedition()
		none = none and w.plan_phenomena(false).is_empty()
		w.end_expedition()
	w.record_tier_boss_victory()
	var plan_intro: Dictionary = w.begin_expedition()["phenomena"]
	t.check(none and plan_intro == PhenomenaDefs.intro_plan(), "Cycles : aucun avant la 1re victoire de palier ; ensuite l'introduction sur les deux routes (A et B)")
	w.record_phenomenon_witnessed(&"a1", &"a1_intro", true)
	w.end_expedition()
	# Imprévisible (varie d'une graine de monde à l'autre) mais non manipulable : même monde, même
	# tirage, quels que soient le camp choisi ou l'issue de la bataille.
	var plans: Dictionary = {}
	for s: int in 40:
		var w2 := WorldState.from_dict(w.to_dict())
		w2.world_seed = s * 7919 + 13
		w2.expeditions_started += 1
		plans[str(w2.plan_phenomena(false))] = true
	var a := WorldState.from_dict(w.to_dict())
	var b := WorldState.from_dict(w.to_dict())
	b.relations[WorldState.PUITS]["grudge"] = 9
	b.factions[WorldState.CRETES]["water"] = 90
	b.history.append({"attacker": &"puits", "winner": &"puits", "alignment": &"cretes"})
	var pa: Dictionary = a.begin_expedition()["phenomena"]
	var pb: Dictionary = b.begin_expedition()["phenomena"]
	var w3 := WorldState.from_dict(w.to_dict())
	w3.tier_boss_defeats = 50
	w3.expeditions_started = 500
	t.check(plans.size() >= 3 and pa == pb and w3.cycle_chance() < 1.0 and w3.cycle_chance() > w.cycle_chance(),
		"Cycles : imprevisibles (%d tirages distincts sur 40 mondes), identiques quels que soient camp et issue (non provocables), plus frequents avec la progression mais jamais certains (%.2f -> %.2f)" % [plans.size(), w.cycle_chance(), w3.cycle_chance()])


# --- Introduction ---------------------------------------------------------------------

func test_first_expedition_has_no_phenomenon() -> void:
	var arena := await new_arena("")
	var plan: Dictionary = arena.run["phenomena"]
	await go(arena, &"exit_a")
	var none_a: bool = imprints(arena).is_empty()
	arena.load_sector(SectorDefs.START)
	await frames(2)
	await go(arena, &"exit_b")
	var none_b: bool = imprints(arena).is_empty()
	t.check(plan.is_empty() and none_a and none_b and not arena.world.supernatural_intro_seen,
		"T-01/R-04/R-05 : premiere expedition, routes A et B -> aucun phenomene surnaturel actif")
	arena.queue_free()
	await frames(2)


func test_no_intro_after_defeats_only() -> void:
	var arena := await new_arena("")
	var any: bool = false
	for i: int in 3:
		await go(arena, &"exit_a" if i % 2 == 0 else &"exit_b")
		any = any or not imprints(arena).is_empty()
		# Échec réel : toute l'équipe à terre -> retour au refuge (aucune victoire de palier).
		arena.hero.receive_hit(DamageInfo.make(9999, &"t"), null)
		await frames(3)
		arena._respawn_timer = 0.01
		await frames(3)
		any = any or not (arena.run["phenomena"] as Dictionary).is_empty()
	var log_ok: bool = arena.world.expedition_log.size() == 3 and arena.world.expedition_log.all(func(e: Dictionary) -> bool: return e["outcome"] == "echec")
	t.check(not any and arena.world.tier_boss_defeats == 0 and log_ok,
		"T-08/R-16 : trois defaites avant le premier boss -> aucune manifestation premature ; echecs comptes a part")
	arena.queue_free()
	await frames(2)


func test_intro_planned_on_both_routes(first: StringName, chief: StringName) -> void:
	var dir := dir_for("intro_" + String(first))
	write_world(dir, world_after_victory(chief))
	var arena := await new_arena(dir)
	var plan: Dictionary = arena.run["phenomena"]
	await go(arena, &"exit_a" if first == &"a1" else &"exit_b")
	var imps := imprints(arena)
	var intro_ok: bool = imps.size() == 1 and (imps[0] as Imprint).intro and (imps[0] as Imprint).phase == Imprint.Phase.DORMANT
	t.check(plan.has(&"a1") and plan.has(&"b1") and intro_ok,
		"T-10/R-14/R-15 : apres la 1re victoire (chef %s), la manifestation d'introduction est sur la route prise (%s), une seule, en attente de l'equipe" % [chief, first])
	arena.queue_free()
	await frames(2)


func test_intro_waits_for_the_team() -> void:
	var dir := dir_for("intro_wait")
	write_world(dir, world_after_victory(WorldState.PUITS))
	var arena := await new_arena(dir)
	await go(arena, &"exit_a")
	var imp: Imprint = imprints(arena)[0]
	await frames(150)  # l'équipe reste à l'entrée, hors de la zone
	var waited: bool = imp.phase == Imprint.Phase.DORMANT and not arena.world.supernatural_intro_seen
	place(arena.hero, Vector2(170, 264))  # sur la première plateforme, dans la zone
	var surfaced := await wait_phase(imp, Imprint.Phase.SURFACED, 150)
	t.check(waited and surfaced and arena.world.supernatural_intro_seen and arena.hud.banner == TestArena.INTRO_TEXT and arena.world.phenomena_witnessed == 1,
		"Introduction inratable : elle attend que l'equipe soit sur place, puis affleure devant elle ; vue une fois (banniere sans explication)")
	t.check(not arena.hud.banner.to_lower().contains("passé") and not arena.hud.banner.to_lower().contains("origine"),
		"Mystere : le texte decrit l'effet, jamais l'origine")
	arena.queue_free()
	await frames(2)


## Vraie physique : une plateforme du présent s'efface sous les pieds, une structure de l'empreinte
## porte le héros pendant l'affleurement puis le laisse retomber sans dégâts.
func test_imprint_changes_terrain_physically() -> void:
	var dir := dir_for("terrain")
	write_world(dir, world_after_victory(WorldState.PUITS))
	var arena := await new_arena(dir)
	await go(arena, &"exit_a")
	var imp: Imprint = imprints(arena)[0]
	var h := arena.hero
	h.health.grant_invulnerability(0.0)
	place(h, Vector2(520, 38))  # debout sur le palier du présent (460..580, y 40)
	await frames(30)
	var on_present: bool = h.is_on_floor() and absf(h.global_position.y - 40.0) < 2.0
	var hp0: int = h.health.hp
	await wait_phase(imp, Imprint.Phase.SURFACED, 200)
	await frames(30)
	var fell_through: bool = h.global_position.y > 60.0
	place(h, Vector2(500, -30))  # au-dessus de la structure de l'empreinte (450..550, y 4)
	await frames(40)
	var carried: bool = h.is_on_floor() and absf(h.global_position.y - 4.0) < 2.0
	await wait_phase(imp, Imprint.Phase.LATENT, 600)
	await frames(40)
	var dropped: bool = h.global_position.y > 10.0 and h.is_on_floor()
	t.check(on_present and fell_through, "Affleurement : le palier du present s'efface reellement sous les pieds (le heros passe au travers)")
	t.check(carried and dropped and h.health.hp == hp0, "Affleurement : la structure de l'empreinte porte le heros, puis le laisse retomber sur un appui sur, sans degats (PV %d -> %d)" % [hp0, h.health.hp])
	arena.queue_free()
	await frames(2)


## La trace (récompense individuelle) ne s'atteint qu'en grimpant sur l'empreinte : un bot de
## navigation l'atteint par de vrais sauts pendant un affleurement, puis le héros la prend.
func test_trace_reached_only_through_imprint() -> void:
	var dir := dir_for("trace")
	write_world(dir, world_after_victory(WorldState.PUITS))
	var arena := await new_arena(dir)
	await go(arena, &"exit_a")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	var imp: Imprint = imprints(arena)[0]
	var h := arena.hero
	h.health.grant_invulnerability(1000.0)
	var trace: Vector2 = imp.layout["trace"]
	# Hors affleurement : posé à l'emplacement de la trace, on tombe (rien ne porte).
	place(h, trace + Vector2(0, -6))
	await frames(40)
	var unreachable_latent: bool = h.global_position.y > trace.y + 20.0
	place(h, Vector2(160, 38))  # alcôve (110..220, y 40)
	await frames(10)
	await wait_phase(imp, Imprint.Phase.SURFACED, 900)
	var bot := HeroBot.new()
	bot.hero = h
	bot.nav_arena = arena
	bot.offense_enabled = false
	arena.add_child(bot)
	bot.set_plan([trace], &"")
	var reached: bool = false
	var best: float = INF
	for i: int in 1500:
		await frames(1)
		best = minf(best, h.global_position.distance_to(trace))
		if h.is_on_floor() and h.global_position.distance_to(trace) < 10.0:
			reached = true
			break
	bot.queue_free()
	await frames(1)
	var got: bool = false
	if reached:
		h.intent.interact_held = true
		await frames(30)
		h.intent.interact_held = false
		got = h.loadout.relics.size() + (1 if h.loadout.technique != &"" else 0) == 1
	t.check(unreachable_latent and reached and got,
		"Exploration : la trace n'est atteignable qu'en sautant sur l'empreinte pendant un affleurement (vrais sauts) ; recompense individuelle prise [latence %s, atteinte %s (%.0f px), prise %s]" % [unreachable_latent, reached, best, got])
	arena.queue_free()
	await frames(2)


## Route B : la passerelle de l'empreinte enjambe les ronces ; quand elle s'efface, le télégraphe
## laisse le temps d'en sortir à pied (aucun dégât inévitable).
func test_bridge_over_brambles_is_fair() -> void:
	var dir := dir_for("bridge")
	write_world(dir, world_after_victory(WorldState.CRETES))
	var arena := await new_arena(dir)
	await go(arena, &"exit_b")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	var imp: Imprint = imprints(arena)[0]
	var h := arena.hero
	place(h, Vector2(700, 318))
	await frames(5)
	await wait_phase(imp, Imprint.Phase.SURFACED, 900)
	place(h, Vector2(830, 280))
	await frames(30)
	var hp0: int = h.health.hp
	var on_bridge: bool = h.is_on_floor() and absf(h.global_position.y - 292.0) < 2.0
	await wait_phase(imp, Imprint.Phase.SINKING, 600)
	# Réaction humaine plausible : 0,25 s pour lire le clignotement, puis on court vers le bout.
	await frames(15)
	for i: int in 80:
		h.intent.move = 1.0
		await frames(1)
	h.intent.move = 0.0
	await frames(40)
	t.check(on_bridge and h.health.hp == hp0, "Route B : la passerelle de l'empreinte porte au-dessus des ronces ; a son effacement, on en sort a pied pendant le telegraphe sans aucun degat (PV %d -> %d)" % [hp0, h.health.hp])
	arena.queue_free()
	await frames(2)


# --- Sauvegarde normale ---------------------------------------------------------------

func test_world_save_roundtrip_and_determinism() -> void:
	var dir := dir_for("roundtrip")
	var a := await new_arena(dir)
	var saved := SaveStore.read(SaveStore.world_path(dir), "monde")
	var plan_a: Dictionary = a.conflict.plan.duplicate(true)
	var exp_a: int = a.world.expeditions_started
	var seed_a: int = a.world.world_seed
	await crash(a)
	var b := await new_arena(dir)
	var leftovers: bool = FileAccess.file_exists(SaveStore.world_path(dir) + ".tmp")
	t.check(not saved.is_empty() and seed_a != 0 and b.world.world_seed == seed_a and b.world.expeditions_started == exp_a and b.conflict.plan == plan_a and not leftovers,
		"Sauvegarde au refuge : monde ecrit (atomique, sans fichier temporaire) ; relancer au refuge redonne le meme monde et la meme expedition (pas de nouveau tirage, pas d'expedition comptee en double)")
	b.queue_free()
	await frames(2)


func test_permanent_unlocks_and_temporary_reset() -> void:
	var dir := dir_for("unlocks")
	var a := await new_arena(dir)
	await go(a, &"exit_a")
	await go(a, &"a1_exit")
	await go(a, &"to_lair")
	a.hero.health.grant_invulnerability(1000.0)
	a.hero.loadout.add(&"echo_frappe")
	for blk: Node in a.actors.get_children():
		if blk is Breakable:
			(blk as Breakable).receive_impact(9)
	await kill_all(a)
	var unlocked: Array = a.world.techniques_unlocked.duplicate()
	var grudge: Dictionary = a.world.relations.duplicate(true)
	await frames(10)
	await go(a, &"lair_return")
	var at_refuge_empty: bool = a.hero.loadout.relics.is_empty()
	await crash(a)
	var b := await new_arena(dir)
	await go(b, &"exit_a")
	await go(b, &"a1_exit")
	await go(b, &"to_lair")
	var blocks: int = b.actors.get_children().filter(func(n: Node) -> bool: return n is Breakable).size()
	t.check(not unlocked.is_empty() and b.world.techniques_unlocked == unlocked and b.world.tier_boss_defeats == 1,
		"Deblocages permanents conserves apres relance (techniques %s, palier franchi 1 fois)" % str(unlocked))
	t.check(at_refuge_empty and b.hero.loadout.relics.is_empty() and blocks == 3 and b.world.relations == grudge,
		"T-18/R-12 : reliques temporaires perdues, decor du repaire remis en etat (3 blocs), rapports entre communautes conserves")
	b.queue_free()
	await frames(2)


# --- Pannes de l'hôte et reprise ------------------------------------------------------

## Panne dans un secteur de route après une trouvaille et une récompense : reprise au début du
## secteur, rien « du futur » (trouvaille, relique), et les reprendre ne les double pas.
func test_crash_in_route_sector_no_duplication() -> void:
	var dir := dir_for("crash_route")
	var a := await new_arena(dir)
	await go(a, &"exit_a")
	var world_at_entry: Dictionary = a.world.to_dict()
	a.hero.health.grant_invulnerability(1000.0)
	place(a.hero, Vector2(160, 40))
	await frames(10)
	var tr_taken: int = int(a.run["trouvailles"].get(1, 0))
	await kill_all(a)
	var reward: bool = await take_reward(a, a.hero)
	var relic_before: int = a.hero.loadout.relics.size() + (1 if a.hero.loadout.technique != &"" else 0)
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
	var restored: bool = b.encounter == &"a1" and b.recovered_from.get("sector", &"") == &"a1"
	var clean: bool = int(b.run["trouvailles"].get(1, 0)) == 0 and b.hero.loadout.relics.is_empty() and b.hero.loadout.technique == &""
	# J7 : la découverte du lieu (constat durable) est volontairement reportée dans le point de reprise.
	var wb: Dictionary = b.world.to_dict()
	wb.erase("discoveries")
	var we: Dictionary = world_at_entry.duplicate(true)
	we.erase("discoveries")
	var same_world: bool = wb == we and b.world.discoveries.size() == 1
	b.hero.health.grant_invulnerability(1000.0)
	place(b.hero, Vector2(160, 40))
	await frames(10)
	await kill_all(b)
	await take_reward(b, b.hero)
	var after: int = b.hero.loadout.relics.size() + (1 if b.hero.loadout.technique != &"" else 0)
	t.check(tr_taken == 1 and reward and relic_before == 1, "Panne route : (mise en place) trouvaille et recompense reellement prises avant la panne")
	t.check(restored and clean and same_world, "T-17/R-18 : reprise au debut du secteur a1 ; monde identique a l'entree ; ni trouvaille ni relique « du futur »")
	t.check(int(b.run["trouvailles"].get(1, 0)) == 1 and after == 1, "Reprise : reprendre la trouvaille et la recompense ne les double pas (1 et 1)")
	b.queue_free()
	await frames(2)


## Panne au carrefour en pleine bataille, après l'engagement : l'épisode revient à son état
## d'entrée (non résolu, camp non fixé), le monde n'a rien appliqué en double.
func test_crash_mid_conflict() -> void:
	var dir := dir_for("crash_conflict")
	var a := await new_arena(dir)
	await go(a, &"exit_a")
	await go(a, &"a1_exit")
	var resolved_before: int = a.world.conflicts_resolved
	var st := a.conflict
	var raider: FactionUnit = null
	for u: FactionUnit in a.conflict_director.units:
		if is_instance_valid(u) and u.faction == st.attacker:
			raider = u
			break
	raider.global_position = a.hero.global_position + Vector2(22, 0)
	a.hero.facing = 1
	await frames(2)
	a.hero.intent.attack_pressed = true
	await frames(6)
	var engaged: bool = st.is_engaged()
	await frames(120)
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
	var st2 := b.conflict
	t.check(engaged and b.encounter == SectorDefs.CONVERGENCE and not st2.resolved and not st2.is_engaged() and b.world.conflicts_resolved == resolved_before and b.conflict_director != null,
		"Panne pendant la bataille : reprise a l'entree du carrefour, bataille relancee, camp non fixe, aucune consequence appliquee")
	b.queue_free()
	await frames(2)


## Panne au repaire APRÈS la victoire et la récompense : la victoire et le déblocage reviennent à
## l'état d'entrée ; revaincre ne compte qu'une victoire et un déblocage.
func test_crash_after_boss_victory() -> void:
	var dir := dir_for("crash_boss")
	var a := await new_arena(dir)
	await go(a, &"exit_a")
	await go(a, &"a1_exit")
	a.conflict_director.resolve_offscreen()
	await go(a, &"to_lair")
	a.hero.health.grant_invulnerability(1000.0)
	await kill_all(a)
	var won: bool = a.world.tier_boss_defeats == 1 and not a.world.techniques_unlocked.is_empty()
	await frames(10)
	var reward_taken := await take_reward(a, a.hero)
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
	var rolled_back: bool = b.encounter == SectorDefs.LAIR and b.tier_boss != null and b.world.tier_boss_defeats == 0 and b.world.techniques_unlocked.is_empty() and b.hero.loadout.relics.is_empty() and b.hero.stat_relics.is_empty()
	b.hero.health.grant_invulnerability(1000.0)
	await kill_all(b)
	await frames(10)
	await take_reward(b, b.hero)
	await go(b, &"lair_return")
	var once: bool = b.world.tier_boss_defeats == 1 and b.world.chief_defeats.values().reduce(func(acc: int, v: int) -> int: return acc + v, 0) == 1
	var cleared: bool = not FileAccess.file_exists(SaveStore.recovery_path(dir))
	t.check(won and reward_taken and rolled_back, "Panne apres la victoire : reprise a l'entree du repaire, chef present, victoire, deblocage et relique « du futur » annules")
	t.check(once and cleared and b.world.expeditions_completed == 0, "Reprise : revaincre compte UNE victoire et UNE defaite de chef ; retour au refuge -> point de reprise efface ; jamais d'expedition complete")
	b.queue_free()
	await frames(2)


func test_crash_after_return_to_refuge() -> void:
	var dir := dir_for("crash_refuge")
	var a := await new_arena(dir)
	await go(a, &"exit_b")
	await go(a, &"b1_exit")
	a.conflict_director.resolve_offscreen()
	await go(a, &"to_lair")
	a.hero.health.grant_invulnerability(1000.0)
	await kill_all(a)
	await frames(10)
	await go(a, &"lair_return")
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
	var plan: Dictionary = b.run["phenomena"]
	t.check(b.encounter == SectorDefs.START and b.recovered_from.is_empty() and b.world.tier_boss_defeats == 1 and b.world.content_end_returns == 1 and plan == PhenomenaDefs.intro_plan(),
		"Panne juste apres le retour au refuge : aucune reprise (monde deja sauvegarde), victoire comptee une fois, introduction programmee")
	b.queue_free()
	await frames(2)


## Panne pendant l'expédition d'introduction, après l'affleurement : l'introduction n'est ni
## perdue ni comptée deux fois (le monde revient à l'entrée, elle réaffleure, vue une fois).
func test_crash_during_intro_not_consumed_twice() -> void:
	var dir := dir_for("crash_intro")
	write_world(dir, world_after_victory(WorldState.PUITS))
	var a := await new_arena(dir)
	await go(a, &"exit_a")
	var imp: Imprint = imprints(a)[0]
	place(a.hero, Vector2(170, 264))
	await wait_phase(imp, Imprint.Phase.SURFACED, 200)
	var seen_a: bool = a.world.supernatural_intro_seen
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
	var imp2: Imprint = imprints(b)[0]
	# Revue J6 : le CONSTAT a été reporté dans le point de reprise -> pas de deuxième introduction.
	var not_replayed: bool = not imp2.intro and imp2.already_witnessed and b.world.supernatural_intro_seen
	place(b.hero, Vector2(170, 264))
	await wait_phase(imp2, Imprint.Phase.SURFACED, 900)
	await frames(30)
	t.check(seen_a and not_replayed and b.world.phenomena_witnessed == 1 and b.hud.banner != TestArena.INTRO_TEXT,
		"Panne apres l introduction : reprise -> le phenomene est toujours la (meme expedition) mais l introduction n est ni rejouee ni comptee deux fois")
	b.queue_free()
	await frames(2)
	# Panne puis ABANDON : l expedition suivante ne rejoue pas l introduction non plus.
	var c := await new_arena(dir, SABREUR, {"recovery": "abandon"})
	t.check(c.world.supernatural_intro_seen and not c.world.supernatural_intro_pending and not bool(c.run["supernatural_intro"]),
		"Panne apres l introduction puis abandon : introduction consideree comme vue, jamais rejouee")
	c.queue_free()
	await frames(2)


## Abandon de la reprise : l'expédition compte comme un échec, avec ses conséquences.
func test_abandon_counts_as_failure() -> void:
	var dir := dir_for("abandon")
	var a := await new_arena(dir)
	var resolved0: int = a.world.conflicts_resolved
	await go(a, &"exit_a")
	await go(a, &"a1_exit")
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "abandon"})
	var last: Dictionary = b.world.expedition_log.back() if not b.world.expedition_log.is_empty() else {}
	var saved := SaveStore.read(SaveStore.world_path(dir), "monde")
	t.check(b.encounter == SectorDefs.START and last.get("outcome", "") == "abandon" and b.world.conflicts_resolved == resolved0 + 1 \
			and not FileAccess.file_exists(SaveStore.recovery_path(dir)) and int(saved.get("world", {}).get("conflicts_resolved", -1)) == resolved0 + 1,
		"Abandon apres panne : echec compte, bataille resolue hors presence (consequences appliquees une fois), point de reprise efface, monde sauvegarde")
	t.check(b.hud.banner.contains("échec"), "Abandon : bilan explicite au refuge (« compte comme un echec »)")
	b.queue_free()
	await frames(2)


## Coop : chaque joueur retrouve SON héros, ses PV et SES reliques (aucun mélange ni doublon).
func test_coop_recovery_keeps_each_player_state() -> void:
	var dir := dir_for("coop")
	var a := await new_arena(dir, SABREUR, {}, true)
	a.load_sector(SectorDefs.START)
	await frames(2)
	a.hero.loadout.add(&"lame_remanente")
	a.hero_for_slot(2).loadout.add(&"echo_frappe")
	a.hero_for_slot(2).loadout.add(&"braise_captive")
	a.hero_for_slot(2).health.hp = 31
	await go(a, &"exit_a")
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume", "local_guest": true})
	var g := b.hero_for_slot(2)
	t.check(g != null and g.data.hero_id == &"mage" and g.health.hp == 31 and g.loadout.relics == ([&"echo_frappe", &"braise_captive"] as Array[StringName]) \
			and b.hero.loadout.relics == ([&"lame_remanente"] as Array[StringName]) and b.heroes.size() == 2,
		"Coop : reprise -> chaque joueur retrouve son heros, ses PV et ses reliques (aucun melange, aucun doublon)")
	b.queue_free()
	await frames(2)


func test_corrupted_and_invalid_saves() -> void:
	var dir := dir_for("corrupt")
	var w1 := WorldState.new()
	w1.tension = 3
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w1.to_dict()})
	w1.tension = 4
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w1.to_dict()})
	var f := FileAccess.open(SaveStore.world_path(dir), FileAccess.READ_WRITE)
	f.seek(20)
	f.store_string("XXXX")
	f.close()
	var d := SaveStore.read(SaveStore.world_path(dir), "monde")
	t.check(int(d.get("world", {}).get("tension", -1)) == 3 and SaveStore.last_error.contains("secours"),
		"Sauvegarde alteree : somme de controle -> copie de secours relue (version precedente)")
	var bad := WorldState.new().to_dict()
	bad["techniques_unlocked"] = [&"inconnue", &"prison_givre", &"prison_givre"]
	bad["factions"][WorldState.PUITS]["water"] = 9999
	var w := WorldState.from_dict(bad)
	t.check(w.techniques_unlocked == ([&"prison_givre"] as Array[StringName]) and w.water(WorldState.PUITS) == WorldState.WATER_MAX,
		"Donnees invalides : identifiants inconnus et doublons ignores, valeurs ramenees dans leurs bornes (jamais de plantage)")
	var f2 := FileAccess.open(SaveStore.world_path(dir) + ".bak", FileAccess.WRITE)
	f2.store_string("Object(Node,\"script\":null)")
	f2.close()
	var f3 := FileAccess.open(SaveStore.world_path(dir), FileAccess.WRITE)
	f3.store_string("pas une sauvegarde")
	f3.close()
	t.check(SaveStore.read(SaveStore.world_path(dir), "monde").is_empty(), "Sauvegarde et secours illisibles (ou contenant un objet) : refus propre, sans plantage")


## Issues distinctes : palier franchi ≠ fin du contenu disponible ≠ expédition complète.
func test_outcome_distinction() -> void:
	var arena := await new_arena("")
	await go(arena, &"exit_a")
	await go(arena, &"a1_exit")
	arena.conflict_director.resolve_offscreen()
	await go(arena, &"to_lair")
	arena.hero.health.grant_invulnerability(1000.0)
	await kill_all(arena)
	var cleared_banner: String = arena.hud.banner
	var before_return: int = arena.world.content_end_returns
	var flag_before: bool = arena.world.prototype_content_end
	await frames(10)
	await go(arena, &"lair_return")
	var last: Dictionary = arena.world.expedition_log.back()
	t.check(cleared_banner.contains("Palier 1 franchi") and before_return == 0 and not flag_before and arena.world.prototype_content_end and last["outcome"] == "fin_contenu" and arena.world.content_end_returns == 1 \
			and arena.world.expeditions_completed == 0 and arena.hud.banner.contains("fin du contenu disponible") and arena.hud.banner.contains("non achevée"),
		"Issues : « palier franchi » a la victoire ; « fin du contenu disponible » au retour provisoire ; « expedition complete » jamais (V1)")
	arena.queue_free()
	await frames(2)


# --- Non-régression des revues J6 ------------------------------------------------------

## Équipe à terre puis panne (processus tué pendant le délai) : la reprise ne peut pas effacer l'échec.
func test_defeat_then_crash_is_still_a_failure() -> void:
	var dir := dir_for("defeat_crash")
	var a := await new_arena(dir)
	await go(a, &"exit_a")
	await go(a, &"a1_exit")
	a.hero.receive_hit(DamageInfo.make(9999, &"t"), null)
	await frames(3)
	var downed: bool = a.hero.is_dead()
	await crash(a)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
	var last: Dictionary = b.world.expedition_log.back() if not b.world.expedition_log.is_empty() else {}
	t.check(downed and b.encounter == SectorDefs.START and b.recovered_from.is_empty() and last.get("outcome", "") == "echec",
		"Equipe a terre puis panne : « Reprendre » ne relance pas le secteur, l'expedition compte comme un echec")
	b.queue_free()
	await frames(2)


## Une clôture purge son reçu. Même un reçu rescapé d'une panne ne condamne
## pas la prochaine partie qui réemploie le numéro depuis le secours du monde.
func test_defeat_receipt_after_world_rollback() -> void:
	var dir := dir_for("defeat_receipt_rollback")
	var path := SaveStore.recovery_path(dir)
	var world_path := SaveStore.world_path(dir)
	var a := await new_arena(dir)
	var before := FileAccess.get_file_as_string(world_path)
	await go(a, &"exit_a")
	var first := SaveStore.read(path, "reprise")
	var first_run: Dictionary = first.get("run", {})
	var first_id: String = first_run.get(SaveStore.DEFEAT_RUN_ID, "")
	var seed_value: int = a.world.world_seed
	a.hero.health.invulnerable_time = 0.0
	a.hero.receive_hit(DamageInfo.make(9999, &"t"), null)
	await frames(2)
	var receipt := FileAccess.get_file_as_string(path + ".defaite")
	t.check(not receipt.is_empty() and not first_id.is_empty() and not first.get("failed", false)
		and SaveStore.apply_recovery_defeat(path, first).get("failed", false),
		"Reçu de défaite : une reprise saine de la même expédition devient terminale")
	await crash(a)
	var closed := await new_arena(dir, SABREUR, {"recovery": "resume"})
	t.check(closed.encounter == SectorDefs.START and not FileAccess.file_exists(path + ".defaite")
		and not SaveStore.recovery_exists(dir)
		and closed.world.expedition_log.back().get(SaveStore.DEFEAT_RUN_ID) == first_id,
		"Reçu de défaite : purgé seulement après la clôture du bon monde et l’effacement de sa reprise")
	await crash(closed)
	# Prépare un retour au secours d'avant la clôture, avec reçu ancien encore présent.
	# La lecture du principal échoue réellement et la nouvelle arène ouvre le secours.
	var backup := FileAccess.open(world_path + ".bak", FileAccess.WRITE)
	backup.store_string(before)
	backup.close()
	var damaged := FileAccess.open(world_path, FileAccess.WRITE)
	damaged.store_string("principal illisible")
	damaged.close()
	SaveStore.clear(path)
	var old_receipt := FileAccess.open(path + ".defaite", FileAccess.WRITE)
	old_receipt.store_string(receipt)
	old_receipt.close()
	var again := await new_arena(dir)
	await go(again, &"exit_a")
	var second := SaveStore.read(path, "reprise")
	var second_run: Dictionary = second.get("run", {})
	t.check(again.world.world_seed == seed_value and again.world.expedition_log.is_empty()
		and second_run.get("expedition") == first_run.get("expedition")
		and not second_run.get(SaveStore.DEFEAT_RUN_ID, "").is_empty()
		and second_run[SaveStore.DEFEAT_RUN_ID] != first_id
		and FileAccess.get_file_as_string(path + ".defaite") == receipt
		and not SaveStore.apply_recovery_defeat(path, second).get("failed", false),
		"Reçu de défaite : même graine et même numéro après rétablissement du secours, mais nouvelle identité")
	await crash(again)
	var resumed := await new_arena(dir, SABREUR, {"recovery": "resume"})
	t.check(resumed.encounter != SectorDefs.START and resumed.world.expedition_log.is_empty(),
		"Reçu de défaite : la seconde expédition reste effectivement jouable après relance")
	await crash(resumed)


## Point de reprise périmé (panne entre l'écriture du monde et l'effacement) : ignoré, pas d'issue réécrite.
func test_stale_recovery_ignored() -> void:
	var dir := dir_for("stale")
	var a := await new_arena(dir)
	await go(a, &"exit_a")
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	await crash(a)
	# Monde déjà sauvegardé avec l'issue de CETTE expédition.
	var w := WorldState.from_dict(snap["world"])
	w.record_expedition_end("fin_contenu")
	write_world(dir, w.to_dict())
	SaveStore.write(SaveStore.recovery_path(dir), "reprise", snap)
	var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
	t.check(b.encounter == SectorDefs.START and b.recovered_from.is_empty() and b.world.expedition_log.back()["outcome"] == "fin_contenu" \
			and not FileAccess.file_exists(SaveStore.recovery_path(dir)),
		"Point de reprise perime : ignore et efface ; l'issue deja enregistree (fin du contenu) n'est pas reecrite en echec")
	b.queue_free()
	await frames(2)


## Point de reprise aux données invalides : jamais de plantage, expédition comptée comme abandonnée.
func test_invalid_recovery_does_not_crash() -> void:
	var dir := dir_for("invalid_rec")
	var bads: Array[Dictionary] = [
		{"sector": &"a1", "world": {}, "conflict": {"plan": "x"}, "run": {}, "heroes": {}},
		{"sector": &"inconnu", "world": {}, "conflict": {}, "run": {}, "heroes": {}},
		{"sector": &"a1", "world": [], "conflict": 3, "run": "r", "heroes": {1: "h"}},
	]
	var ok: bool = true
	for bad: Dictionary in bads:
		wipe(dir)
		SaveStore.write(SaveStore.recovery_path(dir), "reprise", bad)
		var b := await new_arena(dir, SABREUR, {"recovery": "resume"})
		ok = ok and b.encounter == SectorDefs.START and b.world.expedition_log.back()["outcome"] == "abandon" and b.hud.banner.contains("illisible")
		b.queue_free()
		await frames(2)
	t.check(ok, "Point de reprise invalide (3 variantes) : aucun plantage, retour au refuge, expedition comptee comme abandonnee, message clair")


## Panne PENDANT l'écriture (temporaire présent, fichier principal disparu) : la copie de secours sert.
func test_crash_during_write() -> void:
	var dir := dir_for("write_crash")
	var w := WorldState.new()
	w.tension = 7
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w.to_dict()})
	w.tension = 8
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w.to_dict()})
	DirAccess.remove_absolute(SaveStore.world_path(dir))
	var f := FileAccess.open(SaveStore.world_path(dir) + ".tmp", FileAccess.WRITE)
	f.store_string("{\"format\": 1, \"kind\": \"monde\", \"bo")  # écriture interrompue
	f.close()
	var d := SaveStore.read(SaveStore.world_path(dir), "monde")
	t.check(int(d.get("world", {}).get("tension", -1)) == 7, "Panne pendant l'ecriture : fichier principal absent, temporaire tronque ignore, copie de secours relue")


## Revue gameplay : une trace et une récompense de nettoyage ne proposent jamais le même objet.
func test_trace_offer_never_duplicated() -> void:
	var dir := dir_for("trace_dup")
	write_world(dir, world_after_victory(WorldState.PUITS))
	var arena := await new_arena(dir)
	await go(arena, &"exit_a")
	var trace_offer: StringName = &""
	for n: Node in arena.actors.get_children():
		if n is RewardPedestal:
			trace_offer = (n as RewardPedestal).offer_id
	var dup: bool = false
	for s: int in 60:
		arena.loot_rng.seed = s
		dup = dup or arena.roll_offer(arena.hero).get("id", &"") == trace_offer
	t.check(trace_offer != &"" and not dup, "Butin : tant que la trace attend, la recompense de nettoyage ne propose jamais le meme objet (60 tirages)")
	arena.queue_free()
	await frames(2)


## Revue cohérence : raccourcis de test inactifs en expédition (ils permettaient de fuir un échec).
func test_test_shortcuts_disabled_in_run() -> void:
	var arena := await new_arena("")
	await go(arena, &"exit_a")
	var ev := InputEventAction.new()
	ev.action = &"encounter_1"
	ev.pressed = true
	arena._unhandled_input(ev)
	await frames(2)
	t.check(arena.encounter == &"a1", "Raccourcis de test (1/2/3) sans effet pendant une expedition")
	arena.queue_free()
	await frames(2)


## Revue gameplay : depuis la route B (au sol, à l'est), un bot qui VISE les défenseurs. MESURE
## documentée (point ouvert de conception) : dans la mêlée, son premier coup touche souvent un
## assaillant. Ce qui est VÉRIFIÉ ici : la règle [V] (le camp découle du premier coup réellement
## porté, cause « engagement »), jamais l'intention du joueur.
func test_route_b_can_engage_defenders() -> void:
	var arena := await new_arena("")
	await go(arena, &"exit_b")
	await go(arena, &"b1_exit")
	var st := arena.conflict
	arena.hero.health.grant_invulnerability(1000.0)
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.nav_arena = arena
	bot.engage_faction = st.defender
	arena.add_child(bot)
	bot.set_plan([Vector2(300, 320)], &"")  # traverser la mêlée vers la réserve, à l'ouest
	for i: int in 60 * 30:
		await frames(1)
		if st.is_engaged() or st.resolved:
			break
	var first_target: StringName = st.first_engagement.get("target", &"")
	print("  MESURE route B : bot visant les defenseurs -> premier coup porte sur %s, camp %s (%s)" % [first_target, st.alignment, st.alignment_cause])
	t.check(st.alignment_cause == "engagement" and st.alignment == WorldState.opposing(first_target),
		"Route B : le camp decoule du premier coup reellement porte (cible %s -> camp %s) ; viser un defenseur isole reste difficile (point ouvert)" % [first_target, st.alignment])
	arena.queue_free()
	await frames(2)
