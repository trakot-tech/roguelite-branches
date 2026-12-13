extends RefCounted
## P04 · B05 (essai, interrupteur EnemyTactics.pressure_pilot) : les bêtes pilotes (rat géant, loup,
## sanglier) attendent leur tour comme les grunts. Mesures image par image à 60 Hz, sur l'état réel :
## (i) au moins 21 images entre deux débuts de coup sur un même héros ; (ii) une annonce jamais plus
## courte que prévu ; (iii) une annonce jamais annulée ; (iv) aucune bête n'attend plus de 150 images ;
## (v) au plus un coup en cours sur chaque héros à chaque image ; (vi) chaque ennemi finit par attaquer.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const FRAMES: int = 600
const MIN_GAP: int = 21
const MAX_WAIT: int = 150
## [D] 11/12 Conseil : la récupération d'une bête pilote libère la file ; on mesure préparation + coup.
const BUSY := [Enemy.Phase.WINDUP, Enemy.Phase.ACTIVE]

var t: Node


func run(runner: Node) -> void:
	t = runner
	if OS.get_cmdline_user_args().has("--cb23-same-side-only"):
		var previous := EnemyTactics.pressure_pilot
		EnemyTactics.pressure_pilot = true
		for terrain: String in ["mur", "vide"]:
			await _check_same_side(terrain)
		EnemyTactics.pressure_pilot = previous
		return
	if OS.get_cmdline_user_args().has("--cb21-b2-only"):
		await _check_b2()
		return
	if OS.get_cmdline_user_args().has("--cb19-duo-diag"):
		var duo_diag := await _bench([&"loup", &"loup", &"sanglier"], true, true, 120.0)
		_check(&"duo diag", duo_diag)
		_check_announced_target(duo_diag)
		return
	var before: bool = EnemyTactics.pressure_pilot
	var off: Dictionary = await _bench([&"loup", &"loup", &"rat_geant"], false, false)
	print("B05TRACE coupé ", JSON.stringify(off))
	t.check(off["max_wait"] == 0,
		"B05 · interrupteur coupé : aucune bête ne passe par la file d'attente (jeu actuel)")
	var loup := Bestiary.create(&"loup")
	var patriarche := Bestiary.create(&"patriarche")
	var araignee := Bestiary.create(&"araignee")
	EnemyTactics.pressure_pilot = true
	t.check(EnemyTactics.is_pilot(loup) and not EnemyTactics.is_pilot(patriarche) and not EnemyTactics.is_pilot(araignee),
		"B05 · le loup suit le tour de rôle ; le Patriarche (mini-chef) et les espèces hors liste jamais")
	EnemyTactics.pressure_pilot = before
	for b: Beast in [loup, patriarche, araignee]:
		b.free()
	_check(&"Crêtes, 2 loups + rat", await _bench([&"loup", &"loup", &"rat_geant"], false, true))
	_check(&"Puits, 3 rats", await _bench([&"rat_geant", &"rat_geant", &"rat_geant"], false, true))
	var foret: Dictionary = await _bench([&"sanglier", &"loup", &"loup"], false, true)
	_check(&"Forêt, sanglier + 2 loups", foret)
	_check(&"grunt + loup", await _bench([&"grunt", &"loup"], false, true))
	_check(&"à deux, côte à côte", await _bench([&"loup", &"loup", &"sanglier"], true, true))
	# M06 : tenaille mesurée là où une bête attend vraiment plus de 90 images (Forêt, sol libre, un héros).
	# Relecture GPT de Bobby (11/12) : le test exige au moins 60 images mesurées, sinon il ne prouve rien.
	print("M06TRACE tenaille ", JSON.stringify(foret))
	if Beast.PRESSURE_PINCER:
		t.check(foret["pinch_frames"] >= 60 and foret["pinch_opposite"] * 10 >= foret["pinch_frames"] * 7,
			"M06 · tenaille : après 90 images d'attente, la bête en file est du côté opposé à celle qui frappe (%d sur %d images ; 60 images au moins, 70 %% demandés)" % [foret["pinch_opposite"], foret["pinch_frames"]])
	var loaded := await _bench([&"sanglier", &"loup", &"loup", &"rat_geant", &"loup"], false, true, 16.0, 1100)
	print("CB19CAP ", JSON.stringify(loaded))
	t.check(loaded["max_wait"] == MAX_WAIT and loaded["actual_wait"] >= MAX_WAIT
		and loaded["capped_beasts"] > 0 and loaded["capped_attacked"] == loaded["capped_beasts"]
		and loaded["max_busy"] <= 1 and loaded["attackers"] == loaded["enemies"],
		"CB19 · saturation réelle observée, sans monopole ni attaque concurrente")
	await _check_b2()
	await _check_pressure_scope()
	# Héros écartés de 80, 120 et 200 px (pas de tenaille exigée : l'autre héros peut occuper le côté opposé).
	for gap: float in [80.0, 120.0, 200.0]:
		var measured := await _bench([&"loup", &"loup", &"sanglier"], true, true, gap)
		_check(StringName("à deux, écartés de %d px" % int(gap)), measured)
		if gap == 120.0:
			_check_announced_target(measured)


