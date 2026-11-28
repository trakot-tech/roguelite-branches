class_name RunGraph
extends RefCounted
## Graphe d'expédition et validateur d'accessibilité.
## Niveau graphe : sorties valides, deux routes depuis le refuge, convergence obligatoire avant le
## repaire, aucune impasse, aucun retour gratuit au refuge en cours de route.
## Niveau secteur : depuis chaque entrée, chaque sortie obligatoire est atteignable par des sauts
## SIMPLES (sans esquive aérienne, quel que soit le héros) et par un chemin SÛR (sans ronces) ;
## chaque trouvaille, perchoir et plateforme est atteignable.
## Le calcul de chemin (surface_path) sert aussi au bot de navigation des tests.

## Marges de conception, sous les capacités réelles (saut 66 px, ~100 px de portée horizontale).
const RISE_MAX: float = 60.0
const GAP_MAX: float = 80.0
const DROP_GAP_MAX: float = 120.0
const LEVEL_EPS: float = 4.0
const MIN_OVERLAP: float = 16.0
## Physique du saut (identique pour les deux héros, vérifié par test) et héros le plus lent.
const JUMP_VELOCITY: float = 345.0
const GRAVITY: float = 900.0
const FALL_GRAVITY_MULT: float = 1.5
const SLOWEST_RUN_SPEED: float = 130.0
## Marge « humaine » : élan imparfait, départ avant le bord, vitesse pas encore maximale.
const JUMP_MARGIN: float = 30.0


## Écart horizontal franchissable par un saut qui doit monter de `rise` px : distance parcourue
## jusqu'à ce que, en redescendant, les pieds repassent sous la hauteur visée. -1 si impossible.
static func max_jump_gap(rise: float) -> float:
	var apex: float = JUMP_VELOCITY * JUMP_VELOCITY / (2.0 * GRAVITY)
	if rise > minf(apex - 4.0, RISE_MAX):
		return -1.0
	var t_apex: float = JUMP_VELOCITY / GRAVITY
	# rise < 0 : chute (on retombe plus bas que le point de départ, donc plus longtemps).
	var t_land: float = t_apex + sqrt(2.0 * (apex - rise) / (GRAVITY * FALL_GRAVITY_MULT))
	return SLOWEST_RUN_SPEED * t_land - JUMP_MARGIN


# --- Surfaces ------------------------------------------------------------------

## Hauteur au-dessus d'une surface dans laquelle une ronce blesse quelqu'un qui s'y tient.
const HAZARD_BAND: float = 30.0


## Surfaces sur lesquelles on peut se tenir : dessus des blocs pleins et des plateformes
## traversables, DÉCOUPÉS par toute ronce qui empiète sur la bande où se tiennent les pieds
## (sol comme plateforme). {"rect": Rect2(x, y, w, 0), "one_way", "hazard"}.
static func surfaces(def: Dictionary) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var hazards: Array = def.get("hazards", [])
	var raw: Array[Dictionary] = []
	for r: Rect2 in def["solid"]:
		raw.append({"r": r, "one_way": false})
	for r: Rect2 in def["platforms"]:
		raw.append({"r": r, "one_way": true})
	for item: Dictionary in raw:
		var r: Rect2 = item["r"]
		var band := Rect2(r.position.x, r.position.y - HAZARD_BAND, r.size.x, HAZARD_BAND + 1.0)
		var cuts: Array[Vector2] = []
		for h: Rect2 in hazards:
			if h.intersects(band):
				cuts.append(Vector2(maxf(h.position.x, r.position.x), minf(h.end.x, r.end.x)))
		cuts.sort_custom(func(a: Vector2, b: Vector2) -> bool: return a.x < b.x)
		var x: float = r.position.x
		for c: Vector2 in cuts:
			if c.x > x:
				out.append({"rect": Rect2(x, r.position.y, c.x - x, 0), "one_way": item["one_way"], "hazard": false})
			if c.y > maxf(c.x, x):
				out.append({"rect": Rect2(maxf(c.x, x), r.position.y, c.y - maxf(c.x, x), 0), "one_way": item["one_way"], "hazard": true})
			x = maxf(x, c.y)
		if x < r.end.x:
			out.append({"rect": Rect2(x, r.position.y, r.end.x - x, 0), "one_way": item["one_way"], "hazard": false})
	return out


