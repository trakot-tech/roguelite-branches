extends RefCounted
## Tests J3 hors réseau : graphe d'expédition, validateur, routes distinctes, parcours de bout en
## bout (solo et coop locale, bots de navigation), règles de passage de groupe, transitions,
## échec d'expédition, ronces, lanceur, trouvailles individuelles, réplication après transition.
## Les tests à deux vraies instances Godot sont dans net_test_driver.gd (tools/run_net_tests.sh).

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const ROUTE_TIMEOUT_S: float = 200.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_validator_on_real_data()
	test_validator_detects_faults()
	test_routes_are_distinct()
	await test_refuge_has_two_physical_exits()
	for route: String in ["A", "B"]:
		for data: HeroData in [SABREUR, MAGE]:
			await test_route_end_to_end_solo(route, data)
		await test_route_end_to_end_coop(route)
	await test_gate_needs_whole_team()
	await test_gates_split_team_no_transition()
	await test_downed_partner_blocks_exit()
	await test_absent_guest_follows_team()
	await test_transition_keeps_state_and_clears_sector()
	await test_lair_return_locked_until_victory()
	await test_route_wipe_returns_to_refuge()
	await test_hazard_damage_and_dodge()
	await test_lanceur_telegraph_and_dodge()
	await test_trouvaille_individual()
	await test_client_rebuild_after_transition()
	await test_every_sector_replicates_all_entities()
	await test_grunt_stays_on_ledge()
	await test_meta_before_sector_is_deferred()


# --- Aides ------------------------------------------------------------------

func frames(n: int) -> void:
	await t._frames(n)


func new_arena(sector: StringName, coop: bool, data: HeroData = SABREUR) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = sector
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	if coop:
		arena.spawn_guest(&"mage")
		arena.load_sector(sector)
		await frames(2)
	return arena


func free_arena(arena: Node) -> void:
	arena.queue_free()
	await frames(2)


func place(h: Hero, pos: Vector2) -> void:
	h.global_position = pos
	h.velocity = Vector2.ZERO


func faulty(mutate: Callable) -> Array[String]:
	var copy: Dictionary = SectorDefs.SECTORS.duplicate(true)
	mutate.call(copy)
	return RunGraph.validate(copy, SectorDefs.START, SectorDefs.CONVERGENCE, SectorDefs.LAIR)


# --- Validateur -----------------------------------------------------------------

func test_validator_on_real_data() -> void:
	var errs := RunGraph.validate(SectorDefs.SECTORS, SectorDefs.START, SectorDefs.CONVERGENCE, SectorDefs.LAIR)
	t.check(errs.is_empty(), "Graphe : expedition valide (sorties, deux routes, convergence, accessibilite) %s" % str(errs))
	t.check(is_equal_approx(RunGraph.JUMP_VELOCITY, SABREUR.jump_velocity) and is_equal_approx(RunGraph.JUMP_VELOCITY, MAGE.jump_velocity)
		and is_equal_approx(RunGraph.GRAVITY, SABREUR.gravity) and RunGraph.SLOWEST_RUN_SPEED <= minf(SABREUR.run_speed, MAGE.run_speed),
		"Graphe : le validateur utilise la vraie physique de saut des heros (et le plus lent)")
	t.check(RunGraph.max_jump_gap(56.0) < RunGraph.max_jump_gap(20.0) and RunGraph.max_jump_gap(70.0) < 0.0,
		"Graphe : la portee horizontale diminue avec la hauteur a gagner ; montee de 70 px impossible")


