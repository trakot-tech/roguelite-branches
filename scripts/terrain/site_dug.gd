class_name SiteDug
extends RefCounted
## J8-b unités 8 à 10 : sites fixes CREUSÉS dans la montagne (refuge, carrefour, repaire), « à la Dead Cells /
## Nine Sols ». Décision [V] du joueur : AUCUNE plateforme flottante. Toute surface où l'on marche est le dessus
## d'une masse rattachée au massif : corniches épaisses collées aux parois, marches, gradins, culées.
## Grilles d'AUTEUR construites par un script déterministe (aucun hasard) : on part d'un massif plein, on creuse.
## Les collisions viennent de la grille (comme les cartes générées) ; elles passent SectorValidator.audit_masses
## à zéro défaut. Utilisé seulement quand les routes générées (J8) sont actives ; J7 garde SectorDefs.SECTORS.
## Cartes FIXES : une seule version ; l'identité {p, c, v} est annoncée à l'invité, qui reconstruit la même grille
## localement et vérifie l'empreinte (grille, origine, entrées, sorties).

const VERSION: int = 1
const C: int = TerrainGrid.CELL
## Lieux creusés -> forme de la grille. Les rencontres de test des chefs partagent la chambre du repaire.
const SHAPES: Dictionary = {
	&"refuge": &"refuge", &"carrefour": &"carrefour", &"repaire": &"repaire",
	&"chef_puits": &"repaire", &"chef_cretes": &"repaire",
}
const STYLES: Dictionary = {&"refuge": &"refuge", &"carrefour": &"carrefour", &"repaire": &"repaire"}
## Cache : une grille par forme (immuable : les définitions en font une copie).
static var _cache: Dictionary = {}


static func has_site(id: StringName) -> bool:
	return SHAPES.has(id)


## Grille d'un lieu (copie indépendante).
static func grid(id: StringName) -> TerrainGrid:
	var shape: StringName = SHAPES[id]
	if not _cache.has(shape):
		match shape:
			&"refuge":
				_cache[shape] = _build_refuge()
			&"carrefour":
				_cache[shape] = _build_carrefour()
			_:
				_cache[shape] = _build_repaire()
	return (_cache[shape] as TerrainGrid).duplicate_grid()


## Définition de secteur creusée : mêmes clés que SectorDefs (entrées, sorties, placements, chef…) ; les rectangles
## de collision viennent de la grille (cadre invisible compris), `terrain` porte la grille pour l'habillage et la navigation.
static func def(id: StringName) -> Dictionary:
	var base: Dictionary = (SectorDefs.SECTORS[id] as Dictionary).duplicate(true)
	var g: TerrainGrid = grid(id)
	var size: Vector2 = g.size_px()
	var top: float = g.origin.y
	var bottom: float = top + size.y
	var d: Dictionary = base
	d["width"] = size.x
	d["height"] = size.y
	d["top"] = top
	d["bottom"] = bottom
	var shape: StringName = SHAPES[id]
	g.style = STYLES[shape]
	var overrides: Dictionary = _overrides(id)
	for k: String in overrides:
		d[k] = overrides[k]
	var solid: Array[Rect2] = g.merged_rects(TerrainGrid.SOLID)
	var pad: float = 64.0
	solid.append(Rect2(g.origin.x - pad, top - pad, pad, size.y + pad * 2.0))
	solid.append(Rect2(g.origin.x + size.x, top - pad, pad, size.y + pad * 2.0))
	solid.append(Rect2(g.origin.x, top - pad, size.x, pad))
	solid.append(Rect2(g.origin.x, bottom, size.x, pad))
	d["solid"] = solid
	d["platforms"] = g.one_way_rects()
	d["hazards"] = g.hazard_rects()
	d["terrain"] = g
	# Navigation des bots : les obstacles destructibles (acteurs, hors grille de collision) comptent comme roche dans la
	# grille de navigation, sinon le plan de déplacement les traverse en ligne droite. Aucun effet sur la physique.
	if d.has("fragile"):
		var ng: TerrainGrid = g.duplicate_grid()
		for fr: Dictionary in d["fragile"]:
			var r: Rect2 = fr["rect"]
			var a: Vector2i = ng.to_cell(r.position + Vector2(1, 1))
			var b: Vector2i = ng.to_cell(r.end - Vector2(1, 1))
			_rect(ng, a.x, a.y, b.x + 1, b.y + 1, TerrainGrid.SOLID)
		d["nav_terrain"] = ng
	d.erase("generated")  # pas de génération : carte fixe
	d["gen"] = {"p": "site:%s" % id, "c": identity_checksum(g, d), "v": VERSION}
	return d


