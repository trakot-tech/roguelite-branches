extends RefCounted
## Puits « Cloisons » (É1+É2) : données, géométrie sans faux sols, connexité des galeries, branchement dans l'arène.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
## Raster des cavités : cellules de 2 px (assez fin pour les passages, assez léger pour la CI).
const CELL: int = 2
const GRID_W: int = 1256
const GRID_H: int = 628

var t: Node


func run(runner: Node) -> void:
	t = runner
	var data: Dictionary = PuitsCloisons.load_data()
	t.check(not data.is_empty(), "Cloisons : le JSON se charge")
	if data.is_empty():
		return
	var segments: Array = data["segments"]
	# 674 faces du prototype ; la face la plus plate à ~53° est remplacée par un escalier de 6 faces (+5).
	t.check(segments.size() == 679, "Cloisons : 679 segments (674 du prototype, escalier de la face à 53°) : %d" % segments.size())
	_check_bounds(segments)
	_check_no_false_floor(segments)
	_check_basin_wall(segments)
	_check_arms_separated(data["tunnels"])
	var def: Dictionary = PuitsCloisons.def()
	t.check((def["gates"] as Array).is_empty(), "Cloisons : aucune porte")
	t.check((def["entries"] as Dictionary).has("chute") and (def["entries"] as Dictionary).has("retour"),
		"Cloisons : entrées « chute » et « retour »")
	t.check(PuitsCloisons.load_data() == PuitsCloisons.load_data() and PuitsCloisons.def().size() == def.size(),
		"Cloisons : définition stable d'un appel à l'autre")
	await _check_arena()
	await _check_rope_art()


func _check_bounds(segments: Array) -> void:
	var lo := Vector2(INF, INF)
	var hi := Vector2(-INF, -INF)
	for row: Array in segments:
		for i: int in 2:
			var p: Vector2 = row[i]
			lo = lo.min(p)
			hi = hi.max(p)
	t.check(lo.x >= 0.0 and lo.y >= 0.0, "Cloisons : coordonnées positives (%s)" % lo)
	t.check(is_equal_approx(lo.x, 146.0) and is_equal_approx(hi.x, 2399.772) and is_equal_approx(lo.y, 48.0) and is_equal_approx(hi.y, 1036.0),
		"Cloisons : bornes x 146–2400, y 48–1036 (%s → %s)" % [lo, hi])
	t.check(hi.x <= PuitsCloisons.MAP_SIZE.x and hi.y <= PuitsCloisons.MAP_SIZE.y, "Cloisons : tout dans la carte peinte")


## Seuls les sols horizontaux (< 0,5°) existent ; toute face tournée vers le haut est un mur (> 62°).
func _check_no_false_floor(segments: Array) -> void:
	var offenders: Array[String] = []
	var floors: int = 0
	for row: Array in segments:
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		var n: Vector2 = row[2]
		if not PuitsCloisons.is_floor_facing(n):
			continue
		var deg: float = PuitsCloisons.slope_deg(a, b)
		if deg < PuitsCloisons.FLAT_DEG:
			floors += 1
		elif deg < PuitsCloisons.WALL_MIN_DEG:
			offenders.append("%s→%s %.1f°" % [a, b, deg])
	t.check(offenders.is_empty(), "Cloisons : aucune face montante entre 0,5° et 62° %s" % [offenders])
	t.check(floors >= 20, "Cloisons : des sols horizontaux existent (%d)" % floors)


## Paroi droite de la cuvette : de l'angle du fond (503,529) vers le haut, une chaîne sans trou.
func _check_basin_wall(segments: Array) -> void:
	var ends: Dictionary = {}
	for i: int in segments.size():
		var row: Array = segments[i]
		for k: int in 2:
			var key: Vector2i = Vector2i(roundi((row[k] as Vector2).x * 10.0), roundi((row[k] as Vector2).y * 10.0))
			if not ends.has(key):
				ends[key] = []
			(ends[key] as Array).append(i)
	var corner := Vector2i(5030, 5290)
	t.check(ends.has(corner) and (ends[corner] as Array).size() == 2, "Cloisons : angle du fond de cuvette à deux faces")
	if not ends.has(corner):
		return
	var came: int = -1
	var floor_index: int = -1
	for i: int in ends[corner]:
		var r0: Array = segments[i]
		if absf((r0[0] as Vector2).y - (r0[1] as Vector2).y) < 0.01:
			floor_index = i
		else:
			came = i
	t.check(floor_index >= 0 and came >= 0, "Cloisons : un fond plat et une paroi droite au même angle")
	if came < 0:
		return
	var wall: Array = segments[came]
	t.check(PuitsCloisons.slope_deg(wall[0], wall[1]) > 80.0, "Cloisons : paroi droite quasi verticale")
	var chain: int = 1
	var at: Vector2i = corner
	var current: int = came
	for step: int in 12:
		var row: Array = segments[current]
		var far: Vector2i = Vector2i(roundi((row[0] as Vector2).x * 10.0), roundi((row[0] as Vector2).y * 10.0))
		if far == at:
			far = Vector2i(roundi((row[1] as Vector2).x * 10.0), roundi((row[1] as Vector2).y * 10.0))
		var next: Array = (ends[far] as Array).filter(func(j: int) -> bool: return j != current)
		if next.size() != 1:
			break
		at = far
		current = next[0]
		chain += 1
	t.check(chain >= 12, "Cloisons : paroi droite continue sur 12 faces (%d)" % chain)


