class_name SectorValidator
extends RefCounted
## Validation d'un secteur généré (J8), sur la grille logique, par simulation du déplacement réel
## (ReachSim, héros le plus lent) :
## - sortie atteignable depuis l'entrée SANS ronces, par des mouvements ROBUSTES (rejoués à vitesse
##   réduite de 8 % et à la vitesse du héros le plus rapide : ni saut au pixel près, ni plafond qui
##   ne laisse passer qu'un héros) ;
## - aucune poche : depuis tout appui atteignable, la sortie reste atteignable (pas de piège) ;
## - trouvaille, perchoirs, ennemis atteignables ; source de soin atteignable sans ronces ;
## - planches traversables justifiées (ancrées à un mur ou portées par un appui visible) ;
## - aucun bloc de terrain flottant (toute roche tient au massif ou repose sur un appui) ;
## - mesures : hauteur libre minimale sur le chemin, itinéraire alternatif, longueur, sauts.


var grid: TerrainGrid
var spawns: Dictionary
var sim: ReachSim
## Contrôles de structure (ancrages, roche flottante) : coupés pour rejouer d anciennes grilles.
var structure_checks: bool = true
var entry_key := Vector2i(-1, -1)
var exit_key := Vector2i(-1, -1)
var main_path: Array[Vector2i] = []
var reachable_set: Dictionary = {}


func _init(p_grid: TerrainGrid, p_spawns: Dictionary) -> void:
	grid = p_grid
	spawns = p_spawns


