class_name OrganicaBlockWire
extends RefCounted
## Candidat duo : preuve de zone, indépendante du profil et de la sauvegarde.
const KEY := "organica_block"
const VERSION := 1
const MAX_RESIDENT := 8

static func compatible(value: Variant) -> bool:
	return value is int and value == VERSION

static func descriptor(model: OrganicaState, layout: Dictionary, focus: int) -> Dictionary:
	if model == null:
		return {}
	var stream := OrganicaBlockStream.new()
	if not stream.setup(layout):
		return {}
	stream.update_focus(focus)
	if stream.focus() != focus:
		return {}
	var variants: Dictionary = {}
	for id: int in stream.active_ids():
		variants[id] = int(model.room_definition(id).get("room_terrain", {}).get("passage", 0))
	var spec := {"version": VERSION, "seed": model.run_seed(), "focus": focus, "variants": variants}
	var hash := fingerprint(layout, spec)
	if hash.is_empty():
		return {}
	spec["hash"] = hash
	return spec

static func verify(layout: Dictionary, spec: Variant) -> bool:
	if not spec is Dictionary or not spec.get("hash") is String or spec["hash"].length() != 64:
		return false
	var calculated := fingerprint(layout, spec)
	return not calculated.is_empty() and calculated == spec["hash"]

static func fingerprint(layout: Dictionary, spec: Dictionary) -> String:
	if not compatible(spec.get("version")) or not spec.get("seed") is int or not spec.get("focus") is int:
		return ""
	var variants: Variant = spec.get("variants")
	if not variants is Dictionary or variants.is_empty() or variants.size() > MAX_RESIDENT:
		return ""
	var stream := OrganicaBlockStream.new()
	if not stream.setup(layout):
		return ""
	var focus: int = spec["focus"]
	stream.update_focus(focus)
	var ids := stream.active_ids()
	if stream.focus() != focus or ids.size() != variants.size():
		return ""
	var index := OrganicaGridTerrain.compile(layout)
	if index.is_empty():
		return ""
	var fields := PackedStringArray([str(VERSION), str(spec["seed"]), str(focus)])
	for id: int in ids:
		var variant: Variant = variants.get(id)
		if not variant is int or variant not in [0, 1, 2, 3]:
			return ""
		for cell: Vector2i in stream.footprint(id):
			var grid := OrganicaGridTerrain.cell_grid(index, cell, variant)
			if grid == null:
				return ""
			fields.append("%d/%d/%d/%d/%s" % [id, cell.x, cell.y, variant, grid.checksum()])
	return "|".join(fields).sha256_text()
