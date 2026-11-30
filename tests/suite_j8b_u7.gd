extends RefCounted
## J8-b unité 7 : (A) fond peint par lieu derrière le terrain creusé J8, sans trou ni bord de texture ;
## (B) sites fixes (refuge, carrefour, repaire) habillés par TerrainSkin sur une grille visuelle distincte, avec
## comparaison avant/après (J7 vs J8 dans le même binaire) des collisions, sens traversables, zones d'interaction,
## points d'apparition, cadre, bornes de caméra — sans aucun écart.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const SITES: Array[StringName] = [&"refuge", &"carrefour", &"repaire"]

var t: Node


func run(runner: Node) -> void:
	t = runner
	await test_painted_backdrop_j8()
	test_pool_sky_bound()
	test_skin_fallback()
	await test_sites_before_after()
	test_site_grid()


func new_arena(generated: bool) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.generated_routes = generated
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	return arena


# --- A : fond peint ------------------------------------------------------------------

func test_painted_backdrop_j8() -> void:
	var arena := await new_arena(true)
	for id: StringName in [&"a1", &"b1"]:
		arena.load_sector(id, "from_refuge")
		await t._frames(3)
		var def: Dictionary = arena._current_def
		t.check(def.has("terrain"), "u7 %s : carte J8 chargée" % id)
		var skin: TerrainSkin = arena.terrain_skin
		var bd: DecorBackdrop = skin.get_node_or_null("Backdrop") as DecorBackdrop
		t.check(bd != null, "u7 %s : fond peint posé sur l'habillage du terrain" % id)
		if bd == null:
			continue
		t.check(bd.z_index < skin.back_layer.z_index and bd.z_index < skin.solid_layer.z_index, "u7 %s : fond derrière les parois de grotte (z %d < %d)" % [id, bd.z_index, skin.back_layer.z_index])
		t.check(not skin._sky.visible and not skin._talus_mesh.visible, "u7 %s : dégradé et silhouettes de secours masqués" % id)
		var top: int = arena.camera.limit_top
		var bottom: int = arena.camera.limit_bottom
		var grid: TerrainGrid = def["terrain"]
		var lowest_sky: float = _lowest_sky(grid)
		t.check(bd._mid[0].position.y + 360.0 == 360.0 and bottom > top + 360, "u7 %s : horizon (bas de mid) au sol de référence y 360, carte plus haute que l'écran (%d px)" % [id, bottom - top])
		t.check(360.0 + bd.extend_down >= lowest_sky and bd._mid_ext.size() == (bd._mid.size() if bd.extend_down > 0.0 else 0), "u7 %s : bord de mid jamais visible : prolongé jusqu'à y %d, ciel le plus bas y %d" % [id, 360 + int(bd.extend_down), int(lowest_sky)])
		# Aucune position de caméra ne montre un trou : far couvre toute la vue, mid ne dépasse pas le bas de la carte.
		var holes: int = 0
		var x_samples: Array[float] = [320.0, 777.0, def["width"] * 0.5, def["width"] - 320.0]
		var steps: int = 12
		for i: int in steps + 1:
			var cy: float = lerpf(top + 180.0, bottom - 180.0, float(i) / steps)
			for cx: float in x_samples:
				arena.camera.global_position = Vector2(cx, cy)
				arena.camera.force_update_scroll()
				bd.update_layers()
				var c: Vector2 = arena.camera.get_screen_center_position()
				var left: float = c.x - 320.0
				var vtop: float = c.y - 180.0
				var vbot: float = c.y + 180.0
				for layer: Array[Sprite2D] in [bd._far, bd._mid]:
					var cover_l: float = INF
					var cover_r: float = -INF
					for s: Sprite2D in layer:
						cover_l = minf(cover_l, s.position.x)
						cover_r = maxf(cover_r, s.position.x + s.texture.get_width())
					if cover_l > left or cover_r < left + 640.0:
						holes += 1

				var far: Sprite2D = bd._far[0]
				# Tolérance de 0,5 px : l'ancrage est arrondi au pixel et le centre d'un pixel écran est à +0,5.
				if far.position.y > vtop + 0.5 or far.position.y + far.texture.get_height() < vbot - 0.5:
					holes += 1
				var mid: Sprite2D = bd._mid[0]
				if mid.position.y != 0.0 or (not bd._mid_ext.is_empty() and bd._mid_ext[0].position.y != 360.0):
					holes += 1
		t.check(holes == 0, "u7 %s : aucun trou ni bord de texture (%d positions de caméra testées, %d défauts)" % [id, (steps + 1) * x_samples.size(), holes])
	# J7 inchangé : le fond reste un enfant du niveau, mid ancré à 360.
	arena.generated_routes = false
	arena.load_sector(&"refuge")
	await t._frames(2)
	var bd7: DecorBackdrop = arena.level.get_node_or_null("Backdrop") as DecorBackdrop
	t.check(bd7 != null and bd7._mid[0].position.y == 0.0 and bd7.extend_down == 0.0 and arena.terrain_skin == null, "u7 : J7 inchangé (fond du niveau, mid à 360, pas d'habillage terrain)")
	arena.queue_free()
	await t._frames(2)


