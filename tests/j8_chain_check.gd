extends Node
## J8-b unité 1/2 : les écarts « mouvement principal » de la vérification physique sont-ils SANS EFFET ?
## Pour chaque mouvement du chemin principal dont le rejeu réel n'atterrit pas sur l'appui prévu, on
## continue en conditions réelles : le héros est posé dans la VRAIE arène (collisions du jeu, ronces
## actives), le mouvement est rejoué, puis le bot de navigation reprend depuis l'endroit où le héros
## a atterri et doit atteindre la porte de sortie SANS blessure ni blocage (8 s immobile = blocage).
## godot --headless --path . --fixed-fps 60 res://tests/j8_chain_check.tscn -- --seeds=1000,1001 [--plans=a1,b1]
## J8-b u6b : --pool=a1:0-47 rejoue la même preuve sur les cartes DÉSÉRIALISÉES du réservoir (chargement normal du
## jeu, graphe de navigation relu du fichier), puis la preuve du phénomène (activation / disparition) en physique réelle.
## Options : --no-chain (phénomène seulement), --no-pheno, --heroes=sabreur,mage.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const DATA: Dictionary = {&"sabreur": preload("res://data/heroes/sabreur.tres"), &"mage": preload("res://data/heroes/mage.tres")}

var seeds: Array[int] = [1000, 1001]
var plans: Array[StringName] = [&"a1", &"b1"]
var _intent_plan: Array = []
var _frame: int = -1
var _hold: int = 0
var _drop: bool = false
var _hero: Hero
var _bot_active: bool = false
var _verbose: bool = false
var _cases: int = 0
var _same: int = 0
var _ok: int = 0
var _ko: int = 0
var _pool_specs: Array = []
var _do_chain: bool = true
var _pheno: bool = true
var _heroes: Array = [&"sabreur", &"mage"]
var _pheno_ok: int = 0
var _ghosts_tested: int = 0
var _fading_tested: int = 0
var _control: bool = false
var _pheno_ko: int = 0


func _ready() -> void:
	process_physics_priority = Combat.PRIORITY_BOT
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds.clear()
			for s: String in a.substr(8).split(","):
				seeds.append(int(s))
		elif a == "--verbose":
			_verbose = true
		elif a.begins_with("--pool="):
			var q := a.substr(7).split(":")
			var r := q[1].split("-")
			_pool_specs.append([StringName(q[0]), int(r[0]), int(r[1])])
		elif a == "--control":
			_control = true  # contrôle négatif : le phénomène doit alors ÉCHOUER (planches décalées)
		elif a == "--no-chain":
			_do_chain = false
		elif a == "--no-pheno":
			_pheno = false
		elif a.begins_with("--heroes="):
			_heroes.clear()
			for hh: String in a.substr(9).split(","):
				_heroes.append(StringName(hh))
		elif a.begins_with("--plans="):
			plans.clear()
			for p: String in a.substr(8).split(","):
				plans.append(StringName(p))
	if not _pool_specs.is_empty():
		plans.clear()
		for sp: Array in _pool_specs:
			for idx: int in range(sp[1], sp[2] + 1):
				await _map_pool(sp[0], idx)
		print("PHÉNOMÈNE : %d cartes prouvées, %d échecs (%d planches d'empreinte et %d planches du présent rejouées)" % [_pheno_ok, _pheno_ko, _ghosts_tested, _fading_tested])
	for id: StringName in plans:
		var gen := SectorGenerator.new(SectorPlans.PLANS[id])
		for s: int in seeds:
			var res := gen.generate(s)
			if not res["ok"]:
				print("INVALIDE ", id, " ", s)
				_ko += 1
				continue
			for hero_id: StringName in DATA:
				await _map(id, s, res, hero_id)
	print("CHAÎNE : %d mouvements principaux rejoués, %d identiques, %d écarts : %d suites franchissables sans dégât, %d échecs" % [_cases, _same, _cases - _same, _ok, _ko])
	get_tree().quit(0 if _ko == 0 and _pheno_ko == 0 else 1)


