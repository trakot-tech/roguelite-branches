extends Node
## J6 — Boucle complète de bout en bout, jouée par des bots (vraie navigation, vrais combats) :
## refuge → route A/B → rencontres → conflit (camp choisi par un vrai premier coup) → chef adverse
## → récompenses → retour provisoire → évolution du monde → RELANCE DU JEU (sauvegarde relue) →
## nouvelle expédition avec la première manifestation surnaturelle → chef → retour.
## Matrice : Sabreur seul, Mage seul, coop (Sabreur + Mage) × deux camps × deux routes de départ.
## La seconde expédition prend l'AUTRE route (l'introduction est ainsi vérifiée sur A et sur B).
## Lancer : godot --headless --path . --fixed-fps 60 res://tests/loop_report.tscn [-- --quick]
## Code de sortie 0 = toutes les boucles terminées et tous les invariants respectés.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const EXPEDITION_TIMEOUT_S: float = 420.0

var _fails: int = 0
var _lines: Array[String] = []
## J8 : routes A et B générées (terrain sculpté) au lieu des secteurs J7 (-- --generated).
var _generated: bool = false


func _ready() -> void:
	var quick: bool = OS.get_cmdline_user_args().has("--quick")
	_generated = OS.get_cmdline_user_args().has("--generated")
	var teams: Array = [["Sabreur seul", [SABREUR]], ["Mage seul", [MAGE]], ["Coop Sabreur+Mage", [SABREUR, MAGE]]]
	var camps: Array[String] = ["defenseurs", "assaillants"]
	var routes: Array[String] = ["A", "B"]
	var n: int = 0
	for team: Array in teams:
		for camp: String in camps:
			for route: String in routes:
				n += 1
				if quick and n % 4 != 1:
					continue
				await _loop(team[0], team[1], camp, route, n)
	print("")
	print("=== BOUCLES COMPLETES : %d echec(s) ===" % _fails)
	for l: String in _lines:
		print(l)
	get_tree().quit(1 if _fails > 0 else 0)


func _check(ok: bool, label: String) -> void:
	if not ok:
		_fails += 1
	print(("  ok    " if ok else "  ECHEC ") + label)


func _frames(count: int) -> void:
	for i: int in count:
		await get_tree().physics_frame


func _new_arena(dir: String, datas: Array) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = true
	arena.save_dir = dir
	arena.generated_routes = _generated
	var h: Hero = arena.get_node("Hero")
	h.data = datas[0]
	h.use_device_input = false
	add_child(arena)
	await _frames(2)
	if datas.size() > 1:
		arena.spawn_guest(datas[1].hero_id)
		await _frames(1)
	return arena


