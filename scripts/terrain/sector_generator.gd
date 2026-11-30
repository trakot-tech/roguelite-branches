class_name SectorGenerator
extends RefCounted
## Génération HYBRIDE d'un secteur (J8) : un PLAN fixe (taille, entrée, sortie, repères à place
## fixe = géographie reconnaissable) + des MODULES conçus, choisis et assemblés selon une graine.
## 1. chemin principal entre les cases d'entrée et de sortie (passant par les repères) ;
## 2. détours et boucles (itinéraires alternatifs) greffés sur le chemin ;
## 3. choix d'un module par case selon les prises exigées (et leur type, cohérent entre voisins) ;
## 4. tampon des modules dans la grille logique (bords réécrits : roche sauf prises utilisées) ;
## 5. variations locales (cellules « ? », ronces « ! », érosion des parois pour les régions organiques) ;
## 6. choix des emplacements (ennemis, trouvaille, soin) parmi les marqueurs des modules ;
## 7. validation par simulation du déplacement réel (SectorValidator) ; sinon tentative suivante.
## Entièrement déterministe : même plan + même graine = même grille (checksum identique).

## Plafond d'essais de la graine du secteur (déterministe) : au-delà, graines de repli prévalidées
## (SectorFallbacks). Mesuré : 240 cartes de référence, au plus 5 essais (a1) et 3 (b1).
const MAX_ATTEMPTS: int = 6
const DIRS: Dictionary = {"L": Vector2i(-1, 0), "R": Vector2i(1, 0), "T": Vector2i(0, -1), "B": Vector2i(0, 1)}
const OPPOSITE: Dictionary = {"L": "R", "R": "L", "T": "B", "B": "T"}

var plan: Dictionary
var rng := RandomNumberGenerator.new()
var _sock: Dictionary
var _size: Vector2i
var _variants: Array[Dictionary] = []


func _init(p_plan: Dictionary) -> void:
	plan = p_plan
	_sock = ModuleLibrary.SOCKETS[plan["set"]]
	_size = _sock["size"]
	for m: Dictionary in ModuleLibrary.by_set(plan["set"]):
		_variants.append(_variant(m, false))
		if not bool(m.get("no_mirror", false)) and not (m["tags"] as Array).has(&"landmark"):
			_variants.append(_variant(m, true))


## Version du générateur (modules + règles) : une sauvegarde ou un invité d'une autre version
## ne doit pas reconstruire « la même » graine différemment sans le savoir.
## v9 : plafond de 6 essais + graines de repli (la SUITE d'essais change pour les rares graines qui
## dépassaient 6 essais ; toutes les autres cartes sont inchangées, graine de tentative comprise).
## v10 (J8-b 7b) : montagne creusée, aucune plateforme flottante (MassRules + SectorValidator.solid_masses_only),
## corniches épaisses et puits espacés (a1 et b1), b1 : deux massifs « profondeurs » sur trois étages, ruines posées au sol.
## TOUTES les cartes sculptées changent : les reconstructions « gen v9 » ne sont plus servies (reprise : J7).
const VERSION: int = 10
## Règle 7b active (les outils peuvent la couper pour comparer).
static var SOLID_MASSES: bool = true
const MassRules = preload("res://scripts/terrain/mass_rules.gd")
## Sel de la graine de tentative : figé à 8 (valeur de la v8) pour que les cartes existantes restent identiques.
const SEED_SALT: int = 8
## Le budget se compte en ESSAIS (MAX_ATTEMPTS), jamais en temps : une machine lente trouve le même secteur.


## Nombre d'essais de la suite DÉTERMINISTE d'un secteur : MAX_ATTEMPTS essais de la graine, puis les
## graines de repli prévalidées (SectorFallbacks) dans un ordre fixé par la graine.
func try_count() -> int:
	return MAX_ATTEMPTS + SectorFallbacks.seeds(plan["id"]).size()


## Essai numéro `i` de la suite : Vector2i(graine, numéro de tentative) à donner à generate_attempt.
## Pur calcul sur (graine, version, plan) : identique sur PC, Web, hôte et invité.
func try_at(seed_value: int, i: int) -> Vector2i:
	if i < MAX_ATTEMPTS:
		return Vector2i(seed_value, i)
	var fb: Array = SectorFallbacks.seeds(plan["id"])
	return Vector2i(int(fb[(absi(seed_value) + i - MAX_ATTEMPTS) % fb.size()]), 0)