func _new_arena(hero_id: StringName) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = true
	_hero = arena.get_node("Hero")
	_hero.data = DATA[hero_id]
	_hero.use_device_input = false
	add_child(arena)
	return arena


func _map(id: StringName, s: int, res: Dictionary, hero_id: StringName) -> void:
	var v: SectorValidator = res["validator"]
	var arena := _new_arena(hero_id)
	await _settle()
	arena.run["expedition"] = 1
	var sd: int = SectorBuilder.sector_seed(arena.world.world_seed, 1, id)
	arena._gen_cache["%s|%d" % [id, sd]] = SectorBuilder._to_def(id, SectorDefs.SECTORS[id], res, SectorPlans.PLANS[id])
	_enter(arena, id)
	await _run_plan(arena, id, "graine %d" % s, v.sim, v.main_plan, hero_id)
	arena.queue_free()
	for i2: int in 3:
		await get_tree().physics_frame


func _settle() -> void:
	for i: int in 3:
		await get_tree().physics_frame


## Carte `index` du réservoir, chargée par le chemin normal du jeu (expédition choisie pour que la permutation la désigne).
func _map_pool(id: StringName, index: int) -> void:
	var plan_id: StringName = SectorDefs.SECTORS[id]["generated"]
	for hero_id: StringName in _heroes:
		var arena := _new_arena(hero_id)
		await _settle()
		var ex: int = 1
		while MapPool.pick(arena.world.world_seed, ex, plan_id) != index and ex < 200:
			ex += 1
		arena.run["expedition"] = ex
		_enter(arena, id)
		var ident: Dictionary = arena.map_identity()
		var def: Dictionary = arena.sector_def()
		var nav: Dictionary = MapPool.load_nav(def)
		if ident.is_empty() or int(ident["index"]) != index or nav.is_empty() or not def.has("terrain"):
			print("ECHEC %s carte %d : identité/navigation introuvable (%s)" % [id, index, ident])
			_ko += 1
			arena.queue_free()
			await _settle()
			continue
		def["nav"] = nav["sim"]
		if _do_chain:
			await _run_plan(arena, id, "réservoir %d" % index, nav["sim"], nav["main_plan"], hero_id)
		if _pheno and hero_id == _heroes[0]:
			await _phenomenon(arena, id, index)
		arena.queue_free()
		await _settle()


