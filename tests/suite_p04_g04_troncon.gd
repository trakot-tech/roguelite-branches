extends RefCounted
## P04 / G04 : le tronçon pilote (rb2_puits_niche) tient dans le vrai terrain du jeu.
## Non activé dans les parties : le test le construit seul.

const HEROES: Array[String] = ["sabreur", "mage", "faucheuse"]
const EXPECTED_SHA: String = "61c023b39aaf0511dfaf2b8b28dfea6b25d98f3b6c1d50d1243b00fe011c1d3f"


func run(t: Node) -> void:
	var data: Dictionary = P04Troncon.load_data()
	t.check(not data.is_empty() and data.get("id", "") == "rb2_puits_niche", "G04 · le tronçon pilote se lit")
	if data.is_empty():
		return
	var sha: String = P04Troncon.geometry_sha256(data)
	t.check(sha == EXPECTED_SHA and sha == String(data.get("geometry_sha256", "")), "G04 · l'empreinte de géométrie relue dans Godot correspond")
	var built: Dictionary = P04Troncon.build(data)
	t.check(not built.is_empty(), "G04 · la grille se construit (tailles cohérentes)")
	if built.is_empty():
		return
	var grid: TerrainGrid = built["grid"]
	var spawns: Dictionary = built["spawns"]
	t.check(grid.width == 90 and grid.height == 48, "G04 · grille de 90 x 48 cellules")

	var v := SectorValidator.new(grid, spawns)
	var rep: Dictionary = v.run()
	var errors: Array = rep.get("errors", ["rapport sans clé errors"])
	t.check(errors.is_empty(), "G04 · validateur : aucune erreur (errors = %s)" % str(errors))
	t.check(v.entry_key.x >= 0 and v.exit_key.x >= 0, "G04 · validateur : entrée et sortie ont chacune un appui")
	t.check(int(rep.get("path_len", 0)) > 0, "G04 · validateur : un chemin relie l'entrée à la sortie (path_len = %s)" % str(rep.get("path_len")))
	t.check(v.reachable_set.has(v.exit_key), "G04 · validateur : la sortie est atteignable depuis l'entrée")
	t.check(int(rep.get("pockets", -1)) == 0, "G04 · validateur : aucune poche (pockets = %s)" % str(rep.get("pockets")))
	t.check((v.check_floating_solids() as Array).is_empty(), "G04 · aucune roche flottante (check_floating_solids)")

	# Collisions : mêmes rectangles que SectorBuilder (cadre compris), calques du jeu.
	for hero_id: String in HEROES:
		var data_h: HeroData = load("res://data/heroes/%s.tres" % hero_id)
		t.check(data_h != null, "G04 · données du héros %s chargées" % hero_id)
		if data_h == null:
			continue
		var world := Node2D.new()
		t.add_child(world)
		for r: Rect2 in SectorBuilder.solid_rects(grid):
			_add_body(world, r, false)
		for r: Rect2 in grid.one_way_rects():
			_add_body(world, r, true)
		var entry: Vector2 = spawns["entry"]
		var hero: Hero = t._spawn_hero(world, data_h, entry.x)
		hero.position = entry
		await t._frames(30)
		t.check(hero.is_on_floor(), "G04 · %s tient au sol au pied d'entrée" % data_h.display_name)
		t.check(hero.position.distance_to(entry) < 4.0, "G04 · %s reste au pied d'entrée (écart %.1f px)" % [data_h.display_name, hero.position.distance_to(entry)])
		t.check(grid.body_clear(hero.position), "G04 · %s n'est pas pris dans la roche" % data_h.display_name)
		# Marche vers la sortie : ne doit pas rester coincé contre un mur.
		hero.intent.move = 1.0
		await t._frames(60)
		t.check(hero.position.x > entry.x + 20.0 and hero.is_on_floor(), "G04 · %s avance au sol sans coincement (x = %.0f)" % [data_h.display_name, hero.position.x])
		await t._cleanup(world)


func _add_body(world: Node2D, rect: Rect2, one_way: bool) -> void:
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
	world.add_child(body)
