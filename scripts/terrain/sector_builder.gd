class_name SectorBuilder
extends RefCounted
## Adaptateur J8 : transforme une génération (grille logique + emplacements) en DÉFINITION de
## secteur compatible avec le reste du jeu (mêmes clés que SectorDefs : solid, platforms, hazards,
## entries, gates, grunts…), plus la grille pour l'habillage et le graphe de navigation des bots.
## - bornes réelles dérivées de la grille (top / bottom) et CADRE de collision tout autour (hors de
##   la grille = roche pour le validateur : le jeu doit avoir la même limite) ;
## - identité de génération {plan, graine, tentative, empreinte, version} : synchronisation coop,
##   reprise après panne ;
## - repli EXPLICITE sur le secteur écrit à la main (J7) si aucune tentative n'est valide.

## Graine d'un secteur généré : stable pour un monde et une expédition (la géographie et les
## repères ne changent pas ; chemins, salles et rencontres varient d'une expédition à l'autre).
static func sector_seed(world_seed: int, expedition: int, id: StringName) -> int:
	var s: int = world_seed * 2654435761 + expedition * 40503
	for ch: int in String(id).to_utf8_buffer():
		s = s * 131 + ch
	return absi(s) % 2147483647


static func is_generated(id: StringName) -> bool:
	return SectorDefs.SECTORS.has(id) and SectorDefs.SECTORS[id].has("generated")


## Essaie au plus trois cartes distinctes, dans l'ordre cyclique du réservoir.
## Le chargeur injectable sert à exercer les échecs sans modifier les ressources.
static func draw_puits_descent(seed: int, expedition: int, load_card: Callable = Callable()) -> Dictionary:
	if not load_card.is_valid():
		load_card = MapPool.load_def
	var count := MapPool.size(&"a1") if MapPool.has_pool(&"a1") else 0
	var first := MapPool.pick(seed, expedition, &"a1")
	for attempt: int in mini(count, 3):
		var def: Dictionary = load_card.call(&"a1", (first + attempt) % count)
		var identity := MapPool.identity(def)
		if not identity.is_empty():
			return identity
	return puits_descent_fallback()["gen"]


## Terrain creusé du repaire, réemployé sans boss ni obstacle destructible.
static func puits_descent_fallback() -> Dictionary:
	var def := SiteDug.def(SectorDefs.LAIR)
	def["entries"] = {"from_refuge": def["entries"]["from_carrefour"]}
	def["fragile"] = []
	def.erase("nav_terrain")
	def["boss"] = null
	def.erase("tier_boss")
	def["grunts"] = [Vector2(280, 320), Vector2(420, 320)]
	def["lanceurs"] = []
	var checksum := SiteDug.identity_checksum(def["terrain"], def)
	def["gen"] = {"p": "site:puits_descente", "v": SiteDug.VERSION,
		"c": (checksum + var_to_str(def["grunts"])).sha256_text()}
	return def


## Génère (hôte, solo) : la recherche d'une tentative valide (validation complète).
static func build(id: StringName, seed_value: int) -> Dictionary:
	var base: Dictionary = SectorDefs.SECTORS[id]
	var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
	var gen := SectorGenerator.new(plan)
	var res := gen.generate(seed_value)
	if not res.get("ok", false):
		return fallback_def(id, seed_value)
	return _to_def(id, base, res, plan)


## Génération PAR TRANCHES (anticipée) : même résultat que build(), voir GenerationJob.
static func job(id: StringName, seed_value: int) -> GenerationJob:
	return GenerationJob.new(id, seed_value)


## Définition finale d'une génération réussie (grille, rectangles, tracés du phénomène).
static func finish(id: StringName, base: Dictionary, res: Dictionary, plan: Dictionary, with_phenomena: bool = true) -> Dictionary:
	return _to_def(id, base, res, plan, with_phenomena)


## Tracés du phénomène par tranches (dernière étape de finish(…, false)) : même résultat que _to_def complet.
## Renvoie l'état à passer à phenomena_step(), ou {} s'il n'y a pas de validateur.
static func phenomena_begin(id: StringName, def: Dictionary, res: Dictionary) -> Dictionary:
	if not res.has("validator"):
		return {}
	return PhenomenonPlanner.plan_begin(id, def["terrain"], def["spawns"], res["validator"], int(res["seed"]))


## true quand c'est fini ; le résultat est alors écrit dans def["phenomena"].
static func phenomena_step(def: Dictionary, st: Dictionary) -> bool:
	if st.is_empty():
		return true
	if PhenomenonPlanner.plan_step(st):
		def["phenomena"] = st["out"]
		return true
	return false


## Dernier recours (jamais vu sur les graines de référence, le repli prévalidé passe avant) : secteur J7.
static func fallback_def(id: StringName, seed_value: int = 0) -> Dictionary:
	push_warning("J8 : génération de %s impossible (graine %d) : repli sur le secteur J7" % [id, seed_value])
	var fb: Dictionary = (SectorDefs.SECTORS[id] as Dictionary).duplicate(true)
	fb["gen_fallback"] = true
	return fb


## Reconstruit une tentative connue (invité, reprise) SANS revalider. Vide si l'empreinte diffère.
static func rebuild(id: StringName, gen_info: Dictionary) -> Dictionary:
	var base: Dictionary = SectorDefs.SECTORS[id]
	var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
	if int(gen_info.get("v", -1)) != SectorGenerator.VERSION:
		return {}
	var gen := SectorGenerator.new(plan)
	var res := gen.generate_attempt(int(gen_info["s"]), int(gen_info["a"]))
	if res.is_empty() or res["checksum"] != String(gen_info.get("c", "")):
		return {}
	return _to_def(id, base, res, plan)


