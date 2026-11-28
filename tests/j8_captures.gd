extends Node
## Captures finales J8-a : pour chaque graine, la vue d'ENSEMBLE habillée, le PLAN annoté (parcours
## principal en jaune, boucles en cyan), les deux plus grandes ZONES DE COMBAT (vues 1280 × 720 px du monde,
## soit deux écrans de large) et un embranchement de boucle ; puis une planche par route.
## godot --path . res://tests/j8_captures.tscn -- --plan=a1 --seeds=1000,1001 --out=docs/media_j8_v3 [--proposal]

const VIEW := Vector2i(1280, 720)


func _ready() -> void:
	var id: StringName = &"a1"
	var seeds: Array[int] = []
	var out: String = "res://docs/media_j8_v3"
	var proposal: bool = OS.get_cmdline_user_args().has("--proposal")
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--plan="):
			id = StringName(a.substr(7))
		elif a.begins_with("--seeds="):
			for s: String in a.substr(8).split(","):
				seeds.append(int(s))
		elif a.begins_with("--out="):
			out = a.substr(6)
	var dir: String = ProjectSettings.globalize_path(out)
	DirAccess.make_dir_recursive_absolute(dir)
	var sheet_script: GDScript = load("res://tests/j8_sheet.gd")
	var wide: Array[Image] = []
	for s2: int in seeds:
		var res := SectorGenerator.new(SectorPlans.PLANS[id]).generate(s2)
		print(id, " ", s2, " ", res["ok"], " ", res["layout"], " boucles ", res["report"]["bypassable"])
		var prop: Array = EncounterPlanner.propose(res) if proposal else []
		var img: Image = await _render(res, prop)
		img.convert(Image.FORMAT_RGB8)
		var base: String = "%s/%s_graine_%d" % [dir, id, s2]
		if proposal:
			var half := img.duplicate() as Image
			half.resize(img.get_width() / 2, img.get_height() / 2, Image.INTERPOLATE_LANCZOS)
			half.save_png(base + "_rencontres_proposees.png")
			continue
		img.save_png(base + "_ensemble.png")
		wide.append(img)
		var plan: Image = sheet_script.draw(res, 4)
		plan.save_png(base + "_plan_parcours.png")
		var v: SectorValidator = res["validator"]
		var n: int = 1
		for c: Vector2 in _arenas(v):
			_crop(img, c - v.grid.origin).save_png("%s_combat%d.png" % [base, n])
			n += 1
		if not v.loops.is_empty():
			var lp: Dictionary = v.loops[0]
			_crop(img, v.sim.spots[lp["points"][0]] - v.grid.origin).save_png(base + "_embranchement.png")
	if not proposal and not wide.is_empty():
		_sheet(wide, id == &"a1").save_png("%s/%s_planche.png" % [dir, id])
	get_tree().quit()


## Centres des deux plus grandes zones de combat, éloignées l'une de l'autre.
func _arenas(v: SectorValidator) -> Array[Vector2]:
	var list: Array = EncounterPlanner._grounds(v)
	list.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return minf(a["len"], 40) * minf(a["head"], 20) > minf(b["len"], 40) * minf(b["head"], 20))
	var out: Array[Vector2] = []
	for g: Dictionary in list:
		if out.size() < 2 and (out.is_empty() or out[0].distance_to(g["pos"]) > 700.0):
			out.append(g["pos"])
	return out


func _crop(img: Image, c: Vector2) -> Image:
	var w: int = mini(VIEW.x, img.get_width())
	var h: int = mini(VIEW.y, img.get_height())
	var x: int = clampi(int(c.x) - w / 2, 0, img.get_width() - w)
	var y: int = clampi(int(c.y) - int(h * 0.62), 0, img.get_height() - h)
	return img.get_region(Rect2i(x, y, w, h))


func _render(res: Dictionary, prop: Array) -> Image:
	var grid: TerrainGrid = res["grid"]
	var vp := SubViewport.new()
	vp.size = Vector2i(grid.size_px())
	vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	add_child(vp)
	var root := Node2D.new()
	root.position = -grid.origin
	vp.add_child(root)
	var skin := TerrainSkin.new()
	root.add_child(skin)
	skin.build(grid)
	var marks := _Marks.new()
	marks.res = res
	marks.prop = prop
	marks.z_index = 10
	root.add_child(marks)
	for i: int in 3:
		await RenderingServer.frame_post_draw
	var img := vp.get_texture().get_image()
	vp.queue_free()
	return img


