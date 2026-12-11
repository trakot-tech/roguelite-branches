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
	_check(&"Forêt, sanglier + 2 loups", await _bench([&"sanglier", &"loup", &"loup"], false, true), MAX_WAIT_SANGLIER)
	_check(&"grunt + loup", await _bench([&"grunt", &"loup"], false, true))
	_check(&"à deux, côte à côte", await _bench([&"loup", &"loup", &"sanglier"], true, true), MAX_WAIT_SANGLIER)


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


## Banc plat : un héros passif (ou deux, côte à côte) et des ennemis autour. L'interrupteur n'est
## allumé que pendant ce banc, puis remis à sa valeur.
func _bench(kinds: Array[StringName], duo: bool, pilot: bool) -> Dictionary:
	var before: bool = EnemyTactics.pressure_pilot
	EnemyTactics.pressure_pilot = pilot
	var world: Node2D = t._make_world()
	var heroes: Array[Hero] = [t._spawn_hero(world, SABREUR, 400.0)]
	if duo:
		heroes.append(t._spawn_hero(world, MAGE, 416.0))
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
		"cancelled": 0, "max_wait": 0, "max_busy": 0}
	for frame: int in FRAMES:
		await t.get_tree().physics_frame
		for h: Hero in heroes:
			h.health.reset()
			r["max_busy"] = maxi(r["max_busy"], _busy_on(h, enemies))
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
			last[id] = p
			if e is Beast:
				r["max_wait"] = maxi(r["max_wait"], int(round((e as Beast).pressure_wait * 60.0)))
	r["attackers"] = who.size()
	await t._cleanup(world)
	EnemyTactics.pressure_pilot = before
	return r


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
