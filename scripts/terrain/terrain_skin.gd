class_name TerrainSkin
extends Node2D
## HABILLAGE provisoire du terrain (J8), séparé des données logiques : TileMapLayer + TileSet
## générés par le code (aucune image externe, formes et couleurs temporaires). Les décors définitifs
## remplaceront l'atlas (même découpage 8 px, mêmes rôles de tuiles) sans toucher à la grille.
## Lecture : arêtes éclairées (dessus moussu/herbu, dessous sombre), coins arrondis, cœur des
## massifs plus sombre (profondeur), parois de grotte à l'arrière, ciel et silhouettes lointaines.
## MODELÉ (J8-a v3) : congés dans les angles, voûtes et parois irrégulières, pierriers au pied des
## marches. Purement visuel — les collisions restent les rectangles de la grille ; sur les sols, le
## modelé reste bas (≤ 6 px, au fond des angles) pour ne jamais faire croire à une pente praticable.

const T: int = TerrainGrid.CELL
## Rangées de l'atlas (une par matière) ; colonnes 0–15 : arêtes selon les côtés exposés,
## 16–30 : intérieur (5 profondeurs × 3 veines). ROCK_B / ROCK_C : autres grains de la roche.
enum Row { ROCK = 0, MASONRY = 1, BACK = 2, PLANK = 3, PILLAR = 4, POST = 5, ROCK_B = 6, ROCK_C = 7, BACK_EDGE = 8, ROCK_LEG = 9, CRAG = 10 }
const ATLAS_COLS: int = 31
const ATLAS_ROWS: int = 11
const LEVELS: int = 5
const ROCK_SHADER: Shader = preload("res://scripts/terrain/rock_mass.gdshader")
const ROCK_FORMATIONS := {&"escarpement": 0, &"basses_terres": 1, &"repaire": 2}
## J8-b u11 : atlas PEINT par lieu (RGBA 248x88 = 31x11 cases de 8 px, même disposition que l'atlas procédural).
## Absent ou aux mauvaises dimensions : l'atlas procédural reste le secours.
const PAINTED_PATH: String = "res://art/environment/%s/terrain_j8.png"
## Atlas Organica : bloc de surface 16×16, bloc de masse 16×16, et tablier 16×8.
## Découpé en quarts de 8 px pour respecter les collisions existantes au pixel.
const ORGANICA_TILES := "res://art/environment/organica/tiles.png"
## Fonds de caverne (640x360) échantillonnés uniquement dans le masque des tuiles de paroi.
const CAVE_PATH: String = "res://art/environment/%s/cave_far.png"
const CAVE_MID_PATH: String = "res://art/environment/%s/cave_mid.png"
const CAVE_SHADER: String = """shader_type canvas_item;
uniform sampler2D cave : filter_nearest, repeat_enable;
uniform sampler2D cave_mid : filter_nearest, repeat_enable;
uniform bool has_mid = false;
uniform float shift = 0.0;
uniform float mid_shift = 0.0;
uniform float amount : hint_range(0.0, 1.0) = 0.8;
varying vec2 rock_position;

void vertex() {
	rock_position = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
}

void fragment() {
	vec4 tile = COLOR;
	vec2 uv = vec2(SCREEN_UV.x, clamp(SCREEN_UV.y, 0.0, 359.5 / 360.0));
	vec3 distant = texture(cave, uv + vec2(shift, 0.0)).rgb;
	if (has_mid) {
		vec4 middle = texture(cave_mid, uv + vec2(mid_shift, 0.0));
		distant = mix(distant, middle.rgb, middle.a);
	}
	// Strates et coulures fixées à la paroi, indépendantes du défilement peint.
	vec2 p = floor(rock_position);
	float bend = 5.0 * sin(p.x / 34.0) + 3.0 * sin(p.x / 17.0);
	float bed = mod(p.y + p.x * 0.17 + bend, 43.0);
	float strata = smoothstep(0.0, 3.0, bed) * (1.0 - smoothstep(9.0, 21.0, bed));
	float seep = pow(0.5 + 0.5 * sin(p.x / 11.0 + sin(p.y / 39.0)), 7.0);
	float shade = 1.0 - 0.11 * strata - 0.07 * seep;
	COLOR = vec4(mix(tile.rgb, distant, amount) * shade, tile.a);
}
"""
static var _cave_shader: Shader
## Désactive l'atlas peint (tests du secours, comparaisons avant/après).
static var painted_enabled: bool = true

const PALETTES: Dictionary = {
	&"escarpement": {"rock": Color(0.40, 0.42, 0.42), "lip": Color(0.42, 0.58, 0.36), "under": Color(0.17, 0.19, 0.21),
		"back": Color(0.19, 0.22, 0.25), "sky_top": Color(0.42, 0.55, 0.66), "sky_bottom": Color(0.74, 0.78, 0.74),
		"far": Color(0.50, 0.58, 0.62), "masonry": Color(0.55, 0.52, 0.46)},
	&"basses_terres": {"rock": Color(0.46, 0.36, 0.25), "lip": Color(0.50, 0.58, 0.28), "under": Color(0.22, 0.16, 0.11),
		"back": Color(0.16, 0.12, 0.09), "sky_top": Color(0.58, 0.62, 0.70), "sky_bottom": Color(0.88, 0.80, 0.62),
		"far": Color(0.62, 0.62, 0.55), "masonry": Color(0.68, 0.62, 0.52)},
	# J8-b u7 : sites fixes (grille visuelle SiteGrid). "plain" : ni touffes, ni arbres, ni racines (le décor peint
	# fournit la végétation) ; "plank" : bois des planches, accordé aux fonds peints du lieu.
	&"refuge": {"rock": Color(0.30, 0.26, 0.30), "lip": Color(0.47, 0.40, 0.36), "under": Color(0.12, 0.10, 0.13),
		"back": Color(0.14, 0.12, 0.16), "sky_top": Color(0.38, 0.34, 0.44), "sky_bottom": Color(0.52, 0.44, 0.48),
		"far": Color(0.34, 0.32, 0.40), "masonry": Color(0.42, 0.38, 0.38), "plain": true, "plank": Color(0.42, 0.31, 0.22)},
	&"carrefour": {"rock": Color(0.30, 0.32, 0.37), "lip": Color(0.46, 0.48, 0.53), "under": Color(0.11, 0.12, 0.15),
		"back": Color(0.13, 0.14, 0.18), "sky_top": Color(0.28, 0.32, 0.40), "sky_bottom": Color(0.46, 0.50, 0.56),
		"far": Color(0.32, 0.36, 0.43), "masonry": Color(0.40, 0.42, 0.47), "plain": true, "plank": Color(0.36, 0.34, 0.36)},
	&"repaire": {"rock": Color(0.28, 0.25, 0.32), "lip": Color(0.44, 0.39, 0.50), "under": Color(0.10, 0.08, 0.13),
		"back": Color(0.12, 0.10, 0.16), "sky_top": Color(0.22, 0.20, 0.30), "sky_bottom": Color(0.34, 0.30, 0.42),
		"far": Color(0.26, 0.24, 0.34), "masonry": Color(0.36, 0.33, 0.42), "plain": true, "plank": Color(0.38, 0.33, 0.42)},
}

