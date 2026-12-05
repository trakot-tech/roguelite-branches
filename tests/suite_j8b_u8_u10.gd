extends RefCounted
## J8-b unités 8 à 10 : sites fixes CREUSÉS (SiteDug) : refuge (u8), carrefour (u9), repaire (u10).
## Chaque lieu : aucune plateforme flottante (audit_masses à zéro défaut), collisions venues de la grille, points
## d'interaction conservés, accès par ReachSim et par bots en physique réelle (Sabreur, Mage, équipe), J7 inchangé,
## identité de carte côté invité (carte fixe reconstruite et vérifiée).

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_refuge_grid()
	await test_refuge_loading()
	await test_refuge_exits()
	test_carrefour_grid()
	await test_carrefour_loading()
	await test_carrefour_conflict()
	await test_carrefour_access()
	test_repaire_grid()
	await test_repaire_loading()
	await test_repaire_fights()
	await test_repaire_door_and_cover()


func new_arena(generated: bool, hero_data: HeroData = SABREUR, start: StringName = SectorDefs.START) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = start
	arena.auto_respawn = false
	arena.generated_routes = generated
	var h: Hero = arena.get_node("Hero")
	h.data = hero_data
	h.use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	return arena


# --- Communs ------------------------------------------------------------------------------

func audit_zero(g: TerrainGrid) -> bool:
	var rep: Dictionary = SectorValidator.audit_masses(g)
	for k: String in rep:
		if k != "massifs entre galeries" and int(rep[k]) != 0:
			return false
	return true


## Les deux héros (ReachSim, mouvements réels du moteur) atteignent chaque sortie depuis chaque entrée, et reviennent.
func reach_ok(d: Dictionary, label: String) -> void:
	var g: TerrainGrid = d["terrain"]
	for data: HeroData in [SABREUR, MAGE]:
		var sim := ReachSim.new(g, data)
		sim.build()
		for en: String in d["entries"]:
			var from: Vector2i = sim.nearest_spot(d["entries"][en])
			var reach: Dictionary = sim.reachable(from)
			for gt: Dictionary in d["gates"]:
				var goal: Vector2i = sim.nearest_spot(RunGraph.gate_foot(gt))
				var back: Dictionary = sim.reachable(goal)
				t.check(reach.has(goal), "%s : %s atteint %s depuis %s (ReachSim)" % [label, data.hero_id, gt["id"], en])
				if not bool(gt.get("requires_clear", false)):
					t.check(back.has(from), "%s : %s revient de %s à %s (ReachSim)" % [label, data.hero_id, gt["id"], en])


## Fait traverser une sortie par des bots (physique réelle) : renvoie le secteur atteint ("" si bloqué).
func cross(arena: TestArena, gate_id: StringName, max_s: float = 90.0) -> String:
	var start_sector: StringName = arena.encounter
	var bots: Array[HeroBot] = []
	for h: Hero in arena.present_heroes():
		var bot := HeroBot.new()
		bot.hero = h
		bot.offense_enabled = false
		bot.defense_enabled = false
		bot.nav_arena = arena
		arena.add_child(bot)
		bot.set_plan([] as Array[Vector2], gate_id)
		bots.append(bot)
	var frames: int = 0
	while frames < int(max_s * 60.0) and arena.encounter == start_sector:
		await t._frames(1)
		frames += 1
	for b: HeroBot in bots:
		b.queue_free()
	return String(arena.encounter) if arena.encounter != start_sector else ""


# --- Refuge (u8) ------------------------------------------------------------------------------

