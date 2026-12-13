extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")

func run(t: Node) -> void:
	var model := OrganicaState.begin(51803)
	var mount := OrganicaBlockMount.new()
	t.check(mount.setup(model), "CB35 4a : plan lot 3 instanciable")
	if mount.model == null:
		mount.free()
		return
	t.add_child(mount)
	var hall := model.entry_room()
	mount.show_room(hall)
	var start := mount.zone_ids()
	var zone_hall := mount.zone_node(hall)
	var handoff := -1
	for id: int in start:
		if id != hall:
			handoff = id
			break
	t.check(start.size() > 1 and mount.get_child_count() == start.size()
		and zone_hall != null and mount.primary_skin(hall).position == mount.stream.origin(hall),
		"CB35 4a : seules les zones résidentes ont TerrainSkin et nœuds de terrain")
	t.check(mount.primary_skin(hall).get_children().any(func(n: Node) -> bool:
		return n is StaticBody2D and (n as StaticBody2D).collision_layer == Combat.WORLD_MASK),
		"CB35 4a : vrais corps de collision montés")
	if handoff >= 0:
		mount.show_room(handoff)
		t.check(mount.zone_node(hall) == zone_hall,
			"CB35 4a : un voisin conservé n’est ni détruit ni reconstruit")
	var logical: int = OrganicaLayout.generate(model.run_seed())["rooms"].size()
	var exact := true
	for route: int in range(logical):
		if not mount.show_room(route):
			exact = false
			continue
		var loaded := mount.zone_ids()
		for id: int in range(logical):
			exact = exact and ((mount.zone_node(id) != null) == (id in loaded))
	t.check(exact, "CB35 4a : le chargement effectif respecte la fenêtre dans toutes les salles")

	var proof := _find_eviction(mount, logical)
	t.check(not proof.is_empty(), "CB35 4a : salle peuplée réellement évictable")
	if not proof.is_empty():
		var victim: int = proof["room"]
		var far: int = proof["far"]
		mount.show_room(victim)
		var beast_id: int = model.monsters_in(victim)[0]
		var beast := (model.live[beast_id] as WeakRef).get_ref() as OrganicaBeast
		var last_parent := mount.zone_node(victim)
		model.bestiary.kill(beast_id)
		mount.show_room(far)
		t.check(mount.zone_node(victim) == null and not last_parent.is_inside_tree(),
			"CB35 4a : le terrain et les acteurs retirés quittent l’arbre tout de suite")
		mount.show_room(victim)
		t.check(model.bestiary.fate(beast_id) != OrganicaBestiary.ALIVE and
			not mount.zone_actors(victim).get_children().any(func(n: Node) -> bool:
				return n is OrganicaBeast and n.monster_id == beast_id),
			"CB35 4a : un monstre mort ne réapparaît pas au rechargement")
	mount.clear()
	t.check(mount.get_child_count() == 0, "CB35 4a : toutes les zones se démontent à la sortie")
	mount.queue_free()
	await _try_solo(t)

func _find_eviction(mount: OrganicaBlockMount, count: int) -> Dictionary:
	for far: int in range(count):
		mount.show_room(far)
		for id: int in range(count):
			if id not in mount.zone_ids() and not mount.model.monsters_in(id).is_empty():
				return {"far": far, "room": id}
	return {}

