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
## [D] 11/12 Conseil : 210 images [T] seulement pour les groupes avec un sanglier (sa charge dure à elle seule ~150 images).
const MAX_WAIT_SANGLIER: int = 210
## [D] 11/12 Conseil : la récupération d'une bête pilote libère la file ; on mesure préparation + coup.
const BUSY := [Enemy.Phase.WINDUP, Enemy.Phase.ACTIVE]

var t: Node


func run(runner: Node) -> void:
	t = runner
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
	_check(&"Forêt, sanglier + 2 loups", foret, MAX_WAIT_SANGLIER)
	_check(&"grunt + loup", await _bench([&"grunt", &"loup"], false, true))
	_check(&"à deux, côte à côte", await _bench([&"loup", &"loup", &"sanglier"], true, true), MAX_WAIT_SANGLIER)
	# M06 : tenaille mesurée là où une bête attend vraiment plus de 90 images (Forêt, sol libre, un héros).
	# Relecture GPT de Bobby (11/12) : le test exige au moins 60 images mesurées, sinon il ne prouve rien.
	print("M06TRACE tenaille ", JSON.stringify(foret))
	if Beast.PRESSURE_PINCER:
		t.check(foret["pinch_frames"] >= 60 and foret["pinch_opposite"] * 10 >= foret["pinch_frames"] * 7,
			"M06 · tenaille : après 90 images d'attente, la bête en file est du côté opposé à celle qui frappe (%d sur %d images ; 60 images au moins, 70 %% demandés)" % [foret["pinch_opposite"], foret["pinch_frames"]])
	# Héros écartés de 80, 120 et 200 px (pas de tenaille exigée : l'autre héros peut occuper le côté opposé).
	for gap: float in [80.0, 120.0, 200.0]:
		_check(StringName("à deux, écartés de %d px" % int(gap)), await _bench([&"loup", &"loup", &"sanglier"], true, true, gap), MAX_WAIT_SANGLIER)


func _check(label: StringName, r: Dictionary, max_wait: int = MAX_WAIT) -> void:
	print("B05TRACE ", label, " ", JSON.stringify(r))
	t.check(r["attackers"] == r["enemies"],
		"B05 · %s : chaque ennemi finit par attaquer (%d sur %d, %d coups)" % [label, r["attackers"], r["enemies"], r["starts"]])
	t.check(r["min_gap"] >= MIN_GAP,
		"B05 · %s : au moins %d images entre deux coups sur un même héros (%d)" % [label, MIN_GAP, r["min_gap"]])
	t.check(r["short_windups"] == 0 and r["cancelled"] == 0,
		"B05 · %s : aucune annonce raccourcie ni annulée (%d, %d)" % [label, r["short_windups"], r["cancelled"]])
	t.check(r["max_wait"] <= max_wait,
		"B05 · %s : aucune bête n'attend son tour plus de %d images (%d)" % [label, max_wait, r["max_wait"]])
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
func _bench(kinds: Array[StringName], duo: bool, pilot: bool, duo_gap: float = 16.0) -> Dictionary:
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
	var xs: Array[float] = [460.0, 340.0, 480.0]
	for i: int in kinds.size():
		var e: Enemy = GRUNT_SCENE.instantiate() if kinds[i] == &"grunt" else Bestiary.create(kinds[i])
		e.position = Vector2(xs[i], t.FLOOR_Y)
		world.add_child(e)
		enemies.append(e)
	await t._frames(2)
	var last: Dictionary = {}
	var windup_frames: Dictionary = {}
	var windup_need: Dictionary = {}
	var last_start: Dictionary = {}  # héros -> image du dernier début de coup qui le concernait
	var who: Dictionary = {}
	var r := {"enemies": enemies.size(), "starts": 0, "attackers": 0, "min_gap": 9999, "short_windups": 0,
		"cancelled": 0, "max_wait": 0, "max_busy": 0,
		# M06 : en file, jamais dans sa propre portée ; bouge vraiment ; tenaille ; aucune annonce en traversée.
		"in_reach": 0, "still_windows": 0, "pinch_frames": 0, "pinch_opposite": 0, "cross_starts": 0, "other_reach": 0, "diag": 0}
	var wait_xs: Dictionary = {}  # bête -> positions x des images d'attente consécutives
	var crossing_before: Dictionary = {}
	for frame: int in FRAMES:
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
			if p == Enemy.Phase.WINDUP:
				windup_frames[id] = int(windup_frames.get(id, 0)) + 1
			if was == Enemy.Phase.WINDUP and p == Enemy.Phase.ACTIVE:
				if int(windup_frames.get(id, 0)) < int(windup_need.get(id, 0)):
					r["short_windups"] += 1
				r["starts"] += 1
				who[id] = true
				for h: Hero in _concerned(e, heroes):
					if last_start.has(h):
						r["min_gap"] = mini(r["min_gap"], frame - int(last_start[h]))
					last_start[h] = frame
			elif was == Enemy.Phase.WINDUP and p != Enemy.Phase.WINDUP:
				r["cancelled"] += 1  # personne ne pare ni n'étourdit ici : une annonce ne doit jamais tomber
			if p == Enemy.Phase.WINDUP and was != Enemy.Phase.WINDUP:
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
				_queue_metrics(e as Beast, heroes, enemies, r, wait_xs)
				crossing_before[id] = (e as Beast).pinch_crossing
	r["attackers"] = who.size()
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