func _check_announced_target(r: Dictionary) -> void:
	t.check(r["charge_closer_peer"] > 0 and r["charge_target_drift"] == 0,
		"B2 · duo 120 : la charge conserve cible et axe annoncés quand l'autre héros devient le plus proche")


func _check(label: StringName, r: Dictionary) -> void:
	print("B05TRACE ", label, " ", JSON.stringify(r))
	t.check(r["attackers"] == r["enemies"],
		"B05 · %s : chaque ennemi finit par attaquer (%d sur %d, %d coups)" % [label, r["attackers"], r["enemies"], r["starts"]])
	t.check(r["min_gap"] >= MIN_GAP,
		"B05 · %s : au moins %d images entre deux coups sur un même héros (%d)" % [label, MIN_GAP, r["min_gap"]])
	t.check(r["short_windups"] == 0 and r["cancelled"] == 0,
		"B05 · %s : aucune annonce raccourcie ni annulée (%d, %d)" % [label, r["short_windups"], r["cancelled"]])
	t.check(r["max_wait"] <= MAX_WAIT,
		"B05 · %s : compteur moteur plafonné à %d images (%d), attente réelle observée %d" %
		[label, MAX_WAIT, r["max_wait"], r["actual_wait"]])
	t.check(r["max_busy"] <= 1,
		"B05 · %s : au plus un coup en cours sur chaque héros à chaque image (%d)" % [label, r["max_busy"]])
	if not Beast.PRESSURE_PINCER:
		return
	t.check(r["in_reach"] == 0 and r["other_reach"] == 0,
		"M06 · %s : en file, jamais à portée de son propre coup, ni de l'autre héros (%d, %d images)" % [label, r["in_reach"], r["other_reach"]])
	t.check(r["still_windows"] == 0,
		"M06 · %s : en file, la bête bouge d'au moins 6 px par seconde d'attente (%d secondes immobiles)" % [label, r["still_windows"]])
	t.check(r["cross_starts"] == 0,
		"M06 · %s : aucune annonce pendant un changement de côté (%d)" % [label, r["cross_starts"]])