func test_validator_detects_faults() -> void:
	# Plateau de sortie surélevé de 24 px : la dernière montée devient impossible (80 px).
	var e1 := faulty(func(s: Dictionary) -> void:
		s[&"a1"]["platforms"][-1] = Rect2(560, -40, 340, 8)
		s[&"a1"]["gates"][0]["rect"] = Rect2(840, -100, 40, 60))
	t.check(e1.any(func(e: String) -> bool: return e.contains("a1_exit")), "Validateur : saut impossible detecte (sortie hors d'atteinte)")
	var e2 := faulty(func(s: Dictionary) -> void: s[&"a1"]["gates"] = [])
	t.check(e2.any(func(e: String) -> bool: return e.contains("impasse")), "Validateur : impasse detectee")
	var e3 := faulty(func(s: Dictionary) -> void:
		var g: Dictionary = s[&"b1"]["gates"][0]
		g["to"] = &"repaire"
		g["entry"] = "from_carrefour")
	t.check(e3.any(func(e: String) -> bool: return e.contains("contourne")), "Validateur : route qui contourne la convergence detectee")
	var e4 := faulty(func(s: Dictionary) -> void:
		s[&"a1"]["gates"].append({"id": &"triche", "rect": Rect2(60, 260, 40, 60), "to": &"refuge", "entry": "home", "label": "", "requires_clear": false}))
	t.check(e4.any(func(e: String) -> bool: return e.contains("gratuite")), "Validateur : retour gratuit au refuge en cours de route detecte")
	var e5 := faulty(func(s: Dictionary) -> void: s[&"refuge"]["gates"].pop_back())
	t.check(e5.any(func(e: String) -> bool: return e.contains("moins de deux")), "Validateur : refuge a une seule sortie detecte")
	var e6 := faulty(func(s: Dictionary) -> void: s[&"b1"]["platforms"][1] = Rect2(730, 140, 200, 8))
	t.check(e6.any(func(e: String) -> bool: return e.contains("sans ronces")), "Validateur : sortie atteignable seulement a travers les ronces detectee")
	# Écart à plat de 70 px (au-delà de la portée « humaine » de 60 px) : refusé.
	var flat_a := {"rect": Rect2(0, 200, 100, 0), "one_way": true, "hazard": false}
	var flat_b := {"rect": Rect2(170, 200, 100, 0), "one_way": true, "hazard": false}
	t.check(not RunGraph.can_move(flat_a, flat_b) and RunGraph.can_move(flat_a, {"rect": Rect2(150, 200, 100, 0), "one_way": true, "hazard": false}),
		"Validateur : ecart a plat limite par la vraie portee du saut (70 px refuse, 50 px accepte)")
	var e7 := faulty(func(s: Dictionary) -> void: s[&"b1"]["hazards"].append(Rect2(1500, 196, 100, 12)))
	t.check(e7.any(func(e: String) -> bool: return e.contains("b1_exit")), "Validateur : ronce posee sur une plateforme prise en compte (sortie piegee detectee)")
	var e8 := faulty(func(s: Dictionary) -> void:
		s[&"b1"]["platforms"].append(Rect2(200, 206, 60, 8))
		s[&"b1"]["trouvailles"].append(Vector2(230, 206))
		s[&"b1"]["hazards"].append(Rect2(140, 308, 200, 12)))
	t.check(e8.any(func(e: String) -> bool: return e.contains("poche") or e.contains("trouvaille")), "Validateur : detour dont le retour passe forcement par les ronces detecte")
	var e9 := faulty(func(s: Dictionary) -> void: s[&"a1"]["gates"][0]["rect"] = Rect2(20, 260, 40, 60))
	t.check(e9.any(func(e: String) -> bool: return e.contains("côté")), "Validateur : sortie du mauvais cote par rapport a la carte du monde detectee")
	t.check(RunGraph.check_geography(SectorDefs.SECTORS).is_empty(), "Geographie : chaque sortie et chaque entree sont du cote coherent avec la carte du monde")


func test_routes_are_distinct() -> void:
	var a := RunGraph.content_signature(SectorDefs.SECTORS[&"a1"])
	var b := RunGraph.content_signature(SectorDefs.SECTORS[&"b1"])
	var diffs: int = 0
	for key: String in ["grunts", "lanceurs", "hazards"]:
		if a[key] != b[key]:
			diffs += 1
	t.check(diffs >= 2 and float(a["verticalite"]) > 2.0 * float(b["verticalite"]) and float(b["largeur"]) > 1.5 * float(a["largeur"]),
		"Routes distinctes : A verticale (%d px) au corps a corps, B horizontale (%d px) a distance + ronces — %s / %s" % [a["verticalite"], b["largeur"], a, b])
	var worlds: Dictionary = {}
	for id: StringName in SectorDefs.SECTORS:
		if SectorDefs.is_run_sector(id):
			worlds[SectorDefs.SECTORS[id]["world"]] = true
	t.check(worlds.size() == 5, "Geographie : chaque secteur d'expedition a sa place sur la carte du monde")