func test_refuge_grid() -> void:
	var j7: Dictionary = SectorDefs.SECTORS[&"refuge"]
	var d: Dictionary = SiteDug.def(&"refuge")
	var g: TerrainGrid = d["terrain"]
	t.check(audit_zero(g), "u8 refuge : audit_masses à zéro défaut (aucune plateforme flottante)")
	t.check(g.cells.count(TerrainGrid.ONE_WAY) == 0 and (d["platforms"] as Array).is_empty(), "u8 refuge : aucune planche ONE_WAY, aucune plateforme")
	t.check(d["width"] == j7["width"] and d["height"] == j7["height"] and d["top"] == 0.0 and d["bottom"] == 360.0, "u8 refuge : cadre identique à J7 (960 x 360)")
	t.check(d["entries"] == j7["entries"], "u8 refuge : point de retour 'home' inchangé (480, 320)")
	var gates_same: bool = (d["gates"] as Array).size() == (j7["gates"] as Array).size()
	for i: int in (d["gates"] as Array).size():
		gates_same = gates_same and d["gates"][i]["rect"] == j7["gates"][i]["rect"] and d["gates"][i]["to"] == j7["gates"][i]["to"] and d["gates"][i]["id"] == j7["gates"][i]["id"]
	t.check(gates_same, "u8 refuge : sorties A (30, 92) et B (905, 260) aux mêmes coordonnées")
	# Sortie A en corniche (dessus à y 152), sortie B au sol (y 320).
	var ga: Rect2 = d["gates"][0]["rect"]
	var gb: Rect2 = d["gates"][1]["rect"]
	t.check(g.is_solid(g.to_cell(Vector2(ga.get_center().x, ga.end.y + 1)).x, g.to_cell(Vector2(0, ga.end.y + 1)).y) and not g.is_solid(g.to_cell(Vector2(ga.get_center().x, ga.end.y - 1)).x, g.to_cell(Vector2(0, ga.end.y - 1)).y), "u8 refuge : sortie A posée sur le dessus de la corniche (y 152)")
	t.check(gb.end.y == 320.0 and g.is_solid(g.to_cell(Vector2(gb.get_center().x, 321)).x, g.to_cell(Vector2(0, 321)).y), "u8 refuge : sortie B au sol (y 320)")
	# Le sol de la nef (point de retour) est dégagé : corps debout au point 'home'.
	t.check(g.body_clear(d["entries"]["home"]) and g.is_solid(g.to_cell(d["entries"]["home"] + Vector2(0, 1)).x, g.to_cell(d["entries"]["home"] + Vector2(0, 1)).y), "u8 refuge : point de retour posé sur le sol, corps dégagé")
	reach_ok(d, "u8 refuge")
	t.check(str(SectorDefs.SECTORS[&"refuge"]) == str(j7), "u8 refuge : définition J7 non modifiée")
	# Déterminisme : deux constructions, même empreinte.
	t.check(SiteDug.def(&"refuge")["gen"] == SiteDug.def(&"refuge")["gen"] and String(d["gen"]["c"]).length() == 16, "u8 refuge : grille déterministe (identité %s)" % d["gen"]["c"])


func test_refuge_loading() -> void:
	# J7 : identique (rectangles, aucun terrain).
	var a7 := await new_arena(false)
	t.check(a7._current_def.is_empty() and a7.terrain_skin == null and a7.current_gen.is_empty(), "u8 refuge : J7 inchangé (rectangles, aucun terrain, aucune identité)")
	var solid7: int = 0
	for c: Node in a7.level.get_children():
		if c is StaticBody2D:
			solid7 += 1
	t.check(solid7 == (SectorDefs.SECTORS[&"refuge"]["solid"] as Array).size() + (SectorDefs.SECTORS[&"refuge"]["platforms"] as Array).size() + 2, "u8 refuge : J7 : %d corps de collision (rectangles + murs)" % solid7)
	a7.queue_free()
	await t._frames(2)
	# J8 : grille creusée, collisions venues de la grille.
	var a8 := await new_arena(true)
	var d8: Dictionary = a8._current_def
	t.check(d8.has("terrain") and a8.terrain_skin != null and String(a8.current_gen.get("p", "")) == "site:refuge", "u8 refuge : J8 : site creusé chargé, identité annoncée")
	var rects: Array[Rect2] = (d8["solid"] as Array[Rect2]).duplicate()
	var bodies: Array[Rect2] = []
	for c: Node in a8.level.get_children():
		if c is StaticBody2D and not (c as StaticBody2D).get_child(0).get("one_way_collision"):
			var cs := (c as StaticBody2D).get_child(0) as CollisionShape2D
			if cs != null and cs.shape is RectangleShape2D:
				bodies.append(Rect2(c.global_position + cs.position - (cs.shape as RectangleShape2D).size * 0.5, (cs.shape as RectangleShape2D).size))
	var same: int = 0
	for r: Rect2 in rects:
		for b: Rect2 in bodies:
			if r.is_equal_approx(b):
				same += 1
				break
	t.check(same == rects.size() and bodies.size() == rects.size(), "u8 refuge : les %d collisions viennent de la grille (cadre compris), aucune autre" % rects.size())
	t.check(a8.hero.global_position.is_equal_approx(Vector2(480, 320)) or a8.hero.global_position.distance_to(Vector2(480, 320)) < 4.0, "u8 refuge : le héros apparaît à (480, 320)")
	t.check(a8.camera.limit_top == 0 and a8.camera.limit_bottom == 360 and a8.camera.limit_right == 960, "u8 refuge : bornes de caméra 960 x 360")
	# Réglage de repli : sites J7 même en J8.
	a8.dug_sites_enabled = false
	a8.load_sector(&"refuge", "home")
	await t._frames(2)
	t.check(a8._current_def.is_empty() and a8.current_gen.is_empty(), "u8 : dug_sites_enabled = false rend le site J7 en J8")
	a8.queue_free()
	await t._frames(2)


