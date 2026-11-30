class_name NpcPlacer
extends RefCounted
## Où poser les PNJ dans un secteur (données pures, aucun nœud) : pieds sur un SOL réel (dessus d'une masse
## pleine, jamais une plateforme traversable ni flottante), en géométrie J7 comme en terrain creusé J8.
## Jamais devant une sortie, jamais sur l'entrée, hors de portée des ennemis et des ronces (PNJ.md §2).

## Demi-largeur d'appui exigée sous les pieds et hauteur libre au-dessus (corps le plus haut : 37 px + marge).
const FOOT_HALF: float = 10.0
const HEADROOM: float = 48.0
## Distances minimales (px).
const GATE_MARGIN: float = 56.0
const ENTRY_MARGIN: float = 56.0
const HAZARD_MARGIN: float = 48.0
## Grunt : détection |dx| ≤ 190 et |dy| ≤ 60, + patrouille 50, + portée de conversation 28 ; lanceur : portée 300 (hauteur 160) + 28.
const GRUNT_CLEAR_X: float = 270.0
const GRUNT_CLEAR_Y: float = 60.0
const LANCEUR_CLEAR_X: float = 330.0
const LANCEUR_CLEAR_Y: float = 160.0
const SOURCE_MARGIN: float = 48.0
const PICKUP_MARGIN: float = 32.0
const NPC_SPACING: float = 56.0
## Fenêtre de recherche après l'entrée d'une route (« ~200 premiers px », PNJ.md §2).
const ROUTE_MIN_DX: float = 64.0
const ROUTE_MAX_DX: float = 240.0
const ROUTE_PREF_DX: float = 132.0
const ROUTE_MAX_DY: float = 64.0
## Repli : entre la paroi et le point d'arrivée, à au moins 20 px de celui-ci.
const BEHIND_DX: float = 20.0
const STEP: float = 4.0


## Hauteur du sol (y des pieds) sous l'abscisse x, au plus près de `pref_y` ; NAN s'il n'y a pas de sol
## praticable (appui de ±FOOT_HALF px, hauteur libre HEADROOM).
static func ground_y(def: Dictionary, x: float, pref_y: float) -> float:
	var grid: TerrainGrid = def.get("terrain")
	if grid != null:
		return _grid_ground(grid, x, pref_y)
	return _rect_ground(def.get("solid", []), x, pref_y, def)


static func _grid_ground(g: TerrainGrid, x: float, pref_y: float) -> float:
	var c := TerrainGrid.CELL
	var cx0: int = int(floor((x - FOOT_HALF - g.origin.x) / c))
	var cx1: int = int(floor((x + FOOT_HALF - 0.01 - g.origin.x) / c))
	if cx0 < 0 or cx1 >= g.width:
		return NAN
	var best: float = NAN
	var need: int = int(ceil(HEADROOM / c))
	for y: int in range(need, g.height):
		var ok: bool = true
		for cx: int in range(cx0, cx1 + 1):
			if not g.is_solid(cx, y) or g.headroom(cx, y - 1, need + 1) < need:
				ok = false
				break
		if not ok:
			continue
		var fy: float = g.origin.y + y * c
		if is_nan(best) or absf(fy - pref_y) < absf(best - pref_y):
			best = fy
	return best


static func _rect_ground(solids: Array, x: float, pref_y: float, def: Dictionary) -> float:
	var best: float = NAN
	var top_limit: float = float(def.get("top", 360.0 - float(def.get("height", 360.0))))
	for r: Rect2 in solids:
		if r.position.x > x - FOOT_HALF or r.end.x < x + FOOT_HALF:
			continue
		var fy: float = r.position.y
		if fy - HEADROOM < top_limit - 0.5:
			continue
		var head := Rect2(x - FOOT_HALF, fy - HEADROOM, FOOT_HALF * 2.0, HEADROOM - 0.5)
		var blocked: bool = false
		for o: Rect2 in solids:
			if o.intersects(head):
				blocked = true
				break
		if blocked:
			continue
		if is_nan(best) or absf(fy - pref_y) < absf(best - pref_y):
			best = fy
	return best


## Le point (pieds) respecte-t-il toutes les distances (sorties, entrées, ennemis, ronces, soins, trouvailles, autres PNJ) ?
static func spot_ok(def: Dictionary, p: Vector2, others: Array = [], entry_margin: float = ENTRY_MARGIN, enemies: bool = true) -> bool:
	return spot_problem(def, p, others, entry_margin, enemies) == ""


## `enemies` faux : dernier repli quand l'équipe est déjà à portée du premier ennemi dès son arrivée (aucun
## point plus sûr que l'arrivée elle-même n'existe dans la fenêtre).
static func spot_problem(def: Dictionary, p: Vector2, others: Array = [], entry_margin: float = ENTRY_MARGIN, enemies: bool = true) -> String:
	for g: Dictionary in def.get("gates", []):
		if (g["rect"] as Rect2).grow(GATE_MARGIN).has_point(p - Vector2(0, 1)):
			return "sortie %s" % g["id"]
	for e: Vector2 in (def.get("entries", {}) as Dictionary).values():
		if absf(p.x - e.x) < entry_margin and absf(p.y - e.y) < 48.0:
			return "entrée"
	for r: Rect2 in def.get("hazards", []):
		if r.grow(HAZARD_MARGIN).has_point(p - Vector2(0, 1)):
			return "ronces"
	for gp: Vector2 in (def.get("grunts", []) if enemies else []):
		if absf(gp.x - p.x) < GRUNT_CLEAR_X and absf(gp.y - p.y) < GRUNT_CLEAR_Y:
			return "ennemi"
	for lp: Vector2 in (def.get("lanceurs", []) if enemies else []):
		if absf(lp.x - p.x) < LANCEUR_CLEAR_X and absf(lp.y - p.y) < LANCEUR_CLEAR_Y:
			return "lanceur"
	if def.get("boss") is Vector2:
		return "chef"
	for sp: Vector2 in def.get("sources", []):
		if sp.distance_to(p) < SOURCE_MARGIN:
			return "source"
	for tp: Vector2 in def.get("trouvailles", []):
		if tp.distance_to(p) < PICKUP_MARGIN:
			return "trouvaille"
	for o: Vector2 in others:
		if o.distance_to(p) < NPC_SPACING:
			return "autre PNJ"
	return ""