var grid: TerrainGrid
var palette: Dictionary
var back_layer: TileMapLayer
## Parois BACK_CAVE (et leurs coins) : sous les supports ; reçoit le fond de caverne peint s'il existe.
var cave_layer: TileMapLayer
var cave_material: ShaderMaterial
var solid_layer: TileMapLayer
var _tileset: TileSet
var _source_id: int = 0
var _organica_source_id: int = -1
var _bowel_atlas := false
var _bowel_world_cell := Vector2i.ZERO
const BOWEL_ATLAS = preload("res://scripts/terrain/organica_flesh_atlas.gd")
const BOWEL_TILES := "res://art/environment/organica/bowel_tiles.png"
static var _tileset_cache: Dictionary = {}
static var _source_cache: Dictionary = {}
static var _organica_source_cache: Dictionary = {}
## Distance (cellules, plafonnée) à l'air le plus proche : dégradé de profondeur sans halo en escalier.
var _dist := PackedByteArray()
## Fond peint (parallaxe du lieu) : remplace le dégradé et les silhouettes de secours.
var _painted: Node2D
var _sky: Node2D
var _talus_mesh: Node2D
## Vrai si les tuiles viennent de art/environment/<lieu>/terrain_j8.png (faux : atlas procédural de secours).
var atlas_is_painted: bool = false
static var _palette_cache: Dictionary = {}


func build(p_grid: TerrainGrid, organica_tiles: bool = false, world_offset: Vector2 = Vector2.ZERO) -> void:
	build_begin(p_grid, organica_tiles, world_offset)
	while not build_step(1 << 60):
		pass


## Construction par TRANCHES (habillage préparé hors de l'arbre pendant la génération anticipée) :
## build_begin(), puis build_step(échéance en µs) jusqu'à true. Même résultat que build().
const ST_TALUS: int = 0
const ST_RELIEF: int = 1
const ST_FILL: int = 2
const ST_DONE: int = 3
var _stage: int = ST_TALUS
var _cursor: int = 0


func build_begin(p_grid: TerrainGrid, organica_tiles: bool = false, world_offset: Vector2 = Vector2.ZERO) -> void:
	grid = p_grid
	_bowel_world_cell = Vector2i(((world_offset + grid.origin) / float(T)).floor())
	palette = PALETTES.get(grid.style, PALETTES[&"escarpement"])
	for c: Node in get_children():
		c.queue_free()
	# L'atlas ne dépend que du style : fabriqué une fois, partagé ensuite (J8-b unité 6).
	var key: String = "%s|%s" % [grid.style, "p" if painted_enabled and painted_texture(grid.style) != null else "g"]
	var painted: Texture2D = painted_texture(grid.style) if painted_enabled else null
	var foreground := _organica_texture() if organica_tiles and painted_enabled else null
	_bowel_atlas = BOWEL_ATLAS.supports(foreground)
	if foreground != null:
		key += "|bowel" if _bowel_atlas else "|organica"
	_organica_source_id = -1
	if painted != null:
		palette = _palette_from_atlas(palette, painted)
	if _tileset_cache.has(key):
		_tileset = _tileset_cache[key]
		_source_id = int(_source_cache[key])
		_organica_source_id = int(_organica_source_cache.get(key, -1))
	else:
		_tileset = _make_tileset(painted)
		if foreground != null:
			_organica_source_id = _tileset.add_source(BOWEL_ATLAS.make_source(foreground)) if _bowel_atlas else _add_organica_source(_tileset, foreground)
			_organica_source_cache[key] = _organica_source_id
		_tileset_cache[key] = _tileset
		_source_cache[key] = _source_id
	atlas_is_painted = painted != null
	var bg := _Backdrop.new()
	bg.skin = self
	bg.z_index = -30
	_sky = bg
	add_child(bg)
	cave_layer = TileMapLayer.new()
	cave_layer.tile_set = _tileset
	cave_layer.collision_enabled = false
	cave_layer.position = grid.origin
	cave_layer.z_index = -21
	cave_material = null
	var cave_tex: Texture2D = cave_texture(grid.style) if painted_enabled else null
	if cave_tex != null:
		cave_material = ShaderMaterial.new()
		if _cave_shader == null:
			_cave_shader = Shader.new()
			_cave_shader.code = CAVE_SHADER
		cave_material.shader = _cave_shader
		cave_material.set_shader_parameter("cave", cave_tex)
		var mid: Texture2D = cave_texture(grid.style, true)
		if mid != null:
			cave_material.set_shader_parameter("has_mid", true)
			cave_material.set_shader_parameter("cave_mid", mid)
		cave_layer.material = cave_material
	add_child(cave_layer)
	set_process(cave_material != null)
	back_layer = TileMapLayer.new()
	back_layer.tile_set = _tileset
	back_layer.collision_enabled = false  # collisions : rectangles fusionnés de la grille logique
	back_layer.position = grid.origin
	back_layer.z_index = -20
	add_child(back_layer)
	solid_layer = TileMapLayer.new()
	solid_layer.tile_set = _tileset
	solid_layer.collision_enabled = false
	solid_layer.position = grid.origin
	solid_layer.z_index = -5
	add_child(solid_layer)
	# Les anciennes herbes et congés de roche se dessinent sinon devant la chair.
	_stage = ST_FILL if _organica_source_id >= 0 else ST_TALUS
	_cursor = 0


