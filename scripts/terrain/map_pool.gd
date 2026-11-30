class_name MapPool
extends RefCounted
## RÉSERVOIR de cartes prévalidées (J8-b unité 6b) : en jeu, la carte d'un secteur généré n'est plus
## calculée mais LUE (48 cartes par route, générées et prouvées hors ligne par tools/map_pool_build).
## Chemin normal : sélection par permutation déterministe -> décodage Zstd -> définition de secteur ->
## habillage. Aucun appel au générateur, au validateur ni à ReachSim (compteurs vérifiés par test).
##
## Fichiers : data/map_pool/manifest.res (MapPoolManifest) + data/map_pool/<plan>_<index>.res (MapPoolCard).
## Données de navigation des bots (graphe ReachSim, plan principal) : tests/map_pool_nav/<plan>_<index>.bin,
## hors export (tests/* exclu) ; absentes, elles sont recalculées à la demande (bots/outils seulement).
## Identité d'une carte : {sector, version, index, fp} (reprise, coop). `fp` = SHA-256 de l'enregistrement.

const SCHEMA: int = 1
const DIR: String = "res://data/map_pool/"
const NAV_DIR: String = "res://tests/map_pool_nav/"
const MANIFEST_PATH: String = "res://data/map_pool/manifest.res"
const CYCLE_SALT: int = 48611

static var _manifest: MapPoolManifest
static var _manifest_tried: bool = false


# --- Manifeste ----------------------------------------------------------------------

static func manifest() -> MapPoolManifest:
	if not _manifest_tried:
		_manifest_tried = true
		if ResourceLoader.exists(MANIFEST_PATH):
			_manifest = load(MANIFEST_PATH) as MapPoolManifest
	return _manifest


static func reset_cache() -> void:
	_manifest = null
	_manifest_tried = false


static func has_pool(plan_id: StringName) -> bool:
	var m := manifest()
	return m != null and m.schema_version == SCHEMA and size(plan_id) > 0


static func size(plan_id: StringName) -> int:
	var m := manifest()
	if m == null or not m.routes.has(String(plan_id)):
		return 0
	return (m.routes[String(plan_id)] as Array).size()


static func card_path(plan_id: StringName, index: int) -> String:
	return "%s%s_%02d.res" % [DIR, plan_id, index]


# --- Sélection ----------------------------------------------------------------------

## Permutation DÉTERMINISTE de 0..n-1 pour un cycle (Fisher-Yates, arithmétique explicite : identique
## partout, indépendante de hash() et de RandomNumberGenerator).
static func cycle_order(world_seed: int, plan_id: StringName, cycle: int, n: int) -> Array[int]:
	var order: Array[int] = []
	for i: int in n:
		order.append(i)
	var s: int = absi(world_seed * 2654435761 + cycle * 40503 + CYCLE_SALT) % 2147483647
	for ch: int in String(plan_id).to_utf8_buffer():
		s = (s * 131 + ch) % 2147483647
	for i: int in range(n - 1, 0, -1):
		s = (s * 1103515245 + 12345) % 2147483648
		var j: int = (s >> 8) % (i + 1)
		var t: int = order[i]
		order[i] = order[j]
		order[j] = t
	return order


## Cycle `cycle` avec GARDE à la jonction : si sa première carte est la dernière du cycle précédent,
## elle est échangée avec la deuxième (la dernière du cycle précédent ne dépend d'aucune garde : pas de récursion).
static func cycle_guarded(world_seed: int, plan_id: StringName, cycle: int, n: int) -> Array[int]:
	var cur := cycle_order(world_seed, plan_id, cycle, n)
	if cycle > 0 and n > 1:
		var prev_last: int = cycle_order(world_seed, plan_id, cycle - 1, n)[n - 1]
		if cur[0] == prev_last:
			var t: int = cur[0]
			cur[0] = cur[1]
			cur[1] = t
	return cur


## Index de la carte pour (graine du monde, n° d'expédition >= 1, secteur) : cycles de n cartes, chaque
## carte une fois par cycle, jamais deux fois de suite (expéditions consécutives, jonctions comprises).
static func pick(world_seed: int, expedition: int, plan_id: StringName) -> int:
	var n: int = size(plan_id)
	if n <= 0:
		return -1
	var pos: int = maxi(expedition - 1, 0)
	return cycle_guarded(world_seed, plan_id, pos / n, n)[pos % n]