## Indice de la surface sous un point (pieds), ou -1.
static func surface_at(surfs: Array[Dictionary], pos: Vector2, tolerance: float = 6.0) -> int:
	var best: int = -1
	var best_dy: float = INF
	for i: int in surfs.size():
		var r: Rect2 = surfs[i]["rect"]
		if pos.x >= r.position.x - 2.0 and pos.x <= r.end.x + 2.0:
			var dy: float = r.position.y - pos.y
			if dy >= -tolerance and dy < best_dy:
				best_dy = dy
				best = i
	return best if best_dy <= tolerance else -1


## Peut-on passer de la surface a à la surface b par un déplacement simple ?
static func can_move(a: Dictionary, b: Dictionary) -> bool:
	var ra: Rect2 = a["rect"]
	var rb: Rect2 = b["rect"]
	var rise: float = ra.position.y - rb.position.y  # > 0 : b plus haute
	var gap: float = maxf(0.0, maxf(rb.position.x - ra.end.x, ra.position.x - rb.end.x))
	var overlap: float = minf(ra.end.x, rb.end.x) - maxf(ra.position.x, rb.position.x)
	if rise > LEVEL_EPS:
		if rise > RISE_MAX:
			return false
		if b["one_way"] and overlap >= MIN_OVERLAP:
			return true  # saut vertical à travers la plateforme
		if overlap > 0.0 and not b["one_way"]:
			# Bloc plein au-dessus : il faut l'aborder par un côté qui dépasse.
			return (ra.position.x < rb.position.x - 10.0 or ra.end.x > rb.end.x + 10.0) and gap <= max_jump_gap(rise)
		# Montée ET écart : la portée réelle du saut diminue avec la hauteur à gagner.
		return gap <= max_jump_gap(rise)
	if rise < -LEVEL_EPS:
		if overlap > 0.0:
			if a["one_way"]:
				return true  # descendre à travers la plateforme (bas + saut)
			return rb.position.x < ra.position.x - 4.0 or rb.end.x > ra.end.x + 4.0
		return gap <= minf(DROP_GAP_MAX, max_jump_gap(rise))
	return gap <= minf(GAP_MAX, max_jump_gap(0.0))


## Chemin de surfaces (indices) entre deux points ; [] si impossible.
static func surface_path(def: Dictionary, from: Vector2, to: Vector2, safe: bool) -> Array[int]:
	var surfs := surfaces(def)
	var s: int = surface_at(surfs, from, 40.0)
	var g: int = surface_at(surfs, to)
	if s < 0 or g < 0:
		return []
	var prev: Dictionary = {s: -1}
	var queue: Array[int] = [s]
	while not queue.is_empty():
		var cur: int = queue.pop_front()
		if cur == g:
			break
		for nxt: int in surfs.size():
			if prev.has(nxt) or nxt == cur:
				continue
			if safe and surfs[nxt]["hazard"]:
				continue
			if can_move(surfs[cur], surfs[nxt]):
				prev[nxt] = cur
				queue.append(nxt)
	if not prev.has(g):
		return []
	var path: Array[int] = []
	var c: int = g
	while c != -1:
		path.push_front(c)
		c = prev[c]
	return path


static func gate_foot(gate: Dictionary) -> Vector2:
	var r: Rect2 = gate["rect"]
	return Vector2(r.get_center().x, r.end.y)


# --- Validation ----------------------------------------------------------------

