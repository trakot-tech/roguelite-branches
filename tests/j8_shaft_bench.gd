extends SceneTree
## Banc d'essai des puits (J8) : chaque nature, hauteur et pied, seul dans une grille ; part de puits que
## le simulateur sait REMONTER par mouvements tolérants (descendre ne suffit pas pour une boucle).
func _init() -> void:
	var st: Dictionary = {}
	var shown: Dictionary = {}
	var want: int = int(OS.get_cmdline_user_args()[0]) if OS.get_cmdline_user_args().size() > 0 else 0
	for rows: int in range(10, 38):
		for foot: bool in [false, true]:
			for first: int in [-1, 1]:
				for kind: int in 3:
					for rep: int in 4:
						var rng := RandomNumberGenerator.new()
						rng.seed = rows * 1000 + kind * 100 + rep * 10 + (1 if foot else 0) + first
						var H: int = rows + 34
						var s := TerrainSculptor.new(90, H, &"escarpement", rng)
						var top: int = 16
						var bot: int = top + rows
						s.pads.append(Vector3i(45, top, bot))
						for x: int in range(2, 88):
							for y: int in range(4, top):
								s.carve(x, y)
						var a: int = 12 if foot or first < 0 else 30
						var b: int = 78 if foot or first > 0 else 60
						if not foot:
							a = 12 if first > 0 else 45 - 9
							b = 45 + 9 if first > 0 else 78
						s.room(a, s.floor_profile(a, b, bot, bot, 8, 0.0), 8.0, minf(11.0, rows - 4.0), 8.0, 5)
						s.force_kind = kind
						s.shaft(45, 18, top, bot, first, 0.0, 9, foot)
						s.cleanup()
						s.fill_slits()
						var k2: int = s.last_shaft
						var sim := ReachSim.new(s.g)
						sim.build()
						var lo := sim.nearest_spot(s.feet(16 if (foot or first > 0) else 74, s.ground(16 if (foot or first > 0) else 74, bot - 4)))
						var hi := sim.nearest_spot(s.feet(8, top))
						var ok: bool = lo.x >= 0 and hi.x >= 0 and sim.human_plan(lo, hi) != null
						var key: String = "nature %d pied %s" % [k2, foot]
						if not st.has(key):
							st[key] = {}
						var band: int = rows / 4 * 4
						var e: Array = st[key].get(band, [0, 0])
						e[0] += 1
						e[1] += 1 if ok else 0
						st[key][band] = e
						if not ok and shown.get(key, 0) < want:
							shown[key] = shown.get(key, 0) + 1
							print("-- ", key, " rangées ", rows, " côté ", first)
							var hr := sim.human_runs(lo) if lo.x >= 0 else {}
							for y2: int in range(top - 2, bot + 3):
								var l := "%3d " % (bot - y2)
								for x2: int in range(22, 70):
									var c := "#" if s.g.is_solid(x2, y2) else "."
									var kk := Vector2i(x2, y2 + 1)
									if sim.spots.has(kk):
										c = "o" if hr.has(sim.runs[kk]) else "X"
									l += c
								print(l)
	for k: String in st:
		print(k, " : ", st[k])
	quit()