# --- Enregistrement d'une carte ------------------------------------------------------

## Données de jeu d'une définition générée : tout ce qui n'est pas recalculable vite.
## Le reste (rectangles de collision, portes, bornes) est DÉRIVÉ de la grille et des repères par SectorBuilder.
static func record_from_def(def: Dictionary) -> Dictionary:
	var g: TerrainGrid = def["terrain"]
	var gen: Dictionary = def["gen"]
	return {"sc": SCHEMA, "p": String(gen["p"]), "s": int(gen["s"]), "a": int(gen["a"]), "v": int(gen["v"]),
		"w": g.width, "h": g.height, "o": g.origin, "cells": g.cells, "back": g.back, "mat": g.mat, "sup": g.supports,
		"spawns": def["spawns"], "phenomena": def.get("phenomena", {})}


## Empreinte COMPLÈTE d'un enregistrement (grille, origine, repères/rencontres, phénomène, identité d'origine).
static func fingerprint(rec: Dictionary) -> String:
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update(var_to_bytes(rec))
	return ctx.finish().hex_encode()


# --- Carte reçue du réseau : bornes et schéma, AVANT toute allocation ---------------------------
## Plus grands plans réels (96 cartes) : 801 x 136 cases (78 498), enregistrement 315 Ko ; les bornes ont une marge d'environ 3.
const NET_MAX_BLOB: int = 262144
const NET_MAX_RAW: int = 1 << 20
const NET_MAX_W: int = 1280
const NET_MAX_H: int = 256
const NET_MAX_CELLS: int = 262144
const NET_MAX_ITEMS: int = 128
const NET_MAX_COORD: float = 1000000.0
const REC_KEYS: Array[String] = ["sc", "p", "s", "a", "v", "w", "h", "o", "cells", "back", "mat", "sup", "spawns", "phenomena"]


static func _vec_ok(v: Variant) -> bool:
	return typeof(v) == TYPE_VECTOR2 and is_finite((v as Vector2).x) and is_finite((v as Vector2).y) \
		and absf((v as Vector2).x) <= NET_MAX_COORD and absf((v as Vector2).y) <= NET_MAX_COORD


static func _rect_ok(v: Variant) -> bool:
	return typeof(v) == TYPE_RECT2 and _vec_ok((v as Rect2).position) and _vec_ok((v as Rect2).size)


static func _list_ok(v: Variant, rect: bool) -> bool:
	if typeof(v) != TYPE_ARRAY or (v as Array).size() > NET_MAX_ITEMS:
		return false
	for e: Variant in v as Array:
		if not (_rect_ok(e) if rect else _vec_ok(e)):
			return false
	return true


static func _bytes_ok(v: Variant, n: int, max_value: int) -> bool:
	if typeof(v) != TYPE_PACKED_BYTE_ARRAY or (v as PackedByteArray).size() != n:
		return false
	for b: int in v as PackedByteArray:
		if b > max_value:
			return false
	return true


