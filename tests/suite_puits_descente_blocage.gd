extends RefCounted


func run(t: Node) -> void:
	var identity := SectorBuilder.draw_puits_descent(51803, 1)
	t.check(identity.get("index", -1) == 17 and not BiomeLayout.has_secret(51803),
		"Descente : la première expédition 51803 charge a1_17 sans salle secrète")
	var count := MapPool.size(&"a1")
	t.check(count == 48, "Descente : les 48 cartes du réservoir sont couvertes")
	var bot := HeroBot.new()
	for index: int in count:
		var card := MapPool.load_def(&"a1", index)
		var room := BiomeLayout.room_def(BiomeLayout.DESCENTE, MapPool.identity(card), true)
		var nav := MapPool.load_nav(card)
		t.check(not card.is_empty() and not room.is_empty() and not nav.is_empty(),
			"Descente a1/%d : salle et graphe chargeables" % index)
		if card.is_empty() or room.is_empty() or nav.is_empty():
			continue
		var sim: ReachSim = nav["sim"]
		var gate: Dictionary = room["gates"][0]
		var start := sim.nearest_spot(room["entries"]["arrival"])
		var finish := sim.nearest_spot(RunGraph.gate_foot(gate))
		t.check(gate.get("requires_clear", false) and gate.get("to", &"") == BiomeLayout.BOSS
			and sim.spots.has(start) and sim.spots.has(finish),
			"Descente a1/%d : arrivée et porte de nettoyage sur le graphe" % index)
		if not sim.spots.has(start) or not sim.spots.has(finish):
			continue
		var outbound := sim.human_runs(start)
		var inbound := sim.human_runs(finish, true)
		for post: Vector2 in room["grunts"] + room["lanceurs"]:
			var ground := sim.nearest_spot(post)
			var band: int = sim.runs.get(ground, -1)
			t.check(outbound.has(band) and inbound.has(band),
				"Descente a1/%d : entrée → poste %s → porte" % [index, post])
		for post: Vector2 in room["grunts"]:
			# Au premier palier, trois rats espacés de 20 px ou deux chauves-souris à ±10 px.
			for offset: float in [-Bestiary.PACK_SPREAD, 0.0, Bestiary.PACK_SPREAD]:
				var landing := sim.grid.to_cell(post + Vector2(offset, 0.5))
				while landing.y < sim.grid.height and not sim.grid.is_floor(landing.x, landing.y):
					landing.y += 1
				var band: int = sim.runs.get(landing, -1)
				t.check(outbound.has(band) and inbound.has(band),
					"Descente a1/%d : appui du rat à %s, décalage %s" % [index, post, offset])
			for offset: float in [-Bestiary.PACK_SPREAD * 0.5, Bestiary.PACK_SPREAD * 0.5]:
				var aim_point := post + Vector2(offset, -5)
				var air := sim.grid.to_cell(aim_point)
				t.check(not sim.grid.is_solid(air.x, air.y)
					and sim.spots.has(bot._descent_combat_spot(sim, start, aim_point, true))
					and sim.spots.has(bot._descent_combat_spot(sim, start, aim_point, false)),
					"Descente a1/%d : approche du volant à %s" % [index, aim_point])
		if index == 17:
			_check_flying_target(t, bot, sim, Vector2(1990, -512), Vector2(2142, -581), true)
			_check_flying_target(t, bot, sim, Vector2(1335, 264), Vector2(1246, 219), false)
	bot.free()
	if OS.get_name() == "Linux":
		t.check(FumeeExport._memory_bytes() > 0 and FumeeExport._memory_source() == "process_rss",
			"Descente : un export Linux peut relever sa mémoire résidente")


func _check_flying_target(t: Node, bot: HeroBot, sim: ReachSim, feet: Vector2, aim_point: Vector2,
		mage: bool) -> void:
	var start := bot._spot_under(sim, feet)
	if not sim.spots.has(start):
		t.check(false, "Descente a1/17 : position d’arrêt sur un appui")
		return
	var approach := bot._descent_combat_spot(sim, start, aim_point, mage)
	t.check(not sim.spots.has(bot._spot_under(sim, aim_point)) and sim.spots.has(approach)
		and sim.human_plan(start, approach) != null,
		"Descente a1/17 : cible hors graphe, appui de combat accessible depuis %s" % feet)