## Phénomène sur la carte courante : activation (planches de l'empreinte portantes, planches du présent effacées)
## puis disparition (le héros qui se tenait dessus retombe sans dommage sur un appui), en physique réelle.
func _phenomenon(arena: TestArena, id: StringName, index: int) -> void:
	var lays: Dictionary = arena.sector_def().get("phenomena", {})
	var fails: Array[String] = []
	if lays.is_empty():
		fails.append("aucun tracé de phénomène")
	var hurts: Array[int] = [0]
	var cb := func(_i: DamageInfo) -> void: hurts[0] += 1
	_hero.hurt.connect(cb)
	for kind: String in lays:
		var layout: Dictionary = lays[kind]
		var imp := Imprint.new()
		imp.setup_custom(StringName("preuve_" + kind), layout, false, 7)
		arena.actors.add_child(imp)
		imp.active = false  # la phase est pilotée ici, pas par les minuteries
		await _settle()
		for r0: Rect2 in layout["ghosts"]:
			var r: Rect2 = r0 if not _control else Rect2(r0.position + Vector2(0, -60), r0.size)
			_ghosts_tested += 1
			# latent : traversable par dessous et sans appui ; émergé : on s'y tient ; effacé : on retombe sans dommage.
			imp._set_phase(Imprint.Phase.SURFACED, 1000.0)
			var feet: float = await _stand(r.get_center().x, r.position.y - 4.0)
			if absf(feet - r.position.y) > 2.0:
				fails.append("%s : planche émergée non portante (pieds %.0f pour %.0f)" % [kind, feet, r.position.y])
				continue
			hurts[0] = 0
			imp._set_phase(Imprint.Phase.LATENT, 1000.0)
			var after: float = await _stand(_hero.global_position.x, _hero.global_position.y)
			if after <= r.position.y + 2.0 or hurts[0] > 0 or _hero.is_dead():
				fails.append("%s : planche effacée, le héros ne retombe pas sainement (pieds %.0f, blessures %d)" % [kind, after, hurts[0]])
		for r20: Rect2 in layout["fading"]:
			var r2: Rect2 = r20 if not _control else Rect2(r20.position + Vector2(0, -60), r20.size)
			_fading_tested += 1
			imp._set_phase(Imprint.Phase.LATENT, 1000.0)
			var feet2: float = await _stand(r2.get_center().x, r2.position.y - 4.0)
			if absf(feet2 - r2.position.y) > 2.0:
				fails.append("%s : planche du présent non portante au repos (pieds %.0f pour %.0f)" % [kind, feet2, r2.position.y])
				continue
			hurts[0] = 0
			imp._set_phase(Imprint.Phase.SURFACED, 1000.0)
			var after2: float = await _stand(_hero.global_position.x, _hero.global_position.y)
			if after2 <= r2.position.y + 2.0 or hurts[0] > 0 or _hero.is_dead():
				fails.append("%s : planche du présent effacée, chute dangereuse (pieds %.0f, blessures %d)" % [kind, after2, hurts[0]])
			imp._set_phase(Imprint.Phase.LATENT, 1000.0)
			await _settle()
			var back: float = await _stand(r2.get_center().x, r2.position.y - 4.0)
			if absf(back - r2.position.y) > 2.0:
				fails.append("%s : planche du présent non rétablie (pieds %.0f)" % [kind, back])
		imp.queue_free()
		await _settle()
	_hero.hurt.disconnect(cb)
	if fails.is_empty():
		_pheno_ok += 1
	else:
		_pheno_ko += 1
		for f: String in fails:
			print("ECHEC phénomène %s carte %d : %s" % [id, index, f])
	print("%s phénomène %s carte %d : %d tracé(s)" % ["ok   " if fails.is_empty() else "ECHEC", id, index, lays.size()])


## Pose le héros (pieds) en (x, y), laisse tomber jusqu'au repos ; renvoie y des pieds (INF si jamais posé).
func _stand(x: float, y: float) -> float:
	_hero.health.reset()
	_hero.velocity = Vector2.ZERO
	_hero.global_position = Vector2(x, y)
	var still: int = 0
	var last_y: float = y
	for f: int in 240:
		await get_tree().physics_frame
		if _hero.is_on_floor() and absf(_hero.global_position.y - last_y) < 0.01:
			still += 1
			if still >= 4:
				return _hero.global_position.y
		else:
			still = 0
		last_y = _hero.global_position.y
	return INF


func _run_plan(arena: TestArena, id: StringName, tag: String, sim: ReachSim, main_plan: Array, hero_id: StringName) -> void:
	var gate: Dictionary = arena.sector_def()["gates"][0]
	var hurts: Array[int] = [0]
	_hero.hurt.connect(func(_i: DamageInfo) -> void: hurts[0] += 1)
	var seen: Dictionary = {}
	for st: Dictionary in main_plan:
		var e: Dictionary = st["e"]
		var key: String = "%s>%s" % [st["from"], e["to"]]
		if seen.has(key) or e["kind"] == &"walk":
			continue
		seen[key] = true
		for off: float in [0.0, -4.0, 4.0]:
			_cases += 1
			if arena.encounter != id:
				_enter(arena, id)
			_hero.health.reset()
			var landed: Vector2 = await _replay(sim, st["from"], e, DATA[hero_id], off)
			var same: bool = landed != Vector2.INF and sim.runs.get(sim.nearest_spot(landed), -1) == sim.runs.get(e["to"], -2)
			if same:
				_same += 1
				continue
			hurts[0] = 0
			var out: String = await _chain(arena, id, gate, landed, hurts)
			if out == "":
				_ok += 1
			else:
				_ko += 1
			print("%s %s %s %s déc %.0f : %s %s -> prévu %s réel %s : %s" % ["ok   " if out == "" else "ECHEC", id, tag, hero_id, off, e["kind"], sim.spots[st["from"]], sim.spots[e["to"]], landed, "suite franchissable" if out == "" else out])


