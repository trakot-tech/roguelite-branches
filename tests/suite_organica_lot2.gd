extends RefCounted

const LAYOUT: GDScript = preload("res://scripts/run/organica_layout.gd")
const SEED_COUNT: int = 1000


func run(t: Node) -> void:
	var started := Time.get_ticks_msec()
	var counts: Array[int] = [0, 0, 0]
	var bounds: Array[Vector2i] = [Vector2i(10, 12), Vector2i(12, 15), Vector2i(15, 18)]
	var first_error := ""
	for run_seed: int in range(SEED_COUNT):
		var layout: Dictionary = LAYOUT.generate(run_seed)
		var repeated: Dictionary = LAYOUT.generate(run_seed)
		if layout != repeated:
			first_error = "graine %d, plan non reproductible" % run_seed
			break

		var rooms: Array[Dictionary] = []
		rooms.assign(layout.get("rooms", []))
		var hearts: Dictionary = {}
		var heart_count := 0
		for room: Dictionary in rooms:
			var heart: StringName = room.get("heart", &"")
			if heart != &"":
				heart_count += 1
				hearts[heart] = true
		if heart_count < 3 or heart_count > 5 or hearts.size() != heart_count:
			first_error = "graine %d, nombre de cœurs ou unicité" % run_seed
			break
		var room_range := bounds[heart_count - 3]
		if rooms.size() < room_range.x or rooms.size() > room_range.y:
			first_error = "graine %d, nombre de salles" % run_seed
			break
		var errors: PackedStringArray = LAYOUT.validate(layout)
		if not errors.is_empty():
			first_error = "graine %d, %s" % [run_seed, errors[0]]
			break
		counts[heart_count - 3] += 1

	t.check(first_error.is_empty(), "GEN-01/02 · 1 000 graines, reproductibilité, tailles, unicité et validation. %s" % first_error)
	# Une marge de cinq points laisse jouer le hasard sur 1 000 tirages.
	var distribution_ok: bool = absi(counts[0] - 300) <= 50 and absi(counts[1] - 400) <= 50 and absi(counts[2] - 300) <= 50
	t.check(distribution_ok, "GEN-01 · répartition proche de 30/40/30 %% (%s)" % str(counts))
	t.check(Time.get_ticks_msec() - started < 20000, "GEN-01/02 · 1 000 graines en moins de 20 s")

	_check_valve_trap(t)
	_check_destroyed_hearts(t)


func _check_valve_trap(t: Node) -> void:
	var layout: Dictionary = LAYOUT.generate(0)
	var links: Array[Dictionary] = []
	links.assign(layout.get("links", []))
	var exit_room: int = layout.get("exit", -1)
	# Toutes les issues de la salle de sortie deviennent des entrées à sens unique.
	for link: Dictionary in links:
		var from_room: int = link.get("from", -1)
		var to_room: int = link.get("to", -1)
		if from_room == exit_room:
			link["from"] = to_room
			link["to"] = exit_room
		if link.get("to", -1) == exit_room:
			link["kind"] = &"valve"
	t.check(not LAYOUT.validate(layout).is_empty(), "GEN-02 · le validateur refuse une salle piégée par les valves")


func _check_destroyed_hearts(t: Node) -> void:
	var layout: Dictionary = LAYOUT.generate(0)
	var rooms: Array[Dictionary] = []
	rooms.assign(layout.get("rooms", []))
	for room: Dictionary in rooms:
		room["heart"] = &""
	t.check(LAYOUT.validate(layout).is_empty(), "GEN-02 · la sortie reste accessible après la destruction des cœurs")
