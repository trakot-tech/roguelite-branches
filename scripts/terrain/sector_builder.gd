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


## Génère (hôte, solo) : la recherche d'une tentative valide (validation complète).
static func build(id: StringName, seed_value: int) -> Dictionary:
	var base: Dictionary = SectorDefs.SECTORS[id]
	var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
	var gen := SectorGenerator.new(plan)
	var res := gen.generate(seed_value)
	if not res.get("ok", false):
		push_warning("J8 : génération de %s impossible (graine %d) : repli sur le secteur J7" % [id, seed_value])
		var fb: Dictionary = base.duplicate(true)
		fb["gen_fallback"] = true
		return fb
	return _to_def(id, base, res, plan)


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
	v.run()
	def["nav"] = v.sim
	def["phenomena"] = PhenomenonPlanner.plan(id, def["terrain"], def["spawns"], v, int(def["gen"]["s"]))
	return def


## Définition à partir d'une grille reçue telle quelle (repli coop si l'empreinte diffère).
static func from_grid_bytes(id: StringName, gen_info: Dictionary, data: PackedByteArray) -> Dictionary:
	var base: Dictionary = SectorDefs.SECTORS[id]
	var plan: Dictionary = SectorPlans.PLANS[base["generated"]]
	var raw: Variant = bytes_to_var(data.decompress_dynamic(-1, FileAccess.COMPRESSION_ZSTD))
	if typeof(raw) != TYPE_DICTIONARY:
		return {}
	var d: Dictionary = raw
	var grid := TerrainGrid.new(int(d["w"]), int(d["h"]))
	grid.origin = d["o"]
	grid.cells = d["cells"]
	grid.back = d["back"]
	grid.mat = d["mat"]
	grid.supports = d["sup"]
	grid.style = plan["set"]
	if grid.checksum() != String(gen_info.get("c", "")):
		return {}
	var res: Dictionary = {"grid": grid, "spawns": d["spawns"], "seed": int(gen_info["s"]), "attempt": int(gen_info["a"]), "checksum": grid.checksum()}
	return _to_def(id, base, res, plan)


## Grille sérialisée et compressée (quelques Ko) pour l'envoi fiable à l'invité.
static func grid_bytes(def: Dictionary) -> PackedByteArray:
	var g: TerrainGrid = def["terrain"]
	var d: Dictionary = {"w": g.width, "h": g.height, "o": g.origin, "cells": g.cells, "back": g.back,
		"mat": g.mat, "sup": g.supports, "spawns": def["spawns"]}
	return var_to_bytes(d).compress(FileAccess.COMPRESSION_ZSTD)


static func _to_def(id: StringName, base: Dictionary, res: Dictionary, plan: Dictionary) -> Dictionary:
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
	var solid: Array[Rect2] = grid.merged_rects(TerrainGrid.SOLID)
	# Cadre : au-delà de la grille, roche (comme pour le validateur). Invisible (habillage hors champ).
	var pad: float = 64.0
	solid.append(Rect2(grid.origin.x - pad, top - pad, pad, size.y + pad * 2.0))
	solid.append(Rect2(grid.origin.x + size.x, top - pad, pad, size.y + pad * 2.0))
	solid.append(Rect2(grid.origin.x, top - pad, size.x, pad))
	solid.append(Rect2(grid.origin.x, bottom, size.x, pad))
	def["solid"] = solid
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
		def["phenomena"] = PhenomenonPlanner.plan(id, grid, sp, v, int(res["seed"]))
	return def
