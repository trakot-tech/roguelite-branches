class_name SiteGrid
extends RefCounted
## J8-b unité 7 : GRILLE VISUELLE des sites fixes (refuge, carrefour, repaire), distincte de toute grille de jeu.
## Elle est dérivée des rectangles d'origine de SectorDefs (sol plein, plateformes traversables) pour que
## TerrainSkin les habille ; elle ne produit AUCUNE collision : le jeu garde les rectangles d'origine, le cadre,
## les bornes de caméra, les sorties, les entrées et les placements, à l'identique de J7.
## Les rectangles sont alignés sur les cellules de 8 px : en x vers l'extérieur (le bord visuel couvre le bord
## porteur), en y à la rangée la plus proche (écart visuel ≤ 4 px, jamais de collision déplacée).
## Les supports (piliers sous les corniches) sont des cellules d'AIR pour la physique, dessinés au fond
## (calque arrière) : ils ne cachent jamais un passage et ne portent rien.

const SITES: Array[StringName] = [&"refuge", &"carrefour", &"repaire"]
## Habillage par site : style (palette de TerrainSkin), matière du sol, arrière-plan (ciel peint ou paroi sombre).
const LOOKS: Dictionary = {
	&"refuge": {"style": &"refuge", "mat": TerrainGrid.MAT_ROCK, "back": TerrainGrid.BACK_SKY, "pillars": false},
	&"carrefour": {"style": &"carrefour", "mat": TerrainGrid.MAT_MASONRY, "back": TerrainGrid.BACK_SKY, "pillars": false},
	&"repaire": {"style": &"repaire", "mat": TerrainGrid.MAT_ROCK, "back": TerrainGrid.BACK_SKY, "pillars": false},
}
const MAX_PILLAR_CELLS: int = 12


static func has_site(id: StringName) -> bool:
	return SITES.has(id)


## Grille visuelle d'un site à partir de sa définition fixe (ne modifie pas `def`).
static func build(id: StringName, def: Dictionary, force_pillars: bool = false) -> TerrainGrid:
	var look: Dictionary = LOOKS[id]
	var c: int = TerrainGrid.CELL
	var width_px: float = def["width"]
	var height_px: float = def["height"]
	var top: float = def.get("top", 360.0 - height_px)
	var g := TerrainGrid.new(ceili(width_px / c), ceili(height_px / c), TerrainGrid.AIR)
	g.origin = Vector2(0.0, top)
	g.style = look["style"]
	g.back.fill(look["back"])
	for r: Rect2 in def["solid"]:
		_fill(g, r, TerrainGrid.SOLID, look["mat"])
	for r: Rect2 in def["platforms"]:
		_fill(g, r, TerrainGrid.ONE_WAY, TerrainGrid.MAT_ROCK)
	if look["pillars"] or force_pillars:
		_pillars(g)
	return g


static func _fill(g: TerrainGrid, r: Rect2, kind: int, mat: int) -> void:
	var c: float = TerrainGrid.CELL
	var x0: int = floori((r.position.x - g.origin.x) / c)
	var x1: int = ceili((r.end.x - g.origin.x) / c)
	var y0: int = roundi((r.position.y - g.origin.y) / c)
	var y1: int = maxi(y0 + 1, roundi((r.end.y - g.origin.y) / c))
	for y: int in range(maxi(y0, 0), mini(y1, g.height)):
		for x: int in range(maxi(x0, 0), mini(x1, g.width)):
			g.set_cell(x, y, kind)
			g.mat[y * g.width + x] = mat


## Piliers sous les bords des corniches, seulement quand la colonne est libre jusqu'au sol (aucun autre appui
## ni plateforme dessous) : dessinés au fond, ils laissent le passage libre.
static func _pillars(g: TerrainGrid) -> void:
	for y: int in g.height:
		for x: int in g.width:
			if g.get_cell(x, y) != TerrainGrid.ONE_WAY or g.get_cell(x - 1, y) == TerrainGrid.ONE_WAY and g.get_cell(x + 1, y) == TerrainGrid.ONE_WAY:
				continue  # seulement les extrémités
			var n: int = 0
			var yy: int = y + 1
			while yy < g.height and g.get_cell(x, yy) == TerrainGrid.AIR and n < MAX_PILLAR_CELLS:
				yy += 1
				n += 1
			if yy < g.height and g.get_cell(x, yy) == TerrainGrid.SOLID:
				for k: int in range(y + 1, yy):
					g.supports[k * g.width + x] = TerrainGrid.SUPPORT_PILLAR
