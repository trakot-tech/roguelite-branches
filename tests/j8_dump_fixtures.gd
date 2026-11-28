extends SceneTree
## Fige en texte des grilles du générateur COURANT : régressions indépendantes des versions suivantes.
## --tag=v2 --sector=b1 --expeditions=14,15   ou   --seeds=123,456
## (les 5 grilles a1_v1_* ont été figées de la même façon avec le générateur v1)
func _init() -> void:
	var tag: String = "v2"
	var sector: StringName = &"b1"
	var seeds: Array = []
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--tag="):
			tag = a.substr(6)
		elif a.begins_with("--sector="):
			sector = StringName(a.substr(9))
		elif a.begins_with("--expeditions="):
			for e: String in a.substr(14).split(","):
				seeds.append([SectorBuilder.sector_seed(0, int(e), sector), "exp%s_" % e])
		elif a.begins_with("--seeds="):
			for s: String in a.substr(8).split(","):
				seeds.append([int(s), ""])
	for p: Array in seeds:
		var res := SectorGenerator.new(SectorPlans.PLANS[sector]).generate(p[0])
		print(sector, " ", p, " ok=", res["ok"], " tentative ", res.get("attempt"), " empreinte ", res.get("checksum"))
		var d := dump(res["grid"], res["spawns"], p[0])
		d["sector"] = sector
		var f := FileAccess.open("res://tests/fixtures_j8/%s_%s_%s%d.json" % [sector, tag, p[1], p[0]], FileAccess.WRITE)
		f.store_string(JSON.stringify(d, "\t"))
	quit()


static func dump(g: TerrainGrid, spawns: Dictionary, seed_value: int) -> Dictionary:
	var rows: Array = []
	for y: int in g.height:
		var l := ""
		for x: int in g.width:
			l += [".", "#", "=", "^"][g.get_cell(x, y)]
		rows.append(l)
	var sp: Dictionary = {}
	for k: String in spawns:
		var v: Variant = spawns[k]
		if v is Vector2:
			sp[k] = [v.x, v.y]
		elif v is Array and (v as Array).all(func(p: Variant) -> bool: return p is Vector2):
			sp[k] = (v as Array).map(func(p: Vector2) -> Array: return [p.x, p.y])
	return {"seed": seed_value, "origin": [g.origin.x, g.origin.y], "style": String(g.style), "rows": rows, "spawns": sp}