## Banc plat : un héros passif (ou deux, côte à côte) et des ennemis autour. L'interrupteur n'est
## allumé que pendant ce banc, puis remis à sa valeur.
func _bench(kinds: Array[StringName], duo: bool, pilot: bool, duo_gap: float = 16.0, frame_count: int = FRAMES) -> Dictionary:
	var before: bool = EnemyTactics.pressure_pilot
	EnemyTactics.pressure_pilot = pilot
	var world: Node2D = t._make_world()
	var heroes: Array[Hero] = [t._spawn_hero(world, SABREUR, 400.0)]
	if duo:
		heroes.append(t._spawn_hero(world, MAGE, 400.0 + duo_gap))
	for h: Hero in heroes:
		h.health.max_hp = 100000
		h.health.reset()
	var enemies: Array[Enemy] = []
	var xs: Array[float] = [460.0, 340.0, 480.0, 320.0, 500.0]
	for i: int in kinds.size():
		var e: Enemy = GRUNT_SCENE.instantiate() if kinds[i] == &"grunt" else Bestiary.create(kinds[i])
		e.position = Vector2(xs[i], t.FLOOR_Y)
		world.add_child(e)
		enemies.append(e)
	await t._frames(2)
	var last: Dictionary = {}
	var windup_frames: Dictionary = {}
	var windup_need: Dictionary = {}
	var last_context: Dictionary = {}
	var last_start: Dictionary = {}  # héros -> image du dernier début de coup qui le concernait
	var who: Dictionary = {}
	var r := {"enemies": enemies.size(), "starts": 0, "attackers": 0, "min_gap": 9999, "short_windups": 0,
		"cancelled": 0, "max_wait": 0, "max_busy": 0,
		# M06 : en file, jamais dans sa propre portée ; bouge vraiment ; tenaille ; aucune annonce en traversée.
		"in_reach": 0, "still_windows": 0, "pinch_frames": 0, "pinch_opposite": 0, "cross_starts": 0, "other_reach": 0, "diag": 0}
	var wait_xs: Dictionary = {}  # bête -> positions x des images d'attente consécutives
	var crossing_before: Dictionary = {}
	var announced_charges: Dictionary = {}
	r["charge_closer_peer"] = 0
	r["charge_target_drift"] = 0
	var queue_start: Dictionary = {}
	var capped: Dictionary = {}
	var capped_then_attacked: Dictionary = {}
	r["actual_wait"] = 0
	for frame: int in frame_count:
		await t.get_tree().physics_frame
		for h: Hero in heroes:
			h.health.reset()
			var busy: int = _busy_on(h, enemies)
			r["max_busy"] = maxi(r["max_busy"], busy)
			if pilot and busy >= 2 and int(r["diag"]) < 30:
				r["diag"] += 1
				_diag_busy(frame, h, heroes, enemies)
		for e: Enemy in enemies:
			if not is_instance_valid(e) or not e.is_alive():
				continue
			var id: int = e.get_instance_id()
			var p: int = e.phase
			var was: int = last.get(id, Enemy.Phase.IDLE)
			if p == Enemy.Phase.WINDUP and was != Enemy.Phase.WINDUP:
				windup_frames[id] = 0
				windup_need[id] = int(round(e.current.windup * 60.0)) - 1
				announced_charges.erase(id)
				if e is Sanglier and e.current.id == &"sanglier_charge":
					announced_charges[id] = [e.target, (e as Sanglier).aim_point]
			if p == Enemy.Phase.WINDUP:
				windup_frames[id] = int(windup_frames.get(id, 0)) + 1
			if was == Enemy.Phase.WINDUP and p == Enemy.Phase.ACTIVE:
				if int(windup_frames.get(id, 0)) < int(windup_need.get(id, 0)):
					r["short_windups"] += 1
				r["starts"] += 1
				who[id] = true
				if announced_charges.has(id):
					var charge: Array = announced_charges[id]
					var aimed: Hero = charge[0]
					if is_instance_valid(aimed):
						for other: Hero in heroes:
							if other != aimed and e.global_position.distance_squared_to(other.global_position) \
									< e.global_position.distance_squared_to(aimed.global_position):
								r["charge_closer_peer"] += 1
						if e.target != aimed or (e as Sanglier).aim_point != charge[1]:
							r["charge_target_drift"] += 1
				if capped.has(id):
					capped_then_attacked[id] = true
				for h: Hero in _concerned(e, heroes):
					var context := [frame, (e as Beast).species if e is Beast else &"grunt", e.get_instance_id(),
						e.current.id, heroes.find(e.target), e.global_position.x, h.global_position]
					if last_start.has(h):
						var gap := frame - int(last_start[h])
						if gap < MIN_GAP and pilot:
							print("CB19GAP ", last_context.get(h, []), " -> ", context, " slot=", heroes.find(h))
						r["min_gap"] = mini(r["min_gap"], gap)
					last_start[h] = frame
					last_context[h] = context
			elif was == Enemy.Phase.WINDUP and p != Enemy.Phase.WINDUP:
				r["cancelled"] += 1  # personne ne pare ni n'étourdit ici : une annonce ne doit jamais tomber
			if p == Enemy.Phase.WINDUP and was != Enemy.Phase.WINDUP:
				if OS.get_cmdline_user_args().has("--cb19-duo-diag"):
					print("CB19WIND ", [frame, (e as Beast).species, id, e.current.id, heroes.find(e.target),
						e.global_position, heroes.map(func(h: Hero) -> Vector2: return h.global_position)])
				if bool(crossing_before.get(id, false)):
					r["cross_starts"] += 1
				if e.target is Node2D:
					e.set_meta(&"m06_side", signf(e.global_position.x - (e.target as Node2D).global_position.x))
			last[id] = p
			if e is Beast:
				var waited: int = int(round((e as Beast).pressure_wait * 60.0))
				if waited == 140 and int(r.get("diag_wait", 0)) < 6:
					# Relevé : de quoi est faite une longue attente (qui frappe, qui attend, qui traverse).
					r["diag_wait"] = int(r.get("diag_wait", 0)) + 1
					var others: Array[String] = []
					for o: Enemy in enemies:
						if is_instance_valid(o) and o != e and o is Beast:
							var ob := o as Beast
							others.append("%s ph=%d att=%.2f trav=%s dx=%.0f" % [ob.species, ob.phase, ob.pressure_wait, ob.pinch_crossing,
								ob.global_position.x - (ob.target as Node2D).global_position.x if ob.target is Node2D else 0.0])
					print("B05DIAG attente ", (e as Beast).species, " libre=%s trav=%s | %s" % [EnemyTactics.turn_free(e as Beast),
						(e as Beast).pinch_crossing, " ; ".join(others)])
				r["max_wait"] = maxi(r["max_wait"], waited)
				# Horloge observée indépendante du compteur affiché ; on ne
				# fait pas annoncer un coup hors de portée ou pendant un autre.
				if waited > 0 and p == Enemy.Phase.IDLE and e.target is Hero and not EnemyTactics.turn_free(e as Beast):
					if not queue_start.has(id):
						queue_start[id] = frame
					r["actual_wait"] = maxi(r["actual_wait"], frame - int(queue_start[id]) + 1)
				else:
					queue_start.erase(id)
				if waited >= MAX_WAIT:
					capped[id] = true
				_queue_metrics(e as Beast, heroes, enemies, r, wait_xs)
				crossing_before[id] = (e as Beast).pinch_crossing
	r["attackers"] = who.size()
	r["capped_beasts"] = capped.size()
	r["capped_attacked"] = capped_then_attacked.size()
	await t._cleanup(world)
	EnemyTactics.pressure_pilot = before
	return r