func _sheet(images: Array[Image], two_cols: bool) -> Image:
	var cols: int = 2 if two_cols else 1
	var small: Array[Image] = []
	var cw: int = 0
	var chh: int = 0
	for im: Image in images:
		var c := im.duplicate() as Image
		c.resize(im.get_width() / 2, im.get_height() / 2, Image.INTERPOLATE_LANCZOS)
		small.append(c)
		cw = maxi(cw, c.get_width())
		chh = maxi(chh, c.get_height())
	var sheet := Image.create((cw + 10) * cols, (chh + 10) * ceili(float(small.size()) / cols), false, Image.FORMAT_RGB8)
	sheet.fill(Color(0.08, 0.08, 0.1))
	for i: int in small.size():
		sheet.blit_rect(small[i], Rect2i(Vector2i.ZERO, small[i].get_size()), Vector2i((i % cols) * (cw + 10), (i / cols) * (chh + 10)))
	return sheet


class _Marks:
	extends Node2D
	var res: Dictionary
	var prop: Array

	func _draw() -> void:
		var sp: Dictionary = res["spawns"]
		var e: Vector2 = sp["entry"]
		draw_rect(Rect2(e + Vector2(-6, -28), Vector2(12, 28)), Color(0.3, 0.8, 0.62))
		draw_rect(Rect2(e + Vector2(10, -28), Vector2(12, 28)), Color(0.35, 0.6, 0.95))
		draw_rect(Rect2((sp["exit"] as Vector2) + Vector2(-20, -60), Vector2(40, 60)), Color(1, 0.85, 0.3), false, 2.0)
		var ghost: float = 1.0 if prop.is_empty() else 0.25
		for g: Vector2 in sp.get("grunts", []):
			draw_rect(Rect2(g + Vector2(-7, -24), Vector2(14, 24)), Color(0.62, 0.36, 0.2, ghost))
			draw_rect(Rect2(g + Vector2(2, -20), Vector2(3, 3)), Color(1, 0.9, 0.5, ghost))
		for l: Vector2 in sp.get("lanceurs", []):
			draw_rect(Rect2(l + Vector2(-6, -26), Vector2(12, 26)), Color(0.55, 0.3, 0.62, ghost))
		for t: Vector2 in sp.get("trouvailles", []):
			draw_rect(Rect2(t + Vector2(-5, -10), Vector2(10, 10)), Color(1, 0.8, 0.2))
		for h: Vector2 in sp.get("sources", []):
			draw_rect(Rect2(h + Vector2(-8, -6), Vector2(16, 6)), Color(0.3, 0.75, 0.45))
			draw_line(h + Vector2(0, -16), h + Vector2(0, -8), Color(0.5, 1, 0.6), 2.0)
			draw_line(h + Vector2(-4, -12), h + Vector2(4, -12), Color(0.5, 1, 0.6), 2.0)
		# Proposition : contour rouge (fantassin) ou violet (lanceur), n° de groupe et rôle.
		var seen: Dictionary = {}
		for p: Dictionary in prop:
			var q: Vector2 = p["pos"]
			var col := Color(1, 0.25, 0.15) if p["kind"] == &"grunt" else Color(0.85, 0.3, 1)
			draw_rect(Rect2(q + Vector2(-8, -28), Vector2(16, 28)), Color(col, 0.45))
			draw_rect(Rect2(q + Vector2(-8, -28), Vector2(16, 28)), col, false, 2.0)
			if not seen.has(p["group"]):
				seen[p["group"]] = true
				draw_string(ThemeDB.fallback_font, q + Vector2(-40, -44), "%d %s" % [p["group"], p["label"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(0.1, 0.02, 0.02))
				draw_string(ThemeDB.fallback_font, q + Vector2(-42, -46), "%d %s" % [p["group"], p["label"]], HORIZONTAL_ALIGNMENT_LEFT, -1, 28, Color(1, 0.95, 0.8))
