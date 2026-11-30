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
## J8-b 7b : cartes sculptées, aucune plateforme flottante (voir check_solid_masses). Activé par le générateur.
var solid_masses_only: bool = false
var entry_key := Vector2i(-1, -1)
var exit_key := Vector2i(-1, -1)
var main_path: Array[Vector2i] = []
var reachable_set: Dictionary = {}


func _init(p_grid: TerrainGrid, p_spawns: Dictionary) -> void:
	grid = p_grid
	spawns = p_spawns


## Validation d'un coup (synchrone) : les étapes de run_step() enchaînées sans limite de temps.
func run() -> Dictionary:
	run_begin()
	_sync = true
	while not run_step(1 << 60):
		pass
	return report


## Validation par TRANCHES (génération anticipée) : run_begin() puis run_step(budget) jusqu'à true ;
## `report` est alors le rapport. Mêmes étapes, même ordre, mêmes résultats que run().
enum {ST_ANCHORS, ST_FLOATING, ST_PITS, ST_BUILD_BEGIN, ST_BUILD, ST_BUILD_END, ST_LINKS, ST_PLAN, ST_PATH,
	ST_RUNS_ENTRY, ST_RUNS_EXIT, ST_RUNS_CHECK, ST_ARENA, ST_LOOPS, ST_REPORT, ST_DONE}
var report: Dictionary = {}
var _st: int = ST_ANCHORS
var _t0: int = 0
var _errors: Array[String] = []
var _warnings: Array[String] = []
var _from_entry: Dictionary = {}
var _human_exit: Dictionary = {}


## Synchrone : le graphe peut être calculé sur plusieurs fils (même résultat, indexé par appui).
var _sync: bool = false


## Compteur (tests : le chemin normal du jeu ne doit jamais valider).
static var started: int = 0


func run_begin() -> void:
	started += 1
	_sync = false
	_st = ST_ANCHORS
	_t0 = Time.get_ticks_usec()
	_errors = []
	_warnings = []
	report = {}


func _fail() -> bool:
	report = {"errors": _errors, "warnings": _warnings, "ms": (Time.get_ticks_usec() - _t0) / 1000.0}
	_st = ST_DONE
	return true


## Avance d'au plus `budget_usec` (une étape indivisible peut dépasser). Renvoie true quand c'est fini.
func run_step(budget_usec: int) -> bool:
	var deadline: int = Time.get_ticks_usec() + budget_usec
	while _st != ST_DONE:
		match _st:
			ST_ANCHORS:
				if structure_checks:
					_errors.append_array(check_one_way_anchors())
				_st = ST_FLOATING
			ST_FLOATING:
				if structure_checks:
					_errors.append_array(check_solid_masses() if solid_masses_only else check_floating_solids())
				_st = ST_PITS
			ST_PITS:
				if structure_checks:
					_errors.append_array(check_hazard_pits())
				if not _errors.is_empty():
					report = {"errors": _errors, "warnings": _warnings, "ms": 0.0}
					_st = ST_DONE
					return true
				_st = ST_BUILD_BEGIN
			ST_BUILD_BEGIN:
				sim = ReachSim.new(grid)
				sim.run_speed = 130.0
				if _sync:
					sim.build()
					_st = ST_BUILD_END
				else:
					sim.build_begin()
					_st = ST_BUILD
			ST_BUILD:
				if sim.build_step(deadline):
					_st = ST_BUILD_END
			ST_BUILD_END:
				if not _sync:
					sim.build_finish()
				if not _after_build():
					return _fail()
				if _sync:
					sim.build_links()
					_st = ST_PLAN
				else:
					sim.links_begin()
					_st = ST_LINKS
			ST_LINKS:
				if sim.links_step(deadline):
					_st = ST_PLAN
			ST_PLAN:
				# Chemin PRINCIPAL : mouvements tolérants (marges humaines, deux héros), sans ronces.
				_plan = sim.human_plan(entry_key, exit_key)
				if _plan == null:
					_errors.append("sortie accessible seulement par des ronces ou des mouvements trop exigeants" if not sim.path(entry_key, exit_key, false).is_empty() else "sortie inaccessible depuis l'entrée")
					_st = ST_RUNS_ENTRY
				else:
					main_plan = _plan
					_st = ST_PATH
			ST_PATH:
				main_path = sim.human_path(entry_key, exit_key)
				_st = ST_RUNS_ENTRY
			ST_RUNS_ENTRY:
				_from_entry = sim.human_runs(entry_key)
				_st = ST_RUNS_EXIT
			ST_RUNS_EXIT:
				_human_exit = sim.human_runs(exit_key, true)
				_st = ST_RUNS_CHECK
			ST_RUNS_CHECK:
				_runs_check()
				_st = ST_ARENA
			ST_ARENA:
				_arena_stage()
				loops_begin()
				_st = ST_LOOPS
			ST_LOOPS:
				if loops_step(deadline):
					_st = ST_REPORT
			ST_REPORT:
				_final_report()
				_st = ST_DONE
				return true
		if Time.get_ticks_usec() >= deadline:
			return false
	return true


