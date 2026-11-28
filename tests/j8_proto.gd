extends Node
## Prototype J8-a : génère plusieurs variantes des deux tronçons, les rend en entier (habillage
## provisoire) et produit des planches comparatives avec les secteurs J7.
## godot --path . res://tests/j8_proto.tscn -- --seeds=1000,1001,1002,1003 [--debug] [--out=docs/media_j8]

var out_dir: String = "res://docs/media_j8"
var debug: bool = false
var seeds: Array[int] = [1000, 1001, 1002, 1003]


func _ready() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a == "--debug":
			debug = true
		elif a.begins_with("--out="):
			out_dir = a.substr(6)
		elif a.begins_with("--seeds="):
			seeds.clear()
			for s: String in a.substr(8).split(","):
				seeds.append(int(s))
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(out_dir))
	for id: StringName in ([&"a1", &"b1"] if not OS.get_cmdline_user_args().has("--only-a") else [&"a1"]):
		var gen := SectorGenerator.new(SectorPlans.PLANS[id])
		var images: Array[Image] = []
		for s: int in seeds:
			var res: Dictionary
			if OS.get_cmdline_user_args().has("--raw"):
				res = gen.generate_attempt(s, 0)  # première tentative, même invalide (diagnostic)
				var vv := SectorValidator.new(res["grid"], res["spawns"])
				vv.zones.assign(res.get("zones", []))
				res["report"] = vv.run()
				res["validator"] = vv
				res["ok"] = (res["report"]["errors"] as Array).is_empty()
			else:
				res = gen.generate(s)
			var rep: Dictionary = res.get("report", {})
			print("%s graine %d : %s (tentatives %d) %s" % [id, s, "OK" if res["ok"] else "ÉCHEC", res.get("attempts", 0), rep.get("errors", [])])
			if not res.has("grid"):
				continue
			var img: Image = await _render_grid(res, debug or not res["ok"])
			img.save_png(ProjectSettings.globalize_path("%s/%s_graine_%d%s.png" % [out_dir, id, s, "_debug" if debug or not res["ok"] else ""]))
			images.append(img)
			# Vues à l'échelle du jeu (640 × 360) autour de quelques points du chemin.
			if not debug and res["ok"]:
				var crops: Array[Image] = _game_views(img, res)
				for i: int in crops.size():
					crops[i].save_png(ProjectSettings.globalize_path("%s/%s_graine_%d_vue%d.png" % [out_dir, id, s, i + 1]))
		var old: Image = await _render_old(id)
		old.save_png(ProjectSettings.globalize_path("%s/%s_J7_avant.png" % [out_dir, id]))
		var sheet := _sheet(old, images, id == &"a1")
		sheet.save_png(ProjectSettings.globalize_path("%s/%s_comparaison%s.png" % [out_dir, id, "_debug" if debug else ""]))
	get_tree().quit()


func _render_grid(res: Dictionary, overlay: bool) -> Image:
	var grid: TerrainGrid = res["grid"]
	var vp := SubViewport.new()
	vp.size = Vector2i(grid.size_px())
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	vp.transparent_bg = false
	add_child(vp)
	var root := Node2D.new()
	root.position = -grid.origin
	vp.add_child(root)
	var skin := TerrainSkin.new()
	root.add_child(skin)
	skin.build(grid)
	var marks := _Marks.new()
	marks.res = res
	marks.overlay = overlay
	marks.z_index = 10
	root.add_child(marks)
	for i: int in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	if overlay and res.has("validator"):
		img.convert(Image.FORMAT_RGBA8)
		var v: SectorValidator = res["validator"]
		if v.sim != null:
			for k: Vector2i in v.sim.spots:
				var p := Vector2i(v.sim.spots[k] - grid.origin)
				var col := Color(0.2, 1, 0.3) if v.reachable_set.has(k) else Color(1, 0.15, 0.15)
				img.fill_rect(Rect2i(p + Vector2i(-1, -3), Vector2i(3, 3)).intersection(Rect2i(Vector2i.ZERO, img.get_size())), col)
			for i: int in range(1, v.main_path.size()):
				var a := Vector2(v.sim.spots[v.main_path[i - 1]] - grid.origin)
				var b := Vector2(v.sim.spots[v.main_path[i]] - grid.origin)
				for s: int in 12:
					var q := Vector2i(a.lerp(b, s / 12.0)) + Vector2i(0, -8)
					img.fill_rect(Rect2i(q, Vector2i(2, 2)).intersection(Rect2i(Vector2i.ZERO, img.get_size())), Color(1, 1, 0.2))
	return img