static func _organica_texture() -> Texture2D:
	var detailed := ResourceLoader.load(BOWEL_TILES, "Texture2D") as Texture2D if ResourceLoader.exists(BOWEL_TILES, "Texture2D") else null
	if BOWEL_ATLAS.supports(detailed):
		return detailed
	if not ResourceLoader.exists(ORGANICA_TILES):
		return null
	var tex := load(ORGANICA_TILES) as Texture2D
	if tex == null or tex.get_width() != 48 or tex.get_height() != 16:
		return null
	return tex


static func _add_organica_source(tiles: TileSet, tex: Texture2D) -> int:
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(T, T)
	for x: int in 6:
		src.create_tile(Vector2i(x, 0))
		if x < 4: # le tablier ne possède qu'une seule rangée
			src.create_tile(Vector2i(x, 1))
	return tiles.add_source(src)


func _process(_delta: float) -> void:
	if cave_material == null or grid == null:
		return
	var cam: Camera2D = get_viewport().get_camera_2d()
	if cam == null:
		return
	var travel: float = cam.get_screen_center_position().x - grid.origin.x
	cave_material.set_shader_parameter("shift", fposmod(roundf(travel * 0.15), 640.0) / 640.0)
	cave_material.set_shader_parameter("mid_shift", fposmod(roundf(travel * 0.30), 640.0) / 640.0)


## Fonds peints du lieu (640x360), ou null.
static func cave_texture(style: StringName, middle: bool = false) -> Texture2D:
	var path: String = (CAVE_MID_PATH if middle else CAVE_PATH) % style
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null or tex.get_width() != 640 or tex.get_height() != 360:
		return null
	return tex


## true quand l'habillage est complet.
func build_step(deadline_usec: int) -> bool:
	while _stage != ST_DONE:
		match _stage:
			ST_TALUS:
				_talus()
				_stage = ST_RELIEF
				_cursor = 0
			ST_RELIEF:
				_relief_chunk(_cursor)
				_cursor += CHUNK
				if _cursor >= grid.width:
					var deco := _Deco.new()
					deco.skin = self
					deco.z_index = -4
					add_child(deco)
					_distances()
					_stage = ST_FILL
					_cursor = 0
			ST_FILL:
				# Calques neufs (vides) : rien à effacer.
				for x: int in grid.width:
					_paint_cell(x, _cursor, false)
				_cursor += 1
				if _cursor >= grid.height:
					_stage = ST_DONE
		if Time.get_ticks_usec() >= deadline_usec:
			break
	return _stage == ST_DONE


## Remplace le ciel dégradé et les silhouettes en maillage par un fond peint (z -30 : derrière les parois de
## grotte à -20, qui gardent la roche sombre à l'arrière des grottes). Purement visuel.
func use_painted_backdrop(node: Node2D) -> void:
	_painted = node
	node.z_index = -30
	if _sky != null:
		_sky.visible = false
	if _talus_mesh != null:
		_talus_mesh.visible = false
	add_child(node)


## Mise à jour localisée (événement qui modifie le terrain) : seules les cellules voisines changent.
func refresh_area(cells: Rect2i) -> void:
	var r := cells.grow(9)  # distance plafonnée à 9 dans _distances()
	_distances()
	for y: int in range(r.position.y, r.end.y):
		for x: int in range(r.position.x, r.end.x):
			_paint_cell(x, y)