func _enter(arena: TestArena, id: StringName) -> void:
	arena.load_sector(id)
	for en: Node in get_tree().get_nodes_in_group(&"enemies"):
		en.queue_free()


## Reprise par le bot depuis la position réelle ; "" = porte atteinte sans blessure.
func _chain(arena: TestArena, id: StringName, gate: Dictionary, landed: Vector2, hurts: Array[int]) -> String:
	if landed == Vector2.INF:
		return "aucun atterrissage"
	var bot := HeroBot.new()
	bot.hero = _hero
	bot.offense_enabled = false
	bot.defense_enabled = false
	bot.nav_arena = arena
	arena.add_child(bot)
	bot.set_plan([] as Array[Vector2], gate["id"])
	_bot_active = true
	var t: int = 0
	var still: int = 0
	var last: Vector2 = _hero.global_position
	var out: String = "délai dépassé"
	while t < 60 * 240:
		await get_tree().physics_frame
		t += 1
		if arena.encounter != id:
			out = "" if String(arena.encounter) == String(gate["to"]) and hurts[0] == 0 else ("mort ou blessure (%d)" % hurts[0])
			break
		if _hero.global_position.distance_to(last) < 1.0:
			still += 1
		else:
			still = 0
		last = _hero.global_position
		if _verbose and t % 150 == 0:
			print("   t=%.1fs %s %s arête=%s" % [t / 60.0, _hero.global_position, bot.last_action, bot._edge.get("kind", "-")])
		if still > 60 * 8:
			out = "bloqué en %s" % _hero.global_position
			break
	if out == "" and hurts[0] > 0:
		out = "blessé"
	_bot_active = false
	bot.queue_free()
	await get_tree().physics_frame
	return out


func _replay(sim: ReachSim, from: Vector2i, e: Dictionary, data: HeroData, off: float) -> Vector2:
	_frame = -1
	_hero.velocity = Vector2.ZERO
	_hero.global_position = sim.spots[from]
	var start_x: float = _hero.position.x + off
	var kx := sim.nearest_spot(Vector2(start_x, _hero.position.y))
	if sim.runs.get(kx, -1) == sim.runs.get(from, -2) and kx.y == from.y:
		_hero.global_position.x = start_x
	_intent_plan = []
	for i: int in 4:
		await get_tree().physics_frame
	_hero.velocity.x = float(e["vx0"]) * data.run_speed / sim.run_speed
	_intent_plan = e["moves"]
	_drop = e["drop"]
	_hold = int(e["hold"])
	_frame = 0
	var airborne: bool = false
	var landed: Vector2 = Vector2.INF
	for f: int in 120:
		await get_tree().physics_frame
		if not _hero.is_on_floor():
			airborne = true
		elif airborne or (f > 3 and e["kind"] != &"jump" and not _drop and _hero.global_position.y > sim.spots[from].y + 1.0):
			landed = _hero.global_position
			break
	_frame = -1
	for i2: int in 3:
		await get_tree().physics_frame  # se poser franchement avant la reprise
	if landed != Vector2.INF:
		landed = _hero.global_position
	return landed


func _physics_process(_delta: float) -> void:
	if _hero == null or not is_instance_valid(_hero):
		return
	if _frame < 0:
		if not _bot_active:
			_hero.intent.move = 0.0
			_hero.intent.jump_held = false
		return
	var move: float = 0.0
	for m: Array in _intent_plan:
		if int(m[0]) <= _frame:
			move = float(m[1])
	var it := _hero.intent
	it.move = move
	it.jump_pressed = _frame == 0 and (_hold > 0 or _drop)
	it.jump_held = _frame < _hold
	it.aim = Vector2(0, 1) if _drop and _frame == 0 else Vector2.ZERO
	_frame += 1