## M06 : mesures d'une bête en file (elle attend son tour, aucun coup en cours).
func _queue_metrics(b: Beast, heroes: Array[Hero], enemies: Array[Enemy], r: Dictionary, wait_xs: Dictionary) -> void:
	var id: int = b.get_instance_id()
	# En file = vraiment bloquée par le tour de rôle (une fois son tour venu, elle s'approche pour frapper).
	var queued: bool = b.pressure_wait > 0.0 and b.phase == Enemy.Phase.IDLE and b.target is Hero and not EnemyTactics.turn_free(b)
	if not queued:
		wait_xs.erase(id)
		return
	var hero := b.target as Hero
	# Une demi-seconde [T] pour s'écarter : elle entre souvent en file juste après son propre coup, au contact.
	# Relevé du 11/12 : les bêtes vues « à portée » la traversaient à pleine vitesse (sortie de bond, héros projeté).
	# On ne compte que celles qui s'y tiennent : bête et héros presque immobiles.
	var parked: bool = absf(b.velocity.x) < 30.0 and absf(hero.velocity.x) < 30.0
	if parked and b.pressure_wait >= 0.5 and absf(b.global_position.x - hero.global_position.x) < b._pinch_reach() and not b.pinch_crossing:
		r["in_reach"] += 1
		if int(r.get("diag_reach", 0)) < 20:
			r["diag_reach"] = int(r.get("diag_reach", 0)) + 1
			r["diag"] += 1
			print("M06DIAG portée ", b.species, " dx=%.1f vx=%.1f attente=%.2f côté=%s ok=%s depuis=%s traversée=%s dist=%.0f portée=%.0f héros_vx=%.1f sol=%s" % [
				b.global_position.x - hero.global_position.x, b.velocity.x, b.pressure_wait, b._pinch_side, b._pinch_ok,
				b._pinch_from, b.pinch_crossing, b._pinch_distance(), b._pinch_reach(), hero.velocity.x, b.is_on_floor()])
	for h: Hero in heroes:
		if h != hero and parked and b.pressure_wait >= 0.5 and absf(b.global_position.x - h.global_position.x) < b._pinch_reach() and not b.pinch_crossing:
			r["other_reach"] += 1
	var xs: Array = wait_xs.get(id, [])
	xs.append(b.global_position.x)
	if xs.size() >= 60:
		if float(xs.max()) - float(xs.min()) < 6.0:
			r["still_windows"] += 1
		xs.clear()
	wait_xs[id] = xs
	# Tenaille : après 90 images d'attente, côté opposé à la bête qui frappe le même héros.
	if b.pressure_wait * 60.0 >= 90.0:
		for e: Enemy in enemies:
			if is_instance_valid(e) and e != b and e.target == hero and (e.phase == Enemy.Phase.WINDUP or e.phase == Enemy.Phase.ACTIVE):
				r["pinch_frames"] += 1
				# Côté de l'allié au début de sa préparation (la charge du sanglier traverse le héros).
				var ally_side: float = float(e.get_meta(&"m06_side", signf(e.global_position.x - hero.global_position.x)))
				if signf(b.global_position.x - hero.global_position.x) != ally_side:
					r["pinch_opposite"] += 1
				elif int(r["diag"]) < 10:
					r["diag"] += 1
					print("M06DIAG tenaille_ratée ", b.species, " dx=%.1f vx=%.1f côté=%s ok=%s traversée=%s allié=%s allié_dx=%.1f côté_allié=%s" % [
						b.global_position.x - hero.global_position.x, b.velocity.x, b._pinch_side, b._pinch_ok, b.pinch_crossing,
						(e as Beast).species if e is Beast else &"?", e.global_position.x - hero.global_position.x, ally_side])
				break