## Après la construction du graphe : entrée/sortie, atteignabilité, poches. false = rejeté.
func _after_build() -> bool:
	entry_key = sim.nearest_spot(spawns["entry"])
	exit_key = sim.nearest_spot(spawns["exit"])
	if entry_key.x < 0 or exit_key.x < 0:
		_errors.append("entrée ou sortie sans appui (entrée %s, sortie %s)" % [spawns["entry"], spawns["exit"]])
		return false
	# Rejets peu coûteux d'abord : les mouvements tolérants ne sont calculés que si le reste tient.
	reachable_set = sim.reachable(entry_key)
	var to_exit := sim.can_reach(exit_key)
	if not reachable_set.has(exit_key):
		_errors.append("sortie inaccessible depuis l'entrée")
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
	_pockets = pockets
	if pockets > 0:
		_errors.append("%d appuis d'où la sortie n'est plus atteignable (poche, ex. %s)" % [pockets, sim.spots[example]])
	return _errors.is_empty() or full_report


var _pockets: int = 0


var _plan: Variant = null


func _runs_check() -> void:
	# Pièges humains : un appui qu'on peut atteindre d'où aucun mouvement TOLÉRANT ne ramène à la sortie.
	var traps: Dictionary = {}
	for k1: Vector2i in reachable_set:
		if not sim.hazard_spots.has(k1) and not _human_exit.has(sim.runs[k1]):
			traps[sim.runs[k1]] = k1
	for r: int in traps:
		_errors.append("piège : depuis %s, retour seulement par un mouvement exigeant" % sim.spots[traps[r]])
	# Chemins SECONDAIRES, chacun vérifié seul : entrée -> emplacement et emplacement -> sortie.
	for kind: String in ["grunts", "lanceurs", "trouvailles", "sources"]:
		for p: Vector2 in spawns.get(kind, []):
			var k2 := sim.nearest_spot(p)
			if k2.x < 0:
				_errors.append("%s %s sans appui" % [kind, p])
			elif not _from_entry.has(sim.runs[k2]):
				_errors.append("%s %s : aller sans mouvement tolérant" % [kind, p])
			elif not _human_exit.has(sim.runs[k2]):
				_errors.append("%s %s : retour sans mouvement tolérant" % [kind, p])
			else:
				secondary_ok += 1


func _arena_stage() -> void:
	var min_head: int = 99
	for k3: Vector2i in main_path:
		min_head = mini(min_head, grid.headroom(k3.x, k3.y - 1))
	for i: int in sim.run_spots.size():
		if not _from_entry.has(i):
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
		_errors.append("aucune zone de combat (%d cellules de sol haut d'un seul tenant, %d voulues)" % [arena, ARENA_FLOOR])
	_min_head = min_head


var _min_head: int = 99


