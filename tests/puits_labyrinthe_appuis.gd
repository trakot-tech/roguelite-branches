extends SceneTree
## Style trial: every outward edge must have a keyboard direction, including backtracking.
const MAZE := preload("res://scripts/run/puits_labyrinthe.gd")
var checks := 0
var rejected := 0

func _initialize() -> void:
	exercise.call_deferred()

func verify(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		rejected += 1
		push_error(label)

func exercise() -> void:
	var maze = MAZE.new()
	var directions: Array[Vector2] = []
	for x in [-1,0,1]:
		for y in [-1,0,1]:
			var aim := Vector2(x,y)
			if aim != Vector2.ZERO:
				directions.append(aim.normalized())
	for point in MAZE.POINTS:
		var neighbors: Array[String] = []
		for edge in MAZE.EDGES:
			if point == edge[0]:
				neighbors.append(edge[1])
			elif point == edge[1]:
				neighbors.append(edge[0])
		var arrivals: Array[String] = neighbors.duplicate()
		arrivals.push_back("")
		for previous: String in arrivals:
			var selected: Dictionary = {}
			maze.junction = point
			maze.entered_from = previous
			for aim: Vector2 in directions:
				maze.curve = null
				maze.select_edge(aim)
				if maze.curve != null:
					selected[maze.target] = true
			for neighbor: String in neighbors:
				verify(selected.has(neighbor), "%s via %s cannot reach %s" % [point, previous, neighbor])
	# Play a known long horizontal landing both ways with the production guided movement.
	var edge: Array = MAZE.EDGES[10] # E–H, first 227 px horizontal.
	for sign_dir in [1.0, -1.0]:
		maze.phase = 3
		maze.junction = "E"
		maze.entered_from = ""
		maze.decision_delay = 0.
		maze.feet = MAZE.POINTS["E"]
		maze.take_edge(edge)
		maze.along = 120.0
		maze.feet = maze.curve.sample_baked(maze.along)
		var start: Vector2 = maze.feet
		for i in range(20):
			maze.tick(1.0/60.0,sign_dir,0.,false)
		verify(is_equal_approx(maze.feet.y,start.y) and (maze.feet.x-start.x)*sign_dir > 60.,
			"The E ledge must stay level in both travel directions.")
	maze.free()
	print("PUITS_APPUIS_TEST ",checks-rejected,"/",checks)
	quit(0 if rejected == 0 else 1)