## Secteur J7 rendu comme dans le jeu (rectangles du sol et plateformes), même échelle.
func _render_old(id: StringName) -> Image:
	var def: Dictionary = SectorDefs.SECTORS[id]
	var w: float = def["width"]
	var h: float = def["height"]
	var vp := SubViewport.new()
	vp.size = Vector2i(int(w), int(h))
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := _OldSector.new()
	root.def = def
	root.position = Vector2(0, h - 360.0)
	vp.add_child(root)
	for i: int in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


func _game_views(img: Image, res: Dictionary) -> Array[Image]:
	var out: Array[Image] = []
	var grid: TerrainGrid = res["grid"]
	var v: SectorValidator = res["validator"]
	var path := v.main_path
	if path.is_empty():
		return out
	for f: float in [0.25, 0.7]:
		var k: Vector2i = path[int(path.size() * f)]
		var feet: Vector2 = v.sim.spots[k] - grid.origin
		var x0: int = clampi(int(feet.x) - 320, 0, maxi(0, img.get_width() - 640))
		var y0: int = clampi(int(feet.y) - 200, 0, maxi(0, img.get_height() - 360))
		var crop := img.get_region(Rect2i(x0, y0, mini(640, img.get_width()), mini(360, img.get_height())))
		crop.resize(crop.get_width() * 2, crop.get_height() * 2, Image.INTERPOLATE_NEAREST)
		out.append(crop)
	return out


## Planche : J7 en haut (ou à gauche), puis les variantes, à demi-échelle.
func _sheet(old: Image, images: Array[Image], vertical_sector: bool) -> Image:
	var all: Array[Image] = [old]
	all.append_array(images)
	var scaled: Array[Image] = []
	for im: Image in all:
		var c := im.duplicate() as Image
		c.resize(im.get_width() / 2, im.get_height() / 2, Image.INTERPOLATE_BILINEAR)
		scaled.append(c)
	var gap: int = 12
	var w: int = 0
	var h: int = 0
	for c2: Image in scaled:
		if vertical_sector:
			w += c2.get_width() + gap
			h = maxi(h, c2.get_height())
		else:
			h += c2.get_height() + gap
			w = maxi(w, c2.get_width())
	var sheet := Image.create(w, h, false, Image.FORMAT_RGBA8)
	sheet.fill(Color(0.08, 0.08, 0.1))
	var x: int = 0
	var y: int = 0
	for c3: Image in scaled:
		var src := c3
		if src.get_format() != Image.FORMAT_RGBA8:
			src.convert(Image.FORMAT_RGBA8)
		sheet.blit_rect(src, Rect2i(Vector2i.ZERO, src.get_size()), Vector2i(x, y))
		if vertical_sector:
			x += c3.get_width() + gap
		else:
			y += c3.get_height() + gap
	return sheet


