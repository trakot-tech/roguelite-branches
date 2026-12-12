extends RefCounted
## Banc moteur d'une seule autorité, sans serveur ni paquet réseau.

func run(t: Node) -> void:
	var model := OrganicaState.begin(3833239174)
	var entry := model.entry_room()
	var other := 1 if entry == 0 else 0
	var bench := OrganicaHostRoomBench.new()
	t.add_child(bench)
	t.check(not bench.install_pair(model, entry, other) and bench.get_child_count() == 0,
		"Banc Organica : aucune salle sans l'autorisation explicite de l'essai")
	var installed := bench.install_pair(model, entry, other, true)
	t.check(installed, "Banc Organica : deux vraies salles chargées sous une seule autorité")
	if not installed:
		bench.queue_free()
		await t._frames(1)
		return
	var a := bench.room_at(entry)
	var b := bench.room_at(other)
	t.check(a.context != b.context and a.context.level != b.context.level
		and a.context.actors != b.context.actors and a.context.gates.size() > 0 and b.context.gates.size() > 0
		and a.hero.is_multiplayer_authority() and b.hero.is_multiplayer_authority()
		and a.view.world_2d.space != b.view.world_2d.space,
		"Banc Organica : contextes, portes et espaces physiques distincts, même autorité")

	# Coordonnées volontairement hostiles au ciblage par groupe global :
	# chaque héros étranger est plus proche du monstre que son propre héros.
	a.beast.position = Vector2(150, 100)
	b.beast.position = Vector2(280, 100)
	a.hero.position = b.beast.position
	b.hero.position = a.beast.position
	await t._frames(3)
	t.check(a.beast.global_position.distance_to(b.hero.global_position) < a.beast.global_position.distance_to(a.hero.global_position)
		and b.beast.global_position.distance_to(a.hero.global_position) < b.beast.global_position.distance_to(b.hero.global_position)
		and a.beast.target == a.hero and b.beast.target == b.hero,
		"Banc Organica : le ciblage réel de chaque monstre ignore le héros étranger pourtant plus proche")

	_check_nearby_callbacks(t, a, b)

	var mark := OrganicaHostRoomBench.add_test_solid(a.context.level, Rect2(750, 90, 20, 20), false)
	await t._frames(2)
	var query := PhysicsRayQueryParameters2D.create(Vector2(740, 100), Vector2(780, 100), Combat.WORLD_MASK)
	var hit_a := a.view.world_2d.direct_space_state.intersect_ray(query)
	var hit_b := b.view.world_2d.direct_space_state.intersect_ray(query)
	t.check(hit_a.get("collider") == mark and hit_b.is_empty()
		and _ground_in_context(a.context) and _ground_in_context(b.context),
		"Banc Organica : sols réels dans les deux salles, collision témoin visible dans une seule")

	var a_hero: WeakRef = weakref(a.hero)
	var a_actors: WeakRef = weakref(a.context.actors)
	var first_gate: WeakRef = weakref(a.context.gates[0])
	var local_b: Node2D = b.context.actors
	var clock_before: float = b.beast._clock
	var removed := bench.unmount(entry)
	await t._frames(4)
	t.check(removed and bench.room_at(entry) == null and a_hero.get_ref() == null
		and a_actors.get_ref() == null and first_gate.get_ref() == null
		and bench.room_at(other) == b and local_b.is_inside_tree() and b.hero.is_inside_tree()
		and b.beast._clock > clock_before and b.beast.target == b.hero and _ground_in_context(b.context),
		"Banc Organica : démonter une salle libère ses nœuds, l’autre continue sa physique et son ciblage")
	bench.queue_free()
	await t._frames(1)