## Génère et valide. Renvoie {ok, grid, spawns, layout, attempt, attempts, report, seed, checksum}.
## ok = false : aucune tentative valide dans la suite → l'appelant utilise le secteur de repli.
func generate(seed_value: int, validate: bool = true) -> Dictionary:
	var last: Dictionary = {}
	for i: int in try_count():
		var t := try_at(seed_value, i)
		var res := generate_attempt(t.x, t.y)
		if res.is_empty():
			continue
		res["attempts"] = i + 1
		if not validate:
			res["ok"] = true
			return res
		var v := SectorValidator.new(res["grid"], res["spawns"])
		v.solid_masses_only = SOLID_MASSES and plan.has("sculpt")
		v.zones.assign(res.get("zones", []))
		v.min_loops = int(plan.get("min_loops", 0))
		var report := v.run()
		res["report"] = report
		res["validator"] = v
		last = res
		if report["errors"].is_empty():
			res["ok"] = true
			return res
	if last.is_empty():
		return {"ok": false, "attempts": try_count(), "report": {"errors": ["assemblage impossible"]}, "seed": seed_value}
	last["ok"] = false
	return last


## Reconstruit UNE tentative précise, sans validation (invité, reprise) : assemblage + scellement
## sont déterministes et rapides. Renvoie {} si l'assemblage échoue.
## Compteur (tests : le chemin normal du jeu ne génère jamais).
static var attempts_made: int = 0


func generate_attempt(seed_value: int, attempt: int) -> Dictionary:
	attempts_made += 1
	rng.seed = stable_seed(seed_value, attempt)
	var res: Dictionary = _sculpt() if plan.has("sculpt") else _assemble()
	if res.is_empty():
		return {}
	_seal(res["grid"], res["spawns"]["entry"])
	res["seed"] = seed_value
	res["attempt"] = attempt
	res["checksum"] = (res["grid"] as TerrainGrid).checksum()
	return res


## Graine de tentative stable (arithmétique explicite, indépendante de hash()).
func stable_seed(seed_value: int, attempt: int) -> int:
	var s: int = seed_value * 1000003 + attempt * 7919 + SEED_SALT * 104729
	for ch: int in String(plan["id"]).to_utf8_buffer():
		s = s * 31 + ch
	return s & 0x7fffffffffffffff


## Remplit de roche l'air qui n'est pas relié à l'entrée (tunnels fermés, poches) : on ne montre pas
## de vide inaccessible qui ressemblerait à un chemin. Ne dépend pas du simulateur (reproductible).
func _seal(grid: TerrainGrid, entry: Vector2) -> void:
	var seen := grid.flood(grid.to_cell(entry + Vector2(0, -4)))
	for i: int in seen.size():
		if seen[i] == 0 and grid.cells[i] != TerrainGrid.SOLID and grid.back[i] == TerrainGrid.BACK_CAVE:
			grid.cells[i] = TerrainGrid.SOLID
			grid.supports[i] = TerrainGrid.SUPPORT_NONE


# --- Modules ------------------------------------------------------------------------

func _variant(m: Dictionary, mirror: bool) -> Dictionary:
	var rows: Array = m["rows"]
	if mirror:
		var flipped: Array = []
		for r: String in rows:
			flipped.append(r.reverse())
		rows = flipped
	var sockets: Dictionary = {}
	for side: String in m["sockets"]:
		var s: String = side
		if mirror and (side == "L" or side == "R"):
			s = OPPOSITE[side]
		sockets[s] = m["sockets"][side]
	return {"id": m["id"], "mirror": mirror, "rows": rows, "sockets": sockets, "tags": m["tags"]}


# --- Assemblage -----------------------------------------------------------------------