func _paint_cell(x: int, y: int, erase: bool = true) -> void:
	if not grid.in_bounds(x, y):
		return
	var c := Vector2i(x, y)
	var h: int = hash(c) & 0xffff
	if erase:
		cave_layer.erase_cell(c)
		back_layer.erase_cell(c)
		solid_layer.erase_cell(c)
	var cell: int = grid.get_cell(x, y)
	if _bowel_atlas and _organica_source_id >= 0:
		var role := BOWEL_ATLAS.exposed_role(cell == TerrainGrid.SOLID, cell == TerrainGrid.ONE_WAY,
			grid.in_bounds(x, y - 1) and not grid.is_solid(x, y - 1),
			grid.in_bounds(x, y + 1) and not grid.is_solid(x, y + 1))
		if role >= 0:
			var world_cell := _bowel_world_cell + c
			var finish := BOWEL_ATLAS.finish_for(world_cell, role,
				grid.in_bounds(x - 1, y) and not grid.is_solid(x - 1, y),
				grid.in_bounds(x + 1, y) and not grid.is_solid(x + 1, y))
			solid_layer.set_cell(c, _organica_source_id, BOWEL_ATLAS.atlas_cell(world_cell, role, finish), finish)
		return
	if cell != TerrainGrid.SOLID:
		var sup: int = grid.get_support(x, y)
		if sup == TerrainGrid.SUPPORT_PILLAR:
			back_layer.set_cell(c, _source_id, Vector2i(h % 4, Row.PILLAR))
		elif sup == TerrainGrid.SUPPORT_ROCK:
			back_layer.set_cell(c, _source_id, Vector2i(_edge_mask(x, y, true), Row.ROCK_LEG))
		elif sup == TerrainGrid.SUPPORT_CRAG:
			back_layer.set_cell(c, _source_id, Vector2i(_edge_mask(x, y, true), Row.CRAG))
		elif grid.get_back(x, y) == TerrainGrid.BACK_CAVE:
			# Ombre portée : la paroi du fond s'assombrit près de la roche (profondeur).
			var near: bool = grid.is_solid(x, y - 1) or grid.is_solid(x - 1, y) or grid.is_solid(x + 1, y) or grid.is_solid(x, y + 1)
			var near2: bool = near or grid.is_solid(x, y - 2) or grid.is_solid(x - 2, y) or grid.is_solid(x + 2, y)
			var col: int = 6 + (h % 2) if near else (8 + (h % 2) if near2 else h % 4)
			var edge: int = _edge_mask(x, y, false)
			cave_layer.set_cell(c, _source_id, Vector2i(col, Row.BACK) if edge == 0 else Vector2i(edge, Row.BACK_EDGE))
		if sup == TerrainGrid.SUPPORT_POST:
			solid_layer.set_cell(c, _source_id, Vector2i(0, Row.POST))
		if cell == TerrainGrid.ONE_WAY:
			if _organica_source_id >= 0:
				solid_layer.set_cell(c, _organica_source_id, Vector2i(4 + posmod(x, 2), 0))
				return
			var l: int = 1 if grid.get_cell(x - 1, y) != TerrainGrid.ONE_WAY else 0
			var r2: int = 2 if grid.get_cell(x + 1, y) != TerrainGrid.ONE_WAY else 0
			solid_layer.set_cell(c, _source_id, Vector2i(l | r2, Row.PLANK))
		return
	if _organica_source_id >= 0:
		var grain := posmod(x, 2)
		if not grid.is_solid(x, y - 1):
			solid_layer.set_cell(c, _organica_source_id, Vector2i(grain, 0))
		elif not grid.is_solid(x, y - 2):
			solid_layer.set_cell(c, _organica_source_id, Vector2i(grain, 1))
		else:
			solid_layer.set_cell(c, _organica_source_id, Vector2i(2 + grain, posmod(y, 2)))
	else:
		var row: int = Row.MASONRY if grid.get_mat(x, y) == TerrainGrid.MAT_MASONRY else [Row.ROCK, Row.ROCK_B, Row.ROCK_C][h % 3]
		var mask: int = 0
		if not grid.is_solid(x, y - 1): mask |= 1
		if not grid.is_solid(x + 1, y): mask |= 2
		if not grid.is_solid(x, y + 1): mask |= 4
		if not grid.is_solid(x - 1, y): mask |= 8
		# Hors de la grille vers le haut d'une région à ciel ouvert : bord exposé.
		if y == 0 and grid.style == &"basses_terres":
			mask |= 1
		var col: int = mask
		if mask == 0:
			# Profondeur légèrement brouillée (pas de bande nette) ; veines par strates inclinées.
			var wob: float = sin(x * 0.37 + y * 0.21) + sin(x * 0.13 - y * 0.41)
			var depth: float = float(_dist[y * grid.width + x]) - 2.0
			var level: int = clampi(roundi(depth * 0.65 + wob * 0.38), 0, LEVELS - 1)
			var band: float = sin((y + 0.28 * x + 3.0 * sin(x * 0.11)) * 0.55)
			col = 16 + level * 3 + (2 if band > 0.86 else 1 if band < -0.75 else 0)
		solid_layer.set_cell(c, _source_id, Vector2i(col, row))
	# Paroi sombre derrière les coins arrondis qui donnent sur une grotte (sinon le ciel y paraît).
	for nb: Vector2i in [Vector2i(0, 1), Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, -1)]:
		var q: Vector2i = c + nb
		if grid.in_bounds(q.x, q.y) and not grid.is_solid(q.x, q.y) and grid.get_back(q.x, q.y) == TerrainGrid.BACK_CAVE:
			cave_layer.set_cell(c, _source_id, Vector2i(6 + (h % 2), Row.BACK))
			break


## Coins d'un arrière-plan (paroi de grotte ou pile rocheuse) qui donnent sur le ciel : bits 1 HG, 2 HD,
## 4 BG, 8 BD — un coin est rogné quand ses deux voisins et la diagonale sont du ciel.
func _edge_mask(x: int, y: int, leg: bool) -> int:
	var m: int = 0
	var bit: int = 1
	for d: Vector2i in [Vector2i(-1, -1), Vector2i(1, -1), Vector2i(-1, 1), Vector2i(1, 1)]:
		if _is_sky(x + d.x, y, leg) and _is_sky(x, y + d.y, leg):
			m |= bit
		bit <<= 1
	return m


func _is_sky(x: int, y: int, leg: bool) -> bool:
	if not grid.in_bounds(x, y) or grid.is_solid(x, y):
		return false
	if leg:
		return grid.get_support(x, y) == 0  # bord d une pile ou d une crête : la cellule voisine est vide
	return grid.get_back(x, y) == TerrainGrid.BACK_SKY and grid.get_support(x, y) == 0


## Distance à l'air (chanfrein en deux passes, plafonnée à 9).
func _distances() -> void:
	var w: int = grid.width
	var h: int = grid.height
	_dist.resize(w * h)
	for i: int in w * h:
		_dist[i] = 9 if grid.cells[i] == TerrainGrid.SOLID else 0
	for y: int in h:
		for x: int in w:
			var i1: int = y * w + x
			if _dist[i1] > 1:
				var m: int = _dist[i1]
				if x > 0: m = mini(m, _dist[i1 - 1] + 1)
				if y > 0: m = mini(m, _dist[i1 - w] + 1)
				_dist[i1] = m
	for y2: int in range(h - 1, -1, -1):
		for x2: int in range(w - 1, -1, -1):
			var i2: int = y2 * w + x2
			if _dist[i2] > 1:
				var m2: int = _dist[i2]
				if x2 < w - 1: m2 = mini(m2, _dist[i2 + 1] + 1)
				if y2 < h - 1: m2 = mini(m2, _dist[i2 + w] + 1)
				_dist[i2] = m2


# --- Modelé (visuel seulement) ------------------------------------------------------------

## Bandes verticales de maillage (64 colonnes), culled une à une par le moteur.
const CHUNK: int = 64


