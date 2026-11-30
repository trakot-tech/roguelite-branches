extends RefCounted
## J8-b unité 7b : « montagne creusée », décision [V] du joueur : AUCUNE plateforme flottante. Toute surface praticable est le
## dessus d'une masse de terrain reliée au massif (SectorValidator.audit_masses). (A) le contrôle lui-même (cas fautifs refusés,
## cas valides acceptés) ; (B) les 96 cartes du réservoir, a1 et b1 ; (C) b1 nettement plus profond ; (D) versions.

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_audit_rules()
	test_pool_has_no_floating_platforms()
	test_b1_is_deeper()
	test_versions()


## Grille de 60 x 30 : sol plein dès la rangée 20, ciel au-dessus.
func _grid() -> TerrainGrid:
	var g := TerrainGrid.new(60, 30, TerrainGrid.SOLID)
	for y: int in 20:
		for x: int in 60:
			g.set_cell(x, y, TerrainGrid.AIR)
	return g


func _fill(g: TerrainGrid, x0: int, x1: int, y0: int, y1: int, v: int) -> void:
	for y: int in range(y0, y1 + 1):
		for x: int in range(x0, x1 + 1):
			g.set_cell(x, y, v)


func _bad(g: TerrainGrid) -> int:
	var r: Dictionary = SectorValidator.audit_masses(g)
	var n: int = 0
	for k: String in r:
		if k != "massifs entre galeries":
			n += int(r[k])
	return n


func test_audit_rules() -> void:
	var g := _grid()
	t.check(_bad(g) == 0, "7b : sol plein, aucun défaut")
	# Planche ONE_WAY isolée.
	g = _grid()
	_fill(g, 10, 20, 12, 12, TerrainGrid.ONE_WAY)
	t.check(int(SectorValidator.audit_masses(g)["planche ONE_WAY"]) > 0, "7b : une planche isolée est refusée")
	# Petit bloc de roche en l'air.
	g = _grid()
	_fill(g, 10, 15, 10, 12, TerrainGrid.SOLID)
	t.check(int(SectorValidator.audit_masses(g)["bloc detache"]) == 1, "7b : un petit bloc détaché est refusé")
	# Dalle fine accrochée à un seul bout, trop longue.
	g = _grid()
	_fill(g, 0, 5, 8, 19, TerrainGrid.SOLID)
	_fill(g, 6, 30, 10, 10, TerrainGrid.SOLID)
	_fill(g, 0, 40, 18, 19, TerrainGrid.SOLID)
	t.check(_bad(g) > 0, "7b : une dalle fine en porte-à-faux est refusée")
	# Pont de roche épais rattaché aux deux bouts : accepté ; trop mince : refusé.
	g = _grid()
	_fill(g, 0, 8, 8, 19, TerrainGrid.SOLID)
	_fill(g, 30, 59, 8, 19, TerrainGrid.SOLID)
	_fill(g, 9, 29, 8, 10, TerrainGrid.SOLID)
	t.check(_bad(g) == 0, "7b : un pont de 3 cases rattaché aux deux bouts est accepté (%s)" % SectorValidator.audit_masses(g))
	g = _grid()
	_fill(g, 0, 8, 8, 19, TerrainGrid.SOLID)
	_fill(g, 30, 59, 8, 19, TerrainGrid.SOLID)
	_fill(g, 9, 29, 8, 8, TerrainGrid.SOLID)
	t.check(_bad(g) > 0, "7b : un pont d'une case est refusé")
	# Corniche de 2 cases collée à une paroi, courte : acceptée.
	g = _grid()
	_fill(g, 0, 8, 6, 19, TerrainGrid.SOLID)
	_fill(g, 9, 17, 10, 11, TerrainGrid.SOLID)
	t.check(_bad(g) == 0, "7b : une corniche de 2 cases collée à la paroi est acceptée (%s)" % SectorValidator.audit_masses(g))
	# Gros massif entre deux galeries : toléré (pilier d'une boucle de galeries).
	g = _grid()
	_fill(g, 20, 40, 5, 15, TerrainGrid.SOLID)
	t.check(int(SectorValidator.audit_masses(g)["massifs entre galeries"]) == 1 and _bad(g) == 0, "7b : un gros massif détaché est une masse, pas une plateforme")
	# MassRules corrige : tout bloc, dalle ou planche fautif disparaît ou s'épaissit.
	g = _grid()
	_fill(g, 10, 15, 10, 12, TerrainGrid.SOLID)
	_fill(g, 0, 5, 8, 19, TerrainGrid.SOLID)
	_fill(g, 6, 30, 10, 10, TerrainGrid.SOLID)
	const Rules = preload("res://scripts/terrain/mass_rules.gd")
	Rules.apply(g)
	t.check(_bad(g) == 0, "7b : MassRules ramène une grille fautive à zéro défaut (%s)" % SectorValidator.audit_masses(g))
	# Le validateur applique la règle aux cartes sculptées seulement.
	var v := SectorValidator.new(_grid(), {})
	t.check(not v.solid_masses_only, "7b : règle désactivée par défaut hors générateur")
	t.check(SectorGenerator.SOLID_MASSES, "7b : règle active dans le générateur")


