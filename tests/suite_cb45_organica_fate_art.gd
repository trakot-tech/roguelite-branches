extends RefCounted

const Art := preload("res://scripts/visual/organica_fate_art.gd")


func run(t: Node) -> void:
	var old_graphics := SpriteArt.enabled
	var old_cache := Art._sheets
	var actual_count := 0
	Art._sheets = {}
	SpriteArt.enabled = true
	for key: StringName in OrganicaBestiary.SPECIES:
		if Art.texture(key, OrganicaBestiary.MUTE) != null:
			actual_count += 1
	var assets_installed := ResourceLoader.exists("res://art/enemies/organica/parasite.png")
	t.check(actual_count == (10 if assets_installed else 0),
		"CB45 : dix planches réelles après CB44 ou repli avant ce lot")
	var atlas := ImageTexture.create_from_image(Image.create_empty(512, 192, false, Image.FORMAT_RGBA8))
	Art._sheets = {&"parasite": atlas}
	SpriteArt.enabled = true
	t.check(Art.texture(&"rampant", 2) == atlas and Art.texture(&"parasite", 2) == atlas
		and Art.frame(2, 0) == Rect2(0, 128, 64, 64) and Art.texture(&"rampant", -1) == null
		and Art.texture(&"rampant", 3) == null and Art.texture(&"unknown", 1) == null,
		"CB45 : même planche et rang réel, repli sans identité d'Organica certaine")
	var flat := Art.destination(Vector2(1.0, 0.45), false)
	t.check((flat.position + Vector2(32, 58) * Vector2(1.0, 0.45)).is_zero_approx()
		and Art.destination(Vector2.ONE, true) == Rect2(-32, -58, -64, 64),
		"CB45 : corps aplati et spectre retourné restent ancrés aux pieds")
	SpriteArt.enabled = false
	t.check(Art.texture(&"rampant", 0) == null, "CB45 : OFF conserve le dessin antérieur")
	SpriteArt.enabled = true

	var registry := OrganicaBestiary.new()
	var old_corpses := Servant.corpses.duplicate()
	Servant.clear_corpses()
	var world := Node2D.new()
	t.add_child(world)
	var victims: Array[OrganicaBeast] = []
	for i: int in 3:
		var id := registry.spawn(&"parasite", 0)
		var stage := registry.record(id, OrganicaBestiary.ABOMINATION_AT, OrganicaHostility.AGRESSION)
		var prey := OrganicaPopulation.create(&"parasite", stage, OrganicaHostility.AGRESSION, id)
		prey.position = Vector2(100.0 + 300.0 * i, 200.0)
		prey.registry = registry
		world.add_child(prey)
		prey.set_physics_process(false)
		prey.defeated.connect(func(enemy: Enemy) -> void:
			registry.kill(id)
			Servant.register_corpse(enemy))
		prey._die()
		victims.append(prey)
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	var bodies: Array[OrganicaCorpse] = []
	for child: Node in world.get_children():
		if child is OrganicaCorpse:
			child.set_process(false)
			bodies.append(child)
	bodies.sort_custom(func(a: OrganicaCorpse, b: OrganicaCorpse) -> bool: return a.position.x < b.position.x)
	t.check(bodies.size() == 3, "CB45 : une vraie mort crée un corps une fois, même avec atlas")
	if bodies.size() == 3:
		var eaten := bodies[0]
		var raised := bodies[1]
		var elapsed := bodies[2]
		var corpse_node: Node = eaten
		t.check(not (corpse_node is CollisionObject2D), "CB45 : marqueur de mort sans collision")
		t.check(Art.texture(eaten.species, eaten.stage) == atlas and eaten.stage == OrganicaBestiary.ABOMINATION
			and eaten.consume() and not eaten.consume() and registry.fate(eaten.monster_id) == OrganicaBestiary.EATEN
			and Servant.take_corpse(eaten.global_position, 20.0).is_empty(),
			"CB45 : repas réel une seule fois, plus de relève et destin devoré")
		await t.get_tree().process_frame
		var traces := world.get_children().filter(func(node: Node) -> bool:
			return String(node.name).begins_with("OrganicaMealTrace"))
		t.check(traces.size() == (1 if GameSettings.effects_scale() > 0 else 0)
			and traces.all(func(n: Node) -> bool: return not n is CollisionObject2D),
			"CB45 : unique trace du repas réussi, purement visuelle")
		var mark := Servant.take_corpse(raised.global_position, 20.0)
		var servant := Servant.new()
		if not mark.is_empty():
			servant.configure(mark, 1)
		world.add_child(servant)
		servant.set_physics_process(false)
		var packet := servant.net_state()
		var replica := Servant.new()
		world.add_child(replica)
		replica.set_physics_process(false)
		replica.apply_net_state(packet)
		t.check(not mark.is_empty() and not raised.consume() and registry.fate(raised.monster_id) == OrganicaBestiary.SERVANT
			and Art.texture(servant.species, servant.organica_stage) == atlas
			and Art.texture(replica.species, replica.organica_stage) == null
			and not packet.has("species") and not packet.has("stage"),
			"CB45 : relève unique et spectre fidèle local, aucune identité inventée chez l'invité")
		t.check(OrganicaCorpse.LIFE == 8.0 and elapsed.age(elapsed._left - 0.01) and not elapsed.age(0.02)
			and Servant.take_corpse(elapsed.global_position, 20.0).is_empty(),
			"CB45 : à l'expiration d'origine le corps et sa disponibilité disparaissent")
	world.queue_free()
	Servant.corpses.assign(old_corpses)
	Art._sheets = old_cache
	SpriteArt.enabled = old_graphics
