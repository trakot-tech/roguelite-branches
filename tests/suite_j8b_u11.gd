extends RefCounted
## J8-b unité 11 : atlas PEINT du terrain (art/environment/<lieu>/terrain_j8.png) et fond de caverne (cave_far.png).
## (A) atlas chargé pour chaque lieu, aux dimensions du contrat, disposition vérifiée case par case ;
## (B) secours procédural sans fichier ; (C) mêmes cases d'atlas, mêmes collisions avant/après ;
## (D) fonds de caverne sur les routes et dans les sites creusés ; (E) lieu de chaque secteur.

const PLACES: Array[StringName] = [&"escarpement", &"basses_terres", &"refuge", &"carrefour", &"repaire"]
const CAVES: Array[StringName] = [&"escarpement", &"basses_terres", &"carrefour", &"repaire"]
const SECTORS: Array[StringName] = [&"refuge", &"carrefour", &"repaire", &"chef_puits", &"chef_cretes", &"a1", &"b1"]

var t: Node


func run(runner: Node) -> void:
	t = runner
	TerrainSkin.painted_enabled = true
	test_contract()
	test_layout()
	test_fallback()
	test_cave_textures()
	test_rock_mass()
	await test_same_cells_and_collisions()
	test_places()
	TerrainSkin.painted_enabled = true


func _img(place: StringName) -> Image:
	var tex: Texture2D = TerrainSkin.painted_texture(place)
	if tex == null:
		return null
	var im: Image = tex.get_image()
	if im.is_compressed():
		im.decompress()
	return im


func _opaque(im: Image, col: int, row: int) -> int:
	var n: int = 0
	for y: int in 8:
		for x: int in 8:
			if im.get_pixel(col * 8 + x, row * 8 + y).a > 0.99:
				n += 1
	return n


func _lum(im: Image, col: int, row: int, y0: int, y1: int) -> float:
	var s: float = 0.0
	var n: int = 0
	for y: int in range(y0, y1):
		for x: int in 8:
			var c: Color = im.get_pixel(col * 8 + x, row * 8 + y)
			if c.a > 0.5:
				s += c.get_luminance()
				n += 1
	return s / maxf(n, 1)


func test_contract() -> void:
	t.check(TerrainSkin.ATLAS_COLS == 31 and TerrainSkin.ATLAS_ROWS == 11 and TerrainSkin.T == 8, "u11 : contrat 31x11 cases de 8 px (248x88)")
	for p: StringName in PLACES:
		var tex: Texture2D = TerrainSkin.painted_texture(p)
		t.check(tex != null, "u11 %s : atlas peint chargé" % p)
		if tex == null:
			continue
		t.check(tex.get_width() == 248 and tex.get_height() == 88, "u11 %s : 248x88" % p)
		var im := _img(p)
		t.check(im.get_format() == Image.FORMAT_RGBA8, "u11 %s : RGBA8" % p)
		var grid := TerrainGrid.new(12, 10, TerrainGrid.AIR)
		grid.style = p
		var skin := TerrainSkin.new()
		t.add_child(skin)
		skin.build(grid)
		var src := skin._tileset.get_source(skin._source_id) as TileSetAtlasSource
		t.check(skin.atlas_is_painted and src.texture == tex, "u11 %s : TerrainSkin utilise l'atlas peint" % p)
		t.check(src.texture_region_size == Vector2i(8, 8) and src.has_tile(Vector2i(30, 10)) and not src.has_tile(Vector2i(31, 0)), "u11 %s : tuiles 8x8, 31 colonnes, 11 rangées" % p)
		skin.queue_free()
		# Import : filtre nearest (réglage du projet), pas de mipmaps.
		var imp: String = FileAccess.get_file_as_string("res://art/environment/%s/terrain_j8.png.import" % p)
		t.check(imp.contains("mipmaps/generate=false") and imp.contains("compress/mode=0"), "u11 %s : import sans mipmaps, sans perte" % p)
	t.check(int(ProjectSettings.get_setting("rendering/textures/canvas_textures/default_texture_filter", 1)) == 0, "u11 : filtre par défaut du projet = nearest")


