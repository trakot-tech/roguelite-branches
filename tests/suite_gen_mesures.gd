extends RefCounted

const Mesures := preload("res://tests/gen_mesures.gd")


func run(t: Node) -> void:
	var direct := Mesures.itinerary(false)
	var detour := Mesures.itinerary(true)
	var without_reserve := detour.duplicate()
	without_reserve.remove_at(3)
	without_reserve.remove_at(3)
	t.check(direct == [SectorDefs.START, BiomeLayout.ENTRY, BiomeLayout.CACHOT, BiomeLayout.DESCENTE,
		BiomeLayout.BOSS, BiomeLayout.EXIT, SectorDefs.START] and without_reserve == direct
		and detour[3] == BiomeLayout.RESERVE and detour[4] == BiomeLayout.CACHOT,
		"Mesures Puits : même axe, détour par la Réserve avec retour au Cachot")
	var visits: Array[Dictionary] = [
		{"room": SectorDefs.START, "seconds": 2.0},
		{"room": BiomeLayout.CACHOT, "seconds": 3.0},
		{"room": BiomeLayout.RESERVE, "seconds": 4.0},
		{"room": BiomeLayout.CACHOT, "seconds": 1.0},
		{"room": BiomeLayout.BOSS, "seconds": 40.0},
		{"room": BiomeLayout.EXIT, "seconds": 2.0},
	]
	t.check(is_equal_approx(Mesures.outside_boss(visits), 10.0),
		"Mesures Puits : le total exclut le Refuge et l’Antre et compte les deux visites au Cachot")