func _relief_chunk(x0: int) -> void:
	var v := PackedVector2Array()
	var c := PackedColorArray()
	for x: int in range(x0, mini(x0 + CHUNK, grid.width)):
		for y: int in range(1, grid.height - 1):
			if grid.cells[y * grid.width + x] != TerrainGrid.SOLID:
				_relief_cell(x, y, v, c)
	if v.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	var mi := MeshInstance2D.new()
	mi.mesh = mesh
	mi.position = grid.origin
	mi.z_index = -5
	add_child(mi)


## Talus lointain : sous les escaliers de plein air, une pente d'éboulis floue À L'ARRIÈRE (couleur fondue
## vers l'horizon, sans collision, sous le héros). La silhouette se lit comme une pente ; les marches
## praticables gardent leur arête nette au premier plan. Jamais plus de 3 rangées au-dessus d'une marche.
func _talus() -> void:
	var w: int = grid.width
	var top := PackedFloat32Array()
	top.resize(w)
	for x: int in w:
		var y: int = 0
		while y < grid.height and not (grid.is_solid(x, y) and grid.get_back(x, maxi(0, y - 1)) == TerrainGrid.BACK_SKY):
			y += 1
		top[x] = y
	var v := PackedVector2Array()
	var c := PackedColorArray()
	var col: Color = palette["rock"].lerp(palette["far"], 0.55).darkened(0.08)
	for x2: int in range(2, w - 2):
		# Ligne lissée : le plus haut des sols voisins, adouci (concave seulement : on ne rogne rien).
		var best: float = top[x2]
		for dx: int in range(-4, 5):
			var t2: float = top[clampi(x2 + dx, 0, w - 1)]
			if t2 < top[x2] and top[x2] - t2 <= 6.0:
				best = minf(best, lerpf(top[x2], t2, 1.0 - absf(dx) / 5.0))
		var lift: float = minf(3.0, top[x2] - best)
		if lift < 0.4 or top[x2] >= grid.height:
			continue
		var p := Vector2(x2 * T, top[x2] * T)
		_quad(v, c, p + Vector2(0, -lift * T), p + Vector2(T, -lift * T), p + Vector2(T, 0), p, col)
	if v.is_empty():
		return
	var arrays: Array = []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = v
	arrays[Mesh.ARRAY_COLOR] = c
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays, [], {}, Mesh.ARRAY_FLAG_USE_2D_VERTICES)
	var mi := MeshInstance2D.new()
	mi.mesh = mesh
	mi.position = grid.origin
	mi.z_index = -22  # derrière les parois et le terrain, devant le ciel
	mi.visible = _painted == null
	_talus_mesh = mi
	add_child(mi)


func _rock_at(x: int, y: int) -> bool:
	return grid.in_bounds(x, y) and grid.is_solid(x, y) and grid.get_mat(x, y) == TerrainGrid.MAT_ROCK


func _n01(x: int, y: int, k: int) -> float:
	return float(hash(Vector3i(x, y, k)) & 0xff) / 255.0


## Épaisseur (px) du modelé au sommet de maille `u` d'une face : `d` = sens de la face (air -> roche),
## `s` = axe de la face. `corner` : valeurs aux distances 0, 1, 2 d'un angle rentrant ; `rough` : relief libre.
func _bulge(x: int, y: int, d: Vector2i, s: Vector2i, u: int, corner: Array, rough: float) -> float:
	# Sommet u (0 ou 1) entre la cellule précédente et la suivante le long de la face.
	var p := Vector2i(x, y) + s * u
	var out: float = _n01(p.x, p.y, 11 + d.x * 3 + d.y) * rough
	for side: int in [-1, 1]:
		for k: int in 3:
			# k-ième face de ce côté du sommet.
			var q: Vector2i = p + s * (k if side > 0 else -k - 1)
			if grid.is_solid(q.x, q.y):
				# angle rentrant : mur en travers
				if grid.get_mat(q.x, q.y) == TerrainGrid.MAT_ROCK:
					out = maxf(out, float(corner[k]) * (0.75 + 0.45 * _n01(q.x, q.y, 5)))
				break
			if not grid.is_solid(q.x + d.x, q.y + d.y):
				# angle sortant : on s'efface
				out *= [0.0, 0.55, 0.85][k]
				break
	return out


func _relief_cell(x: int, y: int, v: PackedVector2Array, c: PackedColorArray) -> void:
	var rock: Color = palette["rock"]
	var under: Color = palette["under"]
	var lip: Color = palette["lip"]
	var p := Vector2(x * T, y * T)
	if grid.cells[y * grid.width + x] == TerrainGrid.HAZARD:
		return
	# Voûte : bosses libres, angles largement repris.
	if _rock_at(x, y - 1):
		var a: float = _bulge(x, y, Vector2i(0, -1), Vector2i(1, 0), 0, [8, 5, 2], 3.4)
		var b: float = _bulge(x, y, Vector2i(0, -1), Vector2i(1, 0), 1, [8, 5, 2], 3.4)
		if a > 0.4 or b > 0.4:
			# Remonte de 2 px dans la roche pour effacer le liseré sombre de la tuile.
			_quad(v, c, p + Vector2(0, -minf(2.0, a)), p + Vector2(8, -minf(2.0, b)), p + Vector2(8, b), p + Vector2(0, a), rock.darkened(0.14))
			_quad(v, c, p + Vector2(0, maxf(0, a - 2)), p + Vector2(8, maxf(0, b - 2)), p + Vector2(8, b), p + Vector2(0, a), under.lerp(rock, 0.12))
	# Parois.
	for d: int in [-1, 1]:
		if _rock_at(x + d, y):
			var a2: float = _bulge(x, y, Vector2i(d, 0), Vector2i(0, 1), 0, [4, 2, 0], 2.2)
			var b2: float = _bulge(x, y, Vector2i(d, 0), Vector2i(0, 1), 1, [4, 2, 0], 2.2)
			if a2 > 0.4 or b2 > 0.4:
				var e: float = 8.0 if d > 0 else 0.0
				_quad(v, c, p + Vector2(e, 0), p + Vector2(e - d * a2, 0), p + Vector2(e - d * b2, 8), p + Vector2(e, 8), rock.darkened(0.26 if d < 0 else 0.2))
	# Sol : pierrier bas, seulement au fond des angles rentrants.
	if _rock_at(x, y + 1):
		var a3: float = _bulge(x, y, Vector2i(0, 1), Vector2i(1, 0), 0, [5, 2, 0], 0.0)
		var b3: float = _bulge(x, y, Vector2i(0, 1), Vector2i(1, 0), 1, [5, 2, 0], 0.0)
		if a3 > 0.4 or b3 > 0.4:
			_quad(v, c, p + Vector2(0, 8 - a3), p + Vector2(8, 8 - b3), p + Vector2(8, 8), p + Vector2(0, 8), rock.darkened(0.10))
			_quad(v, c, p + Vector2(0, 8 - a3), p + Vector2(8, 8 - b3), p + Vector2(8, minf(8, 9.2 - b3)), p + Vector2(0, minf(8, 9.2 - a3)), lip.lerp(rock, 0.45))


