extends Node
## Recette de simulation locale ; n'est pas une scène de jeu ni une capture vidéo.
const ARENA := preload("res://scenes/arena/test_arena.tscn")
var rows: Array[Dictionary] = []
func _ready() -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.refuge_bourg = true
	arena.biome_rooms_enabled = true
	arena.auto_respawn = false
	arena.cloisons_route = TestArena.ROUTE_CLOISONS
	arena.net_config = {"net_test": true, "hero": &"sabreur"}
	arena.expedition_cloche_essai = true
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	await get_tree().process_frame
	if not arena._enter_puits_by_fall() or not arena._enter_foret_by_rope():
		get_tree().quit(4)
		return
	var h := arena.local_hero()
	var c := arena._cabane
	var p := c.foe as CabanePredateur
	var door := c.to_global(Vector2(ExpeditionCloche.DOOR_WEST_X, ExpeditionCloche.FLOOR_Y))
	c.advance(0.0, door, false)
	c.advance(0.0, door, true)
	h.global_position = c.to_global(Vector2(333.0, ExpeditionCloche.FLOOR_Y))
	h.velocity = Vector2.ZERO
	var jump_used := false
	var hold := 0
	var did_counter := false
	var did_dodge := false
	for i: int in 420:
		await get_tree().physics_frame
		if not is_instance_valid(p):
			break
		h.intent.move = 0.0
		h.intent.jump_held = hold > 0
		hold = maxi(0, hold - 1)
		if p.phase == Enemy.Phase.WINDUP and p.current == p.bond and not jump_used and p.phase_time < 0.24:
			h.intent.jump_pressed = true
			h.intent.jump_held = true
			hold = 25
			jump_used = true
		if h.is_on_floor() and p.phase == Enemy.Phase.RECOVERY and not did_counter:
			var dx: float = p.global_position.x - h.global_position.x
			if absf(dx) > 24.0:
				h.intent.move = signf(dx)
			else:
				h.intent.move = signf(dx)
				h.intent.attack_pressed = true
				did_counter = true
		if p.phase == Enemy.Phase.WINDUP and p.current == p.balayage and not did_dodge and p.phase_time < 0.15:
			h.intent.move = 1.0 if h.global_position.x >= p.global_position.x else -1.0
			h.intent.dodge_pressed = true
			did_dodge = true
		var cell := p.animation_cell()
		var jaw := p.jaw_drop_pos(cell)
		var tele: Array = []
		for r: Rect2 in p.telegraph_rects():
			tele.append([r.position.x, r.position.y, r.size.x, r.size.y])
		rows.append({"frame":i,"foe":[p.global_position.x,p.global_position.y,p.facing,p.health.hp,p.max_hp,p.phase,cell.x,cell.y,p.windup_progress(),p._clock,jaw.x,jaw.y],"hero":[h.global_position.x,h.global_position.y,h.facing,h.health.hp,h.health.max_hp,h.state,int(h.intent.attack_pressed)],"tele":tele,"attack":String(p.current.id) if p.current != null else ""})
	var f := FileAccess.open(OS.get_environment("BRANCHES_TRACE_FILE"), FileAccess.WRITE)
	if f == null:
		get_tree().quit(5)
		return
	f.store_string(JSON.stringify(rows))
	f.close()
	print("TRACE_CA ",rows.size()," frames")
	get_tree().quit(0)