func _assemble() -> Dictionary:
	var cols: int = plan["cols"]
	var rows: int = plan["rows"]
	var path := _main_path(cols, rows)
	if path.is_empty():
		return {}
	var links: Array = []  # [slotA, slotB]
	for i: int in path.size() - 1:
		links.append([path[i], path[i + 1]])
	var role: Dictionary = {}
	for s: Vector2i in path:
		role[s] = &"path"
	# Boucles : une case libre voisine de deux cases du chemin non consécutives = second itinéraire.
	var loops_wanted: int = int(plan.get("loops", 0))
	# Toujours le générateur de la graine (jamais le hasard global : reproductibilité).
	var free_slots := _rng_shuffle(_free_slots(cols, rows, role))
	for s: Vector2i in free_slots:
		if loops_wanted <= 0:
			break
		var nb: Array[Vector2i] = []
		for d: String in DIRS:
			var n: Vector2i = s + DIRS[d]
			if role.get(n, &"") == &"path":
				nb.append(n)
		if nb.size() >= 2 and absi(path.find(nb[0]) - path.find(nb[1])) > 1:
			role[s] = &"loop"
			links.append([s, nb[0]])
			links.append([s, nb[1]])
			loops_wanted -= 1
	# Détours : une case libre reliée à une seule case du chemin (trouvaille).
	var detours_wanted: int = int(plan.get("detours", 0))
	for s: Vector2i in _rng_shuffle(_free_slots(cols, rows, role)):
		if detours_wanted <= 0:
			break
		var dirs: Array = DIRS.keys()
		dirs = _rng_shuffle_any(dirs)
		for d: String in dirs:
			var n: Vector2i = s + DIRS[d]
			if role.get(n, &"") == &"path" and not (plan.get("pinned", {}) as Dictionary).has(n):
				if _has_module(&"detour", [d]):
					role[s] = &"detour"
					links.append([s, n])
					detours_wanted -= 1
					break
	# Prises exigées par case.
	var need: Dictionary = {}
	for l: Array in links:
		var a: Vector2i = l[0]
		var b: Vector2i = l[1]
		var d := _dir(a, b)
		if not need.has(a):
			need[a] = {}
		if not need.has(b):
			need[b] = {}
		need[a][d] = b
		need[b][OPPOSITE[d]] = a
	# Entrée et sortie du secteur : modules repères imposés.
	var pinned: Dictionary = plan.get("pinned", {})
	var order: Array[Vector2i] = []
	for s: Vector2i in pinned:
		if role.has(s):
			order.append(s)
	for s: Vector2i in path:
		if not order.has(s):
			order.append(s)
	for s: Vector2i in role:
		if not order.has(s):
			order.append(s)
	var link_type: Dictionary = {}
	var chosen: Dictionary = {}
	_ctx_role = role
	_ctx_need = need
	_ctx_pinned = pinned
	_ctx_chosen = chosen
	for s: Vector2i in order:
		var m := _pick_module(s, role[s], need.get(s, {}), pinned.get(s, &""), link_type)
		if m.is_empty():
			return {}
		chosen[s] = m
	var grid := _stamp(cols, rows, chosen, need, link_type)
	var first := _spawns(grid, chosen, role)
	if first.is_empty():
		return {}
	_seal(grid, first["entry"])
	var spawns := _spawns(grid, chosen, role)
	if spawns.is_empty():
		return {}
	var layout: Dictionary = {}
	for s: Vector2i in chosen:
		layout[s] = {"module": chosen[s]["id"], "mirror": chosen[s]["mirror"], "role": role[s]}
	return {"grid": grid, "spawns": spawns, "layout": layout, "path": path}


func _free_slots(cols: int, rows: int, role: Dictionary) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for y: int in rows:
		for x: int in cols:
			if not role.has(Vector2i(x, y)):
				out.append(Vector2i(x, y))
	return out


func _rng_shuffle(a: Array[Vector2i]) -> Array[Vector2i]:
	var out: Array[Vector2i] = a.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Vector2i = out[i]
		out[i] = out[j]
		out[j] = t
	return out


func _rng_shuffle_any(a: Array) -> Array:
	var out: Array = a.duplicate()
	for i: int in range(out.size() - 1, 0, -1):
		var j: int = rng.randi_range(0, i)
		var t: Variant = out[i]
		out[i] = out[j]
		out[j] = t
	return out


func _dir(a: Vector2i, b: Vector2i) -> String:
	var d := b - a
	for k: String in DIRS:
		if DIRS[k] == d:
			return k
	return ""


## Chemin principal (marche aléatoire sans retour ni descente si le plan l'interdit), passant par
## toutes les cases imposées.
func _main_path(cols: int, rows: int) -> Array[Vector2i]:
	var start: Vector2i = plan["entry_slot"]
	var goal: Vector2i = plan["exit_slot"]
	var allowed: Array = plan.get("moves", ["L", "R", "T"])
	var must: Array = (plan.get("pinned", {}) as Dictionary).keys()
	for _try: int in 200:
		var path: Array[Vector2i] = [start]
		var cur := start
		var ok: bool = false
		for _step: int in cols * rows * 2:
			if cur == goal:
				ok = true
				break
			var options: Array = []
			for d: String in allowed:
				var n: Vector2i = cur + DIRS[d]
				if n.x < 0 or n.y < 0 or n.x >= cols or n.y >= rows or path.has(n):
					continue
				# Ne pas s'enfermer : la sortie doit rester atteignable par les mouvements permis.
				if "T" in allowed and not ("B" in allowed) and n.y < goal.y:
					continue
				var w: float = float(plan.get("weights", {}).get(d, 1.0))
				options.append([n, w])
			if options.is_empty():
				break
			var total: float = 0.0
			for o: Array in options:
				total += o[1]
			var r: float = rng.randf() * total
			var pick: Vector2i = options[0][0]
			for o: Array in options:
				r -= o[1]
				if r <= 0.0:
					pick = o[0]
					break
			path.append(pick)
			cur = pick
		if not ok:
			continue
		var all_in: bool = true
		for m: Vector2i in must:
			if not path.has(m):
				all_in = false
		if all_in:
			return path
	return []