func _quad(v: PackedVector2Array, c: PackedColorArray, p0: Vector2, p1: Vector2, p2: Vector2, p3: Vector2, col: Color) -> void:
	v.append_array(PackedVector2Array([p0, p1, p2, p0, p2, p3]))
	for i: int in 6:
		c.append(col)


# --- Atlas procédural -----------------------------------------------------------------

## Atlas peint du lieu, ou null (fichier absent, non importé, ou dimensions hors contrat).
static func painted_texture(style: StringName) -> Texture2D:
	var path: String = PAINTED_PATH % style
	if not ResourceLoader.exists(path):
		return null
	var tex := load(path) as Texture2D
	if tex == null or tex.get_width() != T * ATLAS_COLS or tex.get_height() != T * ATLAS_ROWS:
		return null
	return tex


## Couleurs du modelé (bosses, congés) reprises de l'atlas peint : le relief en maillage reste accordé aux tuiles.
static func _palette_from_atlas(base: Dictionary, tex: Texture2D) -> Dictionary:
	var key: String = tex.resource_path
	if _palette_cache.has(key):
		return _palette_cache[key]
	var out: Dictionary = base.duplicate()
	var img: Image = tex.get_image()
	if img != null and not img.is_empty():
		if img.is_compressed():
			img.decompress()
		# Roche : moyenne de l'intérieur moyen (profondeur 2, veine neutre) ; liseré : ligne 1 d'un dessus ;
		# dessous sombre : dernière ligne d'un dessous.
		var rock := _avg(img, 16 + 2 * 3, Row.ROCK)
		out["rock"] = rock
		out["lip"] = img.get_pixel(1 * T + 3, Row.ROCK * T + 1)
		out["under"] = img.get_pixel(4 * T + 3, Row.ROCK * T + T - 1)
		out["back"] = _avg(img, 0, Row.BACK)
	_palette_cache[key] = out
	return out


static func _avg(img: Image, col: int, row: int) -> Color:
	var r: float = 0.0
	var g: float = 0.0
	var b: float = 0.0
	for y: int in T:
		for x: int in T:
			var c: Color = img.get_pixel(col * T + x, row * T + y)
			r += c.r
			g += c.g
			b += c.b
	var n: float = float(T * T)
	return Color(r / n, g / n, b / n)


func _make_tileset(painted: Texture2D = null) -> TileSet:
	if painted != null:
		return _tileset_from(painted)
	var img := Image.create(T * ATLAS_COLS, T * ATLAS_ROWS, false, Image.FORMAT_RGBA8)
	var rock: Color = palette["rock"]
	var mas: Color = palette["masonry"]
	for m: int in 16:
		_rim_tile(img, m, Row.ROCK, rock, false)
		_rim_tile(img, m, Row.ROCK_B, rock, false)
		_rim_tile(img, m, Row.ROCK_C, rock, false)
		_rim_tile(img, m, Row.MASONRY, mas, true)
	for k: int in LEVELS * 3:
		for rr: int in [Row.ROCK, Row.ROCK_B, Row.ROCK_C]:
			_inner_tile(img, 16 + k, rr, rock, k, false)
		_inner_tile(img, 16 + k, Row.MASONRY, mas, k, true)
	for i: int in 4:
		_back_tile(img, i, Row.BACK, palette["back"])
		# Piles d'arrière-plan : nettement plus sombres et désaturées que la maçonnerie jouable,
		# sans arête éclairée — elles ne se lisent pas comme un solide.
		_back_tile(img, i, Row.PILLAR, Color(mas.v * 0.42, mas.v * 0.40, mas.v * 0.42).lerp(palette["far"], 0.42))
	# Paroi du fond ombrée près de la roche (6–7 : contact, 8–9 : pénombre).
	for j: int in 2:
		_back_tile(img, 6 + j, Row.BACK, palette["back"].darkened(0.24))
		_back_tile(img, 8 + j, Row.BACK, palette["back"].darkened(0.12))
	for em: int in 16:
		_edge_tile(img, em, Row.BACK_EDGE, palette["back"].darkened(0.1))
		# Crêtes lointaines : teinte des montagnes de fond (jamais prises pour un obstacle).
		_edge_tile(img, em, Row.CRAG, palette["far"].lerp(palette["sky_bottom"], 0.12))
		_edge_tile(img, em, Row.ROCK_LEG, Color(rock.v, rock.v, rock.v).darkened(0.35).lerp(palette["far"], 0.45))  # froid et pâle : jamais pris pour un mur
	for p: int in 4:
		_plank_tile(img, p)
	_post_tile(img)
	return _tileset_from(ImageTexture.create_from_image(img))


func _tileset_from(tex: Texture2D) -> TileSet:
	var ts := TileSet.new()
	ts.tile_size = Vector2i(T, T)
	var src := TileSetAtlasSource.new()
	src.texture = tex
	src.texture_region_size = Vector2i(T, T)
	var rock := _rock_material(false, false)
	var masonry := _rock_material(true, false)
	var crag := _rock_material(false, true)
	for r: int in ATLAS_ROWS:
		for cx: int in ATLAS_COLS:
			var coords := Vector2i(cx, r)
			src.create_tile(coords)
			# Seul l'intérieur est modulé. Les arêtes gardent le liseré de l'atlas.
			if r == Row.CRAG and cx < 16:
				src.get_tile_data(coords, 0).material = crag
			elif cx >= 16:
				match r:
					Row.ROCK, Row.ROCK_B, Row.ROCK_C:
						src.get_tile_data(coords, 0).material = rock
					Row.MASONRY:
						src.get_tile_data(coords, 0).material = masonry
	_source_id = ts.add_source(src)
	return ts


