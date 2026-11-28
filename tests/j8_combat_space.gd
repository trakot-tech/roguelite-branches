extends SceneTree
## Espaces de combat (J8) : pour chaque cellule de sol atteignable, ligne de tir dégagée (à hauteur de
## poitrine, des deux côtés) et hauteur libre. Sert à comparer Mage (distance) et Sabreur (mêlée).
func _init() -> void:
	for id: StringName in [&"a1", &"b1"]:
		var tot: int = 0
		var longs: int = 0
		var shorts: int = 0
		var low: int = 0
		var arenas: Array[int] = []
		for s: int in range(1000, 1010):
			var res := SectorGenerator.new(SectorPlans.PLANS[id]).generate(s)
			if not res["ok"]:
				continue
			var g: TerrainGrid = res["grid"]
			var v: SectorValidator = res["validator"]
			arenas.append(v.arena)
			for k: Vector2i in v.reachable_set:
				var d: int = 0
				for dir: int in [-1, 1]:
					var n: int = 0
					while n < 60 and g.in_bounds(k.x + dir * (n + 1), k.y) and not g.is_solid(k.x + dir * (n + 1), k.y - 2):
						n += 1
					d = maxi(d, n)
				tot += 1
				longs += 1 if d >= 30 else 0   # 240 px : le Mage tire hors d'atteinte
				shorts += 1 if d < 12 else 0   # 96 px : mêlée imposée
				low += 1 if g.headroom(k.x, k.y - 1) < 7 else 0  # saut d'esquive gêné
		print("%s : tir long (>= 240 px) %.0f %%, mêlée imposée (< 96 px) %.0f %%, plafond bas (< 56 px) %.0f %%, arènes %s" % [id, 100.0 * longs / tot, 100.0 * shorts / tot, 100.0 * low / tot, arenas])
	quit()