func _check_nearby_callbacks(t: Node, a: OrganicaHostRoomBench.MountedRoom,
		b: OrganicaHostRoomBench.MountedRoom) -> void:
	var local := OrganicaPopulation.create(&"anticorps", OrganicaBestiary.ORIGINEL, OrganicaHostility.DORMANCE, 99)
	a.context.actors.add_child(local)
	var h_scene: PackedScene = preload("res://scenes/heroes/hero.tscn")
	var near := h_scene.instantiate() as Hero
	near.use_device_input = false
	a.context.actors.add_child(near)
	var a_hero_pos := a.hero.position
	var b_hero_pos := b.hero.position
	var a_beast_pos := a.beast.position
	var b_beast_pos := b.beast.position
	var a_species := a.beast.species
	var b_species := b.beast.species
	var at := Vector2(740, 100)
	a.beast.position = at
	b.beast.position = at + Vector2(3, 0)
	local.position = at + Vector2(15, 0)
	a.beast.species = &"loup"
	b.beast.species = &"rat_geant"
	local.species = &"rat_geant"
	t.check(a.beast._find_prey() == local, "Banc Organica : la proie locale reste choisie face à une étrangère plus proche")

	a.beast.target = a.hero
	b.beast.target = a.hero  # témoin volontaire : même cible mais mauvais espace
	b.beast.phase = Enemy.Phase.WINDUP
	local.target = a.hero
	local.phase = Enemy.Phase.ACTIVE
	t.check(a.beast._active_ally() == local and b.beast._active_ally() == null,
		"Banc Organica : l’allié qui attaque est cherché dans le bon espace")

	a.hero.position = at
	b.hero.position = at + Vector2(24, 0)
	near.position = at + Vector2(150, 0)
	var ignored := not a.beast._near_other_hero(a.hero, 1.0, 24.0)
	near.position = b.hero.position
	t.check(ignored and a.beast._near_other_hero(a.hero, 1.0, 24.0),
		"Banc Organica : la tenaille ne tient compte que de l’autre héros du même espace")

	b.beast.add_to_group(&"servants")
	local.add_to_group(&"servants")
	var local_hp := local.health.hp
	var foreign_hp := b.beast.health.hp
	a.beast.current = AttackSpec.make(&"banc_serviteur", &"melee", 0.0, 0.1, 0.0, 3)
	a.beast.hit_heroes_in(Rect2(at - Vector2(4, 25), Vector2(44, 27)))
	t.check(local.health.hp < local_hp and b.beast.health.hp == foreign_hp,
		"Banc Organica : le même coup ne touche pas un serviteur qui est dans l’autre espace")
	b.beast.remove_from_group(&"servants")

	var maw := OrganicaPopulation.create(&"gueule", OrganicaBestiary.MUTE, OrganicaHostility.DORMANCE, 100) as OrganicaMaw
	maw.position = at
	a.context.actors.add_child(maw)
	maw.facing = 1
	maw.current = maw.tongue
	a.hero.position = at + Vector2(28, 0)
	b.hero.position = a.hero.position
	a.hero.velocity = Vector2.ZERO
	b.hero.velocity = Vector2.ZERO
	a.hero.health.grant_invulnerability(1.0)
	b.hero.health.grant_invulnerability(1.0)
	maw._active_process(0.0)
	t.check(a.hero.velocity.x < 0.0 and b.hero.velocity.x == 0.0,
		"Banc Organica : la Gueule tire le héros local, jamais son homologue distant")

	a.hero.position = a_hero_pos
	b.hero.position = b_hero_pos
	a.hero.velocity = Vector2.ZERO
	b.hero.velocity = Vector2.ZERO
	a.beast.position = a_beast_pos
	b.beast.position = b_beast_pos
	a.beast.species = a_species
	b.beast.species = b_species
	a.beast.current = null
	b.beast.phase = Enemy.Phase.IDLE
	for actor: Node in [near, maw, local]:
		actor.get_parent().remove_child(actor)
		actor.queue_free()


func _ground_in_context(context: ArenaRoomContext) -> bool:
	var feet: Vector2 = context.definition["entries"]["arrival"]
	var ray := PhysicsRayQueryParameters2D.create(feet - Vector2(0, 8), feet + Vector2(0, 24),
		Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	var hit := context.level.get_world_2d().direct_space_state.intersect_ray(ray)
	var collider: Variant = hit.get("collider")
	return collider is StaticBody2D and collider.get_parent() == context.level