func _rock_material(masonry: bool, distant: bool) -> ShaderMaterial:
	var material := ShaderMaterial.new()
	material.shader = ROCK_SHADER
	material.set_shader_parameter("formation", ROCK_FORMATIONS.get(grid.style, 3))
	material.set_shader_parameter("masonry", masonry)
	material.set_shader_parameter("distant", distant)
	return material


func _px(img: Image, tx: int, ty: int, x: int, y: int, c: Color) -> void:
	img.set_pixel(tx * T + x, ty * T + y, c)


func _noise(tx: int, ty: int, x: int, y: int) -> float:
	return float(hash(Vector3i(tx * 8 + x, ty * 8 + y, 17)) % 1000) / 1000.0


func _rim_tile(img: Image, mask: int, row: int, base: Color, masonry: bool) -> void:
	var lip: Color = palette["lip"] if not masonry else base.lightened(0.25)
	var under: Color = palette["under"]
	for y: int in T:
		for x: int in T:
			var n: float = _noise(mask, row, x, y)
			var c: Color = base.darkened(0.06 + n * 0.10)
			if masonry and (y % 4 == 3 or (x + (4 if (y / 4) % 2 == 1 else 0)) % 8 == 0):
				c = base.darkened(0.30)  # joints de maçonnerie
			if mask & 8 and x == 0: c = c.darkened(0.25)
			if mask & 2 and x == T - 1: c = c.darkened(0.30)
			if mask & 4 and y >= T - 2: c = under if y == T - 1 else c.darkened(0.25)
			if mask & 1:
				if y == 0: c = lip.lightened(0.15)
				elif y == 1: c = lip
				elif y == 2 and n > 0.5: c = lip.darkened(0.2)
			# Coins arrondis : la paroi n'est pas une boîte (maçonnerie : arêtes vives).
			var cut: bool = false
			var up_r: float = 1.5 if masonry else 4.0
			var low_r: float = 1.5 if masonry else 5.5
			for cn: Array in [[1, 8, x, y, up_r], [1, 2, T - 1 - x, y, up_r], [4, 8, x, T - 1 - y, low_r], [4, 2, T - 1 - x, T - 1 - y, low_r]]:
				if (mask & int(cn[0])) and (mask & int(cn[1])) and float(cn[2]) < cn[4] and float(cn[3]) < cn[4]:
					var dr: float = Vector2(float(cn[4]) - cn[2] - 0.5, float(cn[4]) - cn[3] - 0.5).length() - float(cn[4])
					if dr > 0.0:
						cut = true
					elif dr > -1.4:
						c = lip if int(cn[0]) == 1 else under
			_px(img, mask, row, x, y, Color(0, 0, 0, 0) if cut else c)


## Intérieur : `k` = profondeur (k / 3) et veine (k % 3 : neutre, sombre, claire).
func _inner_tile(img: Image, col: int, row: int, base: Color, k: int, masonry: bool) -> void:
	var dark: float = 0.15 + 0.065 * (k / 3)
	var vein: int = k % 3
	for y: int in T:
		for x: int in T:
			var n: float = _noise(col, row, x, y)
			var c: Color = base.darkened(dark + n * 0.07)
			if vein == 1:
				c = c.darkened(0.06)
			elif vein == 2 and n > 0.35:
				c = c.lightened(0.045)
			if n > 0.965:
				c = base.darkened(maxf(0.0, dark - 0.12))  # éclats
			if masonry and (y % 4 == 3 or (x + (4 if (y / 4) % 2 == 1 else 0)) % 8 == 0):
				c = c.darkened(0.2)
			_px(img, col, row, x, y, c)


func _back_tile(img: Image, col: int, row: int, base: Color) -> void:
	for y: int in T:
		for x: int in T:
			var n: float = _noise(col + 40, row, x, y)
			var c: Color = base.darkened(n * 0.12)
			if (x + y * 3 + col) % 11 == 0:
				c = base.lightened(0.06)
			_px(img, col, row, x, y, c)


func _edge_tile(img: Image, mask: int, row: int, base: Color) -> void:
	_back_tile(img, mask, row, base)
	for y: int in T:
		for x: int in T:
			for cn: Array in [[1, x, y], [2, T - 1 - x, y], [4, x, T - 1 - y], [8, T - 1 - x, T - 1 - y]]:
				if (mask & int(cn[0])) and float(cn[1]) < 6.0 and float(cn[2]) < 6.0 and Vector2(5.5 - cn[1], 5.5 - cn[2]).length() > 6.0:
					_px(img, mask, row, x, y, Color(0, 0, 0, 0))


## Planche traversable : bois clair, extrémités marquées (1 = bout gauche, 2 = bout droit).
func _plank_tile(img: Image, ends: int) -> void:
	var wood: Color = palette.get("plank", Color(0.55, 0.40, 0.24))
	for y: int in T:
		for x: int in T:
			var c := Color(0, 0, 0, 0)
			if y <= 3:
				c = wood.lightened(0.18) if y == 0 else wood.darkened(_noise(ends, 9, x, y) * 0.2)
				if y == 3: c = wood.darkened(0.4)
				if (ends & 1 and x == 0) or (ends & 2 and x == T - 1): c = wood.darkened(0.45)
			elif y <= 5 and ((ends & 1 and x <= 1) or (ends & 2 and x >= T - 2)):
				c = wood.darkened(0.5)  # tasseau sous le bout
			_px(img, ends, Row.PLANK, x, y, c)