## Relevé : quels coups concernent ce héros en même temps (pour comprendre un « 2 coups à la fois »).
func _diag_busy(frame: int, h: Hero, heroes: Array[Hero], enemies: Array[Enemy]) -> void:
	var parts: Array[String] = []
	for e: Enemy in enemies:
		if not is_instance_valid(e) or not e.is_alive() or e.current == null or not BUSY.has(e.phase):
			continue
		if e.target == h or _covers(e, h):
			parts.append("%s %s phase=%d x=%.0f cible=J%d couvre=%s" % [(e as Beast).species if e is Beast else &"grunt",
				e.current.id, e.phase, e.global_position.x, heroes.find(e.target) + 1, _covers(e, h)])
	print("M06DIAG 2coups image=%d héros J%d x=%.0f autres=%s : %s" % [frame, heroes.find(h) + 1, h.global_position.x,
		heroes.map(func(o: Hero) -> int: return roundi(o.global_position.x)), " | ".join(parts)])


## Héros concernés par le coup : celui que l'ennemi vise et ceux que sa zone couvre.
func _concerned(e: Enemy, heroes: Array[Hero]) -> Array[Hero]:
	var out: Array[Hero] = []
	for h: Hero in heroes:
		if e.target == h or _covers(e, h):
			out.append(h)
	return out


## Ennemis dont un coup (préparation, coup, récupération) concerne ce héros, mesuré sur leur état réel.
func _busy_on(h: Hero, enemies: Array[Enemy]) -> int:
	var n: int = 0
	for e: Enemy in enemies:
		if not is_instance_valid(e) or not e.is_alive() or e.current == null or not BUSY.has(e.phase):
			continue
		if e.target == h or _covers(e, h):
			n += 1
	return n


func _body(h: Hero) -> Rect2:
	return Rect2(h.global_position + Vector2(-8, -30), Vector2(16, 30))


func _covers(e: Enemy, h: Hero) -> bool:
	for r: Variant in e.telegraph_rects():
		if r is Rect2 and (r as Rect2).grow(4.0).intersects(_body(h)):
			return true
	return false


## B2 : vrai combat des bêtes, sans appeler start_attack ni régler phase/_rest.
func _check_b2() -> void:
	var previous := EnemyTactics.pressure_pilot
	EnemyTactics.pressure_pilot = true
	for terrain: String in ["plat", "mur", "vide"]:
		var r := await _b2_bench(terrain)
		print("CB21B2 ", terrain, " ", JSON.stringify(r))
		t.check(r["fixture_ok"],
			"B2 · %s : départs opposés sur sol libre et géométrie contraignante vérifiée" % terrain)
		t.check(r["pairs"].size() >= 2 and r["min_notice"] >= MIN_GAP and r["min_hit"] >= MIN_GAP,
			"B2 · %s : au moins 2 paires en tenaille réelle, contact → annonce ≥ %d images (%d paires, min %d)"
			% [terrain, MIN_GAP, r["pairs"].size(), r["min_notice"]])
		if terrain != "plat":
			await _check_same_side(terrain)
	EnemyTactics.pressure_pilot = previous