## Port de verifier_cloisons.py : couper à x 415 (ouest) ou 1935 (est) sépare les deux bras ; sans coupe ils communiquent.
func _check_arms_separated(tunnels: Array) -> void:
	var air: PackedByteArray = _raster(tunnels)
	var west_a := Vector2(300, 700) + PuitsCloisons.OFFSET
	var west_b := Vector2(300, 903) + PuitsCloisons.OFFSET
	var east_a := Vector2(2000, 501) + PuitsCloisons.OFFSET
	var east_b := Vector2(2030, 610) + PuitsCloisons.OFFSET
	var cut_w: int = floori((415.0 + PuitsCloisons.OFFSET.x) / CELL)
	var cut_e: int = floori((1935.0 + PuitsCloisons.OFFSET.x) / CELL)
	var whole_w: PackedByteArray = _flood(air, west_a, 0, GRID_W)
	t.check(_reached(whole_w, west_a) and _reached(whole_w, west_b), "Cloisons : bras ouest reliés sans coupe")
	var left: PackedByteArray = _flood(air, west_a, 0, cut_w)
	t.check(_reached(left, west_a) and not _reached(left, west_b), "Cloisons : coupé à x 415, les deux bras ouest ne communiquent plus")
	var whole_e: PackedByteArray = _flood(air, east_a, 0, GRID_W)
	t.check(_reached(whole_e, east_a) and _reached(whole_e, east_b), "Cloisons : bras est reliés sans coupe")
	var right: PackedByteArray = _flood(air, east_a, cut_e, GRID_W)
	t.check(_reached(right, east_a) and not _reached(right, east_b), "Cloisons : coupé à x 1935, les deux bras est ne communiquent plus")
	t.check(air[_cell(west_b)] == 1 and air[_cell(east_b)] == 1, "Cloisons : points de contrôle dans l'air")


func _cell(p: Vector2) -> int:
	return int(p.y / CELL) * GRID_W + int(p.x / CELL)


func _reached(seen: PackedByteArray, p: Vector2) -> bool:
	return seen[_cell(p)] == 1


## Polygones d'air → cellules (remplissage par lignes, test au centre de la cellule).
func _raster(tunnels: Array) -> PackedByteArray:
	var grid := PackedByteArray()
	grid.resize(GRID_W * GRID_H)
	for item: Variant in tunnels:
		var poly: PackedVector2Array = item
		var count: int = poly.size()
		var y_min: float = INF
		var y_max: float = -INF
		for p: Vector2 in poly:
			y_min = minf(y_min, p.y)
			y_max = maxf(y_max, p.y)
		for row: int in range(maxi(0, int(y_min / CELL) - 1), mini(GRID_H, int(y_max / CELL) + 2)):
			var cy: float = (float(row) + 0.5) * CELL
			var xs: Array[float] = []
			for k: int in count:
				var a: Vector2 = poly[k]
				var b: Vector2 = poly[(k + 1) % count]
				if (a.y <= cy) != (b.y <= cy):
					xs.append(a.x + (cy - a.y) / (b.y - a.y) * (b.x - a.x))
			xs.sort()
			for i: int in range(0, xs.size() - 1, 2):
				var first: int = maxi(0, ceili(xs[i] / CELL - 0.5))
				var last: int = mini(GRID_W - 1, floori(xs[i + 1] / CELL - 0.5))
				for x: int in range(first, last + 1):
					grid[row * GRID_W + x] = 1
	return grid


## Remplissage à 4 voisins depuis `start`, limité aux colonnes [col_min, col_max[.
func _flood(air: PackedByteArray, start: Vector2, col_min: int, col_max: int) -> PackedByteArray:
	var seen := PackedByteArray()
	seen.resize(GRID_W * GRID_H)
	var first: int = _cell(start)
	if air[first] == 0:
		return seen
	var stack := PackedInt32Array([first])
	seen[first] = 1
	while not stack.is_empty():
		var c: int = stack[stack.size() - 1]
		stack.resize(stack.size() - 1)
		var x: int = c % GRID_W
		@warning_ignore("integer_division")
		var y: int = c / GRID_W
		for step: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nx: int = x + step.x
			var ny: int = y + step.y
			if nx < col_min or nx >= col_max or ny < 0 or ny >= GRID_H:
				continue
			var q: int = ny * GRID_W + nx
			if air[q] == 1 and seen[q] == 0:
				seen[q] = 1
				stack.append(q)
	return seen