func test_refuge_exits() -> void:
	# Chaque héros seul, puis l'équipe : sortie A (corniche) et sortie B (sol), en physique réelle.
	var cases: Array = [["Sabreur seul", [SABREUR]], ["Mage seul", [MAGE]], ["équipe Sabreur + Mage", [SABREUR, MAGE]]]
	for cs: Array in cases:
		for gate: StringName in [&"exit_a", &"exit_b"]:
			var datas: Array = cs[1]
			var arena := await new_arena(true, datas[0])
			if datas.size() > 1:
				arena.spawn_guest((datas[1] as HeroData).hero_id)
				await t._frames(2)
			var dest: String = await cross(arena, gate)
			var want: String = "a1" if gate == &"exit_a" else "b1"
			t.check(dest == want, "u8 refuge : %s atteint la sortie %s (physique réelle) -> %s" % [cs[0], gate, dest if dest != "" else "bloqué"])
			arena.queue_free()
			await t._frames(3)


# --- Carrefour (u9) ---------------------------------------------------------------------------

func test_carrefour_grid() -> void:
	var j7: Dictionary = SectorDefs.SECTORS[&"carrefour"]
	var d: Dictionary = SiteDug.def(&"carrefour")
	var g: TerrainGrid = d["terrain"]
	t.check(audit_zero(g), "u9 carrefour : audit_masses à zéro défaut (aucune plateforme flottante)")
	t.check(g.cells.count(TerrainGrid.ONE_WAY) == 0 and (d["platforms"] as Array).is_empty(), "u9 carrefour : aucune planche ONE_WAY, aucune plateforme")
	t.check(d["top"] == -360.0 and d["bottom"] == 360.0 and d["width"] >= j7["width"] and d["width"] <= float(j7["width"]) + 8.0, "u9 carrefour : cadre = J7 (haut -360, bas 360, largeur %d pour 1100)" % int(d["width"]))
	t.check(d["entries"]["from_a"] == j7["entries"]["from_a"], "u9 carrefour : arrivée A inchangée (170, 208)")
	var eb: Vector2 = d["entries"]["from_b"]
	t.check(eb.y == 320.0 and absf(eb.x - 1040.0) <= 16.0 and g.body_clear(eb) and g.body_clear(eb + Vector2(24, 0)), "u9 carrefour : arrivée B au sol (%s), les deux héros apparaissent dégagés" % str(eb))
	var ea: Vector2 = d["entries"]["from_a"]
	var below_a: Vector2i = g.to_cell(ea + Vector2(0, 1))
	t.check(g.is_solid(below_a.x, below_a.y) and g.body_clear(ea) and g.body_clear(ea + Vector2(24, 0)), "u9 carrefour : arrivée A posée sur un gradin (y 208), les deux héros dégagés")
	var gate: Rect2 = d["gates"][0]["rect"]
	t.check(d["gates"].size() == 1 and d["gates"][0]["to"] == &"repaire" and d["gates"][0]["entry"] == "from_carrefour", "u9 carrefour : une porte vers le Repaire")
	var gb: Vector2i = g.to_cell(Vector2(gate.get_center().x, gate.end.y + 1))
	t.check(g.is_solid(gb.x, gb.y) and g.body_clear(Vector2(gate.get_center().x, gate.end.y)), "u9 carrefour : porte du Repaire posée sur un gradin ancré")
	# Vue sur la bataille depuis l'arrivée A : aucune roche entre l'œil du héros (y 192) et la tête des combattants (y 296,
	# x 400 à 1040 : assaillants, porteurs, sortie) ; la réserve (x 300) est dans le cadre de la caméra.
	var eye: Vector2 = ea + Vector2(0, -16)
	var blocked: int = 0
	for x: int in range(400, 1041, 40):
		var p: Vector2 = eye
		var q := Vector2(x, 296)
		for i: int in 40:
			var pt: Vector2 = p.lerp(q, float(i) / 39.0)
			var c: Vector2i = g.to_cell(pt)
			if g.is_solid(c.x, c.y):
				blocked += 1
				break
	t.check(blocked == 0, "u9 carrefour : depuis l'arrivée A, vue dégagée sur l'aire de combat (%d lignes de vue coupées)" % blocked)
	var view_top: float = ea.y - 40.0 - 180.0
	var view_bottom: float = ea.y - 40.0 + 180.0
	t.check(view_top <= 296.0 and view_bottom >= 320.0, "u9 carrefour : le sol de bataille (y 296 à 320) est dans le cadre de la caméra à l'arrivée A (y %d à %d, x 0 à 640 : réserve x 300, assaillants x 470)" % [int(view_top), int(view_bottom)])
	# Aire de combat dégagée : aucun appui ni masse entre x 240 et x 1056, du sol à 128 px de haut.
	var clog: int = 0
	var x0: int = g.to_cell(Vector2(240, 0)).x
	var x1: int = g.to_cell(Vector2(1056, 0)).x
	var yt: int = g.to_cell(Vector2(0, 192)).y
	var yb: int = g.to_cell(Vector2(0, 319)).y
	for y: int in range(yt, yb + 1):
		for x: int in range(x0, x1):
			if g.get_cell(x, y) != TerrainGrid.AIR:
				clog += 1
	t.check(clog == 0, "u9 carrefour : aire de combat (x 240 à 1056, y 192 à 320) entièrement dégagée (%d cellules occupées)" % clog)
	# Même sol que J7 : ligne de sol y 320 sur toute l'aire.
	var floor_ok: bool = true
	for x2: int in range(x0, x1):
		floor_ok = floor_ok and g.is_solid(x2, yb + 1) and g.get_cell(x2, yb) == TerrainGrid.AIR
	t.check(floor_ok, "u9 carrefour : sol de bataille continu à y 320")
	t.check((d["conflict_layout"] as Dictionary)["lookout"] == Vector2(1084, 264), "u9 carrefour : poste du guetteur (1084, 264)")
	var lk: Vector2 = d["conflict_layout"]["lookout"]
	var lc: Vector2i = g.to_cell(lk + Vector2(0, 1))
	t.check(g.is_solid(lc.x, lc.y) and g.body_clear(lk), "u9 carrefour : le guetteur est posté sur un gradin ancré (plus de passerelle flottante)")
	reach_ok(d, "u9 carrefour")
	var sim := ReachSim.new(g, SABREUR)
	sim.build()
	var spot_lk: Vector2i = sim.nearest_spot(lk)
	t.check(sim.reachable(sim.nearest_spot(eb)).has(spot_lk), "u9 carrefour : le gradin du guetteur est atteignable depuis l'arrivée B sans quitter le sol de combat")
	t.check(str(SectorDefs.SECTORS[&"carrefour"]) == str(j7), "u9 carrefour : définition J7 non modifiée")