func _check_same_side(terrain: String) -> void:
	var control := await _b2_bench(terrain, false)
	print("CB21B2TEMOIN ", terrain, " ", JSON.stringify(control))
	t.check(control["fixture_ok"] and control["paires_independantes_cote"] >= 2
		and control["min_notice_tous"] >= MIN_GAP and control["min_hit_tous"] >= MIN_GAP,
		"B2 · %s : contrôle historique même côté, distinct de la preuve de tenaille" % terrain)
	# Même départ ne suffit pas : dans le témoin historique les rats peuvent traverser.
	# Ici une séparation physique bloque uniquement les rats du côté gauche du héros.
	var locked := await _b2_bench(terrain, false, true)
	print("CB23B2MEMECOTE ", terrain, " ", JSON.stringify(locked))
	t.check(locked["fixture_ok"] and locked["paires_independantes_cote"] >= 2 and locked["passages_cote_droit"] == 0
		and locked["pairs"].is_empty() and locked["rejets_cote_ou_traversee"] == locked["paires_independantes_cote"]
		and locked["min_hit_tous"] >= MIN_GAP,
		"CB23 B05 · %s : %d paires de contacts réels du même côté, zéro tenaille, écart minimal %d images"
		% [terrain, locked["paires_independantes_cote"], locked["min_hit_tous"]])


func _b2_bench(terrain: String, opposed: bool = true, lock_side: bool = false) -> Dictionary:
	const ANCHOR := 400.0
	var limit_x: float = 430.0 if opposed else (435.0 if terrain == "mur" else 424.0)
	var world: Node2D = t._make_world()
	var wall_rect := Rect2()
	if terrain == "mur":
		var wall := StaticBody2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(30, 180)
		var collision := CollisionShape2D.new()
		collision.shape = shape
		wall.position = Vector2(limit_x + shape.size.x / 2.0, t.FLOOR_Y - 90)
		wall_rect = Rect2(wall.position - shape.size / 2.0, shape.size)
		wall.add_child(collision)
		world.add_child(wall)
	elif terrain == "vide":
		var floor_body := world.get_child(0) as StaticBody2D
		var floor_shape: RectangleShape2D = (floor_body.get_child(0) as CollisionShape2D).shape
		floor_body.position.x = 0.0
		floor_shape.size.x = limit_x * 2.0
	var h: Hero = t._spawn_hero(world, SABREUR, ANCHOR)
	var partition: StaticBody2D
	if lock_side:
		partition = StaticBody2D.new()
		var shape := RectangleShape2D.new()
		shape.size = Vector2(4, 140)
		var collision := CollisionShape2D.new()
		collision.shape = shape
		partition.position = Vector2(ANCHOR + 6.0, t.FLOOR_Y - 70)
		partition.add_child(collision)
		world.add_child(partition)
		h.add_collision_exception_with(partition)
	h.health.max_hp = 100000
	h.health.reset()
	var enemies: Array[Beast] = []
	var starts: Array[float] = [384.0, 416.0 if opposed else 359.0]
	for x: float in starts:
		var b := Bestiary.create(&"rat_geant")
		b.position = Vector2(x, t.FLOOR_Y)
		world.add_child(b)
		enemies.append(b)
	var starts_ok := enemies[0].body_rect().end.x < ANCHOR and (enemies[1].body_rect().position.x > ANCHOR
		if opposed else enemies[1].body_rect().end.x < ANCHOR)
	for b: Beast in enemies:
		if terrain == "mur":
			starts_ok = starts_ok and not wall_rect.intersects(b.body_rect())
		elif terrain == "vide":
			starts_ok = starts_ok and b.body_rect().end.x < limit_x
	var blocked: bool = terrain == "plat"
	var spawn_support := false
	var throat_pixels: float = enemies[1]._pinch_distance()
	var states: Dictionary = {}
	var crossing: Dictionary = {}
	var windups: Dictionary = {}
	var paired_windups: Dictionary = {}
	var last_contact: Dictionary = {}
	var already_hit: Dictionary = {}
	var r := {"min_notice": 9999, "min_hit": 9999, "pairs": [], "contacts": 0, "annonces": 0,
		"rejets_cote_ou_traversee": 0, "fixture_ok": false, "x_depart": [starts[0], ANCHOR, starts[1]],
		"paires_independantes_cote": 0, "min_notice_tous": 9999, "min_hit_tous": 9999,
		"passages_cote_droit": 0,
		"x_limite_droite": limit_x if terrain != "plat" else null, "x_file_nominale": ANCHOR + throat_pixels}
	for frame: int in 420:
		await t.get_tree().physics_frame
		if frame == 0:
			# Les rayons interrogent cette fois le vrai World2D, décor déjà synchronisé.
			spawn_support = _b2_floor(world, starts[0]) and _b2_floor(world, ANCHOR) and _b2_floor(world, starts[1])
			if terrain == "mur":
				var start := Vector2(416.0, t.FLOOR_Y - 6.0)
				var end := Vector2(ANCHOR + throat_pixels, start.y)
				var q := PhysicsRayQueryParameters2D.create(start, end, Combat.WORLD_MASK)
				blocked = not world.get_world_2d().direct_space_state.intersect_ray(q).is_empty()
			elif terrain == "vide":
				blocked = not _b2_floor(world, ANCHOR + throat_pixels)
		# Le personnage peut encaisser de vrais coups. Le maintien de l'ancrage se
		# fait par les intentions réelles, sans repositionner ni figer un acteur.
		h.intent.move = clampf((ANCHOR - h.global_position.x) / 8.0, -1.0, 1.0)
		for index: int in enemies.size():
			var b := enemies[index]
			var other := enemies[1 - index]
			if lock_side and b.global_position.x >= h.global_position.x:
				r["passages_cote_droit"] += 1
			var before: int = states.get(b, Enemy.Phase.IDLE)
			var before_crossing: bool = crossing.get(b, false)
			if before != Enemy.Phase.WINDUP and b.phase == Enemy.Phase.WINDUP:
				windups.erase(b)
				paired_windups.erase(b)
				already_hit.erase(b)
				if b.target == h and not b.telegraph_rects().is_empty():
					r["annonces"] += 1
					var wind := _b2_mark(frame, index, h, b, other, before_crossing)
					windups[b] = wind
					if not last_contact.is_empty() and last_contact["rat"] != index:
						paired_windups[b] = last_contact
			# _hit_targets n'est rempli que si le héros a accepté de vrais dégâts.
			# Ce n'est pas le premier pas ACTIVE ni une intersection théorique.
			var can_have_hit := b.phase == Enemy.Phase.ACTIVE or (before == Enemy.Phase.ACTIVE and b.phase == Enemy.Phase.RECOVERY)
			if can_have_hit and b._hit_targets.has(h) and windups.has(b) and not already_hit.has(b):
				already_hit[b] = true
				r["contacts"] += 1
				var hit := _b2_mark(frame, index, h, b, other, before_crossing)
				var wind: Dictionary = windups[b]
				hit["propre_annonce"] = wind
				var first: Dictionary = paired_windups.get(b, {})
				if not first.is_empty() and first == last_contact:
					var gap: int = int(wind["image"]) - int(first["image"])
					var impact_gap: int = int(hit["image"]) - int(first["image"])
					r["paires_independantes_cote"] += 1
					r["min_notice_tous"] = mini(r["min_notice_tous"], gap)
					r["min_hit_tous"] = mini(r["min_hit_tous"], impact_gap)
					var first_wind: Dictionary = first["propre_annonce"]
					var is_pinch: bool = _b2_on_opposite_sides(first) and _b2_on_opposite_sides(wind) \
						and _b2_on_opposite_sides(hit) and first["cote"] == first_wind["cote"] \
						and first["cote"] == -wind["cote"] and wind["cote"] == hit["cote"]
					if is_pinch:
						r["min_notice"] = mini(r["min_notice"], gap)
						r["min_hit"] = mini(r["min_hit"], impact_gap)
						r["pairs"].append({"contact_a": first, "annonce_b": wind, "contact_b": hit,
							"repli_avant_annonce": gap, "contacts_ecart": impact_gap})
					else:
						r["rejets_cote_ou_traversee"] += 1
				last_contact = hit
			states[b] = b.phase
			crossing[b] = b.pinch_crossing
	r["fixture_ok"] = starts_ok and spawn_support and blocked
	await t._cleanup(world)
	return r