## Liste des erreurs (vide = graphe et secteurs valides).
static func validate(sectors: Dictionary, start: StringName, convergence: StringName, lair: StringName) -> Array[String]:
	var errors: Array[String] = []
	var run_ids: Array[StringName] = []
	for id: StringName in sectors:
		if sectors[id]["kind"] != "test":
			run_ids.append(id)
	# Sorties : cibles et entrées existantes ; pas de retour gratuit au refuge.
	for id: StringName in run_ids:
		var def: Dictionary = sectors[id]
		var forward: int = 0
		for gate: Dictionary in def["gates"]:
			if not sectors.has(gate["to"]):
				errors.append("%s : sortie %s vers un secteur inconnu" % [id, gate["id"]])
				continue
			if not sectors[gate["to"]]["entries"].has(gate["entry"]):
				errors.append("%s : sortie %s vers une entrée inconnue %s" % [id, gate["id"], gate["entry"]])
			if gate["to"] == start and id != lair:
				errors.append("%s : sortie gratuite vers le refuge en cours de route" % id)
			if not gate["requires_clear"]:
				forward += 1
		if id != lair and forward == 0:
			errors.append("%s : impasse (aucune sortie disponible)" % id)
	# Deux routes au moins depuis le refuge, menant chacune au repaire.
	var start_gates: Array = sectors[start]["gates"]
	if start_gates.size() < 2:
		errors.append("refuge : moins de deux sorties")
	for gate: Dictionary in start_gates:
		if not _sector_reaches(sectors, gate["to"], lair, &""):
			errors.append("refuge : la sortie %s n'atteint pas le repaire" % gate["id"])
		if _sector_reaches(sectors, gate["to"], lair, convergence):
			errors.append("refuge : la sortie %s contourne la convergence" % gate["id"])
	if start_gates.size() >= 2:
		var d: float = Rect2(start_gates[0]["rect"]).get_center().distance_to(Rect2(start_gates[1]["rect"]).get_center())
		if d < 300.0:
			errors.append("refuge : sorties trop proches (%.0f px), pas de vrai choix physique" % d)
	# Tous les secteurs d'expédition accessibles.
	for id: StringName in run_ids:
		if id != start and not _sector_reaches(sectors, start, id, &""):
			errors.append("%s : inaccessible depuis le refuge" % id)
	errors.append_array(check_geography(sectors))
	# Accessibilité intra-secteur.
	for id: StringName in run_ids:
		errors.append_array(validate_sector(id, sectors[id]))
	return errors