func test_carrefour_loading() -> void:
	var a7 := await new_arena(false)
	a7.load_sector(&"carrefour", "from_a")
	await t._frames(3)
	t.check(a7._current_def.is_empty() and a7.terrain_skin == null and a7.current_gen.is_empty(), "u9 carrefour : J7 inchangé (rectangles, aucun terrain)")
	var j7_units: Array[Vector2] = []
	for u: FactionUnit in a7.conflict_director.units:
		j7_units.append(u.position.round())
	a7.queue_free()
	await t._frames(2)
	var a8 := await new_arena(true)
	a8.load_sector(&"carrefour", "from_a")
	await t._frames(3)
	t.check(a8._current_def.has("terrain") and String(a8.current_gen.get("p", "")) == "site:carrefour" and a8.terrain_skin != null, "u9 carrefour : J8 : site creusé chargé, identité annoncée")
	t.check(a8.hero.global_position.distance_to(Vector2(170, 208)) < 4.0, "u9 carrefour : arrivée A à (170, 208) en J8")
	t.check(a8.camera.limit_top == -360 and a8.camera.limit_bottom == 360, "u9 carrefour : bornes de caméra -360 à 360")
	# Unités de la bataille : mêmes positions qu'en J7 (sauf le guetteur, posté sur son gradin).
	var same: int = 0
	var j8_units: Array[Vector2] = []
	for u2: FactionUnit in a8.conflict_director.units:
		j8_units.append(u2.position.round())
	for i: int in mini(j7_units.size(), j8_units.size()):
		if j7_units[i] == j8_units[i] or (i == j7_units.size() - 1 and j8_units[i] == Vector2(1084, 264)):
			same += 1
	t.check(j7_units.size() == j8_units.size() and same == j7_units.size(), "u9 carrefour : %d unités de bataille placées comme en J7 (guetteur sur son gradin)" % j7_units.size())
	a8.dug_sites_enabled = false
	a8.load_sector(&"carrefour", "from_a")
	await t._frames(2)
	t.check(a8._current_def.is_empty(), "u9 : dug_sites_enabled = false rend aussi le carrefour J7")
	a8.queue_free()
	await t._frames(2)


