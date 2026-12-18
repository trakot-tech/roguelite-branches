extends RefCounted
## Contrat atlas, télégraphe et ancrage. Le rendu pixel relève de la scène de capture.


const BASE_BODIES := {&"parasite": Vector2(16, 10), &"oeil": Vector2(16, 16),
	&"gardien": Vector2(24, 30), &"sangsue": Vector2(20, 10), &"anticorps": Vector2(14, 16),
	&"gueule": Vector2(22, 18), &"assimile": Vector2(16, 24), &"genitrice": Vector2(28, 20),
	&"tisseur": Vector2(14, 14), &"devoreur": Vector2(22, 18)}


func run(t: Node) -> void:
	var all_shapes := true
	var all_replicas := true
	var shield_not_inferred := false
	var all_assets := true
	var loaded := 0
	var old_enabled := SpriteArt.enabled
	var factory := NetSync.new()
	for kind: StringName in OrganicaBestiary.SPECIES:
		var bodies: Array[Vector2] = []
		var shapes: Array[Vector2] = []
		var offsets: Array[Vector2] = []
		for rank: int in [OrganicaBestiary.ORIGINEL, OrganicaBestiary.MUTE, OrganicaBestiary.ABOMINATION]:
			var host := OrganicaPopulation.create(kind, rank, OrganicaHostility.DORMANCE)
			t.add_child(host)
			host.set_physics_process(false)
			var box := host.get_node("CollisionShape2D") as CollisionShape2D
			bodies.append(host.body_size)
			shapes.append((box.shape as RectangleShape2D).size)
			offsets.append(box.position)
			all_shapes = all_shapes and host._visual_size() == Vector2.ONE
			var snapshot := host.net_state()
			var guest := factory._create_entity(host.net_type()) as OrganicaBeast
			if guest == null:
				all_replicas = false
			else:
				t.add_child(guest)
				guest.set_physics_process(false)
				guest.apply_net_state(snapshot)
				all_replicas = all_replicas and guest.stage == rank and guest.health.hp == host.health.hp \
					and guest.body_size == host.body_size and guest.facing == host.facing \
					and not snapshot.has("atlas") and not snapshot.has("kind")
				if kind == &"anticorps" and rank == OrganicaBestiary.MUTE:
					shield_not_inferred = ((host as OrganicaAntibody).shield_up
						and not (guest as OrganicaAntibody).shield_up)
				if rank == OrganicaBestiary.ORIGINEL:
					SpriteArt.enabled = true
					var actual := host._visual_atlas()
					var guest_art := guest._visual_atlas()
					var path := "res://art/enemies/organica/%s.png" % kind
					var expected := ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path) else null
					var should_render := expected != null and expected.get_size() == Vector2(512, 192)
					if actual != null:
						loaded += 1
					all_assets = all_assets and actual == guest_art \
						and ((should_render and actual == expected) or (not should_render and actual == null))
					SpriteArt.enabled = false
					all_assets = all_assets and host._visual_atlas() == null and guest._visual_atlas() == null
					SpriteArt.enabled = old_enabled
				guest.queue_free()
			host.queue_free()
		var body: Vector2 = BASE_BODIES[kind]
		all_shapes = (all_shapes and bodies == [body, body, body]
			and shapes[0] == Vector2(body.x - 2.0, body.y) and shapes[0] == shapes[1] and shapes[1] == shapes[2]
			and offsets[0] == Vector2(0, -body.y * 0.5) and offsets[0] == offsets[1] and offsets[1] == offsets[2])
	factory.free()
	t.check(all_shapes, "CB44 : 10 espèces × 3 stades, taille et appui du vrai collider inchangés")
	t.check(all_replicas, "CB44 : la vraie fabrique réseau transmet le stade sans nouveau champ pour l'art")
	t.check(shield_not_inferred, "CB44 : le rang Muté reçu ne prétend pas répliquer un bouclier actif")
	t.check(all_assets, "CB44 : hôte/invité choisissent la même planche ou le même repli; rendu OFF (%d planches)" % loaded)

	var exact_clips := true
	for rank: int in range(3):
		for moving: bool in [false, true]:
			var fps := 8.0 if moving else 4.0
			for i: int in range(4):
				var frame := OrganicaBeast._visual_source(rank, moving, (i + 0.125) / fps)
				exact_clips = exact_clips and frame == Rect2(64.0 * (i + (4 if moving else 0)), rank * 64.0, 64.0, 64.0)
	t.check(exact_clips, "CB44 : les 24 cases sont exactes (4 repos, 4 marche, 3 stades)")
	var normal := OrganicaBeast._visual_dest(Vector2.ONE, false)
	var reversed := OrganicaBeast._visual_dest(Vector2.ONE, true)
	var juvenile := OrganicaBeast._visual_dest(Vector2.ONE * 0.64, false)
	t.check(normal == Rect2(-32, -58, 64, 64) and reversed == Rect2(-32, -58, -64, 64)
		and juvenile.position.is_equal_approx(normal.position * 0.64) and juvenile.size.is_equal_approx(normal.size * 0.64),
		"CB44 : natif 1×, retournement centré, pivot (32,58) et destination du petit Parasite")

	var juvenile_beast := OrganicaCrawler.new()
	juvenile_beast.body_size = Vector2(10, 7) # dimensions canoniques établies par la division
	t.check(juvenile_beast._visual_size().is_equal_approx(Vector2.ONE * 0.64),
		"CB44 : la vraie classe Parasite dérive le petit rendu de son corps 10×7, sans changer l'adulte")
	juvenile_beast.free()
	var cached := OrganicaBeast._visual_textures
	var fixture := OrganicaCrawler.new()
	SpriteArt.enabled = true
	var wrong_image := Image.create_empty(512, 128, false, Image.FORMAT_RGBA8)
	OrganicaBeast._visual_textures = {&"parasite": ImageTexture.create_from_image(wrong_image)}
	t.check(fixture._visual_atlas() == null, "CB44 : une planche de mauvaises dimensions déclenche le repli")
	OrganicaBeast._visual_textures = cached
	SpriteArt.enabled = old_enabled
	fixture.free()

	var calls := [&"gardien_coup", &"rampant_bond", &"oeil_rayon", &"gueule_langue", &"sangsue_trait", &"sangsue_zone"]
	var all_major := true
	for id: StringName in calls:
		all_major = all_major and OrganicaBeast._visual_big_attack(id)
	t.check(all_major and not OrganicaBeast._visual_big_attack(&"anticorps_frappe")
		and not OrganicaBeast._visual_big_attack(&"rampant_morsure") and not OrganicaBeast._visual_big_attack(&""),
		"CB44 : liste des grosses attaques, pas d'accent sur une attaque ordinaire")

	await _guardian(t)
	SpriteArt.enabled = old_enabled