func test_refuge_has_two_physical_exits() -> void:
	var arena := await new_arena(&"refuge", false)
	var a := arena.gate_by_id(&"exit_a")
	var b := arena.gate_by_id(&"exit_b")
	t.check(a != null and b != null and a.is_open and b.is_open, "Refuge : deux sorties physiques ouvertes")
	t.check(absf(a.rect().position.y - b.rect().position.y) > 100.0 and a.rect().get_center().distance_to(b.rect().get_center()) > 500.0,
		"Refuge : sorties eloignees et a des hauteurs differentes (A en hauteur, B au sol)")
	await free_arena(arena)


# --- Parcours de bout en bout -----------------------------------------------------

func _run_route(arena: TestArena, route: String, bots: Array[HeroBot]) -> Dictionary:
	var runner := RouteRunner.new()
	runner.route = route
	arena.add_child(runner)
	runner.start(arena, bots)
	var together: Array[bool] = [true]
	var trouvailles: Array[Dictionary] = [{}]
	var banners: Array[String] = []
	var times: Dictionary = {}
	var frames_elapsed: Array[int] = [0]
	arena.sector_entered.connect(func(sector: StringName, entry: String) -> void:
		times[String(sector)] = frames_elapsed[0] / 60.0
		var at: Vector2 = SectorDefs.SECTORS[sector]["entries"][entry]
		for h: Hero in arena.present_heroes():
			if h.global_position.distance_to(at) > 40.0:
				together[0] = false
		if sector == SectorDefs.START:
			return
		trouvailles[0] = arena.run["trouvailles"].duplicate())
	arena.encounter_cleared.connect(func(sector: StringName) -> void:
		banners.append(arena.hud.banner)
		if sector == SectorDefs.LAIR:
			times["victoire"] = frames_elapsed[0] / 60.0)
	while not runner.done and frames_elapsed[0] < int(ROUTE_TIMEOUT_S * 60.0):
		frames_elapsed[0] += 1
		await frames(1)
	var boss_hp: int = arena.tier_boss.health.hp if is_instance_valid(arena.tier_boss) else -1
	print("MESURE parcours %s : jalons %s, PV du boss restant %d" % [route, times, boss_hp])
	return {"done": runner.done, "won": times.has("victoire"), "visited": runner.visited,
		"time": frames_elapsed[0] / 60.0, "together": together[0],
		"trouvailles": trouvailles[0], "banners": banners}


func test_route_end_to_end_solo(route: String, data: HeroData) -> void:
	var arena := await new_arena(SectorDefs.START, false, data)
	var bot := HeroBot.new()
	bot.hero = arena.hero
	arena.add_child(bot)
	var r := await _run_route(arena, route, [bot])
	var first: String = "a1" if route == "A" else "b1"
	var contexte := {"mode": "solo", "seed": str(arena.world.world_seed), "heros": data.display_name,
		"route": route, "camp": arena._clan_report.get("alignment", "")}
	var expected := ["refuge", first, "carrefour", "repaire", "refuge"]
	t.check(r["done"] and r["visited"] == expected,
		"Parcours solo route %s (%s) : refuge -> %s -> carrefour -> repaire -> refuge en %.0f s %s" % [route, data.display_name, first, r["time"], str(r["visited"])], contexte)
	t.check(int(r["trouvailles"].get(1, 0)) == 1, "Parcours solo route %s (%s) : detour pris, trouvaille ramassee" % [route, data.display_name], contexte)
	var lair_banner: String = r["banners"].filter(func(b: String) -> bool: return b.contains("Palier")).front() if r["banners"].any(func(b: String) -> bool: return b.contains("Palier")) else ""
	t.check(lair_banner != "" and not lair_banner.contains("réussie"), "Parcours solo route %s : boss vaincu -> « palier franchi », jamais « expedition reussie »" % route, contexte)
	await free_arena(arena)