## Une expédition entière jouée par les bots ; retourne un bilan.
func _expedition(arena: TestArena, route: String, camp: String, seed_base: int) -> Dictionary:
	var st: ConflictState = arena.conflict
	var target: StringName = st.attacker if camp == "defenseurs" else st.defender
	var bots: Array[HeroBot] = []
	for h: Hero in arena.present_heroes():
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = seed_base + h.player_slot
		bot.engage_faction = target
		bot.collect_rewards = true
		arena.add_child(bot)
		bots.append(bot)
	var runner := RouteRunner.new()
	runner.route = route
	runner.take_detours = true
	arena.add_child(runner)
	var info: Dictionary = {"phenomenon_sector": "", "imprint_surfaced": false, "rewards": 0, "wipes": 0,
		"max_frame_ms": 0.0, "lair_banner": "", "generated_route": false}
	arena.encounter_outcome.connect(func(o: Dictionary) -> void:
		if o["result"] == "defeat":
			info["wipes"] = int(info["wipes"]) + 1)
	arena.encounter_cleared.connect(func(e: StringName) -> void:
		if SectorDefs.SECTORS[e]["kind"] == "lair":
			info["lair_banner"] = arena.hud.banner)
	runner.start(arena, bots)
	# Au carrefour, le joueur se dirige vers le camp qu'il veut frapper (stabilisation J6 : depuis la
	# route B, le guetteur des défenseurs est sur la passerelle est), puis repart vers le repaire.
	arena.sector_entered.connect(func(sector: StringName, _e: String) -> void:
		if SectorDefs.SECTORS[sector]["kind"] == "route" and arena.sector_def().has("terrain"):
			info["generated_route"] = true
		if sector != SectorDefs.CONVERGENCE:
			return
		var p: Vector2
		if route == "A":
			p = Vector2(380, 320) if target == st.defender else Vector2(560, 320)
		else:
			p = Vector2(870, 264) if target == st.defender else Vector2(800, 320)
		for b: Variant in bots:
			if is_instance_valid(b):
				(b as HeroBot).set_plan([p] as Array[Vector2], (b as HeroBot).nav_gate))
	var frames: int = 0
	var relics_before: int = _equipment(arena)
	var peak_relics: int = relics_before
	while not runner.done and frames < int(EXPEDITION_TIMEOUT_S * 60.0):
		var t0: int = Time.get_ticks_usec()
		await _frames(1)
		info["max_frame_ms"] = maxf(float(info["max_frame_ms"]), (Time.get_ticks_usec() - t0) / 1000.0)
		frames += 1
		if arena.imprint != null and is_instance_valid(arena.imprint):
			info["phenomenon_sector"] = String(arena.encounter)
			info["imprint_surfaced"] = bool(info["imprint_surfaced"]) or arena.imprint.surfacings > 0
		peak_relics = maxi(peak_relics, _equipment(arena))
	info["done"] = runner.done
	info["time"] = frames / 60.0
	if not runner.done:
		var diag: Array[String] = []
		for b: HeroBot in bots:
			diag.append("J%d %s pv %d action « %s »" % [b.hero.player_slot, b.hero.global_position, b.hero.health.hp, b.last_action])
		if arena.tier_boss != null and is_instance_valid(arena.tier_boss):
			diag.append("chef pv %d phase %d" % [arena.tier_boss.health.hp, arena.tier_boss.phase])
		print("    DIAGNOSTIC (delai depasse) secteur %s : %s" % [arena.encounter, " ; ".join(diag)])
	info["visited"] = runner.visited
	info["rewards"] = peak_relics - relics_before
	info["alignment"] = st.alignment
	info["cause"] = st.alignment_cause
	info["boss_faction"] = st.boss_faction()
	info["target"] = target
	for b: HeroBot in bots:
		b.queue_free()
	runner.queue_free()
	await _frames(2)
	return info


func _equipment(arena: TestArena) -> int:
	var n: int = 0
	for h: Hero in arena.present_heroes():
		n += h.loadout.relics.size() + (1 if h.loadout.technique != &"" else 0)
	return n