## Empreinte d'identité : grille (cellules, calques), origine, entrées, sorties et placements.
static func identity_checksum(g: TerrainGrid, d: Dictionary) -> String:
	var parts: Array = [g.checksum(), var_to_str(g.origin)]
	for k: String in ["entries", "gates", "fragile", "boss", "sources"]:
		var value: Variant = d.get(k, null)
		if k == "gates" and value is Array:
			# Conserve les libellés historiques utilisés dans les empreintes sauvegardées.
			value = value.duplicate(true)
			for gate: Dictionary in value:
				match gate["id"]:
					&"exit_a": gate["label"] = "A : Escarpement (en haut)"
					&"exit_b": gate["label"] = "B : Basses terres"
					&"to_lair": gate["label"] = "Repaire"
		parts.append(var_to_str(value))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update("|".join(parts).to_utf8_buffer())
	return ctx.finish().hex_encode().left(16)


## Données de définition qui changent avec la géométrie creusée (entrées, sorties, placements justifiés).
static func _overrides(id: StringName) -> Dictionary:
	match SHAPES[id]:
		&"carrefour":
			return _carrefour_overrides()
		&"repaire":
			return _repaire_overrides(id)
	return {}


# --- Outils de sculpture ------------------------------------------------------------------

## Massif plein (roche) dont on creuse les galeries.
static func _massif(w: int, h: int, top_px: float, mat: int) -> TerrainGrid:
	var g := TerrainGrid.new(w, h, TerrainGrid.SOLID)
	g.origin = Vector2(0.0, top_px)
	g.back.fill(TerrainGrid.BACK_CAVE)
	g.mat.fill(mat)
	return g


## Rectangle de cellules [x0, x1[ x [y0, y1[.
static func _rect(g: TerrainGrid, x0: int, y0: int, x1: int, y1: int, kind: int) -> void:
	for y: int in range(maxi(y0, 0), mini(y1, g.height)):
		for x: int in range(maxi(x0, 0), mini(x1, g.width)):
			g.set_cell(x, y, kind)


static func _sky(g: TerrainGrid, x0: int, y0: int, x1: int, y1: int) -> void:
	for y: int in range(maxi(y0, 0), mini(y1, g.height)):
		for x: int in range(maxi(x0, 0), mini(x1, g.width)):
			g.set_back(x, y, TerrainGrid.BACK_SKY)


## Profil linéaire par morceaux : points [[col, ligne], …] -> ligne pour chaque colonne (arrondi, déterministe).
static func _profile(points: Array, col: int) -> int:
	var p0: Array = points[0]
	if col <= int(p0[0]):
		return int(p0[1])
	for i: int in range(1, points.size()):
		var a: Array = points[i - 1]
		var b: Array = points[i]
		if col <= int(b[0]):
			var t: float = float(col - int(a[0])) / float(maxi(int(b[0]) - int(a[0]), 1))
			return roundi(lerpf(float(a[1]), float(b[1]), t))
	return int((points[points.size() - 1] as Array)[1])


## Creuse l'air entre un plafond (profil) et la ligne `floor_row` (exclue), sur les colonnes [x0, x1[.
static func _hall(g: TerrainGrid, x0: int, x1: int, ceiling: Array, floor_row: int) -> void:
	for x: int in range(x0, x1):
		for y: int in range(_profile(ceiling, x), floor_row):
			g.set_cell(x, y, TerrainGrid.AIR)