static func validate_sector(id: StringName, def: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var entries: Dictionary = def["entries"]
	for entry: String in entries:
		var from: Vector2 = entries[entry]
		for gate: Dictionary in def["gates"]:
			if surface_path(def, from, gate_foot(gate), true).is_empty():
				errors.append("%s : sortie %s inaccessible sans ronces depuis l'entrée %s" % [id, gate["id"], entry])
		for t: Vector2 in def.get("trouvailles", []):
			if surface_path(def, from, t, false).is_empty():
				errors.append("%s : trouvaille %s inaccessible depuis %s" % [id, t, entry])
		# J7 : la source de soin doit être atteignable SANS ronces (un soin derrière un danger n'en est pas un).
		for src: Vector2 in def.get("sources", []):
			if surface_path(def, from, src, true).is_empty():
				errors.append("%s : source de soin %s inaccessible sans ronces depuis %s" % [id, src, entry])
		for l: Vector2 in def.get("lanceurs", []):
			if surface_path(def, from, l, false).is_empty():
				errors.append("%s : perchoir de lanceur %s inaccessible (corps à corps impossible)" % [id, l])
		for p: Rect2 in def["platforms"]:
			if surface_path(def, from, Vector2(p.get_center().x, p.position.y), false).is_empty():
				errors.append("%s : plateforme %s inaccessible depuis %s" % [id, p, entry])
	# Retour depuis chaque détour : aucune poche isolée, aucune descente forcée dans les ronces.
	var spots: Array = []
	spots.append_array(def.get("trouvailles", []))
	spots.append_array(def.get("lanceurs", []))
	for spot: Vector2 in spots:
		for gate: Dictionary in def["gates"]:
			if not gate["requires_clear"] and surface_path(def, spot, gate_foot(gate), true).is_empty():
				errors.append("%s : depuis le détour %s, sortie %s inaccessible sans ronces (poche)" % [id, spot, gate["id"]])
	return errors


## Côté d'un point dans un secteur : x -1 ouest / +1 est / 0 centre ; y -1 en hauteur / +1 au sol.
static func side_of(def: Dictionary, point: Vector2) -> Vector2i:
	var w: float = def["width"]
	var sx: int = -1 if point.x < w * 0.3 else (1 if point.x > w * 0.7 else 0)
	var sy: int = -1 if point.y <= 320.0 - 100.0 else 1
	return Vector2i(sx, sy)


## Géographie : une sortie est du côté où se trouve sa destination sur la carte du monde, et on
## arrive par le côté d'où l'on vient (au moins une composante de la direction est respectée).
static func check_geography(sectors: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	for id: StringName in sectors:
		var def: Dictionary = sectors[id]
		if def["kind"] == "test":
			continue
		for gate: Dictionary in def["gates"]:
			# Le retour provisoire du repaire est un DISPOSITIF (cahier), pas un chemin géographique.
			if gate["requires_clear"] and def["kind"] == "lair":
				continue
			var dest: Dictionary = sectors[gate["to"]]
			var d: Vector2i = dest["world"] - def["world"]
			var s := side_of(def, gate_foot(gate))
			if not _matches(d, s):
				errors.append("%s : sortie %s du côté %s alors que %s est en direction %s" % [id, gate["id"], s, gate["to"], d])
			var e := side_of(dest, dest["entries"][gate["entry"]])
			if not _matches(-d, e):
				errors.append("%s : entrée %s du côté %s alors qu'on arrive de la direction %s" % [gate["to"], gate["entry"], e, -d])
	return errors


static func _matches(dir: Vector2i, side: Vector2i) -> bool:
	return (dir.x != 0 and signi(dir.x) == side.x) or (dir.y != 0 and signi(dir.y) == side.y)


## Le secteur `to` est-il atteignable depuis `from` en évitant `avoid` ?
static func _sector_reaches(sectors: Dictionary, from: StringName, to: StringName, avoid: StringName) -> bool:
	if from == avoid:
		return false
	var seen: Dictionary = {from: true}
	var queue: Array[StringName] = [from]
	while not queue.is_empty():
		var cur: StringName = queue.pop_front()
		if cur == to:
			return true
		for gate: Dictionary in sectors[cur]["gates"]:
			var nxt: StringName = gate["to"]
			if nxt == avoid or seen.has(nxt) or not sectors.has(nxt):
				continue
			seen[nxt] = true
			queue.append(nxt)
	return false


## Signature de contenu d'un secteur (comparaison objective des routes).
static func content_signature(def: Dictionary) -> Dictionary:
	var top: float = INF
	for p: Rect2 in def["platforms"]:
		top = minf(top, p.position.y)
	return {
		"grunts": def["grunts"].size(), "lanceurs": def["lanceurs"].size(),
		"hazards": def["hazards"].size(), "trouvailles": def["trouvailles"].size(),
		"verticalite": 320.0 - top, "largeur": def["width"],
	}


# --- Phénomène « affleurement » (J6) ------------------------------------------------

## Secteur tel qu'il est dans un état du phénomène : affleurement (empreinte tangible, présent
## effacé) ou latence (secteur ordinaire).
static func phase_def(def: Dictionary, layout: Dictionary, surfaced: bool) -> Dictionary:
	if not surfaced:
		return def
	var out: Dictionary = def.duplicate()
	var plats: Array = []
	for p: Rect2 in def["platforms"]:
		if not (layout["fading"] as Array).has(p):
			plats.append(p)
	plats.append_array(layout["ghosts"])
	out["platforms"] = plats
	return out


## Point d'atterrissage d'une chute verticale depuis `pos` : surface la plus haute sous le point.
static func landing_surface(surfs: Array[Dictionary], pos: Vector2) -> int:
	var best: int = -1
	var best_y: float = INF
	for i: int in surfs.size():
		var r: Rect2 = surfs[i]["rect"]
		if pos.x >= r.position.x and pos.x <= r.end.x and r.position.y >= pos.y - 1.0 and r.position.y < best_y:
			best_y = r.position.y
			best = i
	return best


## Garanties d'une disposition du phénomène dans un secteur (liste d'erreurs, vide = valide).
static func validate_phenomenon(id: StringName, def: Dictionary, layout: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	for p: Rect2 in layout["fading"]:
		if not (def["platforms"] as Array).has(p):
			errors.append("%s : plateforme effacée %s absente du secteur" % [id, p])
		# Revue J6 : rien n'est posé sur une plateforme qui s'efface (ennemi, lanceur, trouvaille).
		var spots: Array = []
		spots.append_array(def.get("grunts", []))
		spots.append_array(def.get("lanceurs", []))
		spots.append_array(def.get("trouvailles", []))
		for spot: Vector2 in spots:
			if absf(spot.y - p.position.y) < 2.0 and spot.x >= p.position.x - 2.0 and spot.x <= p.end.x + 2.0:
				errors.append("%s : %s posé sur la plateforme effacée %s" % [id, spot, p])
		# Structure de l'empreinte presque confondue avec une plateforme effacée (illisible).
		for g: Rect2 in layout["ghosts"]:
			var dy: float = absf(g.position.y - p.position.y)
			if dy > 0.5 and dy < 16.0 and minf(g.end.x, p.end.x) - maxf(g.position.x, p.position.x) > 0.0:
				errors.append("%s : structure %s à %.0f px de la plateforme effacée %s (confusion)" % [id, g, dy, p])
	for g: Rect2 in layout["ghosts"]:
		for s: Rect2 in def["solid"]:
			if g.intersects(s):
				errors.append("%s : structure d'empreinte %s dans un bloc plein" % [id, g])
	var states: Array[bool] = [false, true]
	for surfaced: bool in states:
		var pd := phase_def(def, layout, surfaced)
		var tag: String = "affleurement" if surfaced else "latence"
		for entry: String in def["entries"]:
			for gate: Dictionary in def["gates"]:
				if not gate["requires_clear"] and surface_path(pd, def["entries"][entry], gate_foot(gate), true).is_empty():
					errors.append("%s (%s) : sortie %s inaccessible sans ronces depuis %s" % [id, tag, gate["id"], entry])
		# Changement d'état sous les pieds : depuis tout appui de cet état, on retombe (ou reste) sur
		# un appui SANS danger de l'autre état, d'où la sortie reste atteignable sans ronces.
		var other := phase_def(def, layout, not surfaced)
		var other_surfs := surfaces(other)
		for s: Dictionary in surfaces(pd):
			if s["hazard"]:
				continue
			var r: Rect2 = s["rect"]
			for x: float in [r.position.x + 2.0, r.get_center().x, r.end.x - 2.0]:
				var land := landing_surface(other_surfs, Vector2(x, r.position.y))
				if land < 0:
					errors.append("%s (%s) : chute sans appui depuis %s" % [id, tag, Vector2(x, r.position.y)])
					continue
				if other_surfs[land]["hazard"]:
					# Passerelle d'empreinte au-dessus de ronces : acceptée seulement si, pendant le
					# télégraphe de fin d'affleurement, on peut toujours en sortir à pied vers un sol sûr
					# (ses deux bouts surplombent un sol sans danger).
					if surfaced and _ghost_escape_ok(layout, other_surfs, Vector2(x, r.position.y)):
						continue
					errors.append("%s (%s -> autre état) : un héros en %s retombe dans un danger" % [id, tag, Vector2(x, r.position.y)])
					continue
				var foot := Vector2(x, (other_surfs[land]["rect"] as Rect2).position.y)
				for gate: Dictionary in def["gates"]:
					if not gate["requires_clear"] and surface_path(other, foot, gate_foot(gate), true).is_empty():
						errors.append("%s (%s -> autre état) : depuis %s, sortie %s inaccessible (poche)" % [id, tag, foot, gate["id"]])
	var trace: Variant = layout.get("trace")
	if trace != null:
		var on := phase_def(def, layout, true)
		for entry: String in def["entries"]:
			if surface_path(on, def["entries"][entry], trace, false).is_empty():
				errors.append("%s : trace %s inaccessible pendant l'affleurement" % [id, trace])
			if not surface_path(def, def["entries"][entry], trace, false).is_empty():
				errors.append("%s : trace %s accessible sans l'affleurement (l'empreinte ne servirait à rien)" % [id, trace])
	return errors


## Télégraphe de fin d'affleurement (doit rester identique à Imprint.SINK_TIME) : temps laissé pour
## quitter une structure de l'empreinte avant qu'elle ne s'efface.
const IMPRINT_SINK_TIME: float = 2.0  # revue J6 : marge >= 40 px pour quitter une passerelle (lanceur, recul)


## Depuis `pos` sur une structure de l'empreinte, rejoint-on à pied (héros le plus lent, moitié du
## télégraphe) un bout de la structure qui surplombe un sol sans danger ?
static func _ghost_escape_ok(layout: Dictionary, other_surfs: Array[Dictionary], pos: Vector2) -> bool:
	for g: Rect2 in layout["ghosts"]:
		if absf(g.position.y - pos.y) > 0.5 or pos.x < g.position.x or pos.x > g.end.x:
			continue
		var budget: float = SLOWEST_RUN_SPEED * IMPRINT_SINK_TIME * 0.5
		for end_x: float in [g.position.x + 1.0, g.end.x - 1.0]:
			var land := landing_surface(other_surfs, Vector2(end_x, g.position.y))
			if land >= 0 and not other_surfs[land]["hazard"] and absf(end_x - pos.x) <= budget:
				return true
	return false