func test_pool_has_no_floating_platforms() -> void:
	var total: int = 0
	var clean: int = 0
	var one_way: int = 0
	var worst: String = ""
	for pid: StringName in [&"a1", &"b1"]:
		for i: int in MapPool.size(pid):
			var def: Dictionary = MapPool.load_def(pid, i)
			var r: Dictionary = SectorValidator.audit_masses(def["terrain"])
			total += 1
			one_way += int(r["planche ONE_WAY"])
			var n: int = 0
			for k: String in r:
				if k != "massifs entre galeries":
					n += int(r[k])
			if n == 0:
				clean += 1
			elif worst == "":
				worst = "%s_%02d %s" % [pid, i, r]
	t.check(total == 96, "7b : 96 cartes auditées (%d)" % total)
	t.check(clean == total, "7b : %d/%d cartes sans plateforme flottante (a1 et b1) %s" % [clean, total, worst])
	t.check(one_way == 0, "7b : aucune planche ONE_WAY dans la grille de base des cartes du réservoir")


## b1 doit se lire comme un massif creusé sur plusieurs étages : de l'air atteignable depuis l'entrée très au-dessous de la surface.
func test_b1_is_deeper() -> void:
	var deep: int = 0
	var worst_depth: int = 999
	var n: int = 0
	for i: int in MapPool.size(&"b1"):
		var def: Dictionary = MapPool.load_def(&"b1", i)
		var g: TerrainGrid = def["terrain"]
		var seen: PackedByteArray = g.flood(g.to_cell(def["spawns"]["entry"] + Vector2(0, -4)))
		var top: int = g.height
		var low: int = 0
		var floors: Dictionary = {}
		for y: int in g.height:
			for x: int in g.width:
				if seen[y * g.width + x] != 0:
					low = maxi(low, y)
					if g.is_solid(x, y + 1) and not g.is_solid(x, y):
						floors[y / 13] = true
		for x2: int in g.width:
			for y2: int in g.height:
				if not g.is_solid(x2, y2):
					continue
				top = mini(top, y2)
				break
		var depth: int = low - top
		worst_depth = mini(worst_depth, depth)
		n += 1
		if depth >= 50 and floors.size() >= 4:
			deep += 1
	t.check(n == 48 and deep == 48, "7b : les 48 cartes b1 descendent d'au moins 50 rangées sous le point le plus haut, sur 4 étages au moins (%d/48, plus faible %d)" % [deep, worst_depth])


func test_versions() -> void:
	t.check(SectorGenerator.VERSION == 10, "7b : générateur v10")
	t.check(MapPool.manifest().pool_version == 3, "7b : réservoir v3 (%d)" % MapPool.manifest().pool_version)
	var arena_script: GDScript = load("res://scripts/arena/test_arena.gd")
	var arena: TestArena = arena_script.new()
	t.check(not arena.generated_routes, "7b : generated_routes reste faux par défaut")
	arena.free()
