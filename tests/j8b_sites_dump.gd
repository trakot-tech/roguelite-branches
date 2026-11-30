extends Node
## J8-b u8-10 : outil de mise au point des sites creusés. Plan ASCII, audit des masses, accès par ReachSim (deux héros).
## godot --headless --path . res://tests/j8b_sites_dump.tscn -- --site=refuge [--ascii]

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")


func _ready() -> void:
	var site: StringName = &"refuge"
	var ascii: bool = false
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--site="):
			site = StringName(a.substr(7))
		elif a == "--ascii":
			ascii = true
	var d: Dictionary = SiteDug.def(site)
	var g: TerrainGrid = d["terrain"]
	if ascii:
		var marks: Dictionary = {}
		for k: String in d["entries"]:
			marks[g.to_cell(d["entries"][k] - Vector2(0, 1))] = "E"
		for gt: Dictionary in d["gates"]:
			var r: Rect2 = gt["rect"]
			marks[g.to_cell(r.get_center())] = "G"
		for y: int in g.height:
			var line: String = "%3d " % y
			for x: int in g.width:
				var ch: String = "."
				match g.get_cell(x, y):
					TerrainGrid.SOLID: ch = "#"
					TerrainGrid.ONE_WAY: ch = "="
					TerrainGrid.HAZARD: ch = "^"
					_: ch = "~" if g.get_back(x, y) == TerrainGrid.BACK_SKY else " "
				if marks.has(Vector2i(x, y)):
					ch = marks[Vector2i(x, y)]
				line += ch
			print(line)
	var rep: Dictionary = SectorValidator.audit_masses(g)
	print("audit_masses : ", rep)
	for data: HeroData in [SABREUR, MAGE]:
		var sim := ReachSim.new(g, data)
		sim.build()
		var line2: String = "%s : %d appuis ;" % [data.hero_id, sim.spots.size()]
		for en: String in d["entries"]:
			var from: Vector2i = sim.nearest_spot(d["entries"][en])
			var reach: Dictionary = sim.reachable(from)
			for gt2: Dictionary in d["gates"]:
				var foot: Vector2 = RunGraph.gate_foot(gt2)
				var goal: Vector2i = sim.nearest_spot(foot)
				var back: Dictionary = sim.reachable(goal)
				line2 += " %s -> %s : %s (retour %s)," % [en, gt2["id"], "OK" if reach.has(goal) else "NON", "OK" if back.has(from) else "NON"]
		print(line2)
	get_tree().quit()