func _loop(team_name: String, datas: Array, camp: String, route: String, n: int) -> void:
	var label: String = "%s / soutien des %s / route %s" % [team_name, camp, route]
	print("--- Boucle %d : %s" % [n, label])
	var dir: String = "user://loop_report/%d" % n
	if DirAccess.dir_exists_absolute(dir):
		for f: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(f))
	var arena := await _new_arena(dir, datas)
	var w0: Dictionary = arena.world.to_dict()
	# Expédition 1 (sans surnaturel) : un échec légitime (équipe vaincue) est rejoué, comme un
	# joueur qui repart ; aucune tentative ne doit montrer de phénomène avant la victoire.
	var e1: Dictionary = {}
	var tries1: int = 0
	var wipes1: int = 0
	var early_phenomenon: bool = false
	while tries1 < 3:
		tries1 += 1
		var plan: Dictionary = arena.run["phenomena"]
		e1 = await _expedition(arena, route, camp, n * 10 + tries1)
		wipes1 += int(e1["wipes"])
		early_phenomenon = early_phenomenon or not plan.is_empty() or e1["phenomenon_sector"] != ""
		if arena.world.tier_boss_defeats >= 1 or not e1["done"]:
			break
	var w1 := arena.world
	var expected_al: StringName = WorldState.opposing(e1["target"])
	var first: String = "a1" if route == "A" else "b1"
	_check(e1["done"] and (e1["visited"] as Array) == ["refuge", first, "carrefour", "repaire", "refuge"],
		"[%s] Exp. 1 terminee : %s en %.0f s (%d tentative(s))" % [label, str(e1["visited"]), e1["time"], tries1])
	if _generated:
		_check(bool(e1["generated_route"]), "[%s] J8 : la route %s parcourue est un terrain GÉNÉRÉ (graine du monde et de l expédition)" % [label, route])
	_check(not early_phenomenon and w1.phenomena_witnessed == 0, "[%s] Exp. 1 (et tentatives avant la victoire) : aucun phenomene surnaturel" % label)
	# Soutien des assaillants : un vrai premier coup sur les défenseurs, OU l'inaction (attaque laissée
	# réussir, R-06) donnent le même camp ; la cause réelle est rapportée.
	var cause_ok: bool = e1["cause"] == "engagement"  # stabilisation J6 : les deux camps par un vrai coup, depuis A ET B
	_check(e1["alignment"] == expected_al and cause_ok and e1["boss_faction"] == e1["target"],
		"[%s] Exp. 1 : camp %s (cause : %s, cible %s), chef adverse = %s" % [label, e1["alignment"], e1["cause"], e1["target"], e1["boss_faction"]])
	_check(w1.tier_boss_defeats == 1 and int(w1.chief_defeats[e1["target"]]) == 1 and w1.content_end_returns == 1 and w1.expeditions_completed == 0 \
			and String(e1["lair_banner"]).contains("Palier 1 franchi") and not String(e1["lair_banner"]).contains("réussie"),
		"[%s] Exp. 1 : chef vaincu, palier franchi, fin du contenu disponible, jamais d'expedition complete" % label)
	_check(int(e1["rewards"]) >= datas.size(), "[%s] Exp. 1 : recompenses individuelles prises (%d objet(s) pour %d joueur(s))" % [label, e1["rewards"], datas.size()])
	var evolved: bool = w1.to_dict()["factions"] != w0["factions"] and not w1.techniques_unlocked.is_empty() \
		and (int(w1.relations[e1["target"]]["grudge"]) > 0 or e1["cause"] == "inaction") and w1.supernatural_intro_pending
	_check(evolved, "[%s] Monde : reserves/forces changees, technique debloquee %s, rancune des %s, introduction programmee" % [label, str(w1.techniques_unlocked), e1["target"]])
	var w1_dict: Dictionary = w1.to_dict()
	# Relance du jeu : la sauvegarde du refuge doit suffire à retrouver ce monde.
	arena.queue_free()
	await _frames(2)
	var arena2 := await _new_arena(dir, datas)
	var reloaded: Dictionary = arena2.world.to_dict()
	reloaded["expeditions_started"] = w1_dict["expeditions_started"]
	_check(reloaded == w1_dict, "[%s] Relance : monde relu a l'identique depuis la sauvegarde du refuge" % label)
	var route2: String = "B" if route == "A" else "A"
	var second: String = "b1" if route == "A" else "a1"
	var plan2: Dictionary = arena2.run["phenomena"]
	var e2: Dictionary = {}
	var first_e2: Dictionary = {}
	var tries2: int = 0
	var wipes2: int = 0
	while tries2 < 3:
		tries2 += 1
		e2 = await _expedition(arena2, route2, camp, n * 10 + 5 + tries2)
		wipes2 += int(e2["wipes"])
		if first_e2.is_empty():
			first_e2 = e2
		if arena2.world.tier_boss_defeats >= 2 or not e2["done"]:
			break
	var w2 := arena2.world
	var intro_logs: Array = w2.witness_log.filter(func(l: Dictionary) -> bool: return bool(l["intro"]))
	_check(e2["done"] and (e2["visited"] as Array) == ["refuge", second, "carrefour", "repaire", "refuge"],
		"[%s] Exp. 2 (route %s) terminee en %.0f s, chef %s (%d tentative(s))" % [label, route2, e2["time"], e2["boss_faction"], tries2])
	_check(plan2 == PhenomenaDefs.intro_plan() and first_e2["phenomenon_sector"] == second and first_e2["imprint_surfaced"] and w2.supernatural_intro_seen \
			and intro_logs.size() == 1 and String(intro_logs[0]["sector"]) == second,
		"[%s] Exp. 2 : premiere manifestation sur la route prise (%s), reellement survenue devant l'equipe, vue une seule fois" % [label, second])
	_check(w2.tier_boss_defeats == 2 and w2.expeditions_completed == 0 and w2.expedition_log.back()["outcome"] == "fin_contenu",
		"[%s] Exp. 2 : jeu toujours terminable, issues distinctes conservees (expeditions completes : %d)" % [label, w2.expeditions_completed])
	_lines.append("%-44s exp1 %4.0f s x%d (%s, chef %s, %d recomp.)  exp2 %4.0f s x%d (manif. %s)  equipe vaincue %d+%d  pic image %.1f ms" % [
		label, e1["time"], tries1, e1["cause"], e1["boss_faction"], e1["rewards"], e2["time"], tries2, first_e2["phenomenon_sector"], wipes1, wipes2, maxf(e1["max_frame_ms"], e2["max_frame_ms"])])
	arena2.queue_free()
	await _frames(2)