## Déroulement du conflit : même épisode (même monde) en J7 et en J8, sans intervention : l'issue est calculée
## par les mêmes unités ; ici le guetteur et la sortie des porteurs changent de place.
func run_conflict(generated: bool, seed_world: int) -> Dictionary:
	var arena := await new_arena(generated)
	arena.world.world_seed = seed_world
	arena.load_sector(&"carrefour", "from_a")
	await t._frames(2)
	var st: ConflictState = arena.conflict
	var n: int = 0
	var off_floor: int = 0
	var lookout_ok: bool = true
	while not st.resolved and n < 100 * 60:
		await t._frames(1)
		n += 1
		if n % 30 == 0:
			for u: FactionUnit in arena.conflict_director.units:
				if is_instance_valid(u) and u.is_alive():
					if u.lookout:
						lookout_ok = lookout_ok and u.position.y <= 270.0 and u.position.y >= 258.0
					elif u.is_on_floor() and absf(u.position.y - 320.0) > 2.0:
						off_floor += 1
	var out: Dictionary = {"resolved": st.resolved, "winner": st.winner, "loads": st.loads, "att": st.attacker_losses, "def": st.defender_losses,
		"t": n / 60.0, "off_floor": off_floor, "lookout_ok": lookout_ok, "where": st.resolved_where}
	arena.queue_free()
	await t._frames(2)
	return out


func test_carrefour_conflict() -> void:
	for sd: int in [11, 23]:
		var r7: Dictionary = await run_conflict(false, sd)
		var r8: Dictionary = await run_conflict(true, sd)
		print("   conflit graine %d : J7 %s ; J8 %s" % [sd, r7, r8])
		t.check(bool(r7["resolved"]) and bool(r8["resolved"]), "u9 carrefour : la bataille se termine d'elle-même en J7 et en J8 (graine %d : %.0f s, %.0f s)" % [sd, r7["t"], r8["t"]])
		t.check(r7["winner"] == r8["winner"], "u9 carrefour : même vainqueur en J7 et en J8 (graine %d : %s)" % [sd, r8["winner"]])
		t.check(absf(float(r7["t"]) - float(r8["t"])) <= 12.0 and absi(int(r7["att"]) - int(r8["att"])) <= 1 and absi(int(r7["def"]) - int(r8["def"])) <= 1,
			"u9 carrefour : durée et pertes comparables (J7 %.0f s, %d/%d ; J8 %.0f s, %d/%d)" % [r7["t"], r7["att"], r7["def"], r8["t"], r8["att"], r8["def"]])
		t.check(int(r8["off_floor"]) == 0 and bool(r8["lookout_ok"]), "u9 carrefour : toutes les unités sur le sol de bataille (y 320), guetteur sur son gradin (y 264) en J8")


func test_carrefour_access() -> void:
	var cases: Array = [["Sabreur seul", [SABREUR]], ["Mage seul", [MAGE]], ["équipe Sabreur + Mage", [SABREUR, MAGE]]]
	for cs: Array in cases:
		for entry: String in ["from_a", "from_b"]:
			var datas: Array = cs[1]
			var arena := await new_arena(true, datas[0])
			if datas.size() > 1:
				arena.spawn_guest((datas[1] as HeroData).hero_id)
			arena.load_sector(&"carrefour", entry)
			await t._frames(3)
			var dest: String = await cross(arena, &"to_lair", 120.0)
			t.check(dest == "repaire", "u9 carrefour : %s monte au Repaire depuis %s (physique réelle, bataille en cours) -> %s" % [cs[0], entry, dest if dest != "" else "bloqué"])
			arena.queue_free()
			await t._frames(3)


