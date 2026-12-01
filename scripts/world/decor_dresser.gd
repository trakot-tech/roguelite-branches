class_name DecorDresser
extends RefCounted
## Placement sans état de visite. Le plan ne contient que des coordonnées et des régions d'atlas.

# Espacement moyen (px de largeur du secteur par élément).
const DENSITY_STEP := {
	&"refuge": 65, &"escarpement": 72, &"basses_terres": 78,
	&"carrefour": 70, &"repaire": 78,
}
const SAMPLE_STEP := 24
const ESCARPMENT_DUG_STEP := 42
const ESCARPMENT_DUG_SAMPLE_STEP := 16
const ESCARPMENT_DUG_GAP := 9
const GAP := 14
const CONTACT := 1.0
const SIDES := ["sol", "plafond", "mur_gauche", "mur_droit", "fond"]
# Seuls ces motifs plats peuvent être posés sur la paroi peinte.
const BACK_MOTIFS := ["gravure", "racines", "coulure", "suintement", "lichen", "releve_grave"]
const BACK_TINT := Color(0.46, 0.46, 0.46, 0.60)


static func manifest(place: StringName) -> Dictionary:
	var path := "%s%s/decor.json" % [SectorDecor.ROOT, place]
	if not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}


static func atlas_rect(element: Dictionary) -> Rect2:
	var r: Array = element["rect"]
	return Rect2(float(r[0]), float(r[1]), float(r[2]), float(r[3]))


static func build(sector: StringName, def: Dictionary, identity: Dictionary = {}) -> Node2D:
	var layer := Node2D.new()
	layer.name = "DecorDresser"
	layer.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if not SectorDecor.SECTOR_PLACE.has(sector):
		return layer
	var atlas := SectorDecor.texture(SectorDecor.place_for(sector), "decor")
	if atlas == null:
		return layer
	for item: Dictionary in plan(sector, def, identity):
		var texture := AtlasTexture.new()
		texture.atlas = atlas
		texture.region = item["region"]
		texture.filter_clip = true
		var sprite := Sprite2D.new()
		sprite.texture = texture
		sprite.centered = false
		sprite.position = (item["bounds"] as Rect2).position
		sprite.z_index = item["z"]
		sprite.modulate = item["tint"]
		layer.add_child(sprite)
	return layer


## Ouvrage de la Vanne côté approche, calé sur le seuil des deux carrefours.
static func build_vanne_marker(gate: Rect2) -> Node2D:
	var marker := Node2D.new()
	marker.name = "VanneMarker"
	marker.show_behind_parent = true
	marker.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	var atlas := SectorDecor.texture(&"repaire", "decor")
	if atlas == null:
		return marker
	var offsets := {"tablier_vanne": Vector2(-16, -48), "volant": Vector2(28, -24),
		"conduite": Vector2(44, -25)}
	for element: Dictionary in manifest(&"repaire").get("elements", []):
		var id: String = element["id"]
		if not offsets.has(id):
			continue
		var texture := AtlasTexture.new()
		texture.atlas = atlas
		texture.region = atlas_rect(element)
		texture.filter_clip = true
		var sprite := Sprite2D.new()
		sprite.name = id
		sprite.texture = texture
		sprite.centered = false
		sprite.position = Vector2(gate.end.x, gate.end.y) + (offsets[id] as Vector2)
		marker.add_child(sprite)
	return marker