func test_route_end_to_end_coop(route: String) -> void:
	var arena := await new_arena(SectorDefs.START, true)
	var bots: Array[HeroBot] = []
	for h: Hero in [arena.hero, arena.hero_for_slot(2)]:
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = h.player_slot
		arena.add_child(bot)
		bots.append(bot)
	var r := await _run_route(arena, route, bots)
	t.check(r["done"] and r["won"], "Parcours coop route %s : les deux heros vont du refuge au repaire et reviennent (%.0f s) %s" % [route, r["time"], str(r["visited"])])
	t.check(r["together"] and arena.heroes.size() == 2, "Parcours coop route %s : a chaque transition, les deux heros arrivent ensemble a l'entree (ni perdu, ni double)" % route)
	t.check(int(r["trouvailles"].get(1, 0)) == 1 and int(r["trouvailles"].get(2, 0)) == 1, "Parcours coop route %s : trouvaille ramassee par CHAQUE joueur (recompense individuelle) %s" % [route, str(r["trouvailles"])])
	await free_arena(arena)


# --- Règles de passage -------------------------------------------------------------

func test_gate_needs_whole_team() -> void:
	var arena := await new_arena(&"refuge", true)
	var gate := arena.gate_by_id(&"exit_b")
	var foot := RunGraph.gate_foot(gate.data)
	place(arena.hero, foot)
	place(arena.hero_for_slot(2), Vector2(480, 320))
	await frames(60)
	t.check(arena.encounter == &"refuge" and arena.gate_hint.contains("attend"), "Passage : un seul joueur dans la sortie -> pas de transition, consigne affichee (%s)" % arena.gate_hint)
	place(arena.hero_for_slot(2), foot + Vector2(-8, 0))
	await frames(int(SectorGate.HOLD_TIME * 60.0) + 10)
	t.check(arena.encounter == &"b1", "Passage : les deux joueurs dans la sortie -> transition apres %.1f s" % SectorGate.HOLD_TIME)
	await free_arena(arena)


func test_gates_split_team_no_transition() -> void:
	var arena := await new_arena(&"refuge", true)
	place(arena.hero, RunGraph.gate_foot(arena.gate_by_id(&"exit_a").data))
	place(arena.hero_for_slot(2), RunGraph.gate_foot(arena.gate_by_id(&"exit_b").data))
	await frames(180)
	t.check(arena.encounter == &"refuge" and arena.heroes.size() == 2, "Passage : joueurs dans deux sorties differentes -> aucune transition, aucun monde divergent (arbitrage hote)")
	await free_arena(arena)


func test_downed_partner_blocks_exit() -> void:
	var arena := await new_arena(&"refuge", true)
	var foot := RunGraph.gate_foot(arena.gate_by_id(&"exit_b").data)
	place(arena.hero, foot)
	place(arena.hero_for_slot(2), foot + Vector2(-60, 0))
	arena.hero_for_slot(2).receive_hit(DamageInfo.make(500, &"t"), null)
	await frames(90)
	t.check(arena.encounter == &"refuge" and arena.gate_hint.contains("Relevez"), "Passage : partenaire a terre -> on ne part pas sans lui (%s)" % arena.gate_hint)
	await free_arena(arena)


func test_absent_guest_follows_team() -> void:
	var arena := await new_arena(&"refuge", true)
	var guest := arena.hero_for_slot(2)
	arena.set_guest_absent(true)
	place(arena.hero, RunGraph.gate_foot(arena.gate_by_id(&"exit_a").data))
	await frames(int(SectorGate.HOLD_TIME * 60.0) + 10)
	var entry: Vector2 = SectorDefs.SECTORS[&"a1"]["entries"]["from_refuge"]
	t.check(arena.encounter == &"a1" and guest.absent and guest.global_position.distance_to(entry) < 40.0,
		"Passage : invite deconnecte ignore pour partir, mais emmene avec l'equipe (il reviendra dans le bon secteur)")
	await free_arena(arena)


