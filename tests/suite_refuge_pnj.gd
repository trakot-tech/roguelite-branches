extends RefCounted
## E4 : PNJ du Refuge vivant. Halo seulement pour le PNJ INTERACTIF le plus proche (même voie), bulles d'ambiance
## des PNJ non interactifs (2,8 s, recharge 6 s, sans blocage), forgeronne et habitante, pas de second Cabre.

const STUB: String = "extends Node2D\nvar pause_menu = null\nvar hud = null\nvar hero = null\nfunc local_hero():\n\treturn hero\n"
const FEET_Y: float = 320.0

var t: Node


func run(tester: Node) -> void:
	t = tester
	test_data()
	await test_halo()
	await test_bubble_timing()
	await test_bubble_does_not_block()


## Arène minimale : sol, héros local, outil de conversation (physique coupée : on avance à la main).
func make_stage(auto_physics: bool) -> Dictionary:
	var arena := Node2D.new()
	var gd := GDScript.new()
	gd.source_code = STUB
	gd.reload()
	arena.set_script(gd)
	t.add_child(arena)
	var floor_body := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(4000, 40)
	var col := CollisionShape2D.new()
	col.shape = shape
	floor_body.add_child(col)
	floor_body.position = Vector2(1000, FEET_Y + 20.0)
	arena.add_child(floor_body)
	var hero: Hero = t.HERO_SCENE.instantiate()
	hero.use_device_input = false
	hero.data = t.SABREUR
	hero.position = Vector2(100, FEET_Y)
	arena.add_child(hero)
	arena.set("hero", hero)
	var talk := NpcTalk.new()
	talk.arena = arena
	talk.read_device = false
	arena.add_child(talk)
	talk.set_physics_process(auto_physics)
	return {"arena": arena, "hero": hero, "talk": talk}


func add_npc(arena: Node, id: StringName, x: float, y: float = FEET_Y) -> NpcActor:
	var a := NpcActor.new()
	a.setup(id, Vector2(x, y), 1, "", [])
	arena.add_child(a)
	return a


func halos(list: Array[NpcActor]) -> Array[bool]:
	var out: Array[bool] = []
	for a: NpcActor in list:
		out.append(a.halo_visible())
	return out


func test_data() -> void:
	t.check(NpcDefs.has(&"forgeronne") and NpcDefs.ORDER.has(&"forgeronne"), "Refuge : la forgeronne existe dans npc_defs")
	t.check(NpcDefs.is_interactive(&"forgeronne") and NpcDefs.is_interactive(&"vernelle") and not NpcDefs.is_interactive(&"residente"),
		"Refuge : forgeronne et PNJ historiques interactifs par défaut, habitante non interactive")
	var sheet: Texture2D = NpcDefs.texture(NpcDefs.sheet_path(&"forgeronne"))
	var por: Texture2D = NpcDefs.texture(NpcDefs.portrait_path(&"forgeronne"))
	t.check(sheet != null and sheet.get_size() == Vector2(576, 192), "Refuge : planche de la forgeronne chargée (576 × 192)")
	t.check(por != null and por.get_size() == Vector2(48, 48), "Refuge : portrait de la forgeronne 48 × 48")
	var frames := NpcDefs.build_frames(&"forgeronne")
	t.check(frames != null and frames.has_animation(&"idle") and frames.has_animation(&"talk") and frames.has_animation(&"strike"),
		"Refuge : animations de la forgeronne construites")
	for i: int in 4:
		t.check(NpcDefs.texture("res://art/npcs/forgeronne/forgeronne_pose_%d.png" % i) != null, "Refuge : pose %d de la forgeronne se charge" % i)
	var rs: Texture2D = NpcDefs.texture(NpcDefs.sheet_path(&"residente"))
	t.check(rs != null and rs.get_size() == Vector2(576, 192) and NpcDefs.build_frames(&"residente") != null,
		"Refuge : planche de l'habitante chargée")
	t.check(NpcLines.pick_main(&"forgeronne", NpcLines.context(WorldState.new())) == "forgeronne.accueil"
		and not NpcLines.ambient(&"residente").is_empty(), "Refuge : la forgeronne parle, l'habitante a des répliques d'ambiance")
	var cabres: int = 0
	for id: StringName in NpcDefs.ORDER:
		cabres += int(id == &"cabre")
	var named: int = 0
	for id: StringName in NpcDefs.DEFS:
		named += int(NpcDefs.display_name(id) == "Cabre")
	t.check(cabres == 1 and named == 1 and not NpcDefs.REFUGE_CANDIDATES.has(&"cabre"),
		"Refuge : aucun doublon de Cabre (marchand des biomes)")