## Hôte après une reprise : la tentative a été reconstruite sans validation ; on recalcule le graphe
## de navigation et les tracés du phénomène (mêmes résultats : grille et graine identiques).
static func complete(id: StringName, def: Dictionary) -> Dictionary:
	if def.has("nav") or not def.has("terrain"):
		return def
	var v := SectorValidator.new(def["terrain"], def["spawns"])
	v.solid_masses_only = SectorGenerator.SOLID_MASSES and SectorPlans.PLANS[SectorDefs.SECTORS[id]["generated"]].has("sculpt")
	v.run()
	def["nav"] = v.sim
	def["phenomena"] = PhenomenonPlanner.plan(id, def["terrain"], def["spawns"], v, int(def["gen"]["s"]))
	return def


## Définition à partir d'un enregistrement reçu de l'hôte (repli coop si la carte locale diverge). Refuse tout ce qui
## n'est pas borné, au bon schéma et conforme à l'empreinte ANNONCÉE par l'hôte dans l'identité (réservoir : `pool.fp`,
## hors réservoir : `rf`), qui couvre grille, origine, placements et tracés du phénomène, puis à l'empreinte de grille `c`.
static func from_grid_bytes(id: StringName, gen_info: Dictionary, data: PackedByteArray) -> Dictionary:
	var base: Dictionary = SectorDefs.SECTORS[id]
	var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
	if data.size() > MapPool.NET_MAX_BLOB or data.size() < 5:
		return {}
	var raw: Variant = MapPool.unpack(data, MapPool.NET_MAX_RAW)
	if not MapPool.valid_record(raw, plan["id"]):
		return {}
	var rec: Dictionary = raw
	var expected: String = String((gen_info.get("pool", {}) as Dictionary).get("fp", "")) if gen_info.get("pool") is Dictionary else ""
	if expected == "":
		expected = String(gen_info.get("rf", ""))
	if expected == "" or MapPool.fingerprint(rec) != expected:
		return {}
	var def := MapPool.def_from_record(id, rec)
	if def.is_empty() or String((def["gen"] as Dictionary)["c"]) != String(gen_info.get("c", "")):
		return {}
	def["gen"] = gen_info.duplicate(true)  # identité complète de l'hôte (réservoir comprise)
	return def


## Enregistrement complet (celui du réservoir) d'une définition, pour l'envoi fiable à l'invité.
static func grid_bytes(def: Dictionary) -> PackedByteArray:
	return MapPool.pack(MapPool.record_from_def(def))


## Empreinte d'enregistrement d'une définition hors réservoir (annoncée dans `gen["rf"]`).
static func record_fingerprint(def: Dictionary) -> String:
	return MapPool.fingerprint(MapPool.record_from_def(def))


static func _to_def(id: StringName, base: Dictionary, res: Dictionary, plan: Dictionary, with_phenomena: bool = true) -> Dictionary:
	var grid: TerrainGrid = res["grid"]
	var sp: Dictionary = res["spawns"]
	var size := grid.size_px()
	var top: float = grid.origin.y
	var bottom: float = grid.origin.y + size.y
	var def: Dictionary = {
		"title": base["title"], "kind": base["kind"], "route": base["route"],
		"width": size.x, "height": bottom - top, "top": top, "bottom": bottom,
		"world": base["world"], "variant": StringName("%s_%d_%d" % [plan["id"], res["seed"], res.get("attempt", 0)]),
		"tint": base["tint"], "generated": base["generated"],
	}
	var entry_name: String = SectorDefs.default_entry(id)
	def["entries"] = {entry_name: sp["entry"]}
	var gates: Array = []
	for g: Dictionary in base["gates"]:
		var g2: Dictionary = g.duplicate()
		var x: Vector2 = sp["exit"]
		g2["rect"] = Rect2(x.x - 20.0, x.y - 60.0, 40.0, 60.0)
		gates.append(g2)
	def["gates"] = gates
	def["solid"] = solid_rects(grid)
	def["platforms"] = grid.one_way_rects()
	def["hazards"] = grid.hazard_rects()
	def["dummies"] = []
	def["grunts"] = sp.get("grunts", [])
	def["lanceurs"] = sp.get("lanceurs", [])
	def["trouvailles"] = sp.get("trouvailles", [])
	def["sources"] = sp.get("sources", [])
	def["boss"] = null
	def["terrain"] = grid
	def["spawns"] = sp
	def["gen"] = {"p": String(plan["id"]), "s": int(res["seed"]), "a": int(res.get("attempt", 0)), "c": String(res["checksum"]), "v": SectorGenerator.VERSION}
	if res.has("validator"):
		var v: SectorValidator = res["validator"]
		def["nav"] = v.sim
		# Tracés du phénomène calculés et vérifiés pour cette géométrie (hôte uniquement).
		if with_phenomena:
			def["phenomena"] = PhenomenonPlanner.plan(id, grid, sp, v, int(res["seed"]))
	return def



## Collisions communes aux secteurs générés et aux galeries creusées.
static func solid_rects(grid: TerrainGrid) -> Array[Rect2]:
	var size := grid.size_px()
	var top := grid.origin.y
	var bottom := top + size.y
	var solid: Array[Rect2] = grid.merged_rects(TerrainGrid.SOLID)
	# Cadre : au-delà de la grille, roche (comme pour le validateur). Invisible (habillage hors champ).
	var pad: float = 64.0
	solid.append(Rect2(grid.origin.x - pad, top - pad, pad, size.y + pad * 2.0))
	solid.append(Rect2(grid.origin.x + size.x, top - pad, pad, size.y + pad * 2.0))
	solid.append(Rect2(grid.origin.x, top - pad, size.x, pad))
	solid.append(Rect2(grid.origin.x, bottom, size.x, pad))
	return solid