# --- Repaire et chefs (u10) -------------------------------------------------------------------

func test_repaire_grid() -> void:
	var j7: Dictionary = SectorDefs.SECTORS[&"repaire"]
	for id: StringName in [&"repaire", &"chef_puits", &"chef_cretes"]:
		var d: Dictionary = SiteDug.def(id)
		var g: TerrainGrid = d["terrain"]
		var j7id: Dictionary = SectorDefs.SECTORS[id]
		t.check(audit_zero(g) and g.cells.count(TerrainGrid.ONE_WAY) == 0 and (d["platforms"] as Array).is_empty(), "u10 %s : audit_masses à zéro défaut, aucune plateforme" % id)
		t.check(d["width"] == j7id["width"] and d["height"] == j7id["height"] and d["boss"] == j7id["boss"] and d.get("chief") == j7id.get("chief"), "u10 %s : cadre 640 x 360, chef (470, 320) et chef imposé inchangés" % id)
		t.check(d["fragile"] == j7id["fragile"], "u10 %s : couverts fragiles aux mêmes rectangles (2 piliers de résistance 3, 1 caisse de résistance 1)" % id)
		var en: Vector2 = (d["entries"] as Dictionary).values()[0]
		var below: Vector2i = g.to_cell(en + Vector2(0, 1))
		t.check(en == Vector2(60, 264) and g.is_solid(below.x, below.y) and g.body_clear(en) and g.body_clear(en + Vector2(24, 0)), "u10 %s : apparition (60, 264) sur le gradin ouest, les deux héros dégagés" % id)
	var dr: Dictionary = SiteDug.def(&"repaire")
	var g2: TerrainGrid = dr["terrain"]
	var gate: Rect2 = dr["gates"][0]["rect"]
	var gc: Vector2i = g2.to_cell(Vector2(gate.get_center().x, gate.end.y + 1))
	t.check(dr["gates"].size() == 1 and dr["gates"][0]["requires_clear"] == true and dr["gates"][0]["to"] == &"refuge" and g2.is_solid(gc.x, gc.y) and g2.body_clear(Vector2(gate.get_center().x, gate.end.y)),
		"u10 repaire : porte de retour fermée jusqu'à la victoire, posée sur le gradin est (y 216)")
	# Sol de combat libre de x 96 à 520 (aucun toit) : de y 100 au sol, rien. Voûte (y <= 80) au-dessus de tout vol de projectile.
	var occupied: int = 0
	for y: int in range(g2.to_cell(Vector2(0, 100)).y, 40):
		for x: int in range(12, 65):
			if g2.get_cell(x, y) != TerrainGrid.AIR:
				occupied += 1
	t.check(occupied == 0, "u10 repaire : sol de combat (x 96 à 520, y 100 à 320) entièrement dégagé, aucun plafond sur les trajectoires de la volée (apex y 186) ni de la charge (%d cellules)" % occupied)
	var ceil_ok: bool = true
	for x2: int in range(12, 65):
		ceil_ok = ceil_ok and g2.get_cell(x2, 10) == TerrainGrid.AIR
	t.check(ceil_ok, "u10 repaire : voûte au plus bas à y 80 au-dessus du sol de combat")
	reach_ok(dr, "u10 repaire")
	var sim := ReachSim.new(g2, MAGE)
	sim.build()
	t.check(sim.reachable(sim.nearest_spot(Vector2(60, 264))).has(sim.nearest_spot(Vector2(130, 320))) and sim.reachable(sim.nearest_spot(Vector2(130, 320))).has(sim.nearest_spot(Vector2(60, 264))),
		"u10 repaire : on descend du gradin ouest au sol de combat et on y remonte")
	var ng: TerrainGrid = dr["nav_terrain"]
	var nav_solid: int = ng.cells.count(TerrainGrid.SOLID) - g2.cells.count(TerrainGrid.SOLID)
	t.check(nav_solid > 0 and g2.get_cell(27, 36) == TerrainGrid.AIR and ng.get_cell(27, 36) == TerrainGrid.SOLID, "u10 repaire : la grille de navigation des bots compte les obstacles destructibles (%d cellules), pas la grille de collision" % nav_solid)
	t.check(str(SectorDefs.SECTORS[&"repaire"]) == str(j7), "u10 repaire : définition J7 non modifiée")