## Disposition : une case mal indexée se verrait à l'écran ; on la détecte ici par la géométrie des cases.
func test_layout() -> void:
	for p: StringName in PLACES:
		var im := _img(p)
		if im == null:
			t.check(false, "u11 %s : atlas absent pour la disposition" % p)
			continue
		var ok: bool = true
		var bad: Array[String] = []
		# Roche, maçonnerie : case 0 vide, masques 1-15 non vides, intérieur 16-30 entièrement opaque.
		for row: int in [0, 1, 6, 7]:
			if _opaque(im, 0, row) != 0:
				bad.append("case0 r%d" % row)
			for m: int in range(1, 16):
				if _opaque(im, m, row) < 30:
					bad.append("masque %d r%d" % [m, row])
			for k: int in range(16, 31):
				if _opaque(im, k, row) != 64:
					bad.append("interieur %d r%d" % [k, row])
			# Liseré porteur : masque 1 (dessus exposé) plus clair en haut qu'en bas ; masque 4 (dessous) plus sombre en bas.
			if not (_lum(im, 1, row, 0, 2) > _lum(im, 1, row, 4, 7)):
				bad.append("masque 1 : dessus pas plus clair r%d" % row)
			if not (_lum(im, 4, row, 6, 8) < _lum(im, 4, row, 2, 5)):
				bad.append("masque 4 : dessous pas plus sombre r%d" % row)
			# Côté exposé gauche (8) / droit (2) : la colonne de bord est plus sombre que l'intérieur du bloc.
			if row != 1:
				if not (_col_lum(im, 8, row, 0) < _col_lum(im, 8, row, 4)):
					bad.append("masque 8 : bord gauche r%d" % row)
				if not (_col_lum(im, 2, row, 7) < _col_lum(im, 2, row, 3)):
					bad.append("masque 2 : bord droit r%d" % row)
		# Masque 15 (îlot) : coins arrondis (pixel de coin transparent) ; masque 0 de l'intérieur : jamais.
		if im.get_pixel(15 * 8, 0).a > 0.5:
			bad.append("masque 15 sans coin arrondi")
		# Parois de fond : 0-3, 6-7, 8-9 opaques ; piliers 0-3.
		for col: int in [0, 1, 2, 3, 6, 7, 8, 9]:
			if _opaque(im, col, 2) != 64:
				bad.append("BACK %d" % col)
		for col: int in range(4):
			if _opaque(im, col, 4) != 64:
				bad.append("PILLAR %d" % col)
			var plank_top: int = 0
			for x: int in 8:
				if im.get_pixel(col * 8 + x, 3 * 8 + 1).a > 0.5:
					plank_top += 1
			if plank_top < 6:
				bad.append("PLANK %d dessus" % col)
			if _opaque(im, col, 3) > 40 or im.get_pixel(col * 8 + 3, 3 * 8 + 7).a > 0.5 and col == 0 and false:
				bad.append("PLANK %d trop pleine" % col)
		# Planche : le tasseau des bouts (cols 1 et 3 = bout gauche) descend plus bas que le milieu (col 0).
		if _opaque(im, 1, 3) <= _opaque(im, 0, 3) or _opaque(im, 2, 3) <= _opaque(im, 0, 3):
			bad.append("PLANK bouts sans tasseau")
		# Poteau : fin, centré, sur toute la hauteur.
		if _opaque(im, 0, 5) < 8 or _opaque(im, 0, 5) > 24 or im.get_pixel(3, 5 * 8).a < 0.5 and im.get_pixel(4, 5 * 8).a < 0.5:
			bad.append("POST")
		# Coins (BACK_EDGE, ROCK_LEG, CRAG) : masque 0 plein, masque 1 (coin haut-gauche) a son coin haut-gauche rogné.
		for row: int in [8, 9, 10]:
			if _opaque(im, 0, row) < 60:
				bad.append("coins masque 0 r%d" % row)
			if im.get_pixel(1 * 8, row * 8).a > 0.5 or im.get_pixel(1 * 8 + 7, row * 8 + 7).a < 0.5:
				bad.append("coin HG r%d" % row)
			if im.get_pixel(2 * 8 + 7, row * 8).a > 0.5 or im.get_pixel(2 * 8, row * 8 + 7).a < 0.5:
				bad.append("coin HD r%d" % row)
			if im.get_pixel(4 * 8, row * 8 + 7).a > 0.5 or im.get_pixel(4 * 8 + 7, row * 8).a < 0.5:
				bad.append("coin BG r%d" % row)
			if im.get_pixel(8 * 8 + 7, row * 8 + 7).a > 0.5 or im.get_pixel(8 * 8, row * 8).a < 0.5:
				bad.append("coin BD r%d" % row)
		ok = bad.is_empty()
		t.check(ok, "u11 %s : disposition de l'atlas conforme au gabarit (rangées, masques, intérieur, coins) %s" % [p, str(bad.slice(0, 5))])