func run() -> Dictionary:
	var t0: int = Time.get_ticks_usec()
	var errors: Array[String] = []
	var warnings: Array[String] = []
	if structure_checks:
		errors.append_array(check_one_way_anchors())
	if structure_checks:
		errors.append_array(check_floating_solids())
		errors.append_array(check_hazard_pits())
	if not errors.is_empty():
		return {"errors": errors, "warnings": warnings, "ms": 0.0}
	sim = ReachSim.new(grid)
	sim.run_speed = 130.0
	sim.build()
	entry_key = sim.nearest_spot(spawns["entry"])
	exit_key = sim.nearest_spot(spawns["exit"])
	if entry_key.x < 0 or exit_key.x < 0:
		errors.append("entrée ou sortie sans appui (entrée %s, sortie %s)" % [spawns["entry"], spawns["exit"]])
		return {"errors": errors, "warnings": warnings, "ms": (Time.get_ticks_usec() - t0) / 1000.0}
	# Rejets peu coûteux d'abord : les mouvements tolérants ne sont calculés que si le reste tient.
	reachable_set = sim.reachable(entry_key)
	var to_exit := sim.can_reach(exit_key)
	if not reachable_set.has(exit_key):
		errors.append("sortie inaccessible depuis l'entrée")
	# Sur-approximation : tout appui de la cavité reliée à l'entrée, même non atteint par le simulateur.
	var access := connected_spots()
	for k0: Vector2i in reachable_set:
		access[k0] = true
	var pockets: int = 0
	var example := Vector2i(-1, -1)
	for k: Vector2i in access:
		if not to_exit.has(k):
			pockets += 1
			example = k
	if pockets > 0:
		errors.append("%d appuis d'où la sortie n'est plus atteignable (poche, ex. %s)" % [pockets, sim.spots[example]])
	if not errors.is_empty() and not full_report:
		return {"errors": errors, "warnings": warnings, "ms": (Time.get_ticks_usec() - t0) / 1000.0}
	sim.build_links()
	# Chemin PRINCIPAL : mouvements tolérants (marges humaines, deux héros), sans ronces.
	var plan: Variant = sim.human_plan(entry_key, exit_key)
	if plan == null:
		errors.append("sortie accessible seulement par des ronces ou des mouvements trop exigeants" if not sim.path(entry_key, exit_key, false).is_empty() else "sortie inaccessible depuis l'entrée")
	else:
		main_plan = plan
		main_path = sim.human_path(entry_key, exit_key)
	var from_entry := sim.human_runs(entry_key)
	var human_exit := sim.human_runs(exit_key, true)
	# Pièges humains : un appui qu'on peut atteindre d'où aucun mouvement TOLÉRANT ne ramène à la sortie.
	var traps: Dictionary = {}
	for k1: Vector2i in reachable_set:
		if not sim.hazard_spots.has(k1) and not human_exit.has(sim.runs[k1]):
			traps[sim.runs[k1]] = k1
	for r: int in traps:
		errors.append("piège : depuis %s, retour seulement par un mouvement exigeant" % sim.spots[traps[r]])
	# Chemins SECONDAIRES, chacun vérifié seul : entrée -> emplacement et emplacement -> sortie.
	for kind: String in ["grunts", "lanceurs", "trouvailles", "sources"]:
		for p: Vector2 in spawns.get(kind, []):
			var k2 := sim.nearest_spot(p)
			if k2.x < 0:
				errors.append("%s %s sans appui" % [kind, p])
			elif not from_entry.has(sim.runs[k2]):
				errors.append("%s %s : aller sans mouvement tolérant" % [kind, p])
			elif not human_exit.has(sim.runs[k2]):
				errors.append("%s %s : retour sans mouvement tolérant" % [kind, p])
			else:
				secondary_ok += 1
	var min_head: int = 99
	for k3: Vector2i in main_path:
		min_head = mini(min_head, grid.headroom(k3.x, k3.y - 1))
	for i: int in sim.run_spots.size():
		if not from_entry.has(i):
			continue
		var cells: Array = sim.run_spots[i]
		# Cellules hautes CONTIGUËS (une cellule basse ou un trou coupe la zone).
		var high: int = 0
		var prev_x: int = -99
		for k4: Vector2i in cells:
			if k4.x != prev_x + 1:
				high = 0
			prev_x = k4.x
			high = high + 1 if grid.headroom(k4.x, k4.y - 1) >= ARENA_HEADROOM else 0
			arena = maxi(arena, high)
	if arena < ARENA_FLOOR:
		errors.append("aucune zone de combat (%d cellules de sol haut d'un seul tenant, %d voulues)" % [arena, ARENA_FLOOR])
	find_loops()
	if errors.is_empty() and loops.size() < min_loops:
		errors.append("%d boucle(s) véritable(s) sur %d exigée(s)" % [loops.size(), min_loops])
	return {
		"errors": errors, "warnings": warnings, "ms": (Time.get_ticks_usec() - t0) / 1000.0,
		"spots": sim.spots.size(), "reachable": reachable_set.size(), "path_len": main_path.size(),
		"path_jumps": main_plan.size(), "min_headroom_px": min_head * TerrainGrid.CELL, "arena": arena,
		"alternative": not loops.is_empty(), "bypassable": loops.size(), "loops": loops, "zones": zones.size(), "pockets": pockets, "secondary": secondary_ok,
	}


## Zone de combat : sol d'un seul tenant (cellules) sous au moins ARENA_HEADROOM rangées libres.
const ARENA_FLOOR: int = 24
const ARENA_HEADROOM: int = 10
var arena: int = 0
var secondary_ok: int = 0
## Étapes du chemin principal : [{from, e}].
var main_plan: Array = []


## Appuis situés dans la cavité (air relié) qui contient l'entrée.
func connected_spots() -> Dictionary:
	var out: Dictionary = {}
	var region := _air_region()
	for k: Vector2i in sim.spots:
		if region[(k.y - 1) * grid.width + k.x] != 0:
			out[k] = true
	return out


func _air_region() -> PackedByteArray:
	return grid.flood(Vector2i(entry_key.x, entry_key.y - 1))


## Zones du parcours (cellules) : celles du chemin principal qu'on peut CONTOURNER (la sortie reste
## atteignable par mouvements tolérants si l'on interdit leurs appuis) mesurent les vrais détours.
var zones: Array[Rect2i] = []
## Boucles VÉRITABLES exigées (plan du secteur) : le second parcours quitte le premier sur au moins
## LOOP_MIN_CELLS appuis et passe à au moins LOOP_MIN_GAP cellules de lui (pas un simple pas de côté).
## Il n'emprunte que des mouvements tolérants, donc à la vitesse des DEUX héros.
var min_loops: int = 0
var loops: Array = []
## Rapport complet même quand un contrôle rapide échoue (diagnostic, anciennes grilles).
var full_report: bool = false
const LOOP_MIN_CELLS: int = 24
const LOOP_MIN_GAP: int = 8