## Bas (y monde) de la dernière cellule d'air à ciel ouvert.
func _lowest_sky(grid: TerrainGrid) -> float:
	var low: float = -1e9
	for y: int in grid.height:
		for x: int in grid.width:
			if grid.get_cell(x, y) == TerrainGrid.AIR and grid.get_back(x, y) == TerrainGrid.BACK_SKY:
				low = maxf(low, grid.origin.y + (y + 1) * 8.0)
	return low


## Toutes les cartes du réservoir : le ciel ouvert ne descend jamais au-delà de la borne de prolongement.
func test_pool_sky_bound() -> void:
	var worst: float = 0.0
	var n: int = 0
	for id: StringName in [&"a1", &"b1"]:
		for i: int in MapPool.size(id):
			var d: Dictionary = MapPool.load_def(id, i)
			worst = maxf(worst, _lowest_sky(d["terrain"]) - 360.0)
			n += 1
	t.check(n == 96 and worst <= 256.0, "u7 : %d cartes du réservoir, ciel ouvert au plus %d px sous y 360 (prolongement borné à 256)" % [n, int(worst)])


func test_skin_fallback() -> void:
	var grid := TerrainGrid.new(20, 12, TerrainGrid.AIR)
	grid.style = &"escarpement"
	var skin := TerrainSkin.new()
	t.add_child(skin)
	skin.build(grid)
	t.check(skin._sky != null and skin._sky.visible and (skin._talus_mesh == null or skin._talus_mesh.visible), "u7 : sans fond peint, le dégradé de secours reste visible")
	skin.queue_free()


# --- B : sites fixes, avant / après ----------------------------------------------------

## Tout ce que la physique et le gameplay voient d'un secteur chargé : corps et zones de collision (position, couches,
## formes, sens traversable), sorties, dangers, bornes de caméra, héros et acteurs posés.
func snapshot(arena: TestArena) -> Array[String]:
	var out: Array[String] = []
	_walk(arena.level, out)
	for g: SectorGate in arena.gates:
		out.append("gate %s %s" % [g.id(), str(g.rect())])
	out.append("camera %d %d %d %d" % [arena.camera.limit_left, arena.camera.limit_top, arena.camera.limit_right, arena.camera.limit_bottom])
	out.append("hero %s" % str(arena.hero.global_position.round()))
	for a: Node in arena.actors.get_children():
		var n2 := a as Node2D
		out.append("actor %s %s" % [a.get_class() if a.get_script() == null else str(a.get_script().resource_path), str(n2.global_position.round()) if n2 else ""])
	out.sort()
	return out


func _walk(n: Node, out: Array[String]) -> void:
	var co := n as CollisionObject2D
	if co != null:
		var shapes: Array[String] = []
		for c: Node in co.get_children():
			var cs := c as CollisionShape2D
			if cs != null and cs.shape != null:
				var sz: String = str((cs.shape as RectangleShape2D).size) if cs.shape is RectangleShape2D else str(cs.shape.get_rect())
				shapes.append("%s %s %s ow=%s dis=%s" % [cs.shape.get_class(), sz, str(cs.position), cs.one_way_collision, cs.disabled])
		out.append("body %s %s L%d M%d mon=%s %s" % [n.get_class(), str(co.global_position), co.collision_layer, co.collision_mask,
			str((co as Area2D).monitoring) if co is Area2D else "-", ",".join(shapes)])
	for c: Node in n.get_children():
		_walk(c, out)


