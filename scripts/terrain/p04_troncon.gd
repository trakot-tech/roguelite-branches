class_name P04Troncon
extends RefCounted
## Dossier P04 : lit un tronçon candidat (JSON) et le convertit en TerrainGrid + points d'apparition,
## au format déjà attendu par SectorValidator. Rien ici n'est branché sur les parties.

const PILOT_PATH: String = "res://data/p04/troncon_pilote.json"


## Lit le JSON du tronçon ; renvoie {} si le fichier est absent ou illisible.
static func load_data(path: String = PILOT_PATH) -> Dictionary:
	if not FileAccess.file_exists(path):
		return {}
	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return parsed if parsed is Dictionary else {}


## SHA-256 de la géométrie : lignes `rows` jointes par "\n", sans retour final.
static func geometry_sha256(data: Dictionary) -> String:
	var rows: PackedStringArray = PackedStringArray(data.get("rows", []))
	return "\n".join(rows).sha256_text()


## Construit {"grid": TerrainGrid, "spawns": {"entry": Vector2, "exit": Vector2}} ; {} si les données sont invalides.
static func build(data: Dictionary) -> Dictionary:
	var rows: Array = data.get("rows", [])
	var back_rows: Array = data.get("back_rows", [])
	var mat_rows: Array = data.get("mat_rows", [])
	var support_rows: Array = data.get("support_rows", [])
	var size: Array = data.get("size", [])
	if size.size() != 2 or rows.size() != int(size[1]) or back_rows.size() != rows.size() \
			or mat_rows.size() != rows.size() or support_rows.size() != rows.size():
		return {}
	var w: int = int(size[0])
	var h: int = int(size[1])
	var grid := TerrainGrid.new(w, h, TerrainGrid.AIR)
	var org: Array = data.get("origin_px", [0, 0])
	grid.origin = Vector2(float(org[0]), float(org[1]))
	grid.style = StringName(str(data.get("style", "")))
	for y: int in h:
		var r: String = rows[y]
		var b: String = back_rows[y]
		var m: String = mat_rows[y]
		var s: String = support_rows[y]
		if r.length() != w or b.length() != w or m.length() != w or s.length() != w:
			return {}
		for x: int in w:
			match r[x]:
				"#":
					grid.set_cell(x, y, TerrainGrid.SOLID)
				"=":
					grid.set_cell(x, y, TerrainGrid.ONE_WAY)
				_:
					grid.set_cell(x, y, TerrainGrid.AIR)
			grid.set_back(x, y, b.unicode_at(x) - 48)
			grid.mat[y * w + x] = m.unicode_at(x) - 48
			grid.supports[y * w + x] = s.unicode_at(x) - 48
	var entry: Array = data.get("entry_foot", [])
	var exit_foot: Array = data.get("exit_foot", [])
	if entry.size() != 2 or exit_foot.size() != 2:
		return {}
	return {
		"grid": grid,
		"spawns": {"entry": Vector2(float(entry[0]), float(entry[1])), "exit": Vector2(float(exit_foot[0]), float(exit_foot[1]))},
	}