static func plan(sector: StringName, def: Dictionary, identity: Dictionary = {}) -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if not SectorDecor.SECTOR_PLACE.has(sector):
		return out
	var place := SectorDecor.place_for(sector)
	var data := manifest(place)
	var solids: Array = def["solid"]
	var terrain: TerrainGrid = def.get("terrain")
	var dense_escarpment := place == &"escarpement" and terrain != null
	var width: float = def["width"]
	var top: float = def.get("top", 360.0 - float(def["height"]))
	var bounds := Rect2(0, top, width, float(def.get("bottom", 360.0)) - top)
	var rng := RandomNumberGenerator.new()
	# Les sites fixes (y compris les sites J8) et J7 suivent le secteur. Hors réservoir,
	# le checksum de grille est commun à la génération et à la reconstruction invitée.
	var gen: Dictionary = def.get("gen", {})
	var map_key: String = String(identity.get("fp", ""))
	if map_key.is_empty() and terrain != null and not SiteDug.has_site(sector):
		map_key = String(gen.get("c", ""))
	rng.seed = ("%s|%s" % [sector, map_key]).hash()

	var choices: Dictionary = {}
	for side: String in SIDES:
		choices[side] = []
	var landmarks: Array[Dictionary] = []
	for element: Dictionary in data.get("elements", []):
		var side: String = element["ancrage"]
		if not choices.has(side) or (side == "fond" and element["id"] not in BACK_MOTIFS):
			continue
		var size := atlas_rect(element).size
		var surface_pebbles: bool = dense_escarpment and element["id"] == "cailloux"
		if element["couche"] == "avant" and not surface_pebbles \
				and (sector != &"refuge" or side != "sol" or size.x > 20 or size.y > 10):
			continue
		if side == "sol" and size.y >= 28:
			landmarks.append(element)
		else:
			(choices[side] as Array).append(element)

	var sample_step := ESCARPMENT_DUG_SAMPLE_STEP if dense_escarpment else SAMPLE_STEP
	var gap := ESCARPMENT_DUG_GAP if dense_escarpment else GAP
	var points := _samples(solids, bounds, terrain, rng, sample_step)
	var forbidden := exclusions(sector, def)
	var occupied: Array[Rect2] = []
	var density_step: int = ESCARPMENT_DUG_STEP if dense_escarpment else DENSITY_STEP[place]
	var limit := maxi(3, roundi(width / float(density_step)))
	var front_count := 0
	var off_floor := 0
	var off_floor_limit := ceili(float(limit) * (0.40 if dense_escarpment else 0.50))
	var uses: Dictionary = {}
	# Réserver au plus une pièce maîtresse. Le même placement pondéré sert aux deux passes.
	for landmark: bool in [true, false]:
		for sample: Dictionary in points:
			var side: String = sample["side"]
			if landmark and side != "sol":
				continue
			if side != "sol" and off_floor >= off_floor_limit:
				continue
			var pool: Array = landmarks if landmark else choices[side]
			var fits: Array[Dictionary] = []
			var total := 0
			for element: Dictionary in pool:
				var front: bool = sector == &"refuge" and element["couche"] == "avant"
				if front and front_count >= 2:
					continue
				var region := atlas_rect(element)
				var p: Array = element["pivot"]
				var box := Rect2((sample["point"] as Vector2) - Vector2(float(p[0]), float(p[1])), region.size)
				if not bounds.encloses(box) or _overlaps(box, forbidden) or _overlaps(box.grow(gap), occupied):
					continue
				if not anchor_ok(box, side, float(element["surface_min"]), solids, terrain):
					continue
				var weight := maxi(1, int(element["poids"]))
				if dense_escarpment:
					weight = maxi(1, floori(float(weight) / (1 + int(uses.get(element["id"], 0)))))
				total += weight
				fits.append({"id": element["id"], "anchor": side, "region": region, "bounds": box,
					"surface_min": float(element["surface_min"]), "z": 1 if front else -3, "weight": weight,
					"tint": BACK_TINT if side == "fond" else Color(0.83, 0.83, 0.83, 0.78 if front else 1.0)})
			if fits.is_empty():
				continue
			var ticket := rng.randi_range(1, total)
			for item: Dictionary in fits:
				ticket -= int(item["weight"])
				if ticket > 0:
					continue
				out.append(item)
				if dense_escarpment:
					uses[item["id"]] = int(uses.get(item["id"], 0)) + 1
				occupied.append(item["bounds"])
				front_count += int(item["z"] > 0)
				off_floor += int(side != "sol")
				break
			if landmark or out.size() >= limit:
				break
	return out


static func _samples(solids: Array, bounds: Rect2, terrain: TerrainGrid, rng: RandomNumberGenerator, sample_step: int) -> Array[Dictionary]:
	var points: Array[Dictionary] = []
	for face: Rect2 in solids:
		# Les fermetures de collision hors carte ne sont pas du terrain visible.
		if not bounds.intersects(face):
			continue
		for x: int in range(ceili(face.position.x) + 6, floori(face.end.x), sample_step):
			points.append({"side": "sol", "point": Vector2(x, face.position.y)})
			points.append({"side": "plafond", "point": Vector2(x, face.end.y)})
		for y: int in range(ceili(face.position.y) + 6, floori(face.end.y), sample_step):
			points.append({"side": "mur_gauche", "point": Vector2(face.end.x, y)})
			points.append({"side": "mur_droit", "point": Vector2(face.position.x, y)})
	if terrain != null:
		for y: int in range(2, terrain.height, 4):
			for x: int in range(2, terrain.width, 4):
				if terrain.get_cell(x, y) == TerrainGrid.AIR and terrain.get_back(x, y) == TerrainGrid.BACK_CAVE:
					points.append({"side": "fond", "point": terrain.cell_rect(x, y).get_center()})
	# En J7, pas de paroi de fond : aucun motif « fond » (il flotterait sur le ciel peint, règle [V] du 29/11).
	for i: int in range(points.size() - 1, 0, -1):
		var j := rng.randi_range(0, i)
		var previous := points[i]
		points[i] = points[j]
		points[j] = previous
	return points