func test_transition_keeps_state_and_clears_sector() -> void:
	var arena := await new_arena(&"b1", true)
	arena.hero.receive_hit(DamageInfo.make(30, &"t"), null)
	await frames(60)
	arena.hero.intent.zone_pressed = true
	await frames(20)
	var zone_left: float = arena.hero.zone_cd.remaining
	var foot := RunGraph.gate_foot(arena.gate_by_id(&"b1_exit").data)
	place(arena.hero, foot)
	place(arena.hero_for_slot(2), foot + Vector2(-8, 0))
	await frames(int(SectorGate.HOLD_TIME * 60.0) + 5)
	t.check(arena.encounter == &"carrefour" and arena.hero.health.hp == 70 and arena.hero.zone_cd.remaining > zone_left - 1.0,
		"Transition : PV et recharges conserves, aucun soin en changeant de secteur (PV %d)" % arena.hero.health.hp)
	var leftovers: int = 0
	for n: Node in arena.actors.get_children():
		if n is Lanceur:
			leftovers += 1
	# J4 : le carrefour accueille la bataille des deux communautés (réserve + combattants du plan).
	var plan: Dictionary = arena.conflict.plan
	var expected: int = int(plan["garrison"]) + int(plan["raiders"]) + int(plan["carriers"]) + 1  # + le guetteur (stabilisation J6)
	var units: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is FactionUnit).size()
	var reserves: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is WaterReserve).size()
	t.check(leftovers == 0 and units == expected and reserves == 1,
		"Transition : les ennemis du secteur precedent ont disparu, ceux du nouveau sont la (bataille : %d combattants + reserve)" % units)
	await free_arena(arena)


func test_lair_return_locked_until_victory() -> void:
	var arena := await new_arena(&"repaire", false)
	var gate := arena.gate_by_id(&"lair_return")
	place(arena.hero, RunGraph.gate_foot(gate.data))
	await frames(60)
	t.check(not gate.is_open and arena.encounter == &"repaire", "Repaire : retour ferme tant que le boss n'est pas vaincu (aucune sortie gratuite)")
	arena.tier_boss.health.hp = 1
	arena.tier_boss.receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await frames(2)
	t.check(gate.is_open and arena.hud.banner.contains("Palier 1 franchi") and not arena.hud.banner.contains("réussie"),
		"Repaire : victoire -> retour provisoire ouvert, « palier franchi » (pas de run reussie)")
	place(arena.hero, RunGraph.gate_foot(gate.data))
	await frames(int(SectorGate.HOLD_TIME * 60.0) + 10)
	t.check(arena.encounter == &"refuge" and arena.run["path"] == ["refuge"], "Repaire : retour au refuge, nouvelle expedition prete")
	await free_arena(arena)


func test_route_wipe_returns_to_refuge() -> void:
	var arena := await new_arena(&"refuge", true)
	var foot := RunGraph.gate_foot(arena.gate_by_id(&"exit_b").data)
	place(arena.hero, foot)
	place(arena.hero_for_slot(2), foot)
	await frames(int(SectorGate.HOLD_TIME * 60.0) + 10)
	t.check(arena.run["route"] == "B" and arena.run["path"] == ["refuge", "b1"], "Expedition : route choisie et chemin enregistres (route B)")
	arena.hero.receive_hit(DamageInfo.make(500, &"t"), null)
	arena.hero_for_slot(2).receive_hit(DamageInfo.make(500, &"t"), null)
	await frames(int(TestArena.RESPAWN_DELAY * 60.0) + 10)
	t.check(arena.encounter == &"refuge" and arena.hud.banner.contains("échouée") and arena.outcomes[-1]["result"] == "defeat",
		"Expedition : equipe a terre sur une route -> echec, retour au refuge, aucune victoire")
	await free_arena(arena)


# --- Éléments des routes --------------------------------------------------------

func test_hazard_damage_and_dodge() -> void:
	var arena := await new_arena(&"b1", false)
	var h := arena.hero
	place(h, Vector2(330, 320))
	await frames(3)
	h.intent.move = 1.0
	await frames(25)
	h.intent.move = 0.0
	t.check(h.damage_taken == Hazard.DAMAGE and h.hits_taken == 1, "Ronces : marcher dedans blesse (%d) une seule fois grace a l'invulnerabilite" % h.damage_taken)
	place(h, Vector2(745, 320))
	h.health.invulnerable_time = 0.0
	await frames(70)
	var before: int = h.damage_taken
	h.intent.move = 1.0
	h.intent.dodge_pressed = true
	await frames(8)
	h.intent.move = 0.0
	t.check(h.damage_taken == before, "Ronces : l'esquive (invulnerable) traverse sans degats")
	# Propriété générique du terrain : un ennemi dans les ronces s'y blesse aussi (avec délai).
	var g: Grunt = null
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			g = n
	g.process_mode = Node.PROCESS_MODE_DISABLED
	g.global_position = Vector2(820, 320)
	g.process_mode = Node.PROCESS_MODE_INHERIT
	var hp0: int = g.health.hp
	await frames(int(Hazard.ENEMY_COOLDOWN * 60.0 * 2.0) + 5)
	t.check(g.health.hp < hp0 and g.health.hp >= hp0 - 3 * Hazard.ENEMY_DAMAGE, "Ronces : un ennemi qui s'y tient se blesse aussi, a cadence limitee (%d -> %d PV)" % [hp0, g.health.hp])
	await free_arena(arena)


