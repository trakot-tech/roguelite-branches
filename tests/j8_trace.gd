extends Node
## Trace d'un mouvement : simulation contre physique réelle, image par image (diagnostic J8).
const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
var _hero: Hero
var _f: int = -1
var _moves: Array = []
var _hold: int = 0

func _ready() -> void:
	process_physics_priority = Combat.PRIORITY_BOT
	var gen := SectorGenerator.new(SectorPlans.PLANS[&"a1"])
	var res := gen.generate(1000)
	var grid: TerrainGrid = res["grid"]
	var v: SectorValidator = res["validator"]
	var from := v.sim.nearest_spot(Vector2(396, 32))
	var e: Dictionary = {}
	for ed: Dictionary in v.sim.edges[from]:
		if ed["kind"] == &"jump" and ed["vx0"] == 0.0 and ed["moves"] == [[0, 1]] and ed["hold"] == 40:
			e = ed
	print("départ ", from, " ", v.sim.spots[from], " arête ", e)
	var r := v.sim.simulate(v.sim.spots[from], 0.0, e["moves"], e["hold"], false, true)
	var sp: Array = []
	for i in range(0, r["path"].size(), 3):
		sp.append(Vector2i(r["path"][i]))
	print("SIM : ", sp)
	var c := grid.to_cell(v.sim.spots[from] + Vector2(0, 0.5))
	for y in range(c.y - 10, c.y + 5):
		var line := "%3d " % y
		for x in range(c.x - 4, c.x + 10):
			var k := grid.get_cell(x, y)
			line += "#" if k == TerrainGrid.SOLID else ("=" if k == TerrainGrid.ONE_WAY else ".")
		print(line)
	print("    (colonne de départ = %d, 5e caractère)" % c.x)
	var level := Node2D.new()
	add_child(level)
	for rr: Rect2 in grid.merged_rects(TerrainGrid.SOLID):
		level.add_child(_block(rr, false))
	for rr2: Rect2 in grid.one_way_rects():
		level.add_child(_block(rr2, true))
	_hero = HERO_SCENE.instantiate()
	_hero.data = preload("res://data/heroes/mage.tres")
	_hero.use_device_input = false
	_hero.position = v.sim.spots[from]
	add_child(_hero)
	for i in 4:
		await get_tree().physics_frame
	_moves = e["moves"]
	_hold = e["hold"]
	_f = 0
	var rp: Array = []
	for i in 60:
		await get_tree().physics_frame
		if i % 3 == 0:
			rp.append(Vector2i(_hero.global_position))
	print("RÉEL : ", rp)
	get_tree().quit()

func _block(rect: Rect2, one_way: bool) -> StaticBody2D:
	var body := StaticBody2D.new()
	body.collision_layer = Combat.PLATFORM_MASK if one_way else Combat.WORLD_MASK
	body.position = rect.get_center()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var col := CollisionShape2D.new()
	col.shape = shape
	col.one_way_collision = one_way
	body.add_child(col)
	return body

func _physics_process(_d: float) -> void:
	if _f < 0 or _hero == null:
		return
	_hero.intent.move = float(_moves[0][1])
	_hero.intent.jump_pressed = _f == 0
	_hero.intent.jump_held = _f < _hold
	_f += 1