func test_repaire_loading() -> void:
	for id: StringName in [&"repaire", &"chef_puits", &"chef_cretes"]:
		var a7 := await new_arena(false, SABREUR, id)
		t.check(a7._current_def.is_empty() and a7.terrain_skin == null and a7.current_gen.is_empty(), "u10 %s : J7 inchangé (rectangles)" % id)
		a7.queue_free()
		await t._frames(2)
		var a8 := await new_arena(true, SABREUR, id)
		t.check(a8._current_def.has("terrain") and String(a8.current_gen.get("p", "")) == "site:%s" % id and a8.terrain_skin != null, "u10 %s : J8 : chambre creusée chargée, identité annoncée" % id)
		t.check(a8.hero.global_position.distance_to(Vector2(60, 264)) < 4.0 and a8.camera.limit_top == 0 and a8.camera.limit_bottom == 360, "u10 %s : apparition (60, 264), caméra 640 x 360" % id)
		var boss_ok: bool = is_instance_valid(a8.tier_boss) and a8.tier_boss.position.distance_to(Vector2(470, 320)) < 6.0
		var blocks: Array = a8.actors.get_children().filter(func(n: Node) -> bool: return n is Breakable)
		t.check(boss_ok and blocks.size() == 3, "u10 %s : chef en (470, 320) et 3 obstacles destructibles posés (%s, %d)" % [id, str(a8.tier_boss.position) if is_instance_valid(a8.tier_boss) else "absent", blocks.size()])
		a8.queue_free()
		await t._frames(2)


## Un combat de chef (bots avec navigation sur la grille quand elle existe). Retourne victoire, durée, dégâts, PV, y mini d'un projectile.
func fight(generated: bool, id: StringName, datas: Array, seed_boss: int) -> Dictionary:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = id
	arena.auto_respawn = false
	arena.boss_seed = seed_boss
	arena.generated_routes = generated
	var h0: Hero = arena.get_node("Hero")
	h0.data = datas[0]
	h0.use_device_input = false
	t.add_child(arena)
	await t._frames(1)
	if datas.size() > 1:
		arena.spawn_guest((datas[1] as HeroData).hero_id)
		arena.load_sector(id)
		await t._frames(1)
	var bots: Array[HeroBot] = []
	for h: Hero in arena.present_heroes():
		var bot := HeroBot.new()
		bot.hero = h
		bot.reaction_delay = 0.25
		bot.noise_seed = seed_boss * 10 + h.player_slot  # comme chief_report : sans navigation (même branche du bot en J7 et en J8)
		arena.add_child(bot)
		bots.append(bot)
	var won: Array[bool] = [false]
	var by_attack: Dictionary = {}
	for h3: Hero in arena.present_heroes():
		h3.hurt.connect(func(info: DamageInfo) -> void: by_attack[String(info.ability_id)] = int(by_attack.get(String(info.ability_id), 0)) + info.amount)
	arena.encounter_cleared.connect(func(_e: StringName) -> void: won[0] = true)
	var frames: int = 0
	var min_y: float = 9999.0
	while not won[0] and frames < 240 * 60:
		await t._frames(1)
		frames += 1
		for c: Node in arena.actors.get_children():
			if c is EnemyProjectile:
				min_y = minf(min_y, (c as Node2D).global_position.y)
		if arena.present_heroes().all(func(h: Hero) -> bool: return h.is_dead()):
			break
	var dmg: int = 0
	var hp: int = 0
	for h2: Hero in arena.present_heroes():
		dmg += h2.damage_taken
		hp += h2.health.hp
	var out: Dictionary = {"won": won[0], "time": frames / 60.0, "damage": dmg, "hp": hp, "min_y": min_y, "by": by_attack}
	arena.queue_free()
	await t._frames(2)
	return out