func test_sites_before_after() -> void:
	var before: Dictionary = {}
	var defs_before: Dictionary = {}
	for id: StringName in SITES:
		defs_before[id] = str(SectorDefs.SECTORS[id])
	var a7 := await new_arena(false)
	for id: StringName in SITES:
		a7.load_sector(id, SectorDefs.default_entry(id))
		await t._frames(3)
		before[id] = snapshot(a7)
		t.check(a7.terrain_skin == null, "u7 %s : J7 sans habillage terrain (inchangé)" % id)
	a7.queue_free()
	await t._frames(2)
	var a8 := await new_arena(true)
	a8.site_skin_enabled = true
	a8.dug_sites_enabled = false  # u8-10 : les sites creusés ont leurs propres tests ; ici, le chemin visuel de l'unité 7
	for id: StringName in SITES:
		a8.load_sector(id, SectorDefs.default_entry(id))
		await t._frames(3)
		t.check(a8.terrain_skin != null and a8.terrain_skin.grid != null, "u7 %s : habillé par TerrainSkin (grille visuelle)" % id)
		var after: Array[String] = snapshot(a8)
		var b: Array[String] = before[id]
		var diff: Array[String] = []
		for s: String in after:
			if not b.has(s):
				diff.append("+ " + s)
		for s: String in b:
			if not after.has(s):
				diff.append("- " + s)
		t.check(diff.is_empty() and after.size() == b.size(), "u7 %s : collisions, sens traversables, zones, sorties, bornes caméra et apparitions identiques avant/après (%d éléments comparés, %d écarts)" % [id, b.size(), diff.size()])
		if not diff.is_empty():
			print("   écarts ", id, " : ", diff.slice(0, 6))
		# Aucune collision issue de la grille visuelle : TileMapLayer sans collision.
		t.check(not a8.terrain_skin.solid_layer.collision_enabled and not a8.terrain_skin.back_layer.collision_enabled, "u7 %s : calques visuels sans collision" % id)
		t.check(a8.camera.limit_top == int(SectorDefs.SECTORS[id].get("top", 360.0 - float(SectorDefs.SECTORS[id]["height"]))), "u7 %s : borne haute de caméra = définition fixe" % id)
		t.check(a8.terrain_skin.get_node_or_null("Backdrop") is DecorBackdrop, "u7 %s : fond peint du lieu derrière l'habillage" % id)
		# Retour : le réglage de repli rend l'ancien habillage.
	a8.site_skin_enabled = false
	a8.load_sector(&"refuge", "home")
	await t._frames(2)
	t.check(a8.terrain_skin == null and a8.level.get_node_or_null("Backdrop") != null, "u7 : site_skin_enabled = false rend l'habillage peint J7")
	for id: StringName in SITES:
		t.check(str(SectorDefs.SECTORS[id]) == defs_before[id], "u7 %s : définition fixe non modifiée par le chargement" % id)
	a8.queue_free()
	await t._frames(2)


func test_site_grid() -> void:
	for id: StringName in SITES:
		var def: Dictionary = SectorDefs.SECTORS[id]
		var g: TerrainGrid = SiteGrid.build(id, def)
		t.check(g.size_px().x >= float(def["width"]) and g.size_px().y == float(def["height"]) and g.origin.y == 360.0 - float(def["height"]), "u7 %s : grille visuelle = cadre de la définition (%dx%d cellules)" % [id, g.width, g.height])
		# Chaque rectangle d'origine est couvert (le visuel couvre le bord porteur en x, à ≤ 4 px en y).
		var covered: bool = true
		for r: Rect2 in def["solid"]:
			covered = covered and g.get_cell(g.to_cell(r.position + Vector2(1, 1)).x, g.to_cell(r.position + Vector2(1, 1)).y) == TerrainGrid.SOLID
		for r: Rect2 in def["platforms"]:
			var c0: Vector2i = g.to_cell(r.position + Vector2(1, r.size.y * 0.5))
			var c1: Vector2i = g.to_cell(r.end - Vector2(1, r.size.y * 0.5))
			covered = covered and g.get_cell(c0.x, c0.y) == TerrainGrid.ONE_WAY and g.get_cell(c1.x, c1.y) == TerrainGrid.ONE_WAY
		t.check(covered, "u7 %s : sol et plateformes d'origine couverts par la grille visuelle" % id)
		# Supports (piliers) : de l'air pour la physique, jamais en travers d'un passage, dessinés au fond.
		var gp := SiteGrid.build(id, def, true)
		var bad: int = 0
		var n_sup: int = 0
		for y: int in gp.height:
			for x: int in gp.width:
				var s: int = gp.get_support(x, y)
				if s != TerrainGrid.SUPPORT_NONE:
					n_sup += 1
					if gp.get_cell(x, y) != TerrainGrid.AIR or s != TerrainGrid.SUPPORT_PILLAR:
						bad += 1
				if gp.get_cell(x, y) != g.get_cell(x, y):
					bad += 1
		t.check(bad == 0, "u7 %s : supports au fond seulement (%d cellules), cellules physiques identiques avec ou sans supports" % [id, n_sup])
