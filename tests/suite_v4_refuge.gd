extends RefCounted


func run(t: Node) -> void:
	t.check(RefugePlan.validate().is_empty(), "Refuge V4 : plan valide")
	_check_rooms_and_paths(t)
	_check_exits(t)
	_check_unlocks(t)


func _check_rooms_and_paths(t: Node) -> void:
	var rooms: Array[Dictionary] = RefugePlan.rooms()
	for room: Dictionary in rooms:
		var id: StringName = room["id"]
		t.check(not RefugePlan.path(RefugePlan.ENTRANCE, id).is_empty()
			and not room["name"].is_empty() and not room["role"].is_empty()
			and not room["activities"].is_empty(), "Refuge V4 : salle renseignée et accessible dans le plan %s" % id)
		for adjacent: StringName in RefugePlan.neighbors(id):
			t.check(RefugePlan.neighbors(adjacent).has(id), "Refuge V4 : liaison réciproque %s ↔ %s" % [id, adjacent])
	t.check(RefugePlan.path(&"boss_rush", RefugePlan.EXIT_ROOM) == [
		&"boss_rush", &"entrainement", RefugePlan.ENTRANCE, RefugePlan.EXIT_ROOM],
		"Refuge V4 : trajet le plus court entre le Boss Rush et les départs")
	t.check(RefugePlan.path(RefugePlan.ENTRANCE, RefugePlan.ENTRANCE) == [RefugePlan.ENTRANCE],
		"Refuge V4 : trajet sur place")
	t.check(RefugePlan.neighbors(&"inconnue").is_empty()
		and RefugePlan.path(&"inconnue", RefugePlan.EXIT_ROOM).is_empty()
		and RefugePlan.path(RefugePlan.EXIT_ROOM, &"inconnue").is_empty(),
		"Refuge V4 : salle inconnue sans trajet ni voisin")

	var activities: Array = rooms[0]["activities"]
	activities.clear()
	rooms.clear()
	t.check(not RefugePlan.rooms()[0]["activities"].is_empty(), "Refuge V4 : les copies protègent le catalogue")


func _check_exits(t: Node) -> void:
	var exits: Dictionary = RefugePlan.biome_exits()
	var passages: Array = []
	t.check(exits.size() == 3, "Refuge V4 : trois départs physiques prévus")
	for biome_id: StringName in WorldGraph.starts():
		var passage: String = exits.get(biome_id, "")
		t.check(not passage.is_empty() and not passages.has(passage),
			"Refuge V4 : passage distinct vers %s" % biome_id)
		passages.append(passage)


func _check_unlocks(t: Node) -> void:
	var initial: Array[StringName] = RefugePlan.unlocked_rooms({})
	t.check(initial.has(RefugePlan.ENTRANCE) and initial.has(RefugePlan.EXIT_ROOM)
		and initial.has(&"entrainement") and initial.has(&"collection") and not initial.has(&"boss_rush"),
		"Refuge V4 : départs et services de base accessibles sur un profil neuf")
	for invalid: Variant in [null, 42, "boss_geolier", {"boss_geolier": true},
		[null, 42, {}, &"boss_inconnu", &"mini_boss_puits"]]:
		t.check(RefugePlan.unlocked_rooms({"defeated_bosses": invalid}) == initial,
			"Refuge V4 : progression inconnue ou mal formée ignorée")
	for biome_id: StringName in WorldGraph.starts():
		var boss_id: StringName = WorldGraph.biome(biome_id)["boss_id"]
		t.check(RefugePlan.unlocked_rooms({"defeated_bosses": [boss_id]}).has(&"boss_rush")
			and RefugePlan.unlocked_rooms({"defeated_bosses": [null, String(boss_id)]}).has(&"boss_rush"),
			"Refuge V4 : le Boss Rush s'ouvre après %s" % boss_id)