func test_repaire_fights() -> void:
	var cfgs: Array = [["Sabreur seul", [SABREUR]], ["Mage seul", [MAGE]], ["équipe", [SABREUR, MAGE]]]
	var seeds: Array[int] = [1, 2, 3, 4, 5, 6]  # comme chief_report : critère [P] = au moins 4 victoires sur 6
	for chief: StringName in [&"chef_puits", &"chef_cretes"]:
		for cfg: Array in cfgs:
			var w7: int = 0
			var w8: int = 0
			var t7: float = 0.0
			var t8: float = 0.0
			var d7: int = 0
			var d8: int = 0
			var min_y: float = 9999.0
			for sd: int in seeds:
				var r7: Dictionary = await fight(false, chief, cfg[1], sd)
				var r8: Dictionary = await fight(true, chief, cfg[1], sd)
				w7 += 1 if r7["won"] else 0
				w8 += 1 if r8["won"] else 0
				t7 += float(r7["time"])
				t8 += float(r8["time"])
				d7 += int(r7["damage"])
				d8 += int(r8["damage"])
				min_y = minf(min_y, float(r8["min_y"]))
				print("      graine %d : J7 %s %s ; J8 %s %s" % [sd, r7["damage"], r7["by"], r8["damage"], r8["by"]])
			print("   %s %s : J7 %d/6 victoires, %.0f s moy., %d PV perdus moy. ; J8 %d/6, %.0f s, %d PV perdus ; projectile le plus haut y %d" % [chief, cfg[0], w7, t7 / 6.0, d7 / 6, w8, t8 / 6.0, d8 / 6, int(min_y)])
			t.check(w8 >= 4, "u10 %s, %s : victoire atteignable en J8 (%d/6 ; J7 %d/6 ; durée moy. J7 %.0f s, J8 %.0f s ; PV perdus moy. J7 %d, J8 %d)" % [chief, cfg[0], w8, w7, t7 / 6.0, t8 / 6.0, d7 / 6, d8 / 6])
			t.check(min_y > 100.0, "u10 %s, %s : aucun projectile du chef ne monte sous la voûte (y le plus haut %d, voûte y 80 au plus bas)" % [chief, cfg[0], int(min_y)])


func test_repaire_door_and_cover() -> void:
	# Porte de retour : fermée, puis ouverte après la victoire, et franchie par l'équipe.
	var arena := await new_arena(true, SABREUR, &"repaire")
	arena.spawn_guest(&"mage")
	arena.boss_seed = 1
	arena.load_sector(&"repaire")
	await t._frames(2)
	var gate: SectorGate = arena.gate_by_id(&"lair_return")
	t.check(gate != null and not gate.is_open, "u10 repaire : porte de retour fermée avant la victoire")
	var bots: Array[HeroBot] = []
	for h: Hero in arena.present_heroes():
		var bot := HeroBot.new()
		bot.hero = h
		bot.reaction_delay = 0.25
		bot.nav_arena = arena
		arena.add_child(bot)
		bots.append(bot)
	var won: Array[bool] = [false]
	arena.encounter_cleared.connect(func(_e: StringName) -> void: won[0] = true)
	var n: int = 0
	while not won[0] and n < 240 * 60:
		await t._frames(1)
		n += 1
	var boss_hp: int = arena.tier_boss.health.hp if is_instance_valid(arena.tier_boss) else -1
	t.check(won[0] and is_instance_valid(gate) and gate.is_open,
		"u10 repaire : chef vaincu en %.0f s, porte de retour ouverte (PV restants %d)" % [n / 60.0, boss_hp])
	for b: HeroBot in bots:
		b.set_plan([] as Array[Vector2], &"lair_return")
		b.offense_enabled = false
		b.defense_enabled = false
	var m: int = 0
	while arena.encounter == &"repaire" and m < 90 * 60:
		await t._frames(1)
		m += 1
	t.check(arena.encounter == &"refuge", "u10 repaire : l'équipe franchit la porte de retour (physique réelle, gradins) -> %s" % arena.encounter)
	arena.queue_free()
	await t._frames(2)
	# Obstacles destructibles : mêmes seuils qu'en J7 (le pilier cède à la force 3, pas à 2 ; la caisse à 1).
	var a2 := await new_arena(true, SABREUR, &"chef_puits")
	var blocks: Array = a2.actors.get_children().filter(func(nd: Node) -> bool: return nd is Breakable)
	var pillar: Breakable = blocks.filter(func(b: Breakable) -> bool: return b.resistance == 3)[0]
	var crate: Breakable = blocks.filter(func(b: Breakable) -> bool: return b.resistance == 1)[0]
	t.check(not pillar.receive_impact(2) and pillar.receive_impact(3), "u10 chef_puits : pilier fragile intact à la force 2, brisé à la force 3")
	t.check(crate.receive_impact(1), "u10 chef_puits : caisse brisée à la force 1")
	await t._frames(2)
	t.check(a2.actors.get_children().filter(func(nd: Node) -> bool: return nd is Breakable and not nd.is_queued_for_deletion()).size() == 1, "u10 chef_puits : un seul obstacle reste (l'autre pilier)")
	a2.queue_free()
	await t._frames(2)