func _has_module(tag: StringName, sides: Array) -> bool:
	for v: Dictionary in _variants:
		if (v["tags"] as Array).has(tag) and v["sockets"].size() == sides.size():
			var ok: bool = true
			for s: String in sides:
				if not v["sockets"].has(s):
					ok = false
			if ok:
				return true
	return false


func _link_key(a: Vector2i, b: Vector2i) -> String:
	return "%s|%s" % [a, b] if (a.x < b.x or (a.x == b.x and a.y < b.y)) else "%s|%s" % [b, a]


var _ctx_role: Dictionary = {}
var _ctx_need: Dictionary = {}
var _ctx_pinned: Dictionary = {}
var _ctx_chosen: Dictionary = {}


## Variantes admissibles pour une case (étiquettes, prises exigées, types déjà décidés).
func _candidates(slot: Vector2i, slot_role: StringName, req: Dictionary, pin: StringName, link_type: Dictionary) -> Array:
	var out: Array = []
	for v: Dictionary in _variants:
		var tags: Array = v["tags"]
		if pin != &"":
			if v["id"] != pin:
				continue
		elif tags.has(&"landmark") or tags.has(&"filler"):
			continue
		elif slot_role == &"detour" and not tags.has(&"detour"):
			continue
		elif slot_role != &"detour" and tags.has(&"detour"):
			continue
		var ok: bool = true
		for side: String in req:
			if not v["sockets"].has(side):
				ok = false
				break
			var key := _link_key(slot, req[side])
			if link_type.has(key) and not (v["sockets"][side] as Array).has(link_type[key]):
				ok = false
				break
		if ok:
			out.append(v)
	return out


## Module pour une case : bonnes étiquettes, toutes les prises exigées (types compatibles avec les
## liaisons déjà décidées). Décide les types des nouvelles liaisons en s'assurant que la case voisine
## (pas encore choisie) dispose encore d'au moins un module compatible.
func _pick_module(slot: Vector2i, slot_role: StringName, req: Dictionary, pin: StringName, link_type: Dictionary) -> Dictionary:
	var candidates := _rng_shuffle_any(_candidates(slot, slot_role, req, pin, link_type))
	# Variété : un module déjà posé dans une case voisine passe en dernier (pas de répétition
	# immédiate tant qu'une autre solution existe).
	var fresh: Array = []
	var repeated: Array = []
	for c: Dictionary in candidates:
		var dup: bool = false
		for d: String in DIRS:
			for k: int in [1, 2]:
				var n: Vector2i = slot + DIRS[d] * k
				if _ctx_chosen.has(n) and _ctx_chosen[n]["id"] == c["id"]:
					dup = true
		if dup:
			repeated.append(c)
		else:
			fresh.append(c)
	candidates = fresh + repeated
	for v2: Dictionary in candidates:
		var trial: Dictionary = link_type.duplicate()
		var ok: bool = true
		for side: String in req:
			var key := _link_key(slot, req[side])
			if trial.has(key):
				continue
			var types: Array = _rng_shuffle_any(v2["sockets"][side])
			var found: bool = false
			for t: StringName in types:
				trial[key] = t
				var n: Vector2i = req[side]
				if _ctx_chosen.has(n) or not _candidates(n, _ctx_role[n], _ctx_need.get(n, {}), _ctx_pinned.get(n, &""), trial).is_empty():
					found = true
					break
			if not found:
				ok = false
				break
		if ok:
			for k: String in trial:
				link_type[k] = trial[k]
			return v2
	return {}


# --- Tampon dans la grille ----------------------------------------------------------------

func _stamp(cols: int, rows: int, chosen: Dictionary, need: Dictionary, link_type: Dictionary) -> TerrainGrid:
	var W: int = _size.x
	var H: int = _size.y
	var grid := TerrainGrid.new(cols * W, rows * H, TerrainGrid.SOLID)
	grid.style = plan["set"]
	grid.origin = Vector2(0.0, 320.0 - float(plan["ground_row"]) * TerrainGrid.CELL)
	for s: Vector2i in chosen:
		_stamp_one(grid, s, chosen[s], need.get(s, {}), link_type)
	_merge_seams(grid, need)
	if plan["set"] == &"escarpement" and bool(plan.get("erode", true)):
		_erode(grid)
	_drop_floating(grid)
	return grid