func _check_arena() -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = &"chef_puits"
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	arena.load_sector(PuitsCloisons.ID, "chute")
	var body := arena.level.get_node_or_null("CloisonsBody") as StaticBody2D
	t.check(body != null and body.get_child_count() == 679, "Arène : un seul corps statique, un segment par face")
	if body != null:
		t.check(body.collision_layer == Combat.WORLD_MASK, "Arène : corps sur la couche monde")
	# Les deux murs invisibles du cadre (hors de la carte, x < 0 et x > largeur) existent pour toute salle sans grille
	# de terrain : ils ne sont pas du terrain. Tout autre corps dans la carte serait un bloc en trop.
	var bodies: int = 0
	var frame_walls: int = 0
	for child: Node in arena.level.get_children():
		if child is StaticBody2D and child != body:
			if (child as StaticBody2D).position.x < 0.0 or (child as StaticBody2D).position.x > 2512.0:
				frame_walls += 1
			else:
				bodies += 1
	t.check(bodies == 0 and frame_walls <= 2,
		"Arène : aucun autre bloc de terrain (corps : %d, murs du cadre : %d)" % [bodies, frame_walls])
	t.check(arena.level.get_node_or_null("PuitsCloisonsDecor") != null, "Arène : fond peint et accessoires posés")
	t.check(arena.camera.limit_left == 0 and arena.camera.limit_top == 0 and arena.camera.limit_right == 2512
		and arena.camera.limit_bottom == 1256, "Arène : limites de caméra = carte peinte")
	var hero: Hero = arena.get_node("Hero")
	t.check(hero.position.distance_to(PuitsCloisons.ENTRY_CHUTE) < 40.0, "Arène : héros posé à l'entrée « chute » (%s)" % hero.position)
	t.check(hero.scale == Vector2.ONE and arena.camera.zoom == Vector2.ONE, "Arène : échelle et zoom 1")
	var landed: bool = false
	for i: int in 420:
		await t._frames(1)
		if hero.is_on_floor():
			landed = true
			break
	t.check(landed, "Arène : le Sabreur tombe et se pose sur un sol")
	t.check(hero.position.y > PuitsCloisons.ENTRY_CHUTE.y + 100.0 and absf(hero.position.y - 529.0) < 3.0,
		"Arène : il se pose sur le fond plat de la cuvette, y 529 (%s)" % hero.position)
	arena.queue_free()
	await t.get_tree().process_frame

func _check_rope_art() -> void:
	for hero_id: String in ["sabreur", "mage", "faucheuse"]:
		var data := load("res://data/heroes/%s.tres" % hero_id) as HeroData
		var art_id := StringName(hero_id + "_corde")
		var world: Node2D = t._make_world()
		var hero: Hero = t._spawn_hero(world, data)
		hero.rope = Rect2(93, 164, 14, 160)
		await t._frames(5)
		hero.intent.aim = Vector2.UP
		await t._frames(11)
		var clip := hero.art.pick(hero)
		t.check(hero.on_rope and hero.velocity.y < 0 and clip == &"rope_up",
			"CB18-04 %s : accroche et ascension jouent la corde" % hero_id)
		var replica := t._spawn_hero(world, data) as Hero
		replica.apply_net_state(hero.net_state(), func(_id: StringName) -> HeroData: return data)
		t.check(replica.art.pick(replica) == &"rope_up", "CB18-04 %s : pose distante lue depuis l'instantané" % hero_id)
		replica.queue_free()
		hero.intent.aim = Vector2.ZERO
		await t._frames(2)
		t.check(hero.on_rope and hero.velocity.y == 0 and hero.art.pick(hero) == &"rope_hold",
			"CB18-04 %s : tenue immobile" % hero_id)
		hero.intent.aim = Vector2.DOWN
		await t._frames(3)
		t.check(hero.on_rope and hero.velocity.y > 0 and hero.art.pick(hero) == &"rope_down",
			"CB18-04 %s : descente animée" % hero_id)
		hero.intent.aim = Vector2.UP
		var exited := false
		for i: int in 120:
			await t.get_tree().physics_frame
			if hero.rope_art_state() == 2:
				exited = not hero.on_rope and hero.art.pick(hero) == &"rope_exit"
				break
		t.check(exited, "CB18-04 %s : sortie à la margelle avec pose dédiée" % hero_id)
		var sheet: Dictionary = SpriteCatalog.SHEETS[art_id]
		var tex := load(sheet["tex"]) as Texture2D
		var flash := load(sheet["mask"]) as Texture2D
		var regions: Texture2D = SpriteArt.region_mask(art_id)
		t.check(tex != null and flash != null and regions != null and tex.get_size() == Vector2(576, 64)
			and flash.get_size() == tex.get_size() and regions.get_size() == tex.get_size()
			and sheet["pivot"] == Vector2i(48, 56), "CB18-04 %s : grille et masques stables" % hero_id)
		await t._cleanup(world)
