extends Node
## Outil : exporte la grille d'une carte generee en PNG (1 cellule = 1 px, x2), repères en couleur.
## godot --headless --path . res://tests/j8_map_png.tscn -- --route=b1 --seeds=300000,300001 --out=<dossier> [--scale=2] [--pool=0,5]
func _ready() -> void:
	var route: String = "b1"
	var seeds: PackedStringArray = []
	var pool: PackedStringArray = []
	var out: String = "user://png"
	var sc: int = 2
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--route="): route = a.substr(8)
		elif a.begins_with("--seeds="): seeds = a.substr(8).split(",")
		elif a.begins_with("--pool="): pool = a.substr(7).split(",")
		elif a.begins_with("--out="): out = a.substr(6)
		elif a.begins_with("--scale="): sc = int(a.substr(8))
	DirAccess.make_dir_recursive_absolute(out)
	if OS.get_cmdline_user_args().has("--raw"):
		SectorGenerator.SOLID_MASSES = false
		MapPool.reset_cache()
	if not pool.is_empty():
		seeds = pool
	for s: String in seeds:
		var t0: int = Time.get_ticks_msec()
		var def: Dictionary
		if pool.is_empty() and OS.get_cmdline_user_args().has("--nogate"):
			var plan: Dictionary = SectorPlans.PLANS[route]
			var res: Dictionary = SectorGenerator.new(plan).generate_attempt(int(s), 0)
			def = {"terrain": res["grid"], "spawns": res["spawns"], "_route": route, "_seed": int(s)}
		else:
			def = SectorBuilder.build(StringName(route), int(s)) if pool.is_empty() else MapPool.load_def(StringName(route), int(s))
		_dump(def, "%s/%s_s%s.png" % [out, route, s], sc)
		print("seed ", s, " ", Time.get_ticks_msec() - t0, " ms ", def.get("gen", {}).get("a", -1))
	get_tree().quit(0)


func _dump(def: Dictionary, path: String, sc: int) -> void:
	var g: TerrainGrid = def["terrain"]
	var img := Image.create(g.width, g.height, false, Image.FORMAT_RGB8)
	for y: int in g.height:
		for x: int in g.width:
			var c: int = g.get_cell(x, y)
			var col: Color
			if c == TerrainGrid.SOLID:
				col = Color(0.45, 0.32, 0.2) if g.mat[y * g.width + x] == 0 else Color(0.75, 0.7, 0.55)
			elif c == TerrainGrid.ONE_WAY:
				col = Color(0.9, 0.8, 0.3)
			elif c == TerrainGrid.HAZARD:
				col = Color(0.9, 0.1, 0.1)
			else:
				col = Color(0.55, 0.7, 0.85) if g.get_back(x, y) == TerrainGrid.BACK_SKY else Color(0.12, 0.1, 0.12)
			img.set_pixel(x, y, col)
	if OS.get_cmdline_user_args().has("--diff"):
		SectorGenerator.SOLID_MASSES = false
		var res0: Dictionary = SectorGenerator.new(SectorPlans.PLANS[def["_route"]]).generate_attempt(def["_seed"], 0)
		SectorGenerator.SOLID_MASSES = true
		var g0: TerrainGrid = res0["grid"]
		for y2: int in g.height:
			for x2: int in g.width:
				var c0: int = g0.get_cell(x2, y2)
				var c1: int = g.get_cell(x2, y2)
				if c0 != c1:
					img.set_pixel(x2, y2, Color(1, 1, 0) if c1 == TerrainGrid.SOLID else Color(0, 1, 1))
	else:
		SectorValidator.audit_masses(g)
	for m: Vector2i in (SectorValidator.last_marks if not OS.get_cmdline_user_args().has("--diff") else []):
		img.set_pixel(m.x, m.y, Color(1, 0.2, 0.9))
	var sp: Dictionary = def["spawns"]
	_dot(img, g, sp["entry"], Color(0, 1, 0))
	_dot(img, g, sp["exit"], Color(1, 0, 1))
	for k: String in ["grunts", "lanceurs", "trouvailles", "sources"]:
		for p: Vector2 in def.get(k, sp.get(k, [])):
			_dot(img, g, p, Color(1, 0.4, 0) if k != "trouvailles" else Color(0, 1, 1))
	var cr: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--crop="):
			cr = Array(a.substr(7).split(",")).map(func(v: String) -> int: return int(v))
	if cr.size() == 4:
		img = img.get_region(Rect2i(cr[0], cr[1], cr[2] - cr[0], cr[3] - cr[1]))
	img.resize(img.get_width() * sc, img.get_height() * sc, Image.INTERPOLATE_NEAREST)
	img.save_png(path)


func _dot(img: Image, g: TerrainGrid, p: Vector2, col: Color) -> void:
	var c: Vector2i = g.to_cell(p)
	for dy: int in range(-2, 1):
		for dx: int in range(-1, 2):
			if c.x + dx >= 0 and c.x + dx < g.width and c.y + dy >= 0 and c.y + dy < g.height:
				img.set_pixel(c.x + dx, c.y + dy, col)