## Gradin plein : colonnes [x0, x1[, du dessus `top_row` jusqu'au sol `floor_row` (rattaché au massif du sol).
static func _step(g: TerrainGrid, x0: int, x1: int, top_row: int, floor_row: int) -> void:
	_rect(g, x0, top_row, x1, floor_row, TerrainGrid.SOLID)


# --- Refuge -----------------------------------------------------------------------------------

## Refuge (960 x 360 px, 120 x 45 cellules, haut y 0, sol y 320 = ligne 40) : une alcôve habitée creusée dans
## le flanc de la montagne. Sortie A : corniche épaisse à gauche (dessus à y 152), qu'on gagne par trois gradins
## de 56 px collés à la paroi. Sortie B : au sol, à droite, dans un couloir qui s'ouvre sur le dehors.
## Point de retour (480, 320) : inchangé.
static func _build_refuge() -> TerrainGrid:
	var g := _massif(120, 45, 0.0, TerrainGrid.MAT_ROCK)
	# Voûte : haute au centre, basse vers la sortie B.
	var vault: Array = [[0, 8], [30, 8], [46, 5], [62, 4], [80, 5], [96, 12], [106, 26], [119, 26]]
	_hall(g, 0, 120, vault, 40)
	# Gradins à gauche (rattachés au massif du sol et de la paroi) : corniche A (y 152), puis 208, puis 264.
	_step(g, 0, 22, 19, 40)
	_step(g, 22, 35, 26, 40)
	_step(g, 35, 50, 33, 40)
	# Alcôve habitée : toute la nef s'ouvre sur le camp peint (cabane, grand arbre) ; la voûte et les gradins la cadrent.
	for y: int in g.height:
		for x: int in g.width:
			if g.get_cell(x, y) == TerrainGrid.AIR:
				g.set_back(x, y, TerrainGrid.BACK_SKY)
	return g


# --- Carrefour -----------------------------------------------------------------------------

## Carrefour (1104 x 720 px, 138 x 90 cellules, haut y -360, sol y 320 = ligne 85) : une grande nef creusée, fond sombre
## derrière le combat. Le sol de bataille (x 240 à 1056) est LIBRE de toute masse : réserve (300), défenseurs, assaillants
## (470) et porteurs (640) y marchent comme en J7. Ouvrages en maçonnerie ANCRÉS à la paroi ouest : cinq gradins de 56 px
## (264, 208 [arrivée A à (170, 208), vue sur toute la bataille], 152, 96, 40) qui montent à la porte du Repaire, posée sur
## le dernier (voûte ouest). À l'est, un gradin de 56 px (264) remplace la passerelle flottante du guetteur : le guetteur y
## est posté (accessible depuis l'arrivée B au sol, sans traverser la mêlée), les porteurs s'échappent à son pied.
const CARREFOUR_FLOOR: int = 85

static func _build_carrefour() -> TerrainGrid:
	var g := _massif(138, 90, -360.0, TerrainGrid.MAT_ROCK)
	var vault: Array = [[0, 28], [10, 20], [30, 10], [60, 5], [70, 4], [110, 6], [128, 12], [138, 16]]
	_hall(g, 0, 138, vault, CARREFOUR_FLOOR)
	# Pendentifs de la voûte (rattachés au plafond : jamais praticables).
	for p: Array in [[36, 3, 10], [46, 4, 14], [86, 4, 12], [100, 3, 9], [118, 3, 8]]:
		var top: int = _profile(vault, int(p[0]))
		_rect(g, int(p[0]), top, int(p[0]) + int(p[1]), top + int(p[2]), TerrainGrid.SOLID)
	# Gradins ouest (dessus à y 264, 208, 152, 96, 40), du plus bas au plus haut, en maçonnerie.
	_step(g, 25, 30, 78, CARREFOUR_FLOOR)
	_step(g, 17, 25, 71, CARREFOUR_FLOOR)
	_step(g, 11, 17, 64, CARREFOUR_FLOOR)
	_step(g, 6, 11, 57, CARREFOUR_FLOOR)
	_step(g, 0, 6, 50, CARREFOUR_FLOOR)
	# Gradin est du guetteur (dessus à y 264).
	_step(g, 133, 138, 78, CARREFOUR_FLOOR)
	_masonry(g, 0, 30, 50, CARREFOUR_FLOOR)
	_masonry(g, 133, 138, 78, CARREFOUR_FLOOR)
	return g