func test_lanceur_telegraph_and_dodge() -> void:
	var arena := await new_arena(&"b1", false)
	var h := arena.hero
	var l: Lanceur = null
	for n: Node in arena.actors.get_children():
		if n is Lanceur:
			l = n
			break
	place(h, Vector2(l.global_position.x + 55.0, 320))  # sol dégagé, sans plateforme au-dessus
	var windup: float = 0.0
	var mark: Vector2 = Vector2.INF
	for i: int in 120:
		await frames(1)
		if l.phase == Enemy.Phase.WINDUP:
			windup += 1.0 / 60.0
			mark = l._landing
	await frames(90)
	t.check(windup >= 0.6 and h.hits_taken > 0, "Lanceur : telegraphe %.2f s, puis l'orbe touche un heros immobile sur la marque" % windup)
	await free_arena(arena)
	arena = await new_arena(&"b1", false)
	h = arena.hero
	for n: Node in arena.actors.get_children():
		if n is Lanceur:
			l = n
			break
	place(h, Vector2(l.global_position.x + 55.0, 320))  # sol dégagé, sans plateforme au-dessus
	var bot := HeroBot.new()
	bot.hero = h
	bot.offense_enabled = false
	arena.add_child(bot)
	var lob_damage: Array[int] = [0]
	h.hurt.connect(func(info: DamageInfo) -> void:
		if info.ability_id == &"lanceur_lob":
			lob_damage[0] += info.amount)
	await frames(360)
	t.check(lob_damage[0] == 0, "Lanceur : evitable — le bot (reaction 0,25 s) quitte la marque, 0 degat du lanceur en 6 s")
	await free_arena(arena)


func test_trouvaille_individual() -> void:
	var arena := await new_arena(&"b1", true)
	var tr: Trouvaille = null
	for n: Node in arena.actors.get_children():
		if n is Trouvaille:
			tr = n
	place(arena.hero, tr.global_position)
	await frames(5)
	t.check(tr.collected_by.has(1) and not tr.collected_by.has(2) and int(arena.run["trouvailles"].get(1, 0)) == 1,
		"Trouvaille : ramassee par J1 pour lui seul (recompense individuelle)")
	place(arena.hero_for_slot(2), tr.global_position)
	await frames(5)
	t.check(tr.collected_by.has(2) and int(arena.run["trouvailles"].get(2, 0)) == 1 and int(arena.run["trouvailles"].get(1, 0)) == 1,
		"Trouvaille : J2 peut aussi la prendre ; chacun compte la sienne")
	await free_arena(arena)


func test_grunt_stays_on_ledge() -> void:
	var arena := await new_arena(&"a1", false)
	var g: Grunt = null
	for n: Node in arena.actors.get_children():
		if n is Grunt and absf(n.global_position.y - 152.0) < 2.0:
			g = n
	place(arena.hero, Vector2(g.global_position.x + 120.0, 320))  # en contrebas, à portée de poursuite
	arena.hero.global_position.y = 208
	await frames(240)
	t.check(absf(g.global_position.y - 152.0) < 2.0, "Ennemi : poursuit sans se jeter de sa corniche (le combat vertical reste vertical)")
	await free_arena(arena)