## Schéma strict d'un enregistrement venu du réseau (clés, types, tailles, valeurs). Aucune allocation avant d'être passé ici.
static func valid_record(rec: Variant, plan_id: StringName) -> bool:
	if typeof(rec) != TYPE_DICTIONARY:
		return false
	var r: Dictionary = rec
	if r.size() != REC_KEYS.size():
		return false
	for k: String in REC_KEYS:
		if not r.has(k):
			return false
	for k: String in ["sc", "s", "a", "v", "w", "h"]:
		if typeof(r[k]) != TYPE_INT:
			return false
	if typeof(r["p"]) not in [TYPE_STRING, TYPE_STRING_NAME] or int(r["sc"]) != SCHEMA or String(r["p"]) != String(plan_id):
		return false
	var w: int = r["w"]
	var h: int = r["h"]
	if w < 1 or h < 1 or w > NET_MAX_W or h > NET_MAX_H or w * h > NET_MAX_CELLS or not _vec_ok(r["o"]):
		return false
	var n: int = w * h
	if not (_bytes_ok(r["cells"], n, 3) and _bytes_ok(r["back"], n, 1) and _bytes_ok(r["mat"], n, 1) and _bytes_ok(r["sup"], n, 4)):
		return false
	if typeof(r["spawns"]) != TYPE_DICTIONARY or typeof(r["phenomena"]) != TYPE_DICTIONARY:
		return false
	var sp: Dictionary = r["spawns"]
	for k: Variant in sp.keys():
		if typeof(k) != TYPE_STRING or not String(k) in ["entry", "exit", "grunts", "lanceurs", "trouvailles", "sources"]:
			return false
		var single: bool = String(k) in ["entry", "exit"]
		if not (_vec_ok(sp[k]) if single else _list_ok(sp[k], false)):
			return false
	if not sp.has("entry") or not sp.has("exit"):
		return false
	var ph: Dictionary = r["phenomena"]
	for k: Variant in ph.keys():
		if typeof(k) != TYPE_STRING or not String(k) in ["intro", "alt"] or typeof(ph[k]) != TYPE_DICTIONARY:
			return false
		var t: Dictionary = ph[k]
		if t.size() != 5 or not (t.has("sector") and t.has("zone") and t.has("ghosts") and t.has("fading") and t.has("trace")):
			return false
		if typeof(t["sector"]) not in [TYPE_STRING, TYPE_STRING_NAME] or not _rect_ok(t["zone"]) or not _vec_ok(t["trace"]) \
				or not _list_ok(t["ghosts"], true) or not _list_ok(t["fading"], true):
			return false
	return true


## Codec Zstd : [taille décompressée u32][Zstd]. (decompress_dynamic ne gère pas Zstd : la taille doit être connue.)
static func pack(v: Variant) -> PackedByteArray:
	var raw := var_to_bytes(v)
	var out := PackedByteArray()
	out.resize(4)
	out.encode_u32(0, raw.size())
	out.append_array(raw.compress(FileAccess.COMPRESSION_ZSTD))
	return out


## Valeur décodée, ou null si les octets sont invalides (jamais d'objet : bytes_to_var sans objets).
static func unpack(blob: PackedByteArray, max_raw: int = 1 << 26) -> Variant:
	if blob.size() < 5:
		return null
	var size: int = blob.decode_u32(0)
	if size <= 0 or size > max_raw:
		return null
	var raw := blob.slice(4).decompress(size, FileAccess.COMPRESSION_ZSTD)
	if raw.size() != size:
		return null
	return bytes_to_var(raw)


static func encode(def: Dictionary) -> PackedByteArray:
	return pack(record_from_def(def))


static func decode_record(blob: PackedByteArray) -> Dictionary:
	var raw: Variant = unpack(blob)
	if typeof(raw) != TYPE_DICTIONARY or int((raw as Dictionary).get("sc", -1)) != SCHEMA:
		return {}
	return raw


## Définition de secteur depuis un enregistrement ; `identity` (optionnelle) est ajoutée à def["gen"]["pool"].
static func def_from_record(id: StringName, rec: Dictionary) -> Dictionary:
	var base: Dictionary = SectorDefs.SECTORS[id]
	var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
	if rec.is_empty() or String(rec["p"]) != String(plan["id"]):
		return {}
	var grid := TerrainGrid.new(int(rec["w"]), int(rec["h"]))
	grid.origin = rec["o"]
	grid.cells = rec["cells"]
	grid.back = rec["back"]
	grid.mat = rec["mat"]
	grid.supports = rec["sup"]
	grid.style = plan["set"]
	var res: Dictionary = {"grid": grid, "spawns": rec["spawns"], "seed": int(rec["s"]), "attempt": int(rec["a"]),
		"checksum": grid.checksum()}
	var def := SectorBuilder.finish(id, base, res, plan, false)
	def["phenomena"] = rec.get("phenomena", {})
	(def["gen"] as Dictionary)["v"] = int(rec["v"])
	return def