func _b2_floor(world: Node2D, x: float) -> bool:
	var start := Vector2(x, t.FLOOR_Y - 8.0)
	var end := start + Vector2(0, 20.0)
	var q := PhysicsRayQueryParameters2D.create(start, end, Combat.WORLD_MASK)
	return not world.get_world_2d().direct_space_state.intersect_ray(q).is_empty()


func _b2_mark(frame: int, index: int, h: Hero, b: Beast, other: Beast, before_crossing: bool) -> Dictionary:
	return {"image": frame, "rat": index, "x": b.global_position.x, "y": b.global_position.y,
		"x_hero": h.global_position.x, "y_hero": h.global_position.y, "x_autre": other.global_position.x,
		"cote": signf(b.global_position.x - h.global_position.x),
		"cote_autre": signf(other.global_position.x - h.global_position.x),
		"sol": b.is_on_floor(), "sol_autre": other.is_on_floor(),
		"traverse": b.pinch_crossing, "traversait": before_crossing, "autre_traverse": other.pinch_crossing}


func _b2_on_opposite_sides(mark: Dictionary) -> bool:
	return mark["cote"] * mark["cote_autre"] == -1 and mark["sol"] and mark["sol_autre"] \
		and not mark["traverse"] and not mark["traversait"]


## Garde indépendante par héros et monde ; égalité à 150 n'abandonne pas
## la priorité de l'ennemi entré dans la file le premier.
func _check_pressure_scope() -> void:
	var previous := EnemyTactics.pressure_pilot
	EnemyTactics.pressure_pilot = true
	var parent := Node2D.new()
	t.add_child(parent)
	var worlds: Array[SubViewport] = []
	for i: int in 2:
		var viewport := SubViewport.new()
		viewport.world_2d = World2D.new()
		parent.add_child(viewport)
		worlds.append(viewport)
	var w0 := Node2D.new()
	var w1 := Node2D.new()
	worlds[0].add_child(w0)
	worlds[1].add_child(w1)
	# Les tickets ne représentent des candidats mutuellement prioritaires
	# que si eux-mêmes sont sur un vrai sol et à portée de leur morsure.
	var floor := StaticBody2D.new()
	var floor_collision := CollisionShape2D.new()
	var floor_shape := RectangleShape2D.new()
	floor_shape.size = Vector2(640.0, 40.0)
	floor_collision.shape = floor_shape
	floor.add_child(floor_collision)
	floor.position = Vector2(400.0, t.FLOOR_Y + 20.0)
	w0.add_child(floor)
	var j1: Hero = t._spawn_hero(w0, SABREUR, 400.0)
	var j2: Hero = t._spawn_hero(w0, MAGE, 545.0)
	j2.player_slot = 2
	var j1_other: Hero = t._spawn_hero(w1, SABREUR)
	var source := Bestiary.create(&"rat_geant")
	var older := Bestiary.create(&"rat_geant")
	var newer := Bestiary.create(&"rat_geant")
	var foreign := Bestiary.create(&"rat_geant")
	source.position = Vector2(350.0, t.FLOOR_Y)
	older.position = Vector2(386.0, t.FLOOR_Y)
	newer.position = Vector2(414.0, t.FLOOR_Y)
	for b: Beast in [source, newer, older]:
		w0.add_child(b)
		b.set_physics_process(false) # on n'exécute pas son IA pendant la vérification des tickets
	foreign.process_mode = Node.PROCESS_MODE_DISABLED
	w1.add_child(foreign)
	await t._frames(3)
	for b: Beast in [older, newer]:
		b.velocity = Vector2.DOWN * 60.0
		b.move_and_slide() # collision de sol réelle, sans appeler ni forcer une attaque
		b.velocity = Vector2.ZERO
	t.check(older.is_on_floor() and newer.is_on_floor()
		and absf(older.global_position.x - j1.global_position.x) <= 18.0
		and absf(newer.global_position.x - j1.global_position.x) <= 18.0,
		"B2 · contrôle FIFO : les deux rats sont réellement au sol et à portée")
	older.target = j1
	newer.target = j1
	source.target = j1
	for b: Beast in [older, newer]:
		b.pressure_wait_frames = EnemyTactics.PRESSURE_MAX_WAIT_FRAMES
	older.pressure_queue_since = 1
	newer.pressure_queue_since = 2
	var old_ticket_first := EnemyTactics.turn_free(older) and not EnemyTactics.turn_free(newer)
	EnemyTactics.note_pressure_contact(source, j1)
	var spec: AttackSpec = older.attacks()[0]
	t.check(old_ticket_first and not EnemyTactics.may_start_beast(older, spec)
		and not EnemyTactics.pressure_riposte_pending(j2, older)
		and not EnemyTactics.pressure_riposte_pending(j1_other, foreign)
		and not EnemyTactics.pressure_riposte_pending(j1, foreign),
		"B2 · priorité à 150 préservée, le délai bloque même l'ancien ticket et reste local au héros/monde")
	await t._frames(20)
	t.check(not EnemyTactics.may_start_beast(older, spec), "B2 · refus jusqu'à coup + 20, même avec compteur déjà au plafond")
	await t._frames(1)
	t.check(EnemyTactics.may_start_beast(older, spec) and not EnemyTactics.may_start_beast(newer, spec),
		"B2 · coup + 21 : ancien ticket servi, sans monopolisation ni saut de file")
	await t._cleanup(parent)
	EnemyTactics.pressure_pilot = previous