## Méta-données (fiables) arrivées AVANT l'instantané du nouveau secteur : mises en attente.
func test_meta_before_sector_is_deferred() -> void:
	var client: TestArena = ARENA_SCENE.instantiate()
	client.position = Vector2(0, 8000)
	t.add_child(client)
	await frames(2)
	client.net.mode = NetSync.Mode.CLIENT
	client.net.local_slot = 0
	client.local_slot = 2
	client.hero.process_mode = Node.PROCESS_MODE_DISABLED
	client.client_apply_meta({"sv": 7, "b": "Bannière du secteur 7", "o": [], "hint": "", "run": {}})
	t.check(client.hud.banner != "Bannière du secteur 7", "Meta en avance : pas appliquee tant que le secteur n'est pas charge")
	var host := await new_arena(&"b1", false)
	var snap: Dictionary = host.net.build_snapshot()
	snap["sv"] = 7
	client.client_apply_snapshot(snap)
	t.check(client.encounter == &"b1" and client.hud.banner == "Bannière du secteur 7", "Meta en avance : appliquee au chargement du secteur correspondant")
	await free_arena(host)
	await free_arena(client)


# --- Réplication -----------------------------------------------------------------

## Pour chaque secteur accessible en coop : tout type d'entité est au registre, et l'invité reconstruit exactement
## les mêmes entités (type et nombre) que l'hôte. (Défaut trouvé à deux instances : lanceurs et
## trouvailles invisibles chez l'invité.)
func test_every_sector_replicates_all_entities() -> void:
	for id: StringName in SectorDefs.SECTORS:
		if id == SectorDefs.GEOLIER_TEST:
			continue
		var host := await new_arena(id, true)
		var client: TestArena = ARENA_SCENE.instantiate()
		client.position = Vector2(0, 6000)
		t.add_child(client)
		await frames(2)
		client.net.mode = NetSync.Mode.CLIENT
		client.net.local_slot = 0
		client.local_slot = 2
		client.hero.process_mode = Node.PROCESS_MODE_DISABLED
		var snap: Dictionary = host.net.build_snapshot()
		client.client_apply_snapshot(snap)
		await frames(1)
		var host_types: Dictionary = {}
		var registered: bool = true
		for entry: Array in snap["n"]:
			host_types[entry[1]] = int(host_types.get(entry[1], 0)) + 1
			registered = registered and NetSync.ENTITY_REGISTRY.has(entry[1])
		var client_types: Dictionary = {}
		for n: Node in client.actors.get_children():
			if n.has_method("net_type") and not n.is_queued_for_deletion():
				client_types[n.net_type()] = int(client_types.get(n.net_type(), 0)) + 1
		t.check(registered and host_types == client_types, "Replication %s : entites identiques chez l'invite %s" % [id, str(client_types)])
		await free_arena(client)
		await free_arena(host)

func test_client_rebuild_after_transition() -> void:
	var host := await new_arena(&"refuge", true)
	var client: TestArena = ARENA_SCENE.instantiate()
	client.position = Vector2(0, 4000)
	t.add_child(client)
	await frames(2)
	client.net.mode = NetSync.Mode.CLIENT
	client.net.local_slot = 0
	client.local_slot = 2
	client.hero.process_mode = Node.PROCESS_MODE_DISABLED
	client.client_apply_snapshot(host.net.build_snapshot())
	var foot := RunGraph.gate_foot(host.gate_by_id(&"exit_a").data)
	place(host.hero, foot)
	place(host.hero_for_slot(2), foot)
	await frames(int(SectorGate.HOLD_TIME * 60.0) + 10)
	client.client_apply_snapshot(host.net.build_snapshot())
	await frames(1)
	t.check(client.encounter == &"a1" and client.gates.size() == 1 and client.net.client_entity_count(&"grunt") == 4,
		"Replication : apres la transition, l'invite reconstruit le secteur A (sortie, 4 ennemis)")
	var dist: float = client.hero_for_slot(2).global_position.distance_to(host.hero_for_slot(2).global_position)
	t.check(dist < 0.5 and client.heroes.size() == 2, "Replication : deux heros, places a l'entree comme chez l'hote")
	# Même secteur rejoué (version incrémentée) : l'invité recharge et ne garde aucun ancien ennemi.
	host.load_sector(&"a1")
	await frames(1)
	client.client_apply_snapshot(host.net.build_snapshot())
	await frames(1)
	t.check(client.net.client_entity_count(&"grunt") == 4 and client.actors.get_children().filter(func(n: Node) -> bool: return n is Grunt and not n.is_queued_for_deletion()).size() == 4,
		"Replication : secteur rejoue -> rechargement, aucun ennemi en double")
	await free_arena(client)
	await free_arena(host)
