class_name PuitsCloisons
extends RefCounted
## Les Puits « Cloisons » : une coupe dans un massif, découpée en segments (prototype GPT de Bobby,
## handoff/2026-12-17). Données : data/puits_cloisons/coupe.json, déjà décalées de (+96,+108) pour que
## toutes les coordonnées soient positives (x 146–2400, y 48–1036) ; le fond peint mesure 2512×1256 en (0,0).
## Un segment = [a, b, normale vers l'air]. « tunnels » = polygones d'air (vérification de connexité).
## Retouches de géométrie par rapport au prototype : voir docs/PUITS_CLOISONS.md.

const ID: StringName = &"puits_cloisons"
const DATA_PATH: String = "res://data/puits_cloisons/coupe.json"
const MAP_SIZE: Vector2 = Vector2(2512, 1256)
## Décalage appliqué aux coordonnées du prototype.
const OFFSET: Vector2 = Vector2(96, 108)
## Pieds du héros : en haut du conduit (chute) et sur la margelle est (retour vers le Refuge).
const ENTRY_CHUTE: Vector2 = Vector2(397, 86)
const ENTRY_RETOUR: Vector2 = Vector2(2346, 188)
## Reprise après une panne : toujours au sol, dans l'eau peu profonde de la cuvette (sol y 529, x 322–503).
const ENTRY_EAU: Vector2 = Vector2(409, 529)
## Noms des entrées de la définition.
const ENTRY_CHUTE_NAME: String = "chute"
const ENTRY_RETOUR_NAME: String = "retour"
const ENTRY_EAU_NAME: String = "eau"
## Version du plan des Puits « Cloisons » : après MERCHANT_VERSION (6) du plan historique, sans collision avec lui.
## Une expédition sans ce champ dans `run` (ou une reprise dont le plan n'est pas cette version) appartient à l'ancien
## biome (salles Entrée à Sortie) : elle continue dans l'ancien plan, intact, sans migration.
const CLOISONS_VERSION: int = 7
const RUN_FIELD: String = "cloisons_version"
## Seuil physique vers la Forêt (pieds), au bout de la margelle est : le mur de roche ferme la margelle à x 2380
## (plafond y 120, sol y 188). On le franchit en marchant, sans touche. L'entrée « retour » (2346) reste en deçà.
const THRESHOLD_FORET: Rect2 = Rect2(2356, 120, 22, 70)
## Cuvette d'eau de suintement : sol y 529, x 322–495 (prototype : y 421, x 235–399).
const WATER: Rect2 = Rect2(331, 520, 164, 9)
## Corde de la margelle est (x du prototype 2135) : ligne d'accrochage, branchée plus tard.
const ROPE_X: float = 2231.0
## Zone d'accroche de la corde (pieds) : du pied (y 587) au-dessus de la margelle est (y 160) ; sortie vers la droite.
const ROPE: Rect2 = Rect2(ROPE_X - 6.0, 160.0, 12.0, 427.0)
## Une face montante plus plate que ce seuil est un sol pour les héros (floor_max_angle 60°).
const FLAT_DEG: float = 0.5
const WALL_MIN_DEG: float = 62.0

static var _cache: Dictionary = {}
static var _fingerprint: String = ""


## Lit le JSON sans jamais lever d'erreur moteur : {} si le fichier manque ou est abîmé.
## Résultat : {"segments": Array de [a, b, normale] (Vector2), "tunnels": Array[PackedVector2Array]}.
static func load_data() -> Dictionary:
	if not _cache.is_empty():
		return _cache
	if not FileAccess.file_exists(DATA_PATH):
		return {}
	var text: String = FileAccess.get_file_as_string(DATA_PATH)
	var parser := JSON.new()
	if parser.parse(text) != OK or not parser.data is Dictionary:
		return {}
	var raw: Dictionary = parser.data
	if not raw.get("segments") is Array or not raw.get("tunnels") is Array:
		return {}
	var segments: Array = []
	for item: Variant in raw["segments"]:
		if not item is Array or (item as Array).size() != 3:
			return {}
		var row: Array = item
		var a: Vector2 = _point(row[0])
		var b: Vector2 = _point(row[1])
		var n: Vector2 = _point(row[2])
		if not a.is_finite() or not b.is_finite() or not n.is_finite():
			return {}
		segments.append([a, b, n])
	var tunnels: Array = []
	for item: Variant in raw["tunnels"]:
		if not item is Array:
			return {}
		var poly := PackedVector2Array()
		for p: Variant in item:
			poly.append(_point(p))
		tunnels.append(poly)
	_cache = {"segments": segments, "tunnels": tunnels}
	return _cache