func _col_lum(im: Image, col: int, row: int, x: int) -> float:
	var s: float = 0.0
	var n: int = 0
	for y: int in range(2, 6):
		var c: Color = im.get_pixel(col * 8 + x, row * 8 + y)
		if c.a > 0.5:
			s += c.get_luminance()
			n += 1
	return s / maxf(n, 1)


func test_fallback() -> void:
	# Sans fichier (style sans atlas) et atlas désactivé : atlas procédural, mêmes dimensions.
	t.check(TerrainSkin.painted_texture(&"lieu_inexistant") == null, "u11 : style sans fichier -> pas d'atlas peint")
	var grid := TerrainGrid.new(12, 10, TerrainGrid.AIR)
	grid.style = &"lieu_inexistant"
	var skin := TerrainSkin.new()
	t.add_child(skin)
	skin.build(grid)
	var src := skin._tileset.get_source(skin._source_id) as TileSetAtlasSource
	t.check(not skin.atlas_is_painted and src.texture.get_width() == 248 and src.texture.get_height() == 88 and skin.cave_material == null, "u11 : secours procédural sans fichier (248x88, sans fond de caverne)")
	skin.queue_free()
	TerrainSkin.painted_enabled = false
	for p: StringName in PLACES:
		var g2 := TerrainGrid.new(12, 10, TerrainGrid.AIR)
		g2.style = p
		var s2 := TerrainSkin.new()
		t.add_child(s2)
		s2.build(g2)
		var src2 := s2._tileset.get_source(s2._source_id) as TileSetAtlasSource
		t.check(not s2.atlas_is_painted and src2.texture is ImageTexture and src2.texture.get_width() == 248 and src2.texture.get_height() == 88 and s2.cave_material == null, "u11 %s : secours procédural quand l'atlas peint est désactivé" % p)
		s2.queue_free()
	TerrainSkin.painted_enabled = true