class _Marks:
	extends Node2D
	var res: Dictionary
	var overlay: bool

	func _draw() -> void:
		var sp: Dictionary = res["spawns"]
		var font := ThemeDB.fallback_font
		# Silhouettes provisoires des héros à l'entrée (échelle).
		var e: Vector2 = sp["entry"]
		draw_rect(Rect2(e + Vector2(-6, -28), Vector2(12, 28)), Color(0.3, 0.8, 0.62))
		draw_rect(Rect2(e + Vector2(10, -28), Vector2(12, 28)), Color(0.35, 0.6, 0.95))
		var x: Vector2 = sp["exit"]
		draw_rect(Rect2(x + Vector2(-20, -60), Vector2(40, 60)), Color(1, 0.85, 0.3, 0.25))
		draw_rect(Rect2(x + Vector2(-20, -60), Vector2(40, 60)), Color(1, 0.85, 0.3), false, 2.0)
		for g: Vector2 in sp.get("grunts", []):
			draw_rect(Rect2(g + Vector2(-7, -24), Vector2(14, 24)), Color(0.55, 0.38, 0.25))
			draw_rect(Rect2(g + Vector2(2, -20), Vector2(3, 3)), Color(1, 0.9, 0.5))
		for l: Vector2 in sp.get("lanceurs", []):
			draw_rect(Rect2(l + Vector2(-6, -26), Vector2(12, 26)), Color(0.5, 0.3, 0.55))
		for t: Vector2 in sp.get("trouvailles", []):
			draw_rect(Rect2(t + Vector2(-5, -10), Vector2(10, 10)), Color(1, 0.8, 0.2))
		for h: Vector2 in sp.get("sources", []):
			draw_rect(Rect2(h + Vector2(-8, -6), Vector2(16, 6)), Color(0.3, 0.75, 0.45))
			draw_line(h + Vector2(0, -16), h + Vector2(0, -8), Color(0.5, 1, 0.6), 2.0)
			draw_line(h + Vector2(-4, -12), h + Vector2(4, -12), Color(0.5, 1, 0.6), 2.0)
		if not overlay or not res.has("validator"):
			return
		var v: SectorValidator = res["validator"]
		if v.sim == null:
			return
		for k: Vector2i in v.sim.spots:
			var p: Vector2 = v.sim.spots[k]
			var col := Color(0.2, 1, 0.3, 0.8) if v.reachable_set.has(k) else Color(1, 0.2, 0.2, 0.8)
			draw_rect(Rect2(p + Vector2(-1, -2), Vector2(2, 2)), col)
		for i: int in range(1, v.main_path.size()):
			draw_line(v.sim.spots[v.main_path[i - 1]] + Vector2(0, -6), v.sim.spots[v.main_path[i]] + Vector2(0, -6), Color(1, 1, 0.2), 1.5)
		if not OS.get_cmdline_user_args().has("--errors"):
			return
		var y: float = res["grid"].origin.y + 12.0
		for err: String in res.get("report", {}).get("errors", []):
			draw_string(font, Vector2(res["grid"].origin.x + 6, y), err.left(110), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.3, 0.3))
			y += 12.0


class _OldSector:
	extends Node2D
	var def: Dictionary

	func _draw() -> void:
		var w: float = def["width"]
		var h: float = def["height"]
		var tint: Color = def["tint"]
		draw_rect(Rect2(0, 360 - h - 40, w, h + 80), tint.darkened(0.35))
		var count: int = int(w / 150.0) + 1
		for i: int in count:
			var size := Vector2(90 + (i * 37) % 70, 120 + (i * 53) % 110 + (h - 360.0) * 0.6)
			draw_rect(Rect2(Vector2(i * 150 + 20, 320 - size.y), size), tint)
		for r: Rect2 in def["solid"]:
			draw_rect(r, TestArena.GROUND_COLOR)
		for r2: Rect2 in def["platforms"]:
			draw_rect(r2, TestArena.PLATFORM_COLOR)
		for hz: Rect2 in def["hazards"]:
			draw_rect(hz, Color(0.6, 0.2, 0.15))
		for g: Vector2 in def["grunts"]:
			draw_rect(Rect2(g + Vector2(-7, -24), Vector2(14, 24)), Color(0.55, 0.38, 0.25))
		for l: Vector2 in def["lanceurs"]:
			draw_rect(Rect2(l + Vector2(-6, -26), Vector2(12, 26)), Color(0.5, 0.3, 0.55))
		for t: Vector2 in def["trouvailles"]:
			draw_rect(Rect2(t + Vector2(-5, -10), Vector2(10, 10)), Color(1, 0.8, 0.2))
		for gate: Dictionary in def["gates"]:
			draw_rect(gate["rect"], Color(1, 0.85, 0.3), false, 2.0)
