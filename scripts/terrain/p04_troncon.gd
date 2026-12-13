class_name P04Troncon
extends RefCounted
## Dossier P04 : lit un tronçon candidat (JSON) et le convertit en TerrainGrid + points d'apparition,
## au format attendu par SectorValidator, puis raccord optionnel à la Descente native.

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


const PILOT_ID := "rb2_puits_niche"
const PILOT_SHA := "61c023b39aaf0511dfaf2b8b28dfea6b25d98f3b6c1d50d1243b00fe011c1d3f"
const RUN_FIELD := "p04_g04_descente"
const FLAG := "p04_g04_puits"
const SAVE_DIR := "user://p04_g04_puits"
static var test_save_dir: String = ""


static func save_dir() -> String:
	if not OS.has_feature("web") and test_save_dir.begins_with("user://test_p04_g04_"):
		return test_save_dir
	return SAVE_DIR


static func requested(cfg: Dictionary) -> bool:
	return (not OS.has_feature("web") and cfg.get(FLAG) == true and cfg.get("mode") == "solo"
		and not cfg.get("organica_trial", false) and not cfg.get("organica_web_trial", false)
		and not cfg.get("dev", false) and not cfg.has("encounter"))


const DUO_WIRE := "p04_g04_v1"
const DUO_REFUSAL := "Ce duo d’essai nécessite une version compatible et l’option --p04-g04-puits."


static func duo_requested(cfg: Dictionary) -> bool:
	return (not OS.has_feature("web") and cfg.get(FLAG) == true and cfg.get("mode") in ["host", "client"]
		and not cfg.get("organica_trial", false) and not cfg.get("organica_split_trial", false)
		and not cfg.get("organica_web_trial", false) and not cfg.get("dev", false)
		and not cfg.get("net_test_legacy_coop", false) and not cfg.has("encounter"))


static func duo_dir(mode: String) -> String:
	return "user://p04_g04_puits_duo".path_join(mode)


# L'asset livré est immuable durant un processus. La méta coop appelle
# coop_plan plusieurs fois par seconde : ne pas reconstruire la grille ni
# relire le fichier sur le chemin chaud réseau. La salle reconstruit toujours
# son terrain et contrôle son empreinte lorsqu'elle est préparée/chargée.
static var _duo_signature_cache: Variant = null


static func duo_signature() -> String:
	if _duo_signature_cache == null:
		var data := load_data()
		var valid: bool = data.get("id") == PILOT_ID and geometry_sha256(data) == PILOT_SHA \
			and not build(data).is_empty()
		var sha := FileAccess.get_sha256(PILOT_PATH) if valid else ""
		_duo_signature_cache = DUO_WIRE + ":" + sha if not sha.is_empty() else ""
	return String(_duo_signature_cache)


## Variante de terrain de la Descente native, pas un nouveau nœud du graphe.
## Première tranche = franchissement physique. Pas de rencontre ou de récompense ajoutée.
static func assemble_descente(def: Dictionary) -> Dictionary:
	if def.is_empty() or not def["entries"].has("from_antre"):
		return {}
	var data := load_data()
	if data.get("id") != PILOT_ID or geometry_sha256(data) != PILOT_SHA:
		return {}
	var built := build(data)
	if built.is_empty():
		return {}
	var grid: TerrainGrid = built["grid"]
	var feet: Dictionary = built["spawns"]
	var west: Vector2 = feet["entry"]
	var east: Vector2 = feet["exit"]
	var arrive := west + Vector2(32, 0)
	var from_antre := east - Vector2(32, 0)
	if not grid.body_clear(arrive) or not grid.body_clear(from_antre):
		return {}
	var gates: Array = def["gates"]
	if gates.size() != 2 or gates[0]["id"] != &"puits_passage" or gates[1]["id"] != &"puits_retour":
		return {}
	gates[0]["rect"] = Rect2(east - Vector2(14, 60), Vector2(28, 60))
	gates[0]["requires_clear"] = false
	gates[1]["rect"] = Rect2(west - Vector2(14, 60), Vector2(28, 60))
	def["entries"] = {"arrival": arrive, "from_antre": from_antre}
	def["title"] = "Les Puits — Descente (tronçon d’essai)"
	def["kind"] = "room"
	def["terrain"] = grid
	def["solid"] = SectorBuilder.solid_rects(grid)
	def["platforms"] = grid.one_way_rects()
	def["hazards"] = grid.hazard_rects()
	var size := grid.size_px()
	def["width"] = size.x
	def["height"] = size.y
	def["top"] = grid.origin.y
	def["bottom"] = grid.origin.y + size.y
	for key: String in ["grunts", "lanceurs", "dummies", "trouvailles", "sources", "fragile"]:
		def[key] = []
	for key: String in ["nav_terrain", "nav", "nav_main_plan", "miniboss_post", "tier_boss"]:
		def.erase(key)
	def["boss"] = null
	def["room_terrain"] = {"p": PILOT_ID, "v": 1, "c": SiteDug.identity_checksum(grid, def)}
	return def
