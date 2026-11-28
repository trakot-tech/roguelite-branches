extends Node
## J8 : le validateur simule-t-il FIDÈLEMENT la physique réelle ? Pour des secteurs générés, on
## reconstruit les collisions exactement comme le jeu (rectangles fusionnés, planches traversables),
## on place un VRAI héros (Sabreur puis Mage) sur l'appui de départ de chaque mouvement du chemin
## principal (et d'un échantillon d'autres), on rejoue les mêmes entrées image par image, et on
## compare l'appui d'arrivée réel à celui prévu.
## godot --headless --path . --fixed-fps 60 res://tests/j8_physics_check.tscn -- [--seeds=1000,1001] [--sample=60]

const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const DATA: Dictionary = {&"sabreur": preload("res://data/heroes/sabreur.tres"), &"mage": preload("res://data/heroes/mage.tres")}

var seeds: Array[int] = [1000, 1001]
var sample: int = 60
var _intent_plan: Array = []
var _frame: int = 0
var _hero: Hero
var _drop: bool = false


func _ready() -> void:
	process_physics_priority = Combat.PRIORITY_BOT
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--seeds="):
			seeds.clear()
			for s: String in a.substr(8).split(","):
				seeds.append(int(s))
		elif a.begins_with("--sample="):
			sample = int(a.substr(9))
	var total: Dictionary = {}
	var agree: Dictionary = {}
	var bad: Array[String] = []
	for id: StringName in [&"a1", &"b1"]:
		var gen := SectorGenerator.new(SectorPlans.PLANS[id])
		for s: int in seeds:
			var res := gen.generate(s)
			if not res["ok"]:
				print("%s graine %d : génération INVALIDE" % [id, s])
				_invalid += 1
				continue
			var grid: TerrainGrid = res["grid"]
			var v: SectorValidator = res["validator"]
			var level := _build_collisions(grid)
			var moves := _pick_moves(v, s)
			for hero_id: StringName in DATA:
				var key: String = "%s/%s" % [id, hero_id]
				var to_exit := v.sim.can_reach(v.exit_key)
				for mv: Array in moves:
					var part: String = mv[3]
					_tot[part] = int(_tot.get(part, 0)) + 1
					var from: Vector2i = mv[0]
					var e: Dictionary = mv[1]
					var ok: bool = await _replay(v, from, e, DATA[hero_id], mv[2])
					total[key] = int(total.get(key, 0)) + 1
					if not ok:
						var k2 := v.sim.nearest_spot(last_landed) if last_landed != Vector2.INF else Vector2i(-1, -1)
						var safe: bool = to_exit.has(k2)
						# Posé avant ou à côté : le but prévu reste-t-il à portée par mouvements tolérants ?
						if safe and v.sim.human_plan(k2, e["to"]) != null:
							part += ", but repris"
						_bad[part + (" sans danger" if safe else " NON CONFIRMÉ")] = int(_bad.get(part + (" sans danger" if safe else " NON CONFIRMÉ"), 0)) + 1
						if part != "échantillon":
							print("DÉTAIL ", key, " déc ", mv[2], " graine ", s, " ", part, " ", e["kind"], " ", v.sim.spots[from], " prévu ", v.sim.spots[e["to"]], " réel ", last_landed, " sortie ", safe)
					if ok:
						agree[key] = int(agree.get(key, 0)) + 1
					elif bad.size() < 30:
						bad.append("%s graine %d : %s %s -> prévu %s, réel %s (%s, vx0 %.0f)" % [key, s, e["kind"], v.sim.spots[from], v.sim.spots[e["to"]], last_landed, e["moves"], e["vx0"]])
			level.queue_free()
			await get_tree().physics_frame
	var all_ok: bool = true
	for key: String in total:
		var pct: float = 100.0 * int(agree.get(key, 0)) / maxf(1.0, float(total[key]))
		print("PHYSIQUE %s : %d/%d mouvements identiques à la simulation (%.1f %%)" % [key, agree.get(key, 0), total[key], pct])
		if pct < 95.0:
			all_ok = false
	for b: String in bad:
		print("  écart : ", b)
	print("CLASSES : rejoués ", _tot, " ; écarts ", _bad)
	# Échec si un mouvement principal ou secondaire finit là d'où son but n'est plus à portée, si un
	# atterrissage est dangereux, si une graine est invalide ou si rien n'a été rejoué.
	for cls: String in _bad:
		if cls.contains("NON CONFIRMÉ") or cls == "principal sans danger" or cls == "secondaire sans danger":
			all_ok = false
	all_ok = all_ok and _invalid == 0 and int(_tot.get("principal", 0)) > 100
	print("PHYSIQUE : ", "OK" if all_ok else "ÉCARTS")
	get_tree().quit(0 if all_ok else 1)