## Carte `index` du réservoir pour le secteur `id`. {} si indisponible ou corrompue (empreinte différente).
static func load_def(id: StringName, index: int) -> Dictionary:
	var plan_id: StringName = SectorDefs.SECTORS[id]["generated"]
	var m := manifest()
	if m == null or m.schema_version != SCHEMA or index < 0 or index >= size(plan_id):
		return {}
	var path := card_path(plan_id, index)
	if not ResourceLoader.exists(path):
		return {}
	var card := load(path) as MapPoolCard
	if card == null:
		return {}
	var rec := decode_record(card.data)
	var entry: Dictionary = (m.routes[String(plan_id)] as Array)[index]
	if rec.is_empty() or fingerprint(rec) != String(entry["fp"]):
		push_warning("Réservoir : carte %s/%d corrompue (empreinte)" % [plan_id, index])
		return {}
	var def := def_from_record(id, rec)
	if def.is_empty():
		return {}
	(def["gen"] as Dictionary)["pool"] = {"sector": String(id), "version": m.pool_version, "index": index, "fp": String(entry["fp"])}
	return def


## Identité exposée pour la reprise et la coop : {sector, version, index, fp}, ou {} hors réservoir.
static func identity(def_or_gen: Dictionary) -> Dictionary:
	var gen: Dictionary = def_or_gen.get("gen", def_or_gen)
	return (gen.get("pool", {}) as Dictionary).duplicate()


## Recharge la carte désignée par une identité (reprise, invité) ; {} si version/empreinte ne correspondent pas.
static func load_identity(ident: Dictionary) -> Dictionary:
	var m := manifest()
	if m == null or ident.is_empty() or int(ident.get("version", -1)) != m.pool_version:
		return {}
	var id := StringName(String(ident.get("sector", "")))
	if not SectorDefs.SECTORS.has(id) or not SectorBuilder.is_generated(id):
		return {}
	var def := load_def(id, int(ident.get("index", -1)))
	if def.is_empty() or String((def["gen"]["pool"] as Dictionary)["fp"]) != String(ident.get("fp", "")):
		return {}
	return def


# --- Navigation des bots (hors export) ------------------------------------------------

static func nav_bytes(sim: ReachSim, main_plan: Array) -> PackedByteArray:
	var d: Dictionary = {"spots": sim.spots, "edges": sim.edges, "hazard_spots": sim.hazard_spots, "runs": sim.runs,
		"run_spots": sim.run_spots, "links": sim.links, "sims_run": sim.sims_run, "main_plan": main_plan}
	return pack(d)


## {"sim": ReachSim, "main_plan": Array} ; {} si le fichier est absent.
static func nav_from_bytes(grid: TerrainGrid, blob: PackedByteArray) -> Dictionary:
	var raw: Variant = unpack(blob)
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var sim := ReachSim.new(grid)
	sim.spots = d["spots"]
	sim.edges = d["edges"]
	sim.hazard_spots = d["hazard_spots"]
	sim.runs = d["runs"]
	sim.run_spots = d["run_spots"]
	sim.links = d["links"]
	sim.sims_run = int(d["sims_run"])
	return {"sim": sim, "main_plan": d["main_plan"]}


static func nav_path(plan_id: StringName, index: int) -> String:
	return "%s%s_%02d.bin" % [NAV_DIR, plan_id, index]


## Graphe de navigation précalculé d'une carte du réservoir ({} si le fichier n'est pas livré).
static func load_nav(def: Dictionary) -> Dictionary:
	var ident := identity(def)
	if ident.is_empty():
		return {}
	var path := nav_path(SectorDefs.SECTORS[StringName(ident["sector"])]["generated"], int(ident["index"]))
	if not FileAccess.file_exists(path):
		return {}
	return nav_from_bytes(def["terrain"], FileAccess.get_file_as_bytes(path))


# --- Empreinte de la définition dérivée (outils, tests : « désérialisée = générée ») --------

static func def_fingerprint(def: Dictionary) -> String:
	var parts: Array = [(def["terrain"] as TerrainGrid).checksum(), var_to_str(def["terrain"].origin)]
	for k: String in ["spawns", "phenomena", "solid", "platforms", "hazards", "gates", "entries"]:
		parts.append(var_to_str(def.get(k, {})))
	var g: Dictionary = (def["gen"] as Dictionary).duplicate()
	g.erase("pool")
	parts.append(var_to_str(g))
	var ctx := HashingContext.new()
	ctx.start(HashingContext.HASH_SHA256)
	ctx.update("|".join(parts).to_utf8_buffer())
	return ctx.finish().hex_encode()