## Jointures (revue J8) : entre deux modules RELIÉS, là où leurs cavités se font face (vide des deux
## côtés juste à l'intérieur des bords), les bords sont creusés : les cavités fusionnent en salles
## plus grandes et la grille de modules ne se lit plus. Le sol et le plafond des bords restent.
func _merge_seams(grid: TerrainGrid, need: Dictionary) -> void:
	var W: int = _size.x
	var H: int = _size.y
	for s: Vector2i in need:
		for side: String in need[s]:
			# Jointures latérales seulement (une fois chacune) : les prises verticales sont déjà larges,
			# et creuser un bord bas percerait des sols.
			if side != "R":
				continue
			var n: Vector2i = need[s][side]
			var xa: int = s.x * W + W - 3
			var xb: int = n.x * W + 2
			# Une jointure qui porte une planche (ancrage dans le bord) n'est jamais fusionnée :
			# creuser autour laisserait un nœud de roche flottant.
			var seam_plank: bool = false
			for yy: int in range(2, H - 2):
				if grid.get_cell(xa, s.y * H + yy) == TerrainGrid.ONE_WAY or grid.get_cell(xb, s.y * H + yy) == TerrainGrid.ONE_WAY:
					seam_plank = true
			if seam_plank:
				continue
			if true:
				for y: int in range(2, H - 2):
					var gy: int = s.y * H + y
					if not grid.is_solid(xa, gy) and not grid.is_solid(xb, gy):
						for gx: int in range(xa + 1, xb):
							if grid.is_solid(gx, gy):
								grid.set_cell(gx, gy, TerrainGrid.AIR)
								grid.set_back(gx, gy, grid.get_back(xa, gy))



## Tampon d'un module dans sa case, puis réécriture de ses bords selon les prises utilisées.
func _stamp_one(grid: TerrainGrid, s: Vector2i, m: Dictionary, req: Dictionary, link_type: Dictionary) -> void:
	var W: int = _size.x
	var H: int = _size.y
	var open_top: bool = _sock["open_top"]
	if true:
		var rows_txt: Array = m["rows"]
		var ox: int = s.x * W
		var oy: int = s.y * H
		for y: int in H:
			var line: String = rows_txt[y]
			var sky_line: bool = line.contains(" ")
			for x: int in W:
				var ch: String = line[x]
				var gx: int = ox + x
				var gy: int = oy + y
				var idx: int = gy * grid.width + gx
				var c: int = TerrainGrid.AIR
				var bk: int = TerrainGrid.BACK_SKY if ch == " " else TerrainGrid.BACK_CAVE
				match ch:
					"#":
						c = TerrainGrid.SOLID
					"M":
						c = TerrainGrid.SOLID
						grid.mat[idx] = TerrainGrid.MAT_MASONRY
					"?":
						c = TerrainGrid.SOLID if rng.randf() < 0.5 else TerrainGrid.AIR
					"=":
						c = TerrainGrid.ONE_WAY
						bk = TerrainGrid.BACK_SKY if sky_line else TerrainGrid.BACK_CAVE
					"|":
						grid.supports[idx] = TerrainGrid.SUPPORT_POST
						bk = TerrainGrid.BACK_SKY if sky_line else TerrainGrid.BACK_CAVE
					"m":
						grid.supports[idx] = TerrainGrid.SUPPORT_PILLAR
						bk = TerrainGrid.BACK_SKY if sky_line else TerrainGrid.BACK_CAVE
					"^":
						c = TerrainGrid.HAZARD
						bk = TerrainGrid.BACK_SKY if sky_line else TerrainGrid.BACK_CAVE
					"!":
						c = TerrainGrid.HAZARD if rng.randf() < 0.5 else TerrainGrid.AIR
						bk = TerrainGrid.BACK_SKY if sky_line else TerrainGrid.BACK_CAVE
					".", " ":
						pass
					_:
						# Marqueur : de l'air, du même fond que la ligne.
						bk = TerrainGrid.BACK_SKY if sky_line and open_top else TerrainGrid.BACK_CAVE
						if sky_line and not open_top:
							bk = TerrainGrid.BACK_SKY if (x > 0 and line[x - 1] == " ") or (x < W - 1 and line[x + 1] == " ") else TerrainGrid.BACK_CAVE
				grid.cells[idx] = c
				grid.back[idx] = bk
		_apply_band(grid, s, m, req, link_type, open_top)