func test_halo() -> void:
	var st: Dictionary = make_stage(false)
	var arena: Node2D = st["arena"]
	var hero: Hero = st["hero"]
	var talk: NpcTalk = st["talk"]
	var forge: NpcActor = add_npc(arena, &"forgeronne", 500.0)
	var vern: NpcActor = add_npc(arena, &"vernelle", 520.0)
	var res: NpcActor = add_npc(arena, &"residente", 510.0)
	var autre_voie: NpcActor = add_npc(arena, &"cabre", 505.0, FEET_Y - 30.0)
	var all: Array[NpcActor] = [forge, vern, res, autre_voie]
	hero.global_position = Vector2(505, FEET_Y)
	talk.update_proximity(hero, 0.016)
	t.check(halos(all) == [true, false, false, false], "Halo : seul le PNJ interactif le plus proche, sur la même voie %s" % str(halos(all)))
	hero.global_position = Vector2(517, FEET_Y)
	talk.update_proximity(hero, 0.016)
	t.check(halos(all) == [false, true, false, false], "Halo : passe à l'interactif devenu le plus proche %s" % str(halos(all)))
	hero.global_position = Vector2(511, FEET_Y)  # l'habitante est la plus proche (1 px) : jamais de halo
	talk.update_proximity(hero, 0.016)
	t.check(not res.halo_visible() and not res.is_interactive(), "Halo : jamais pour un PNJ non interactif, même le plus proche")
	res.set_halo(true)
	res.set_prompt("E : parler")
	t.check(not res.halo_visible() and res.prompt_text() == "", "Halo : un PNJ non interactif refuse halo et invite « Parler »")
	hero.global_position = Vector2(520.0 + NpcTalk.HALO_KEEP + 5.0, FEET_Y)
	talk.update_proximity(hero, 0.016)
	t.check(halos(all) == [false, false, false, false], "Halo : éteint hors de portée (maintien 42 px)")
	hero.global_position = Vector2(520.0 + NpcTalk.HALO_ENTER + 3.0, FEET_Y)
	talk.update_proximity(hero, 0.016)
	t.check(not vern.halo_visible(), "Halo : pas d'allumage au-delà de l'entrée (34 px)")
	hero.global_position = Vector2(520.0 + NpcTalk.HALO_ENTER - 1.0, FEET_Y)
	talk.update_proximity(hero, 0.016)
	hero.global_position = Vector2(520.0 + NpcTalk.HALO_KEEP - 1.0, FEET_Y)
	talk.update_proximity(hero, 0.016)
	t.check(vern.halo_visible(), "Halo : conservé entre 34 et 42 px une fois allumé")
	arena.queue_free()
	await t._frames(2)


## Une pose de `steps` pas de 0,1 s ; renvoie le texte de bulle visible à la fin.
func advance(talk: NpcTalk, hero: Hero, npc: NpcActor, steps: int, near: bool) -> String:
	hero.global_position = Vector2(npc.global_position.x + (10.0 if near else 400.0), FEET_Y)
	for i: int in steps:
		talk.update_proximity(hero, 0.1)
	return npc.bubble_text()


func test_bubble_timing() -> void:
	var st: Dictionary = make_stage(false)
	var arena: Node2D = st["arena"]
	var hero: Hero = st["hero"]
	var talk: NpcTalk = st["talk"]
	var res: NpcActor = add_npc(arena, &"residente", 700.0)
	var forge: NpcActor = add_npc(arena, &"forgeronne", 900.0)
	t.check(advance(talk, hero, res, 5, false) == "", "Bulle : rien tant que le héros est loin")
	var said: String = advance(talk, hero, res, 1, true)
	t.check(said != "" and NpcLines.ambient(&"residente").has(said), "Bulle : apparaît à l'approche (%s)" % said)
	t.check(advance(talk, hero, res, 26, true) != "", "Bulle : toujours visible à 2,7 s")
	t.check(advance(talk, hero, res, 3, true) == "", "Bulle : disparue après 2,8 s")
	advance(talk, hero, res, 1, false)
	t.check(advance(talk, hero, res, 1, true) == "", "Bulle : ne revient pas à 3,2 s (recharge 6 s)")
	advance(talk, hero, res, 18, false)
	t.check(advance(talk, hero, res, 1, true) == "", "Bulle : ne revient pas à 5,1 s")
	advance(talk, hero, res, 12, false)
	t.check(advance(talk, hero, res, 1, true) != "", "Bulle : revient après la recharge (6,3 s)")
	var big := Vector2(forge.global_position.x + 10.0, FEET_Y)
	hero.global_position = big
	for i: int in 5:
		talk.update_proximity(hero, 0.1)
	t.check(forge.bubble_text() == "" and forge.halo_visible(), "Bulle : un PNJ interactif n'a pas de bulle d'ambiance (il a son halo)")
	arena.queue_free()
	await t._frames(2)


func test_bubble_does_not_block() -> void:
	var st: Dictionary = make_stage(true)
	var arena: Node2D = st["arena"]
	var hero: Hero = st["hero"]
	var res: NpcActor = add_npc(arena, &"residente", 160.0)
	await t._frames(5)
	var x0: float = hero.global_position.x
	var shown: bool = false
	hero.intent.move = 1.0
	for i: int in 40:
		await t._frames(1)
		shown = shown or res.bubble_text() != ""
	hero.intent.move = 0.0
	t.check(shown, "Bulle : affichée pendant la marche du héros")
	t.check(hero.global_position.x > x0 + 20.0 and not hero.dialogue_lock, "Bulle : n'empêche pas de marcher (%.0f -> %.0f, pas de verrou)" % [x0, hero.global_position.x])
	arena.queue_free()
	await t._frames(2)
