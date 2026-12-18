extends RefCounted
## Refuge « bourg » (RefugeBourg) : carte de 2560 px alignée sur le décor, vrai héros au sol, escalier et voie haute,
## margelles du puits qui portent, chute dans l'ouverture, sorties Crêtes et Forêt fermées au départ, PNJ posés
## (un seul Cabre nulle part), ancien Refuge conservé hors mode biomes.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const BACKDROP: Script = preload("res://scripts/visual/refuge_backdrop.gd")
const PORTAIL := preload("res://scripts/visual/refuge_portail.gd")
const PUITS := preload("res://scripts/visual/refuge_puits.gd")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_data()
	await test_spawn_and_stairs()
	await test_well()
	await test_gates_npcs_decor()
	test_decor_art()
	await test_old_refuge_kept()


func make_arena(bourg: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = false
	arena.dug_sites_enabled = false
	arena.save_dir = ""
	arena.biome_mode = bourg
	arena.refuge_bourg = bourg
	arena.net_config = {"net_test": true}
	var player: Hero = arena.get_node("Hero")
	player.use_device_input = false
	t.add_child(arena)
	return arena


func hero_of(arena: TestArena) -> Hero:
	return arena.hero_for_slot(NetSync.HOST_SLOT)


func watch_of(arena: TestArena) -> RefugeBourg.Watch:
	return arena.level.get_node_or_null("PuitsWatch") as RefugeBourg.Watch


## Pose le héros (pieds) et le laisse retomber.
func put(h: Hero, p: Vector2) -> void:
	h.global_position = p
	h.velocity = Vector2.ZERO
	h.intent.move = 0.0


func test_data() -> void:
	var d: Dictionary = RefugeBourg.def()
	t.check(d["width"] == 2560.0 and d["entries"].has("home") and (d["entries"]["home"] as Vector2).y == RefugeBourg.FLOOR_Y,
		"Refuge bourg · carte de 2560 px, entrée « home » sur le sol y 300")
	t.check(RefugeBourg.WELL_OUTER - RefugeBourg.WELL_OPEN > 0.0 and RefugeBourg.WELL_OPEN * 2.0 == 46.0,
		"Refuge bourg · ouverture du puits de 46 px, margelles de chaque côté")
	for row: Dictionary in RefugeBourg.NPCS:
		t.check(NpcDefs.has(row["id"]) and row["id"] != &"cabre", "Refuge bourg · PNJ prévu connu et pas de Cabre : %s" % row["id"])


func test_spawn_and_stairs() -> void:
	var arena := make_arena(true)
	await t._frames(30)
	var h := hero_of(arena)
	t.check(h != null and arena.encounter == SectorDefs.START and arena.sector_def().get("bourg", false) == true,
		"Refuge bourg · le mode biomes charge la nouvelle carte")
	t.check(h.is_on_floor() and absf(h.global_position.y - 300.0) < 1.0 and absf(h.global_position.x - RefugeBourg.HOME.x) < 40.0,
		"Refuge bourg · le héros posé à « home » reste au sol (y 300)", {"pos": h.global_position})
	# Monte l'escalier (vers la gauche) puis la voie haute.
	var top_reached: bool = false
	for i: int in 600:
		h.intent.move = -1.0
		await t._frames(1)
		if h.global_position.y < 190.0 and h.is_on_floor():
			top_reached = true
			break
	t.check(top_reached and h.global_position.x < 520.0, "Refuge bourg · un vrai héros monte l'escalier jusqu'à la voie haute", {"pos": h.global_position})
	for i: int in 400:
		h.intent.move = -1.0
		await t._frames(1)
	t.check(h.is_on_floor() and absf(h.global_position.y - 184.0) < 1.0 and h.global_position.x < 260.0,
		"Refuge bourg · la voie haute se parcourt jusqu'au seuil des Crêtes", {"pos": h.global_position})
	var edge := arena.gate_by_id(RefugeBourg.GATE_CRETES_ID)
	t.check(edge != null and edge.contains(h) and h.global_position.x < RefugeBourg.CAMERA_LEFT + 20.0,
		"Refuge bourg · au bout de la voie haute, le héros touche le bord gauche : seuil des Crêtes", {"pos": h.global_position})
	# Redescend.
	var down: bool = false
	for i: int in 800:
		h.intent.move = 1.0
		await t._frames(1)
		if h.global_position.y > 298.0 and h.global_position.x > 640.0 and h.is_on_floor():
			down = true
			break
	t.check(down, "Refuge bourg · le même héros redescend l'escalier jusqu'au sol", {"pos": h.global_position})
	h.intent.move = 0.0
	arena.queue_free()
	await t._frames(2)


func test_well() -> void:
	var arena := make_arena(true)
	await t._frames(20)
	var h := hero_of(arena)
	var w := watch_of(arena)
	t.check(w != null, "Refuge bourg · surveillance du puits présente")
	var wx: float = RefugeBourg.WELL_X
	# Marcher au sol vers le puits : la margelle bloque, on ne tombe pas.
	put(h, Vector2(wx - 160.0, 300.0))
	for i: int in 240:
		h.intent.move = 1.0
		await t._frames(1)
	t.check(h.global_position.x < wx - RefugeBourg.WELL_OUTER and absf(h.global_position.y - 300.0) < 1.0 and w.fall_count == 0,
		"Refuge bourg · marcher au sol jusqu'au puits ne fait pas tomber (la margelle arrête)", {"pos": h.global_position})
	# Sur chaque rebord : le héros est porté.
	for side: int in [-1, 1]:
		put(h, Vector2(wx + side * 35.0, RefugeBourg.RIM_Y - 6.0))
		await t._frames(40)
		t.check(h.is_on_floor() and absf(h.global_position.y - RefugeBourg.RIM_Y) < 1.0 and w.fall_count == 0,
			"Refuge bourg · le rebord %s porte le héros" % ("gauche" if side < 0 else "droit"), {"pos": h.global_position})
	# Du rebord vers le centre : on tombe, la chute est demandée une seule fois.
	put(h, Vector2(wx - 35.0, RefugeBourg.RIM_Y - 2.0))
	await t._frames(10)
	for i: int in 120:
		h.intent.move = 1.0
		await t._frames(1)
		if w.fall_count > 0:
			break
	h.intent.move = 0.0
	t.check(w.fall_count == 1, "Refuge bourg · entrer dans l'ouverture déclenche la chute vers les Puits", {"chutes": w.fall_count})
	if arena.encounter == SectorDefs.START:
		# Chute refusée ici (ancien plan des Puits dans le banc de tests) : retour au bord, jamais coincé au fond.
		await t._frames(10)
		t.check(h.global_position.y <= RefugeBourg.FLOOR_Y + 1.0 and absf(h.global_position.x - RefugeBourg.WELL_X) > RefugeBourg.WELL_OPEN,
			"Refuge bourg · chute refusée : le héros revient au bord du puits, pas coincé au fond", {"pos": h.global_position})
	# S'y laisser tomber depuis le haut.
	arena.queue_free()
	await t._frames(2)
	var arena2 := make_arena(true)
	await t._frames(20)
	var h2 := hero_of(arena2)
	var w2 := watch_of(arena2)
	put(h2, Vector2(wx, 150.0))
	for i: int in 120:
		await t._frames(1)
		if w2.fall_count > 0:
			break
	t.check(w2.fall_count == 1, "Refuge bourg · se laisser tomber dans le puits déclenche la chute", {"chutes": w2.fall_count})
	arena2.queue_free()
	await t._frames(2)


func test_gates_npcs_decor() -> void:
	var arena := make_arena(true)
	await t._frames(20)
	t.check(arena.gate_by_id(&"exit_a") == null, "Refuge bourg · pas de porte pour le Puits (c'est le puits)")
	var crete := arena.gate_by_id(RefugeBourg.GATE_CRETES_ID)
	t.check(arena.gate_by_id(RefugeBourg.GATE_FORET_ID) == null, "Refuge bourg · aucune porte de la Forêt (refusée par le joueur)")
	t.check(crete != null, "Refuge bourg · seuil des Crêtes présent")
	if crete != null:
		t.check(not crete.is_open, "Refuge bourg · Crêtes fermées au départ")
		t.check(crete.rect().position.x < RefugeBourg.WELL_X, "Refuge bourg · Crêtes à gauche du puits")
		t.check(String(crete.data.get("label", "")) != "", "Refuge bourg · libellé de la sortie fermée", {"crete": crete.data.get("label", "")})
	var seen: Dictionary = {}
	var cabres: int = 0
	for n: Node in arena.actors.get_children():
		if n is NpcActor:
			var a: NpcActor = n
			seen[a.npc_id] = a.position
			if a.npc_id == &"cabre":
				cabres += 1
	t.check(cabres == 0, "Refuge bourg · aucun Cabre au Refuge (marchand des biomes)")
	var mannequins := 0
	for node: Node in arena.find_children("*", "TrainingDummy", true, false):
		var d := node as TrainingDummy
		if d != null and d.refuge_impact_feedback and d.global_position.distance_to(RefugeBourg.MANNEQUIN) < 2.0:
			mannequins += 1
	t.check(mannequins == 1, "Refuge bourg · mannequin d'entraînement (impacts) dans la cour haute")
	for row: Dictionary in RefugeBourg.NPCS:
		t.check(seen.has(row["id"]) and (seen[row["id"]] as Vector2).is_equal_approx(row["feet"]),
			"Refuge bourg · PNJ posé au bon endroit : %s" % row["id"], {"vu": seen.get(row["id"], null)})
	var has_backdrop: bool = false
	for n: Node in arena.level.get_children():
		if n.get_script() == BACKDROP:
			has_backdrop = true
	t.check(has_backdrop, "Refuge bourg · le décor refuge_backdrop remplace l'ancien fond")
	var decor: Node = arena.level.get_node_or_null("BourgDecor")
	var lamps: Node = arena.level.get_node_or_null("BourgLamps")
	var front: Node2D = arena.level.get_node_or_null("BourgDecorFront") as Node2D
	t.check(decor != null and lamps != null and front != null, "Refuge bourg · décor du puits, lanternes et bord avant posés")
	if front != null:
		t.check(front.z_index > 0 and (decor as Node2D).z_index < 0, "Refuge bourg · bord avant de la margelle devant le héros, le reste derrière")
	t.check(arena.camera.limit_left == int(RefugeBourg.CAMERA_LEFT) and arena.camera.limit_right == 2560 and arena.camera.limit_bottom == 360,
		"Refuge bourg · caméra limitée à la carte peinte", {"g": arena.camera.limit_left, "d": arena.camera.limit_right})
	arena.queue_free()
	await t._frames(2)


## Les images du puits, du portail de la Forêt, de la grille des Crêtes et du raccord de sol se chargent, et le dessin
## s'accorde à la collision (ouverture et margelles autour de WELL_X).
func test_decor_art() -> void:
	for path: String in ["res://art/refuge/puits_lueur.png", "res://art/refuge/puits_roche_recadre.png", "res://art/refuge/sol_raccord.png"]:
		var tex: Texture2D = load(path) as Texture2D
		t.check(tex != null and tex.get_width() > 0, "Refuge bourg · texture chargée : %s" % path.get_file())
	t.check(PORTAIL != null and PUITS != null, "Refuge bourg · scripts de dessin du puits et des grilles chargés")
	# Le mur de droite est au pied du rocher peint (rock() commence à CENTER_X + 36) : aucun obstacle invisible avant lui.
	t.check(absf(RefugeBourg.WALL_RIGHT - (PORTAIL.CENTER_X + 36.0)) <= 4.0,
		"Refuge bourg · mur de droite au pied du rocher qui clôt la rue", {"mur": RefugeBourg.WALL_RIGHT})
	for g: Dictionary in RefugeBourg.def()["gates"]:
		t.check(g.get("painted", false) == true, "Refuge bourg · porte %s dessinée par le décor, sans cadre par-dessus" % g["id"])
	# Plus de grille : la sortie des Crêtes est le bord gauche de l'écran, au niveau de la voie haute (décision du joueur, 18/12).
	var g: Rect2 = RefugeBourg.GATE_CRETES
	t.check(g.position.x == RefugeBourg.CAMERA_LEFT and RefugeBourg.WALL_LEFT == RefugeBourg.CAMERA_LEFT
		and g.end.y == RefugeBourg.STAIR_TOP.y and g.end.x < RefugeBourg.STAIR_TOP.x,
		"Refuge bourg · sortie des Crêtes au bord gauche de l'écran, sur la voie haute", {"seuil": g})


func test_old_refuge_kept() -> void:
	var arena := make_arena(false)
	await t._frames(10)
	var d: Dictionary = arena.sector_def()
	t.check(d["width"] == 960.0 and arena.gate_by_id(&"exit_a") != null and arena.gate_by_id(&"exit_b") != null,
		"Refuge bourg · sans le mode biomes, l'ancien Refuge de 960 px est conservé")
	arena.queue_free()
	await t._frames(2)