func _guardian(t: Node) -> void:
	var guardian := OrganicaPopulation.create(&"gardien", OrganicaBestiary.ABOMINATION,
		OrganicaHostility.DORMANCE) as OrganicaGuardian
	guardian.position = Vector2(300, 180)
	t.add_child(guardian)
	guardian.set_physics_process(false)
	var ground := StaticBody2D.new()
	ground.collision_layer = Combat.WORLD_MASK
	ground.collision_mask = 0
	ground.position = Vector2(300, 206)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(112, 12)
	var solid := CollisionShape2D.new()
	solid.shape = shape
	ground.add_child(solid)
	t.add_child(ground)
	var tree := t.get_tree()
	await tree.physics_frame
	await tree.physics_frame
	var contact := guardian.move_and_collide(Vector2(0, 42))
	t.check(contact != null and contact.get_collider() == ground and absf(guardian.global_position.y - 200.0) < 1.0,
		"CB44 : les pieds du vrai Gardien se posent sur le corps physique à y=200")
	guardian.phase = Enemy.Phase.WINDUP
	guardian.current = guardian.slam
	guardian.facing = 1
	SpriteArt.enabled = false
	var right := guardian.telegraph_rects()
	SpriteArt.enabled = true
	var with_art := guardian.telegraph_rects()
	guardian.facing = -1
	var left := guardian.telegraph_rects()
	var center := guardian.global_position.x
	t.check(right.size() == 2 and left.size() == 2 and with_art == right and right[0].size == Vector2(30, 22)
		and left[0] == right[1] and left[1] == right[0]
		and is_equal_approx(right[0].position.x + right[1].end.x, 2.0 * center),
		"CB44 : la vraie annonce du Gardien Abomination entoure ses pieds, avec ou sans atlas")
	guardian.queue_free()
	ground.queue_free()