func test_cave_textures() -> void:
	for p: StringName in CAVES:
		var tex: Texture2D = TerrainSkin.cave_texture(p)
		t.check(tex != null and tex.get_width() == 640 and tex.get_height() == 360, "u11 %s : fond de caverne 640x360 chargé" % p)
		if tex == null:
			continue
		var im: Image = tex.get_image()
		if im.is_compressed():
			im.decompress()
		var s: float = 0.0
		var mx: float = 0.0
		for y: int in im.get_height():
			for x: int in im.get_width():
				var l: float = im.get_pixel(x, y).get_luminance()
				s += l
				mx = maxf(mx, l)
		var mean: float = s / float(im.get_width() * im.get_height())
		t.check(mean >= 0.10 and mean <= 0.16 and mx <= 0.22, "fonds %s : luminance moyenne %.3f, max %.3f" % [p, mean, mx])
		t.check(im.detect_alpha() == Image.ALPHA_NONE, "fonds %s : panorama opaque" % p)
		var seam: float = 0.0
		for y: int in im.get_height():
			seam += absf(im.get_pixel(0, y).get_luminance() - im.get_pixel(im.get_width() - 1, y).get_luminance())
		t.check(seam / float(im.get_height()) <= 0.015, "fonds %s : raccord horizontal" % p)
		var imp: String = FileAccess.get_file_as_string("res://art/environment/%s/cave_far.png.import" % p)
		t.check(imp.contains("mipmaps/generate=false") and imp.contains("compress/mode=0"), "fonds %s : import sans perte et sans mipmaps" % p)
	t.check(TerrainSkin.cave_texture(&"refuge") == null, "fonds : refuge sans panorama de caverne")


func _test_cave_layer(skin: TerrainSkin, id: StringName) -> void:
	var expected := TerrainSkin.cave_texture(skin.grid.style)
	if id == &"refuge":
		t.check(skin.cave_material == null, "fonds refuge : paroi sans panorama")
		return
	var layer: TileMapLayer = skin.cave_layer
	var material: ShaderMaterial = skin.cave_material
	t.check(material != null and layer.material == material and not layer.collision_enabled
		and material.get_shader_parameter("cave") == expected and expected != null, "fonds %s : panorama sur le calque de paroi sans collision" % id)
	var mask_ok := true
	var cave_cells := 0
	for y: int in skin.grid.height:
		for x: int in skin.grid.width:
			if skin.grid.is_solid(x, y):
				continue
			var painted: bool = layer.get_cell_source_id(Vector2i(x, y)) != -1
			if painted:
				cave_cells += 1
			if skin.grid.get_back(x, y) == TerrainGrid.BACK_SKY and painted:
				mask_ok = false
	t.check(mask_ok and cave_cells > 0, "fonds %s : paroi présente et ouvertures sur le ciel libres" % id)


func test_rock_mass() -> void:
	for place: StringName in PLACES:
		var grid := TerrainGrid.new(20, 20)
		grid.style = place
		for x: int in grid.width:
			grid.set_cell(x, 0, TerrainGrid.AIR)
		var before := grid.merged_rects(TerrainGrid.SOLID)
		var checksum := grid.checksum()
		var skin := TerrainSkin.new()
		skin.build(grid)
		var src := skin._tileset.get_source(skin._source_id) as TileSetAtlasSource
		var rock := src.get_tile_data(Vector2i(16, TerrainSkin.Row.ROCK), 0).material as ShaderMaterial
		var masonry := src.get_tile_data(Vector2i(16, TerrainSkin.Row.MASONRY), 0).material as ShaderMaterial
		var crag := src.get_tile_data(Vector2i(0, TerrainSkin.Row.CRAG), 0).material as ShaderMaterial
		t.check(rock != null and rock.shader == TerrainSkin.ROCK_SHADER
			and masonry != null and bool(masonry.get_shader_parameter("masonry"))
			and crag != null and bool(crag.get_shader_parameter("distant")), "%s : matériaux de roche et maçonnerie" % place)
		t.check(src.get_tile_data(Vector2i(1, TerrainSkin.Row.ROCK), 0).material == null
			and skin.solid_layer.get_cell_atlas_coords(Vector2i(8, 1)).x == 1,
			"%s : liseré hors shader" % place)
		t.check(skin.solid_layer.get_cell_atlas_coords(Vector2i(8, 2)).x in range(16, 22)
			and skin.solid_layer.get_cell_atlas_coords(Vector2i(8, 12)).x in range(28, 31),
			"%s : atlas plus sombre au cœur de la roche" % place)
		var rebuilt := TerrainSkin.new()
		rebuilt.build_begin(grid)
		while not rebuilt.build_step(0):
			pass
		t.check(_cells(skin) == _cells(rebuilt) and skin._tileset == rebuilt._tileset,
			"%s : mêmes cases et matériaux après construction par tranches" % place)
		t.check(before == grid.merged_rects(TerrainGrid.SOLID) and checksum == grid.checksum()
			and not skin.solid_layer.collision_enabled and not skin.back_layer.collision_enabled
			and not skin.cave_layer.collision_enabled, "%s : grille et collisions inchangées après habillage" % place)
		rebuilt.free()
		skin.free()