func _try_solo(t: Node) -> void:
	var tree := t.get_tree()
	var runner := tree.current_scene
	var before := tree.auto_accept_quit
	var old_dir := MainMenu.test_organica_block_dir
	var directory := "user://test_organica_block_%d" % Time.get_ticks_usec()
	MainMenu.test_organica_block_dir = directory
	await tree.process_frame
	var menu := MENU.instantiate() as MainMenu
	tree.root.add_child(menu)
	tree.current_scene = menu
	menu._launch(MainMenu._organica_block_config())
	await tree.process_frame
	var arena := tree.current_scene as TestArena
	t.check(is_instance_valid(arena) and arena._is_organica_block_trial()
		and arena.encounter == BiomeLayout.ORGANICA_WAITING
		and arena.save_dir == directory and arena.organica_block_mount == null,
		"CB35 4a : lancement réel du menu vers le hall, répertoire dédié ; rien n’est monté dehors")
	if arena != null:
		var enter := arena.gate_by_id(&"organica_entree")
		if enter != null:
			arena._take_gate(enter)
		await tree.physics_frame
		var mount := arena.organica_block_mount
		var hall := TestArena._organica_room_id(arena.encounter)
		t.check(is_instance_valid(mount) and mount.stream.focus() == hall and hall >= 0,
			"CB35 4a : franchir la porte de l’essai monte le hall et ses voisines dans l’arène")
		if is_instance_valid(mount):
			await _walk_seam(t, arena, mount)
		var run_before := arena.run.duplicate(true)
		arena.load_sector(BiomeLayout.ORGANICA_WAITING, "arrival")
		t.check(arena.organica_block_mount == null and arena.level.position == Vector2.ZERO
			and arena.actors.position == Vector2.ZERO and arena.run.get("biome") == run_before.get("biome"),
			"CB35 4a : retour classique au hall sans conteneur ni décalage résiduel")
	var close := tree.current_scene
	tree.current_scene = runner
	if is_instance_valid(close) and close != runner:
		close.queue_free()
	await tree.process_frame
	tree.auto_accept_quit = before
	MainMenu.test_organica_block_dir = old_dir
	for child: String in DirAccess.get_files_at(directory):
		DirAccess.remove_absolute(directory.path_join(child))
	DirAccess.remove_absolute(directory)


func _walk_seam(t: Node, arena: TestArena, mount: OrganicaBlockMount) -> void:
	var land := mount.layout
	var source := Vector2i.ZERO
	var target := Vector2i.ZERO
	var from := -1
	var into := -1
	for link: Dictionary in land["links"]:
		var path: Array = link["path"]
		if path.size() < 2:
			continue
		if path[0].y == path[1].y:
			source = path[0]
			target = path[1]
			from = link["from"]
			into = link["to"] if path.size() == 2 else link["corridor_id"]
			break
		if path[-1].y == path[-2].y:
			source = path[-1]
			target = path[-2]
			from = link["to"]
			into = link["from"] if path.size() == 2 else link["corridor_id"]
			break
	t.check(from >= 0, "CB35 4b : vraie ouverture latérale dans la graine de l’arène")
	if from < 0:
		return
	arena.load_sector(StringName("organica_%d" % from), "arrival") # préparation du scénario
	await t.get_tree().process_frame
	var hero := arena.local_hero()
	var sign_x := float(target.x - source.x)
	hero.use_device_input = false
	hero.global_position = OrganicaGridTerrain.cell_origin(source) + Vector2(448.0 if sign_x > 0 else 64.0, 159.5)
	hero.health.grant_invulnerability(INF)
	hero.velocity = Vector2.ZERO
	var epoch := arena.sector_version
	var retained := mount.zone_node(from)
	var camera_box := Vector4i(arena.camera.limit_left, arena.camera.limit_top, arena.camera.limit_right, arena.camera.limit_bottom)
	await t._frames(3)
	hero.intent.move = sign_x
	for step: int in range(75):
		await t.get_tree().process_frame
		if mount.stream.focus() == into:
			break
	hero.intent.move = 0.0
	print("CB35WALK ", {"from": from, "into": into, "source": source, "target": target,
		"feet": hero.global_position, "velo": hero.velocity, "focus": mount.stream.focus(),
		"epoch": [epoch, arena.sector_version], "ground": hero.is_on_floor(),
		"enc": arena.encounter, "same": mount.zone_node(from) == retained})
	t.check(mount.stream.focus() == into and mount.stream.room_at(hero.global_position) == into
		and arena.sector_version == epoch and arena.organica_block_mount == mount and mount.zone_node(from) == retained
		and camera_box == Vector4i(arena.camera.limit_left, arena.camera.limit_top, arena.camera.limit_right, arena.camera.limit_bottom),
		"CB35 4b : marche physique et changement de zone sans recharge de secteur ni saut caméra")
	t.check(arena.gates.all(func(g: SectorGate) -> bool:
		return arena._block_portal_kind(into, g.data) != &""),
		"CB35 4b : les anciens liens ordinaires ne sont plus des portes à bouton")
	if mount.model.room_definition(into).is_empty():
		t.check(mount.seen_corridors.has(into) and arena.hud.encounter_name == "Organica · Couloir",
			"CB35 4b : le corridor est découvert au passage réel, sans nouvelle salle persistée")
	else:
		t.check(TestArena._organica_room_id(arena.encounter) == into
			and arena.organica_chart_view().get("current") == into,
			"CB35 4b : l’arrivée à pied actualise la salle et sa mémoire")