## Meilleur point autour de `pref_x` (au plus `span` px), sol le plus proche de `pref_y`. Vector2(NAN, NAN) si aucun.
static func find_spot(def: Dictionary, pref_x: float, pref_y: float, x_min: float, x_max: float, others: Array = [],
		max_dy: float = INF, entry_margin: float = ENTRY_MARGIN, enemies: bool = true) -> Vector2:
	var width: float = float(def.get("width", 960.0))
	var ox: float = 0.0
	var grid: TerrainGrid = def.get("terrain")
	if grid != null:
		ox = grid.origin.x
	x_min = maxf(x_min, ox + FOOT_HALF + 8.0)
	x_max = minf(x_max, ox + width - FOOT_HALF - 8.0)
	var n: int = int(ceil(maxf(pref_x - x_min, x_max - pref_x) / STEP))
	for i: int in range(0, n + 1):
		for s: int in ([1] if i == 0 else [1, -1]):
			var x: float = pref_x + s * i * STEP
			if x < x_min or x > x_max:
				continue
			var y: float = ground_y(def, x, pref_y)
			if is_nan(y) or absf(y - pref_y) > max_dy:
				continue
			var p := Vector2(x, y)
			if spot_ok(def, p, others, entry_margin, enemies):
				return p
	return Vector2(NAN, NAN)


static func valid(p: Vector2) -> bool:
	return not is_nan(p.x) and not is_nan(p.y)


## Placements du secteur `id` : {npc_id: pieds}. `tracelin_route` = secteur où se tient Tracelin (&"" = refuge).
static func placements(id: StringName, def: Dictionary, tracelin_route: StringName = &"") -> Dictionary:
	var out: Dictionary = {}
	var others: Array = []
	if id == SectorDefs.START:
		for npc: StringName in [&"vernelle", &"cabre", &"tracelin"]:
			if npc == &"tracelin" and tracelin_route != &"":
				continue
			var px: float = float(NpcDefs.REFUGE_X[npc])
			var p := find_spot(def, px, 320.0, px - 120.0, px + 120.0, others)
			if valid(p):
				out[npc] = p
				others.append(p)
		return out
	if not NpcDefs.ROUTE_NPC.has(id):
		return out
	var entries: Dictionary = def.get("entries", {})
	if not entries.has("from_refuge"):
		return out
	var e: Vector2 = entries["from_refuge"]
	var list: Array[StringName] = [NpcDefs.ROUTE_NPC[id]]
	if tracelin_route == id:
		list.append(&"tracelin")
	for npc: StringName in list:
		var p := find_spot(def, e.x + ROUTE_PREF_DX + 64.0 * others.size(), e.y, e.x + ROUTE_MIN_DX, e.x + ROUTE_MAX_DX + 64.0 * others.size(),
			others, ROUTE_MAX_DY)
		if not valid(p):
			# Premier ennemi trop près de l'entrée : à l'abri DERRIÈRE le point d'arrivée (entre la paroi et l'équipe),
			# hors du passage, toujours hors de portée des ennemis.
			p = find_spot(def, e.x - BEHIND_DX, e.y, -INF, e.x - BEHIND_DX, others, ROUTE_MAX_DY, BEHIND_DX - 0.5)
		if not valid(p) and npc != &"tracelin":
			# L'équipe est à portée du premier ennemi dès son arrivée : derrière l'arrivée, ce n'est pas pire qu'elle.
			p = find_spot(def, e.x - BEHIND_DX, e.y, -INF, e.x - BEHIND_DX, others, ROUTE_MAX_DY, BEHIND_DX - 0.5, false)
		if valid(p):
			out[npc] = p
			others.append(p)
	return out


## Aller-retour possible autour de `feet` (au plus `half` px de chaque côté) sur le MÊME sol, sans jamais entrer
## dans une zone interdite : Vector2(x_min, x_max).
static func walk_span(def: Dictionary, feet: Vector2, half: float, others: Array = []) -> Vector2:
	var rest: Array = []
	for o: Vector2 in others:
		if o != feet:
			rest.append(o)
	var lo: float = feet.x
	var hi: float = feet.x
	for dir: int in [-1, 1]:
		var d: float = 2.0
		while d <= half:
			var x: float = feet.x + dir * d
			var y: float = ground_y(def, x, feet.y)
			if is_nan(y) or absf(y - feet.y) > 0.5 or not spot_ok(def, Vector2(x, feet.y), rest, BEHIND_DX - 0.5):
				break
			if dir < 0:
				lo = x
			else:
				hi = x
			d += 2.0
	return Vector2(lo, hi)