func find_loops() -> void:
	loops = []
	var on_main: Dictionary = {}
	for k0: Vector2i in main_path:
		on_main[k0] = true
	for z: Rect2i in zones:
		var banned: Dictionary = {}
		var crossed: bool = false
		for x: int in range(z.position.x, z.end.x):
			for y: int in range(z.position.y, z.end.y):
				var k := Vector2i(x, y)
				if sim.spots.has(k):
					banned[k] = true
					crossed = crossed or on_main.has(k)
		if not crossed or banned.has(entry_key) or banned.has(exit_key):
			continue
		var alt := sim.human_path(entry_key, exit_key, banned)
		var own: Array[Vector2i] = []
		var gap: int = 0
		var via := Vector2i(-1, -1)
		for a: Vector2i in alt:
			if on_main.has(a):
				continue
			own.append(a)
			var near: int = 1 << 20
			for m: Vector2i in main_path:
				near = mini(near, maxi(absi(m.x - a.x), absi(m.y - a.y)))
			if near > gap:
				gap = near
				via = a
		if own.size() >= LOOP_MIN_CELLS and gap >= LOOP_MIN_GAP and not _same_loop(own):
			# Points de passage dans l'ordre (bots de test) : début, cœur et fin de la partie propre.
			loops.append({"zone": z, "via": via, "cells": own.size(), "gap": gap, "points": [own[own.size() / 5], via, own[own.size() * 4 / 5]], "alt": alt, "own": own})


## Déjà comptée : plus de la moitié des appuis propres appartiennent à une boucle trouvée par une autre zone.
func _same_loop(own: Array[Vector2i]) -> bool:
	for lp: Dictionary in loops:
		var shared: int = 0
		for k: Vector2i in own:
			shared += 1 if (lp["own"] as Array).has(k) else 0
		if shared * 2 > mini(own.size(), (lp["own"] as Array).size()):  # symétrique : indépendant de l ordre des zones
			return true
	return false


## Une ronce est toujours AU FOND d'une fosse : les deux bords la dominent d'au moins deux rangées
## (elle déborde de 4 px et le corps du héros de 6 px : à fleur de sol, on se blessait sur la rive).
func check_hazard_pits() -> Array[String]:
	var errors: Array[String] = []
	for y: int in grid.height:
		var x: int = 0
		while x < grid.width:
			if grid.get_cell(x, y) != TerrainGrid.HAZARD:
				x += 1
				continue
			var x0: int = x
			while x < grid.width and grid.get_cell(x, y) == TerrainGrid.HAZARD:
				x += 1
			for side: int in [x0 - 1, x]:
				if not grid.is_solid(side, y) or not grid.is_solid(side, y - 1):
					errors.append("ronces à fleur de sol (%d..%d, rangée %d)" % [x0, x - 1, y])
					break
	return errors


## Toute suite de planches traversables touche un mur (à un bout) ou repose sur un appui visible.
func check_one_way_anchors() -> Array[String]:
	var errors: Array[String] = []
	for y: int in grid.height:
		var x: int = 0
		while x < grid.width:
			if grid.get_cell(x, y) != TerrainGrid.ONE_WAY:
				x += 1
				continue
			var x0: int = x
			while x < grid.width and grid.get_cell(x, y) == TerrainGrid.ONE_WAY:
				x += 1
			var anchored: bool = grid.is_solid(x0 - 1, y) or grid.is_solid(x, y) \
				or grid.get_support(x0 - 1, y) != 0 or grid.get_support(x, y) != 0
			for xx: int in range(x0, x):
				if grid.get_support(xx, y + 1) != 0 or grid.get_support(xx, y - 1) != 0:
					anchored = true
			if not anchored:
				errors.append("planche flottante (%d..%d, rangée %d)" % [x0, x - 1, y])
	return errors


