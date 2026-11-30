extends Node
## J8-b u3 : la zone de l'introduction surnaturelle de chaque carte du réservoir est-elle sur le chemin principal ?
## (distance du chemin « humain » entrée -> sortie à la zone ; graphes de navigation précalculés).
## godot --headless --path . res://tests/j8_intro_reach.tscn

func _ready() -> void:
	for plan: StringName in [&"a1", &"b1"]:
		var inside: int = 0
		var near: int = 0
		var visible: int = 0
		var ds: Array[float] = []
		for i: int in MapPool.size(plan):
			var def := MapPool.load_def(StringName(plan), i)
			var nav := MapPool.load_nav(def)
			var sim: ReachSim = nav["sim"]
			var zone: Rect2 = def["phenomena"]["intro"]["zone"]
			var entry: Vector2 = def["spawns"]["entry"]
			var exit_p: Vector2 = def["spawns"]["exit"]
			var path := sim.human_path(sim.nearest_spot(entry), sim.nearest_spot(exit_p))
			var best: float = INF
			var vis: Rect2 = zone.grow_individual(320.0, 180.0, 320.0, 180.0)
			var seen: bool = false
			for k: Vector2i in path:
				var p: Vector2 = sim.spots[k] + Vector2(0, -12)
				var dx: float = maxf(maxf(zone.position.x - p.x, p.x - zone.end.x), 0.0)
				var dy: float = maxf(maxf(zone.position.y - p.y, p.y - zone.end.y), 0.0)
				best = minf(best, Vector2(dx, dy).length())
				if vis.has_point(p):
					seen = true
			ds.append(best)
			if seen:
				visible += 1
			if best == 0.0:
				inside += 1
			if best <= 150.0:
				near += 1
		ds.sort()
		print("%s : zone d'introduction traversee par le chemin humain %d/%d ; a <=150 px %d/%d ; a l'ecran (zone +-320x180) %d/%d ; distance mediane %.0f, max %.0f" % [plan, inside, ds.size(), near, ds.size(), visible, ds.size(), ds[ds.size() / 2], ds[-1]])
	get_tree().quit()
