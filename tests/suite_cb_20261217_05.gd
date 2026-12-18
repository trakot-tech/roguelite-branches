extends RefCounted

func run(t: Node) -> void:
	var cfg: Dictionary = SpriteCatalog.SHEETS[&"mage"]
	var sheet: Texture2D = load(cfg["tex"])
	var white: Texture2D = load(cfg["mask"])
	var regions := SpriteArt.region_mask(&"mage")
	t.check(cfg["frame"] == Vector2i(96, 64) and cfg["pivot"] == Vector2i(48, 56),
		"CB17-05 · cellules et pivot Mage inchangés")
	t.check(sheet.get_size() == Vector2(576, 1152) and white.get_size() == sheet.get_size()
		and regions != null and regions.get_size() == sheet.get_size(),
		"CB17-05 · atlas et masques Mage alignés")
	var body := sheet.get_image()
	var complete := true
	var count := 0
	var grounded := true
	var base := 0
	for name: StringName in cfg["anims"]:
		var info: Dictionary = cfg["anims"][name]
		# Poses d'une case reprises ailleurs dans la planche (CB-20261218-06) : leur case est déjà contrôlée.
		if info.has("col"):
			continue
		base += 1
		for col: int in range(int(info["frames"])):
			var cell := Rect2i(col * 96, int(info["row"]) * 64, 96, 64)
			var box := body.get_region(cell).get_used_rect()
			count += 1
			complete = complete and box.has_area() and box.position.x > 0 and box.position.y > 0
			complete = complete and box.end.x < 96 and box.end.y < 64
			if not name in [&"jump", &"fall"]:
				grounded = grounded and box.end.y == 56
	t.check(complete and base == 18, "CB17-05 · 18 animations, %d cases sans débordement" % count)
	t.check(grounded, "CB17-05 · empreinte des poses au sol alignée au pivot y56")