## Roche qui ne tient ni au massif (bords de la grille) ni sur un appui : « plateforme flottante ».
func check_floating_solids() -> Array[String]:
	var errors: Array[String] = []
	var seen := grid.anchored()
	var w: int = grid.width
	var cells: PackedByteArray = grid.cells
	# Composantes détachées : un gros massif entre deux galeries est de l'architecture (tolérée) ;
	# un petit bloc, ou une dalle mince, détaché de tout est une « plateforme flottante » (refusée).
	massifs = 0
	for y2: int in grid.height:
		for x2: int in grid.width:
			if seen[y2 * w + x2] != 0 or cells[y2 * w + x2] != TerrainGrid.SOLID:
				continue
			var comp: Array[Vector2i] = [Vector2i(x2, y2)]
			seen[y2 * grid.width + x2] = 1
			var h2: int = 0
			var supported: bool = false
			var top: int = y2
			var bottom: int = y2
			while h2 < comp.size():
				var c2: Vector2i = comp[h2]
				h2 += 1
				top = mini(top, c2.y)
				bottom = maxi(bottom, c2.y)
				if grid.get_support(c2.x, c2.y + 1) != 0:
					supported = true
				for d2: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					var n2 := c2 + d2
					if grid.in_bounds(n2.x, n2.y) and grid.is_solid(n2.x, n2.y) and seen[n2.y * grid.width + n2.x] == 0:
						seen[n2.y * grid.width + n2.x] = 1
						comp.append(n2)
			if supported:
				continue
			if chunk_is_structure(grid, comp, bottom - top + 1):
				massifs += 1
				continue
			errors.append("bloc de roche flottant de %d cellules (ex. cellule %s)" % [comp.size(), comp[0]])
	return errors


## Taille à partir de laquelle une masse détachée se lit comme un massif rocheux.
const MASSIF_MIN_CELLS: int = 40
const MASSIF_MIN_ROWS: int = 4
var massifs: int = 0


## Une masse détachée est gardée comme STRUCTURE si elle est assez grosse (massif entre deux galeries)
## ou si elle porte des planches (ancrage) ; sinon c'est une « plateforme flottante ».
static func chunk_is_structure(grid: TerrainGrid, comp: Array[Vector2i], rows: int) -> bool:
	if comp.size() >= MASSIF_MIN_CELLS and rows >= MASSIF_MIN_ROWS:
		return true
	for c: Vector2i in comp:
		if grid.get_cell(c.x - 1, c.y) == TerrainGrid.ONE_WAY or grid.get_cell(c.x + 1, c.y) == TerrainGrid.ONE_WAY:
			return comp.size() >= 12
	return false


## Remplit de roche l'air que personne ne peut atteindre (tunnels non reliés, poches) :
## on ne montre pas de vide inaccessible qui ressemblerait à un chemin.
func seal_unreachable() -> void:
	if sim == null or reachable_set.is_empty():
		return
	var seen := PackedByteArray()
	seen.resize(grid.width * grid.height)
	var queue: Array[Vector2i] = []
	for k: Vector2i in reachable_set:
		for dy: int in range(1, 4):
			var c := Vector2i(k.x, k.y - dy)
			if grid.in_bounds(c.x, c.y) and not grid.is_solid(c.x, c.y) and seen[c.y * grid.width + c.x] == 0:
				seen[c.y * grid.width + c.x] = 1
				queue.append(c)
	var head: int = 0
	while head < queue.size():
		var c2: Vector2i = queue[head]
		head += 1
		for d: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var n := c2 + d
			if grid.in_bounds(n.x, n.y) and not grid.is_solid(n.x, n.y) and seen[n.y * grid.width + n.x] == 0:
				seen[n.y * grid.width + n.x] = 1
				queue.append(n)
	for y: int in grid.height:
		for x: int in grid.width:
			var idx: int = y * grid.width + x
			if seen[idx] == 0 and grid.cells[idx] != TerrainGrid.SOLID and grid.back[idx] == TerrainGrid.BACK_CAVE:
				grid.cells[idx] = TerrainGrid.SOLID
				grid.supports[idx] = TerrainGrid.SUPPORT_NONE