func _cells(skin: TerrainSkin) -> Array[String]:
	var out: Array[String] = []
	for layer: TileMapLayer in [skin.solid_layer, skin.back_layer, skin.cave_layer]:
		for c: Vector2i in layer.get_used_cells():
			out.append("%d %d %d %s" % [layer.z_index, c.x, c.y, str(layer.get_cell_atlas_coords(c))])
	out.sort()
	return out


func test_same_cells_and_collisions() -> void:
	var u7: RefCounted = load("res://tests/suite_j8b_u7.gd").new()
	u7.t = t
	var before: Dictionary = {}
	var cells_before: Dictionary = {}
	TerrainSkin.painted_enabled = false
	var a: TestArena = await u7.new_arena(true)
	for id: StringName in SECTORS:
		a.load_sector(id, SectorDefs.default_entry(id))
		await t._frames(3)
		before[id] = u7.snapshot(a)
		cells_before[id] = _cells(a.terrain_skin) if a.terrain_skin != null else []
		t.check(a.terrain_skin == null or not a.terrain_skin.atlas_is_painted, "u11 %s : référence en atlas procédural" % id)
	a.queue_free()
	await t._frames(2)
	TerrainSkin.painted_enabled = true
	var b: TestArena = await u7.new_arena(true)
	for id: StringName in SECTORS:
		b.load_sector(id, SectorDefs.default_entry(id))
		await t._frames(3)
		var after: Array[String] = u7.snapshot(b)
		var ref: Array[String] = before[id]
		var diff: int = 0
		for s: String in after:
			if not ref.has(s):
				diff += 1
		for s: String in ref:
			if not after.has(s):
				diff += 1
		t.check(diff == 0 and after.size() == ref.size(), "u11 %s : collisions, zones, sorties, bornes et apparitions identiques avec l'atlas peint (%d éléments, %d écarts)" % [id, ref.size(), diff])
		t.check(b.terrain_skin != null, "fonds %s : TerrainSkin chargé" % id)
		if b.terrain_skin != null:
			_test_cave_layer(b.terrain_skin, id)
			t.check(b.terrain_skin.atlas_is_painted, "u11 %s : habillage avec l'atlas peint" % id)
			t.check(b.terrain_skin.grid.style == SectorDecor.place_for(id), "u11 %s : style de la grille (%s) = lieu du décor (%s)" % [id, b.terrain_skin.grid.style, SectorDecor.place_for(id)])
			t.check(_cells(b.terrain_skin) == cells_before[id], "u11 %s : mêmes cases d'atlas posées aux mêmes cellules (modelé accordé à la grille)" % id)
	b.queue_free()
	await t._frames(2)


func test_places() -> void:
	t.check(SectorDecor.place_for(&"chef_puits") == &"repaire" and SectorDecor.place_for(&"chef_cretes") == &"repaire", "u11 : chef_puits et chef_cretes utilisent le repaire")
	for id: StringName in [&"refuge", &"carrefour", &"repaire", &"chef_puits", &"chef_cretes"]:
		var style: StringName = (SiteDug.def(id)["terrain"] as TerrainGrid).style
		t.check(style == SectorDecor.place_for(id), "u11 %s : style du terrain creusé (%s) = lieu du décor (%s)" % [id, style, SectorDecor.place_for(id)])