static func _point(value: Variant) -> Vector2:
	if value is Array and (value as Array).size() == 2:
		return Vector2(float((value as Array)[0]), float((value as Array)[1]))
	return Vector2(NAN, NAN)


## Définition de secteur compatible avec TestArena.load_sector ({} si les données sont illisibles).
static func def() -> Dictionary:
	var data: Dictionary = load_data()
	if data.is_empty():
		return {}
	return {
		"title": "Les Puits — Cloisons",
		"kind": "room", "route": "", "width": MAP_SIZE.x, "height": MAP_SIZE.y,
		"top": 0.0, "bottom": MAP_SIZE.y,
		"world": Vector2i(0, 0), "variant": &"base", "tint": Color(0.075, 0.075, 0.067),
		"entries": {ENTRY_CHUTE_NAME: ENTRY_CHUTE, ENTRY_RETOUR_NAME: ENTRY_RETOUR, ENTRY_EAU_NAME: ENTRY_EAU},
		"gates": [], "solid": [], "platforms": [], "hazards": [], "dummies": [],
		"grunts": [], "lanceurs": [], "trouvailles": [], "boss": null,
		"segments": data["segments"], "water": WATER,
	}


## Angle (degrés) entre la face et l'horizontale, 0–90.
static func slope_deg(a: Vector2, b: Vector2) -> float:
	var d: Vector2 = b - a
	return rad_to_deg(atan2(absf(d.y), absf(d.x)))


## Vrai si la normale pointe vers le haut (face sur laquelle on peut se tenir, y vers le bas).
static func is_floor_facing(normal: Vector2) -> bool:
	return normal.y < -0.02


## Empreinte du plan (dimensions + faces) : une reprise d'une autre carte est refusée.
static func fingerprint() -> String:
	var data: Dictionary = load_data()
	if data.is_empty():
		return ""
	if _fingerprint.is_empty():
		_fingerprint = var_to_str([MAP_SIZE, data["segments"]]).sha256_text()
	return _fingerprint


## Identité de la visite (hôte -> invité, coop) : la carte est fixe, rien d'autre à transmettre.
static func identity(entry: String) -> Dictionary:
	return {"p": "cloisons_v1", "version": CLOISONS_VERSION, "room": String(ID), "entry": entry,
		"fingerprint": fingerprint()}


## Point de reprise : toujours dans l'eau (au sol). « coop_v4 » en coop pour que la reprise reste une reprise d'hôte.
static func checkpoint(world_seed: int, coop: bool) -> Dictionary:
	return {"p": "coop_v4" if coop else "cloisons_v1", "seed": world_seed, "version": CLOISONS_VERSION,
		"room": String(ID), "entry": ENTRY_EAU_NAME, "arrival": ENTRY_EAU, "terrain": {},
		"fingerprint": fingerprint()}


## Les pieds reposent-ils sur une face de sol (normale vers le haut, pente d'au plus 45°) ? Jamais en l'air.
static func resting_on_floor(feet: Vector2, tolerance: float = 1.5) -> bool:
	var data: Dictionary = load_data()
	if data.is_empty() or not feet.is_finite():
		return false
	for row: Array in data["segments"]:
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		var normal: Vector2 = row[2]
		if not is_floor_facing(normal) or slope_deg(a, b) > 45.0 or absf(b.x - a.x) < 0.001:
			continue
		if feet.x < minf(a.x, b.x) or feet.x > maxf(a.x, b.x):
			continue
		var y: float = a.y + (feet.x - a.x) / (b.x - a.x) * (b.y - a.y)
		if absf(y - feet.y) <= tolerance:
			return true
	return false


## Pieds dans le seuil de la Forêt ?
static func in_foret_threshold(feet: Vector2) -> bool:
	return THRESHOLD_FORET.has_point(feet + Vector2(0.0, -2.0))