## Mouvements rejoués : TOUT le chemin principal, TOUS les chemins secondaires (aller et retour de
## chaque emplacement), chacun avec départ décalé de -4, 0 et +4 px, plus un échantillon libre.
func _pick_moves(v: SectorValidator, s: int) -> Array:
	var out: Array = []
	var seen: Dictionary = {}
	var plans: Array = [v.main_plan]
	for kind: String in ["grunts", "lanceurs", "trouvailles", "sources"]:
		for p: Vector2 in v.spawns.get(kind, []):
			var k0 := v.sim.nearest_spot(p)
			for pl: Variant in [v.sim.human_plan(v.entry_key, k0), v.sim.human_plan(k0, v.exit_key)]:
				if pl != null:
					plans.append(pl)
	for pi: int in plans.size():
		for st: Dictionary in plans[pi]:
			var id: String = "%s>%s" % [st["from"], st["e"]["to"]]
			if seen.has(id) or st["e"]["kind"] == &"walk":
				continue
			seen[id] = true
			for off: float in [0.0, -4.0, 4.0]:
				out.append([st["from"], st["e"], off, "principal" if pi == 0 else "secondaire"])
	_sampled = 0
	var rng := RandomNumberGenerator.new()
	rng.seed = s
	var keys: Array = v.reachable_set.keys()
	for n: int in sample:
		var k: Vector2i = keys[rng.randi_range(0, keys.size() - 1)]
		var es: Array = v.sim.edges.get(k, [])
		var jumps: Array = es.filter(func(e: Dictionary) -> bool: return e["kind"] != &"walk")
		if not jumps.is_empty():
			out.append([k, jumps[rng.randi_range(0, jumps.size() - 1)], 0.0, "échantillon"])
			_sampled += 1
	return out


func _build_collisions(grid: TerrainGrid) -> Node2D:
	var level := Node2D.new()
	add_child(level)
	for r: Rect2 in grid.merged_rects(TerrainGrid.SOLID):
		level.add_child(_block(r, false))
	# Cadre fermé du secteur, comme SectorBuilder.
	var o := grid.origin
	var sz := grid.size_px()
	for fr: Rect2 in [Rect2(o.x - 64, o.y - 64, 64, sz.y + 128), Rect2(o.x + sz.x, o.y - 64, 64, sz.y + 128), Rect2(o.x, o.y - 64, sz.x, 64), Rect2(o.x, o.y + sz.y, sz.x, 64)]:
		level.add_child(_block(fr, false))
	for r2: Rect2 in grid.one_way_rects():
		level.add_child(_block(r2, true))
	return level


## Même construction que TestArena._add_block.
func _block(rect: Rect2, one_way: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = Combat.PLATFORM_MASK if one_way else Combat.WORLD_MASK
	body.collision_mask = 0
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var col := CollisionShape2D.new()
	col.shape = shape
	col.one_way_collision = one_way
	body.add_child(col)
	return body


func _replay(v: SectorValidator, from: Vector2i, e: Dictionary, data: HeroData, off: float) -> bool:
	_hero = HERO_SCENE.instantiate()
	_hero.data = data
	_hero.use_device_input = false
	_hero.position = v.sim.spots[from]
	var start_x: float = _hero.position.x + off
	var kx := v.sim.nearest_spot(Vector2(start_x, _hero.position.y))
	if v.sim.runs.get(kx, -1) == v.sim.runs.get(from, -2) and kx.y == from.y:
		_hero.position.x = start_x  # départ décalé (reste sur le même appui)
	add_child(_hero)
	# Se poser (is_on_floor) comme un joueur déjà debout.
	_intent_plan = []
	_frame = -1
	for i: int in 4:
		await get_tree().physics_frame
	var speed_ratio: float = data.run_speed / v.sim.run_speed
	_hero.velocity.x = float(e["vx0"]) * speed_ratio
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
		elif airborne or (f > 3 and e["kind"] != &"jump" and not _drop and _hero.global_position.y > v.sim.spots[from].y + 1.0):
			landed = _hero.global_position
			break
	_frame = -1
	var target: Vector2 = v.sim.spots[e["to"]]
	# Contact hors appui connu : stabilisation sans entrée, puis poussée vers la cible (comme un joueur).
	if landed != Vector2.INF and v.sim.nearest_spot(landed).x < 0:
		for i2: int in 30:
			await get_tree().physics_frame
		var settled := _hero.global_position
		_intent_plan = [[0, signf(target.x - settled.x)]]
		_hold = 0
		_drop = false
		_frame = 1
		var pushed := settled
		for i3: int in 40:
			await get_tree().physics_frame
			pushed = _hero.global_position
			if absf(pushed.y - target.y) < 1.5 and absf(pushed.x - target.x) <= 12.0:
				break
		_frame = -1
		print("ANGLE ", v.sim.spots[from], " cible ", target, " contact ", landed, " stabilisé ", settled, " après poussée ", pushed)
		landed = pushed
	_hero.queue_free()
	await get_tree().physics_frame
	last_landed = landed
	if landed == Vector2.INF:
		return false
	# Réussi : posé sur la MÊME bande continue que prévu (où que ce soit dessus).
	return v.sim.runs.get(v.sim.nearest_spot(landed), -1) == v.sim.runs.get(e["to"], -2)


var _invalid: int = 0
var _hold: int = 0
var _sampled: int = 0
var _tot: Dictionary = {}
var _bad: Dictionary = {}
var last_landed: Vector2 = Vector2.INF


func _physics_process(_delta: float) -> void:
	if _hero == null or not is_instance_valid(_hero) or _frame < 0:
		if _hero != null and is_instance_valid(_hero):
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