func _final_report() -> void:
	var min_head: int = _min_head
	if _errors.is_empty() and loops.size() < min_loops:
		_errors.append("%d boucle(s) véritable(s) sur %d exigée(s)" % [loops.size(), min_loops])
	report = {
		"errors": _errors, "warnings": _warnings, "ms": (Time.get_ticks_usec() - _t0) / 1000.0,
		"spots": sim.spots.size(), "reachable": reachable_set.size(), "path_len": main_path.size(),
		"path_jumps": main_plan.size(), "min_headroom_px": min_head * TerrainGrid.CELL, "arena": arena,
		"alternative": not loops.is_empty(), "bypassable": loops.size(), "loops": loops, "zones": zones.size(), "pockets": _pockets, "secondary": secondary_ok,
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
	loops_begin()
	while not loops_step(1 << 60):
		pass


var _on_main: Dictionary = {}
var _zone_i: int = 0
## Distance de Tchebychev au chemin principal, par cellule (calculée une fois, voir _main_distance).
var _main_dist := PackedInt32Array()


## Plus petite distance de Tchebychev (max(|dx|, |dy|)) entre `a` et une cellule du chemin principal :
## même valeur que le parcours de tout le chemin, par transformée en distance exacte à deux passes.
func _main_distance(a: Vector2i) -> int:
	if main_path.is_empty():
		return 1 << 20
	var w: int = grid.width
	var h: int = grid.height
	if _main_dist.size() != w * h:
		var big: int = 1 << 20
		_main_dist.resize(w * h)
		_main_dist.fill(big)
		for m: Vector2i in main_path:
			_main_dist[m.y * w + m.x] = 0
		for y: int in h:
			for x: int in w:
				var i: int = y * w + x
				var d: int = _main_dist[i]
				if x > 0:
					d = mini(d, _main_dist[i - 1] + 1)
				if y > 0:
					d = mini(d, _main_dist[i - w] + 1)
					if x > 0:
						d = mini(d, _main_dist[i - w - 1] + 1)
					if x < w - 1:
						d = mini(d, _main_dist[i - w + 1] + 1)
				_main_dist[i] = d
		for y2: int in range(h - 1, -1, -1):
			for x2: int in range(w - 1, -1, -1):
				var i2: int = y2 * w + x2
				var d2: int = _main_dist[i2]
				if x2 < w - 1:
					d2 = mini(d2, _main_dist[i2 + 1] + 1)
				if y2 < h - 1:
					d2 = mini(d2, _main_dist[i2 + w] + 1)
					if x2 < w - 1:
						d2 = mini(d2, _main_dist[i2 + w + 1] + 1)
					if x2 > 0:
						d2 = mini(d2, _main_dist[i2 + w - 1] + 1)
				_main_dist[i2] = d2
	return _main_dist[a.y * w + a.x]


func loops_begin() -> void:
	loops = []
	_on_main = {}
	_main_dist = PackedInt32Array()
	for k0: Vector2i in main_path:
		_on_main[k0] = true
	_zone_i = 0


## Une zone par appel (chacune relance un plus court chemin) ; true quand toutes sont vues.
func loops_step(deadline_usec: int) -> bool:
	while _zone_i < zones.size():
		_loop_zone(zones[_zone_i], _on_main)
		_zone_i += 1
		if Time.get_ticks_usec() >= deadline_usec:
			break
	return _zone_i >= zones.size()


func _loop_zone(z: Rect2i, on_main: Dictionary) -> void:
	var banned: Dictionary = {}
	var crossed: bool = false
	for x: int in range(z.position.x, z.end.x):
		for y: int in range(z.position.y, z.end.y):
			var k := Vector2i(x, y)
			if sim.spots.has(k):
				banned[k] = true
				crossed = crossed or on_main.has(k)
	if not crossed or banned.has(entry_key) or banned.has(exit_key):
		return
	var alt := sim.human_path(entry_key, exit_key, banned)
	var own: Array[Vector2i] = []
	var gap: int = 0
	var via := Vector2i(-1, -1)
	for a: Vector2i in alt:
		if on_main.has(a):
			continue
		own.append(a)
		var near: int = _main_distance(a)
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


## Épaisseur minimale d'un rebord rattaché à une paroi / d'un pont de roche rattaché aux deux bouts.
const LEDGE_MIN: int = 2
const BRIDGE_MIN: int = 3
## Sous cette épaisseur de roche sous les pieds, le sol n'est plus « sur la masse » (on regarde un rebord).
const MASS_DEPTH: int = 6
const LEDGE_MAX_LEN: int = 12
## Îlot de roche toléré : au moins ce nombre de cases et cette hauteur (sinon : plateforme flottante).
const ISLAND_MIN_CELLS: int = 100
const ISLAND_MIN_ROWS: int = 6


## Règle « montagne creusée » (décision [V] du joueur, 7b) : toute surface praticable est le dessus d'une
## masse de terrain reliée au massif. Refuse : planche ONE_WAY, bloc de roche détaché (aucune exception,
## ni maçonnerie, ni appui visuel), dalle ou corniche mince, rebord libre trop long.
## Les planches du PHÉNOMÈNE ne sont pas dans la grille de base (tracés `phenomena`) : hors de cette règle.
func check_solid_masses() -> Array[String]:
	var r: Dictionary = audit_masses(grid)
	var errors: Array[String] = []
	for k: String in r:
		if k != "stats" and k != "massifs entre galeries" and int(r[k]) > 0:
			errors.append("%s : %d" % [k, int(r[k])])
	return errors


## Cellules fautives de la dernière audit (outils de dessin).
static var last_marks: Array[Vector2i] = []
## Séries fautives : {bad, run: Array[Vector2i] (dessus), depth: Array[int], left, right}, et blocs {bad: "bloc detache", cells}.
static var last_runs: Array[Dictionary] = []


## Longueur libre admise pour un rebord collé à une paroi par un seul bout : proportionnelle à son épaisseur à la racine.
static func free_allowance(root: int) -> int:
	return maxi(LEDGE_MAX_LEN, roundi(3.5 * float(mini(root, 6))))


static func audit_masses(g: TerrainGrid) -> Dictionary:
	last_marks = []
	last_runs = []
	var out: Dictionary = {"planche ONE_WAY": 0, "bloc detache": 0, "rebord trop mince": 0, "pont trop mince": 0, "rebord libre trop long": 0, "massifs entre galeries": 0}
	var w: int = g.width
	var cells: PackedByteArray = g.cells
	for i: int in cells.size():
		if cells[i] == TerrainGrid.ONE_WAY:
			out["planche ONE_WAY"] += 1
	var seen := g.anchored()
	for i2: int in cells.size():
		if seen[i2] == 0 and cells[i2] == TerrainGrid.SOLID:
			var q: Array[int] = [i2]
			seen[i2] = 1
			var h: int = 0
			var cellsq: Array[Vector2i] = []
			while h < q.size():
				cellsq.append(Vector2i(q[h] % w, q[h] / w))
				var c: int = q[h]
				h += 1
				for n: int in [c + 1, c - 1, c + w, c - w]:
					if n >= 0 and n < cells.size() and seen[n] == 0 and cells[n] == TerrainGrid.SOLID and absi(n % w - c % w) <= 1:
						seen[n] = 1
						q.append(n)
			var y0: int = g.height
			var y1: int = 0
			for cq: Vector2i in cellsq:
				y0 = mini(y0, cq.y)
				y1 = maxi(y1, cq.y)
			# Un vrai massif entre deux galeries (boucle de galeries autour d'un pilier de roche) reste ; un petit bloc non.
			if cellsq.size() >= ISLAND_MIN_CELLS and y1 - y0 + 1 >= ISLAND_MIN_ROWS:
				out["massifs entre galeries"] += 1
			else:
				out["bloc detache"] += 1
				last_marks.append(cellsq[0])
				last_runs.append({"bad": "bloc detache", "cells": cellsq})
	# Dessus praticables : roche avec deux cases libres au-dessus ; épaisseur sous les pieds.
	# Plusieurs dessus par colonne : on traite chaque dessus comme (x, y) ; les séries sont par rangée voisine.
	var tops: Dictionary = {}
	for x2: int in w:
		for y: int in range(2, g.height - 1):
			if cells[y * w + x2] == TerrainGrid.SOLID and cells[(y - 1) * w + x2] != TerrainGrid.SOLID and cells[(y - 2) * w + x2] != TerrainGrid.SOLID:
				var d: int = 0
				while d < MASS_DEPTH and y + d < g.height and cells[(y + d) * w + x2] == TerrainGrid.SOLID:
					d += 1
				if y + d >= g.height:
					d = MASS_DEPTH
				if d < MASS_DEPTH:
					tops[Vector2i(x2, y)] = d
	var done: Dictionary = {}
	var keys: Array = tops.keys()
	keys.sort_custom(func(a: Vector2i, b: Vector2i) -> bool: return a.x < b.x or (a.x == b.x and a.y < b.y))
	for k: Vector2i in keys:
		if done.has(k):
			continue
		var run: Array[Vector2i] = [k]
		done[k] = true
		var cur: Vector2i = k
		while true:
			var nxt := Vector2i(-1, -1)
			for dy: int in [0, -1, 1]:
				var c2 := Vector2i(cur.x + 1, cur.y + dy)
				if tops.has(c2) and not done.has(c2):
					nxt = c2
					break
			if nxt.x < 0:
				break
			done[nxt] = true
			run.append(nxt)
			cur = nxt
		var first: Vector2i = run[0]
		var last: Vector2i = run[run.size() - 1]
		var dmin: int = 99
		for c3: Vector2i in run:
			dmin = mini(dmin, int(tops[c3]))
		var left_att: bool = false
		for yy: int in range(first.y, first.y + int(tops[first])):
			left_att = left_att or g.get_cell(first.x - 1, yy) == TerrainGrid.SOLID
		var right_att: bool = false
		for yy2: int in range(last.y, last.y + int(tops[last])):
			right_att = right_att or g.get_cell(last.x + 1, yy2) == TerrainGrid.SOLID
		var bad: String = ""
		if dmin < LEDGE_MIN:
			bad = "rebord trop mince"
		elif left_att and right_att:
			if dmin < BRIDGE_MIN:
				bad = "pont trop mince"
		elif not (left_att or right_att) or run.size() > free_allowance(int(tops[first]) if left_att else int(tops[last])):
			bad = "rebord libre trop long"
		if bad != "":
			out[bad] += 1
			last_marks.append_array(run)
			var dp: Array[int] = []
			for c4: Vector2i in run:
				dp.append(int(tops[c4]))
			last_runs.append({"bad": bad, "run": run, "depth": dp, "left": left_att, "right": right_att})
	return out