## Matière « maçonnerie » (ouvrage) sur les cellules pleines d'un rectangle (les cellules pleines seulement).
static func _masonry(g: TerrainGrid, x0: int, x1: int, y0: int, y1: int) -> void:
	for y: int in range(y0, mini(y1, g.height)):
		for x: int in range(x0, mini(x1, g.width)):
			if g.get_cell(x, y) == TerrainGrid.SOLID:
				g.mat[y * g.width + x] = TerrainGrid.MAT_MASONRY


static func _carrefour_overrides() -> Dictionary:
	return {
		# Arrivée A inchangée (170, 208) ; arrivée B au sol, reculée de 16 px pour laisser la place au gradin est
		# (le second héros apparaît 24 px plus loin).
		"entries": {"from_a": Vector2(170, 208), "from_b": Vector2(1024, 320)},
		# Porte du Repaire : au sommet du gradin ouest (y 40).
		"gates": [{"id": &"to_lair", "rect": Rect2(4, -20, 40, 60), "to": &"repaire", "entry": "from_carrefour", "label": "", "requires_clear": false}],
		"conflict_layout": {"lookout": Vector2(1084, 264), "escape_x": 1048.0},
	}


# --- Repaire --------------------------------------------------------------------------------

## Repaire et rencontres des chefs (640 x 360 px, 80 x 45 cellules, sol y 320 = ligne 40) : chambre basaltique à voûte.
## Décision [D] 29/11 : plus de plateforme centrale (une dalle ou un pont à cette hauteur aurait formé un toit sur le sol de
## combat : la volée du Puits y aurait heurté). Deux gradins pleins collés aux parois : à l'ouest (dessus y 264, puis 216),
## où l'on apparaît (60, 264) ; à l'est (dessus y 264, puis 216), où s'ouvre la porte de retour. Le sol libre va de x 96 à x 520 :
## chef (470, 320), piliers fragiles (x 214, x 412) et caisse (x 312) sont inchangés. Voûte à y 40 au centre, 80 sur les bords :
## la volée (apex y 186 au plus) et la charge ne touchent aucun plafond.
static func _build_repaire() -> TerrainGrid:
	var g := _massif(80, 45, 0.0, TerrainGrid.MAT_ROCK)
	_hall(g, 0, 80, [[0, 10], [10, 7], [40, 5], [70, 7], [79, 10]], 40)
	_step(g, 0, 12, 33, 40)   # gradin ouest bas (x 0 à 96, dessus y 264)
	_step(g, 0, 6, 27, 40)    # gradin ouest haut (x 0 à 48, dessus y 216)
	_step(g, 65, 73, 33, 40)  # gradin est bas (x 520 à 584)
	_step(g, 73, 80, 27, 40)  # gradin est haut (x 584 à 640, dessus y 216)
	return g


static func _repaire_overrides(id: StringName) -> Dictionary:
	var out: Dictionary = {}
	if id == &"repaire":
		out["entries"] = {"from_carrefour": Vector2(60, 264)}
		out["gates"] = [{"id": &"lair_return", "rect": Rect2(590, 156, 40, 60), "to": &"refuge", "entry": "home", "label": "Refuge (retour provisoire)", "requires_clear": true}]
	else:
		out["entries"] = {"home": Vector2(60, 264)}
	return out