static func anchor_ok(box: Rect2, side: String, surface_min: float, solids: Array, terrain: TerrainGrid) -> bool:
	if _overlaps(box, solids):
		return false
	if side == "fond":
		if terrain == null:
			return true
		var first := terrain.to_cell(box.position)
		var last := terrain.to_cell(box.end - Vector2(0.01, 0.01))
		for y: int in range(first.y, last.y + 1):
			for x: int in range(first.x, last.x + 1):
				if terrain.get_back(x, y) != TerrainGrid.BACK_CAVE or terrain.get_cell(x, y) != TerrainGrid.AIR:
					return false
		return true
	var center := box.get_center()
	var horizontal := side == "sol" or side == "plafond"
	var span := maxf(surface_min, box.size.x if horizontal else box.size.y)
	var strip: Rect2
	match side:
		"sol":
			strip = Rect2(center.x - span * 0.5, box.end.y, span, CONTACT)
		"plafond":
			strip = Rect2(center.x - span * 0.5, box.position.y - CONTACT, span, CONTACT)
		"mur_gauche":
			strip = Rect2(box.position.x - CONTACT, center.y - span * 0.5, CONTACT, span)
		"mur_droit":
			strip = Rect2(box.end.x, center.y - span * 0.5, CONTACT, span)
		_:
			return false
	# Les rectangles adjacents du terrain fusionné peuvent couvrir la bande ensemble.
	var remaining: float = strip.get_area()
	for solid: Rect2 in solids:
		remaining -= strip.intersection(solid).get_area()
	return remaining <= 0.01


static func exclusions(sector: StringName, def: Dictionary) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	var amber := AmberMarker.placement(sector, def)
	if NpcPlacer.valid(amber):
		zones.append(_feet_zone(amber))
	for gate: Dictionary in def["gates"]:
		zones.append((gate["rect"] as Rect2).grow(12))
	for feet: Vector2 in (def["entries"] as Dictionary).values():
		zones.append(Rect2(feet - Vector2(22, 52), Vector2(70, 60)))
	for key: String in ["sources", "dummies", "grunts", "lanceurs", "trouvailles"]:
		for feet: Vector2 in def.get(key, []):
			zones.append(_feet_zone(feet))
	for key: String in ["hazards", "platforms"]:
		for box: Rect2 in def[key]:
			zones.append(box.grow(6))
	for fragile: Dictionary in def.get("fragile", []):
		zones.append((fragile["rect"] as Rect2).grow(8))
	if bool(def.get("conflict", false)):
		var layout: Dictionary = def.get("conflict_layout", {})
		zones.append(Rect2(ConflictDirector.RESERVE_X - 32, ConflictDirector.GROUND_Y - 42, 64, 48))
		zones.append(_feet_zone(layout.get("lookout", ConflictDirector.LOOKOUT_POS)))
	if def.get("boss") is Vector2:
		zones.append(_feet_zone(def["boss"]))
	if bool(def.get("tier_boss", false)):
		var width: float = def["width"]
		for x: float in [width * 0.25, width * 0.75]:
			zones.append(Rect2(x - 14, 146, 28, 54))
		zones.append(Rect2(width - 100, 306, 76, 18))
	if def["kind"] == "lair":
		_reserve_rewards(zones, Vector2(130, 320))
	elif def["kind"] == "route" and not (def["gates"] as Array).is_empty():
		var foot := RunGraph.gate_foot(def["gates"][0])
		_reserve_rewards(zones, foot + Vector2(-50 if foot.x > float(def["width"]) * 0.5 else 50, 0))

	# Réserver les deux états possibles de Tracelin ainsi que le parcours des PNJ mobiles.
	for route: StringName in [&"", sector]:
		var npcs := NpcPlacer.placements(sector, def, route)
		for npc: StringName in npcs:
			var feet: Vector2 = npcs[npc]
			var wander: float = float(NpcDefs.DEFS[npc].get("wander", 0))
			var zone := _feet_zone(feet)
			zones.append(zone.grow_individual(wander, 0, wander, 0))
	if sector == SectorDefs.START:
		var feet := Vector2(DebutGuide.PANTIN_X, (def["entries"]["home"] as Vector2).y)
		zones.append(_feet_zone(feet))
		zones.append(Rect2(feet + DebutGuide.BAG_OFFSET - Vector2(52, 96), Vector2(104, 104)))

	var layouts: Array = []
	if def.get("terrain") == null:
		# cycle_layouts renvoie des IDENTIFIANTS : on réserve la zone de chaque apparition (bogue trouvé par le parcours web).
		for layout_id: StringName in PhenomenaDefs.cycle_layouts(sector):
			layouts.append(PhenomenaDefs.LAYOUTS[layout_id])
	else:
		layouts = (def.get("phenomena", {}) as Dictionary).values()
	for layout: Dictionary in layouts:
		zones.append((layout["zone"] as Rect2).grow(4))
		if layout.get("trace") is Vector2:
			_reserve_rewards(zones, layout["trace"])
	return zones


static func _feet_zone(feet: Vector2) -> Rect2:
	return Rect2(feet - Vector2(24, 52), Vector2(48, 60))


static func _reserve_rewards(zones: Array[Rect2], anchor: Vector2) -> void:
	zones.append(_feet_zone(anchor).merge(_feet_zone(anchor - Vector2(30, 0))))


static func _overlaps(box: Rect2, others: Array) -> bool:
	for other: Rect2 in others:
		if box.intersects(other):
			return true
	return false
