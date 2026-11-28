extends Node
## Planche de travail J8 : grilles entières à l'échelle 1/2 ou 1/3, sans habillage (lecture de la structure),
## chemin principal en jaune, autre parcours en cyan. --plan=a1 --seeds=1,2,3 --out=fichier.png --cols=2 --px=3
func _ready() -> void:
	var id: StringName = &"a1"
	var seeds: Array[int] = []
	var out: String = "user://sheet.png"
	var cols: int = 2
	var px: int = 3
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--plan="):
			id = StringName(a.substr(7))
		elif a.begins_with("--seeds="):
			for s: String in a.substr(8).split(","):
				seeds.append(int(s))
		elif a.begins_with("--out="):
			out = a.substr(6)
		elif a.begins_with("--cols="):
			cols = int(a.substr(7))
		elif a.begins_with("--px="):
			px = int(a.substr(5))
	var imgs: Array[Image] = []
	for s2: int in seeds:
		var res := SectorGenerator.new(SectorPlans.PLANS[id]).generate(s2)
		print(id, " ", s2, " ", res["ok"], " ", res.get("attempts"), " ", res.get("layout", {}), " boucles ", res.get("report", {}).get("bypassable"))
		if res.has("grid"):
			imgs.append(draw(res, px))
	var cw: int = 0
	var chh: int = 0
	for im: Image in imgs:
		cw = maxi(cw, im.get_width())
		chh = maxi(chh, im.get_height())
	var sheet := Image.create((cw + 8) * cols, (chh + 8) * ceili(float(imgs.size()) / cols), false, Image.FORMAT_RGB8)
	for i: int in imgs.size():
		sheet.blit_rect(imgs[i], Rect2i(Vector2i.ZERO, imgs[i].get_size()), Vector2i((i % cols) * (cw + 8), (i / cols) * (chh + 8)))
	sheet.save_png(out)
	get_tree().quit()


static func draw(res: Dictionary, px: int) -> Image:
	var g: TerrainGrid = res["grid"]
	var img := Image.create(g.width * px, g.height * px, false, Image.FORMAT_RGB8)
	for y: int in g.height:
		for x: int in g.width:
			var c := Color(0.62, 0.72, 0.78) if g.get_back(x, y) == TerrainGrid.BACK_SKY else Color(0.16, 0.17, 0.2)
			match g.get_cell(x, y):
				1: c = Color(0.42, 0.4, 0.36) if g.get_mat(x, y) == 0 else Color(0.62, 0.56, 0.45)
				2: c = Color(0.7, 0.5, 0.2)
				3: c = Color(0.9, 0.2, 0.15)
				0:
					if g.get_support(x, y) != 0:
						c = c.lerp(Color(0.35, 0.3, 0.28), 0.8)
			img.fill_rect(Rect2i(x * px, y * px, px, px), c)
	if res.has("validator"):
		var v: SectorValidator = res["validator"]
		for lp: Dictionary in v.loops:
			var banned: Dictionary = {}
			for k: Vector2i in v.sim.spots:
				if (lp["zone"] as Rect2i).has_point(k):
					banned[k] = true
			for k2: Vector2i in v.sim.human_path(v.entry_key, v.exit_key, banned):
				img.fill_rect(Rect2i(k2.x * px, (k2.y - 1) * px, px, px), Color(0.2, 0.9, 1))
		for k3: Vector2i in v.main_path:
			img.fill_rect(Rect2i(k3.x * px, (k3.y - 1) * px, px, px), Color(1, 0.9, 0.2))
	var marks: Dictionary = {"grunts": Color(1, 0.35, 0.2), "lanceurs": Color(0.8, 0.3, 1), "trouvailles": Color(1, 0.8, 0), "sources": Color(0.3, 1, 0.4)}
	for kind: String in marks:
		for p: Vector2 in res["spawns"].get(kind, []):
			var c2 := g.to_cell(p)
			img.fill_rect(Rect2i((c2.x - 1) * px, (c2.y - 3) * px, px * 2, px * 3), marks[kind])
	return img