## Nettoyage : un petit bloc de roche détaché de tout (miette d'érosion, pilier de jonction isolé
## par deux passages) disparaît ; un gros massif reste (architecture). Les appuis visibles portent.
func _drop_floating(grid: TerrainGrid) -> void:
	var seen := grid.anchored()
	var nb: Array[Vector2i] = [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]
	for y2: int in grid.height:
		for x2: int in grid.width:
			if seen[y2 * grid.width + x2] != 0 or grid.cells[y2 * grid.width + x2] != TerrainGrid.SOLID:
				continue
			var comp: Array[Vector2i] = [Vector2i(x2, y2)]
			seen[y2 * grid.width + x2] = 1
			var h: int = 0
			var supported: bool = false
			var top: int = y2
			var bottom: int = y2
			while h < comp.size():
				var c2: Vector2i = comp[h]
				h += 1
				top = mini(top, c2.y)
				bottom = maxi(bottom, c2.y)
				if grid.get_support(c2.x, c2.y + 1) != 0:
					supported = true
				for d2: Vector2i in nb:
					var n2 := c2 + d2
					if grid.in_bounds(n2.x, n2.y) and grid.is_solid(n2.x, n2.y) and seen[n2.y * grid.width + n2.x] == 0:
						seen[n2.y * grid.width + n2.x] = 1
						comp.append(n2)
			if supported or SectorValidator.chunk_is_structure(grid, comp, bottom - top + 1):
				continue
			for c3: Vector2i in comp:
				grid.set_cell(c3.x, c3.y, TerrainGrid.AIR)
				grid.set_back(c3.x, c3.y, TerrainGrid.BACK_CAVE)


## Bords d'un module (2 cellules) : roche, sauf les fenêtres des prises réellement utilisées.
func _apply_band(grid: TerrainGrid, s: Vector2i, m: Dictionary, req: Dictionary, link_type: Dictionary, open_top: bool) -> void:
	var W: int = _size.x
	var H: int = _size.y
	var ox: int = s.x * W
	var oy: int = s.y * H
	var band: Array[Vector2i] = []
	for y: int in H:
		for x: int in [0, 1, W - 2, W - 1]:
			band.append(Vector2i(x, y))
	for x: int in W:
		for y: int in [H - 2, H - 1]:
			band.append(Vector2i(x, y))
		if not open_top:
			for y2: int in [0, 1]:
				band.append(Vector2i(x, y2))
	for b: Vector2i in band:
		# Les fenêtres de ciel ouvert des régions à ciel ouvert ne sont pas fermées par le haut.
		var idx: int = (oy + b.y) * grid.width + ox + b.x
		if grid.cells[idx] != TerrainGrid.SOLID:
			grid.cells[idx] = TerrainGrid.SOLID
			grid.mat[idx] = TerrainGrid.MAT_ROCK
			grid.supports[idx] = TerrainGrid.SUPPORT_NONE
	for side: String in req:
		var t: StringName = link_type[_link_key(s, req[side])]
		if side == "L" or side == "R":
			var xs: Array = [0, 1] if side == "L" else [W - 2, W - 1]
			for w: Vector2i in _sock["h"][t]:
				for y: int in range(w.x, w.y + 1):
					for x: int in xs:
						_carve(grid, ox + x, oy + y, ox + (2 if side == "L" else W - 3), oy + y)
		else:
			var ys: Array = [0, 1] if side == "T" else [H - 2, H - 1]
			for w2: Vector2i in _sock["v"][t]:
				for x2: int in range(w2.x, w2.y + 1):
					for y3: int in ys:
						_carve(grid, ox + x2, oy + y3, ox + x2, oy + (2 if side == "T" else H - 3))


func _carve(grid: TerrainGrid, x: int, y: int, ref_x: int, ref_y: int) -> void:
	grid.set_cell(x, y, TerrainGrid.AIR)
	# Référence pleine : ciel au-dessus du sol d une région à ciel ouvert, grotte sinon.
	var open_sky: bool = _sock["open_top"] and (y % _size.y) < int(plan["ground_row"])
	grid.set_back(x, y, grid.get_back(ref_x, ref_y) if not grid.is_solid(ref_x, ref_y) else (TerrainGrid.BACK_SKY if open_sky else TerrainGrid.BACK_CAVE))