func _post_tile(img: Image) -> void:
	var wood := Color(0.42, 0.30, 0.18)
	for y: int in T:
		for x: int in T:
			var c := Color(0, 0, 0, 0)
			if x >= 3 and x <= 4:
				c = wood if x == 3 else wood.darkened(0.3)
			_px(img, 0, Row.POST, x, y, c)


# --- Fond et détails ------------------------------------------------------------------

class _Backdrop:
	extends Node2D
	var skin: TerrainSkin

	func _draw() -> void:
		var g := skin.grid
		var size := g.size_px()
		var top: Color = skin.palette["sky_top"]
		var bottom: Color = skin.palette["sky_bottom"]
		var steps: int = 24
		for i: int in steps:
			var t: float = float(i) / steps
			draw_rect(Rect2(g.origin + Vector2(-64, size.y * t - 64), Vector2(size.x + 128, size.y / steps + 2 + (128 if i == steps - 1 else 0))), top.lerp(bottom, t))
		# Silhouettes lointaines (crêtes) : deux plans, sans collision.
		var far: Color = skin.palette["far"]
		for layer: int in 2:
			var pts := PackedVector2Array()
			var base_y: float = g.origin.y + size.y * (0.55 + 0.15 * layer)
			pts.append(Vector2(g.origin.x - 64, g.origin.y + size.y + 64))
			var x: float = -64.0
			var k: int = 0
			while x <= size.x + 64:
				var hgt: float = 40.0 + float(hash(Vector2i(k, layer + int(g.style.hash() % 97))) % 90)
				pts.append(Vector2(g.origin.x + x, base_y - hgt * (1.0 - 0.35 * layer)))
				x += 48.0 + float(hash(Vector2i(layer, k)) % 40)
				k += 1
			pts.append(Vector2(g.origin.x + size.x + 64, g.origin.y + size.y + 64))
			draw_colored_polygon(pts, far.darkened(0.12 * layer).lerp(bottom, 0.35 - 0.15 * layer))


class _Deco:
	extends Node2D
	var skin: TerrainSkin

	func _draw() -> void:
		var g := skin.grid
		var lip: Color = skin.palette["lip"]
		var plain: bool = skin.palette.get("plain", false)
		for y: int in range(1, g.height):
			for x: int in g.width:
				var h: int = hash(Vector2i(x, y * 3)) % 100
				var p := g.origin + Vector2(x * TerrainSkin.T, y * TerrainSkin.T)
				if plain:
					continue  # sites fixes : pas de végétation procédurale (ronces : aucune dans ces sites)
				# Touffes sur les dessus exposés.
				if g.is_solid(x, y) and not g.is_solid(x, y - 1) and g.get_cell(x, y - 1) == TerrainGrid.AIR and h < 22 and g.get_mat(x, y) == TerrainGrid.MAT_ROCK:
					draw_line(p + Vector2(2, 0), p + Vector2(1, -3), lip.lightened(0.1), 1.0)
					draw_line(p + Vector2(5, 0), p + Vector2(6, -2), lip, 1.0)
				# Arbres clairsemés sur les replats à ciel ouvert (silhouettes ; aucune collision).
				if h == 7 and g.get_mat(x, y) == TerrainGrid.MAT_ROCK and g.is_solid(x, y) and g.is_solid(x - 2, y) and g.is_solid(x + 2, y) \
						and g.get_back(x, y - 1) == TerrainGrid.BACK_SKY and g.headroom(x, y - 1, 16) >= 16 and not g.is_solid(x - 2, y - 1) and not g.is_solid(x + 2, y - 1):
					_tree(p + Vector2(4, 0), hash(Vector2i(x, 77)) & 0xffff)
				# Racines / concrétions sous les plafonds.
				if g.is_solid(x, y - 1) and not g.is_solid(x, y) and h < 10 and g.get_mat(x, y - 1) == TerrainGrid.MAT_ROCK:
					var len: float = 3.0 + float(h % 5)
					draw_line(p + Vector2(4, 0), p + Vector2(4 + (h % 3) - 1, len), skin.palette["under"].lightened(0.15), 1.0)
				# Ronces.
				if g.get_cell(x, y) == TerrainGrid.HAZARD:
					var thorn := Color(0.55, 0.22, 0.18)
					draw_rect(Rect2(p + Vector2(0, 4), Vector2(8, 4)), thorn.darkened(0.3))
					for i: int in 3:
						draw_line(p + Vector2(1 + i * 3, 8), p + Vector2(2 + i * 3, 1 + (h + i) % 3), thorn, 1.0)

	func _tree(p: Vector2, h: int) -> void:
		var dark: Color = skin.palette["under"].lerp(skin.palette["far"], 0.35)
		var leaf: Color = skin.palette["lip"].darkened(0.35).lerp(skin.palette["far"], 0.3)
		var tall: float = 26.0 + h % 22
		if skin.grid.style == &"escarpement":
			# Conifère : étages de plus en plus étroits.
			draw_line(p, p + Vector2(0, -tall), dark, 2.0)
			for i: int in 4:
				var y0: float = -tall * (0.28 + 0.19 * i)
				var w: float = 9.0 - 1.9 * i
				draw_colored_polygon(PackedVector2Array([p + Vector2(-w, y0), p + Vector2(w, y0), p + Vector2(0, y0 - tall * 0.3)]), leaf.darkened(0.06 * (3 - i)))
		elif h % 3 == 0:
			# Arbre mort, penché.
			var lean: float = float(h % 9) - 4.0
			var top := p + Vector2(lean, -tall * 0.8)
			draw_line(p, top, dark, 2.0)
			draw_line(p.lerp(top, 0.55), p.lerp(top, 0.55) + Vector2(8, -9), dark, 1.0)
			draw_line(p.lerp(top, 0.75), p.lerp(top, 0.75) + Vector2(-7, -8), dark, 1.0)
		else:
			draw_line(p, p + Vector2(0, -tall * 0.6), dark, 2.0)
			for j: int in 4:
				draw_circle(p + Vector2(-6 + 4 * j, -tall * (0.6 + 0.1 * (j % 2))), 6.0 + (h >> j) % 3, leaf.darkened(0.05 * j))