## Érosion des parois (régions organiques) : creuse les parois et plafonds, ajoute des bosses aux
## plafonds hauts. Ne touche jamais une cellule d'appui ni la hauteur libre au-dessus d'un sol.
func _erode(grid: TerrainGrid) -> void:
	# Enveloppe de déplacement : au-dessus de chaque appui (hauteur d'un saut) et 3 cellules de part
	# et d'autre, plus les attaches des planches. L'érosion n'y touche jamais : le relief conçu des
	# modules (marches, corniches, hauteurs libres) reste intact par construction.
	var reserved := PackedByteArray()
	reserved.resize(grid.width * grid.height)
	for feet: Vector2 in grid.standing_spots():
		var c0 := grid.to_cell(feet + Vector2(0, 0.5))
		for yy: int in range(c0.y - 10, c0.y + 1):
			for xx: int in range(c0.x - 3, c0.x + 4):
				if grid.in_bounds(xx, yy):
					reserved[yy * grid.width + xx] = 1
	for y0: int in grid.height:
		for x0: int in grid.width:
			if grid.get_cell(x0, y0) == TerrainGrid.ONE_WAY:
				for d0: Vector2i in [Vector2i(-1, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
					if grid.in_bounds(x0 + d0.x, y0 + d0.y):
						reserved[(y0 + d0.y) * grid.width + x0 + d0.x] = 1
	var changes: Array = []
	for y: int in range(1, grid.height - 1):
		for x: int in range(1, grid.width - 1):
			if reserved[y * grid.width + x] != 0:
				continue
			# Jamais dans les bords des modules (prises, attaches entre modules).
			var lx: int = x % _size.x
			var ly: int = y % _size.y
			if lx < 2 or lx >= _size.x - 2 or ly < 2 or ly >= _size.y - 2:
				continue
			var c: int = grid.get_cell(x, y)
			if c == TerrainGrid.SOLID:
				var above_solid: bool = grid.is_solid(x, y - 1)
				var exposed: bool = grid.get_cell(x - 1, y) == TerrainGrid.AIR or grid.get_cell(x + 1, y) == TerrainGrid.AIR or grid.get_cell(x, y + 1) == TerrainGrid.AIR
				if above_solid and exposed and rng.randf() < 0.22:
					# Creuser : seulement si la cellule ne porte aucun appui et n'en devient pas un.
					if grid.get_cell(x, y + 1) == TerrainGrid.AIR or grid.is_solid(x, y + 1):
						changes.append([x, y, TerrainGrid.AIR])
			elif c == TerrainGrid.AIR and grid.is_solid(x, y - 1):
				var free_below: int = 0
				while free_below < 8 and not grid.is_floor(x, y + 1 + free_below):
					free_below += 1
				if free_below >= 7 and rng.randf() < 0.25:
					changes.append([x, y, TerrainGrid.SOLID])
	for ch: Array in changes:
		grid.set_cell(ch[0], ch[1], ch[2])
		if ch[2] == TerrainGrid.AIR:
			grid.set_back(ch[0], ch[1], TerrainGrid.BACK_CAVE)
	# Parois entre modules : les murs droits laissés par les bords (2 cellules) sont rendus
	# irréguliers par des bosses de 1 à 2 cellules (jamais dans une prise : la cellule de bord voisine
	# doit être pleine). Le validateur refuse toute bosse qui gênerait un passage.
	var bumps: Array[Vector2i] = []
	for y2: int in range(2, grid.height - 2):
		for x2: int in range(2, grid.width - 2):
			if grid.get_cell(x2, y2) != TerrainGrid.AIR or reserved[y2 * grid.width + x2] != 0:
				continue
			var lx2: int = x2 % _size.x
			var ly2: int = y2 % _size.y
			var wall := Vector2i.ZERO
			if lx2 == 2: wall = Vector2i(-1, 0)
			elif lx2 == _size.x - 3: wall = Vector2i(1, 0)
			elif ly2 == 2: wall = Vector2i(0, -1)
			elif ly2 == _size.y - 3: wall = Vector2i(0, 1)
			if wall == Vector2i.ZERO or wall.y == 1 or not grid.is_solid(x2 + wall.x, y2 + wall.y):
				continue
			# Jamais au-dessus d'un sol proche : la hauteur libre des appuis reste intacte.
			var free_below: int = 0
			while free_below < 7 and not grid.is_floor(x2, y2 + 1 + free_below):
				free_below += 1
			if free_below < 6:
				continue
			# Pas sous un plafond de fenêtre ni sur un sol : seulement le long d'un mur plein.
			var side_a := Vector2i(wall.y, wall.x)
			if not grid.is_solid(x2 + wall.x + side_a.x, y2 + wall.y + side_a.y) or not grid.is_solid(x2 + wall.x - side_a.x, y2 + wall.y - side_a.y):
				continue
			if rng.randf() < 0.32:
				bumps.append(Vector2i(x2, y2))
				if rng.randf() < 0.35:
					bumps.append(Vector2i(x2 - wall.x, y2 - wall.y))
	for b: Vector2i in bumps:
		if grid.get_cell(b.x, b.y) == TerrainGrid.AIR:
			grid.set_cell(b.x, b.y, TerrainGrid.SOLID)


# --- Emplacements ------------------------------------------------------------------------

func _spawns(grid: TerrainGrid, chosen: Dictionary, role: Dictionary) -> Dictionary:
	var W: int = _size.x
	var H: int = _size.y
	var markers: Dictionary = {"g": [], "l": [], "t": [], "h": [], "E": [], "X": []}
	for s: Vector2i in chosen:
		var rows_txt: Array = chosen[s]["rows"]
		for y: int in H:
			for x: int in W:
				var ch: String = (rows_txt[y] as String)[x]
				if markers.has(ch) and not grid.is_solid(s.x * W + x, s.y * H + y):
					var feet := _feet_below(grid, s.x * W + x, s.y * H + y)
					if feet.x >= 0.0:
						(markers[ch] as Array).append({"feet": feet, "slot": s, "role": role[s]})
	if markers["E"].is_empty() or markers["X"].is_empty():
		return {}
	var want: Dictionary = plan.get("spawns", {})
	var out: Dictionary = {
		"entry": markers["E"][0]["feet"], "exit": markers["X"][0]["feet"],
		"grunts": _choose(_combat_markers(grid, markers["g"], int(want.get("grunts", 0))), int(want.get("grunts", 0)), [&"path", &"loop"]),
		"lanceurs": _choose(markers["l"], int(want.get("lanceurs", 0)), [&"path", &"loop"]),
		"trouvailles": _choose(markers["t"], int(want.get("trouvailles", 0)), [&"detour", &"path", &"loop"]),
		"sources": _choose(markers["h"], int(want.get("sources", 0)), [&"path"]),
	}
	return out


## Revue J8 : un ennemi de mêlée doit pouvoir combattre — sol continu d'au moins 10 cellules
## (80 px) et 8 rangées libres (64 px) au-dessus. Sinon il devient une tourelle immobile sur une
## lèvre, facile à abattre de loin. Repli sur tous les marqueurs s'il n'y en a pas assez.
const COMBAT_FLOOR_MIN: int = 10
const COMBAT_HEADROOM_MIN: int = 8
var combat_fallback: bool = false


func _combat_markers(grid: TerrainGrid, cands: Array, n: int) -> Array:
	var ok: Array = []
	for c: Dictionary in cands:
		var cell := grid.to_cell((c["feet"] as Vector2) + Vector2(0, 0.5))
		var run: int = 1
		for dir: int in [-1, 1]:
			var x: int = cell.x + dir
			while grid.is_floor(x, cell.y) and not grid.is_floor(x, cell.y - 1) and not grid.is_solid(x, cell.y - 1) and grid.headroom(x, cell.y - 1) >= 4:
				run += 1
				x += dir
		if run >= COMBAT_FLOOR_MIN and grid.headroom(cell.x, cell.y - 1) >= COMBAT_HEADROOM_MIN:
			ok.append(c)
	combat_fallback = ok.size() < n
	return ok if not combat_fallback else cands


## n marqueurs parmi les candidats, par ordre de préférence des rôles, en évitant deux fois la même case.
func _choose(cands: Array, n: int, roles: Array) -> Array[Vector2]:
	var out: Array[Vector2] = []
	var used_slots: Dictionary = {}
	for pass_i: int in 2:
		for r: StringName in roles:
			var pool: Array = []
			for c: Dictionary in cands:
				if c["role"] == r and not out.has(c["feet"]) and (pass_i == 1 or not used_slots.has(c["slot"])):
					pool.append(c)
			pool = _rng_shuffle_any(pool)
			for c2: Dictionary in pool:
				if out.size() >= n:
					return out
				if pass_i == 0 and used_slots.has(c2["slot"]):
					continue
				out.append(c2["feet"])
				used_slots[c2["slot"]] = true
	return out


func _feet_below(grid: TerrainGrid, x: int, y: int) -> Vector2:
	for yy: int in range(y, grid.height):
		if grid.is_floor(x, yy):
			return grid.origin + Vector2(x * TerrainGrid.CELL + TerrainGrid.CELL * 0.5, yy * TerrainGrid.CELL)
	return Vector2(-1, -1)


## J8-a v2 : régions sculptées (masse de roche creusée), au lieu de l assemblage de cases.
func _sculpt() -> Dictionary:
	var r: Dictionary = {}
	match StringName(plan["sculpt"]):
		&"escarpement":
			r = SculptEscarpement.run(plan, rng)
		&"basses_terres":
			r = SculptBassesTerres.run(plan, rng)
	if not r.is_empty():
		if SOLID_MASSES:
			if MassRules.apply(r["grid"]) > 0:
				MassRules.resnap_spawns(r["grid"], r["spawns"])
		else:
			_drop_floating(r["grid"])
	return r
