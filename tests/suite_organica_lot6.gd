extends RefCounted
## Lot 6 d'Organica : hostilité et premier cœur (HRT-02, préparation de HRT-01).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	_test_table(t)
	_test_progression(t)
	await _test_heart(t)


func _test_table(t: Node) -> void:
	var D := OrganicaHostility.DORMANCE
	var I := OrganicaHostility.IRRITATION
	var A := OrganicaHostility.AGRESSION
	var X := OrganicaHostility.AGONIE
	var expected: Dictionary = {
		3: [D, I, X, X],
		4: [D, I, A, X, X],
		5: [D, D, I, A, X, X],
	}
	for total: int in expected:
		var got: Array = []
		for destroyed: int in range(total + 1):
			got.append(OrganicaHostility.level(total, destroyed))
		t.check(got == expected[total], "HRT-02 · niveaux pour %d cœurs : %s" % [total, got])
	t.check(OrganicaHostility.monster_scale(A) == Vector2(1.25, 1.15)
		and OrganicaHostility.heart_scale(X) == Vector2(1.40, 1.25)
		and OrganicaHostility.monster_scale(&"inconnu") == Vector2.ONE,
		"HRT-02 · multiplicateurs par niveau, sans cumul")
	t.check(OrganicaHostility.cue(D, I) != "" and OrganicaHostility.cue(I, I) == ""
		and OrganicaHostility.cue(A, I) == "", "HRT-02 · annonce seulement quand l'hostilité monte")


## Détruit tous les cœurs d'une expédition, un par un, avec une contraction entre chaque.
func _test_progression(t: Node) -> void:
	# Une graine par nombre de cœurs (3, 4 et 5), plus la graine de référence.
	var chosen: Dictionary = {}
	for candidate: int in range(1, 200):
		var count: int = 0
		for room: Dictionary in OrganicaLayout.generate(candidate)["rooms"]:
			if room["heart"] != &"":
				count += 1
		if not chosen.has(count):
			chosen[count] = candidate
	var seeds: Array[int] = [51803]
	for count: int in [3, 4, 5]:
		if chosen.has(count):
			seeds.append(chosen[count])
	t.check(seeds.size() == 4, "HRT-02 · graines trouvées pour 3, 4 et 5 cœurs")
	for run_seed: int in seeds:
		var expedition := OrganicaState.begin(run_seed)
		if expedition == null:
			t.check(false, "HRT-02 · préparation de la graine %d" % run_seed)
			continue
		var total: int = expedition.heart_total()
		var plan: Dictionary = expedition.to_dict()["plan"]
		var hearts: Array[int] = []
		for room_id: int in range(plan["rooms"].size()):
			if plan["rooms"][room_id]["heart"] != &"":
				hearts.append(room_id)
		var levels: Array[StringName] = [expedition.hostility()]
		var dir := "user://organica_lot6_%d_%d" % [run_seed, Time.get_ticks_usec()]
		var steady: bool = expedition.final_room() == -1
		var refused_twice: bool = true
		for index: int in range(hearts.size()):
			var room_id: int = hearts[index]
			if expedition.announce_contraction(room_id).is_empty():
				steady = false
				break
			levels.append(expedition.hostility())
			# Le même cœur, ou un autre pendant la contraction, ne peut pas être détruit.
			refused_twice = refused_twice and expedition.announce_contraction(room_id).is_empty()
			if index + 1 < hearts.size():
				refused_twice = refused_twice and expedition.announce_contraction(hearts[index + 1]).is_empty()
				var spot := {0: {"room": room_id, "feet": OrganicaTerrain.ENTRY_FEET}}
				if not expedition.commit_contraction(dir, spot):
					steady = false
					break
				steady = steady and expedition.final_room() == -1
		var expected: Array[StringName] = []
		for destroyed: int in range(total + 1):
			expected.append(OrganicaHostility.level(total, destroyed))
		t.check(steady and levels == expected and refused_twice,
			"HRT-02 · graine %d (%d cœurs) : un niveau par cœur, sans saut ni double destruction" % [run_seed, total])
		var effects: Array[StringName] = expedition.active_consequences()
		t.check(effects.size() >= hearts.size() - 1 and effects.size() <= hearts.size() + 1,
			"HRT-01 · graine %d : une conséquence durable par cœur détruit (%s)" % [run_seed, effects])
		t.check(expedition.final_room() == hearts.back() and expedition.hostility() == OrganicaHostility.AGONIE,
			"HRT-02 · graine %d : le dernier cœur ouvre le combat final dans sa salle" % run_seed)
		var before_last: StringName = levels[levels.size() - 2] if levels.size() >= 2 else &""
		t.check(before_last == OrganicaHostility.AGONIE,
			"HRT-02 · graine %d : Agonie quand il ne reste qu'un cœur" % run_seed)
		SaveStore.clear(dir.path_join(OrganicaState.FILE))
		DirAccess.remove_absolute(dir)


func _test_heart(t: Node) -> void:
	var world: Node2D = t._make_world()
	var heart := OrganicaHeart.new()
	t.check(not heart.configure(&"inconnu", OrganicaHostility.DORMANCE)
		and not heart.configure(&"musculaire", &"rage"), "HRT-01 · refus d'un cœur ou d'un niveau inconnu")
	t.check(heart.configure(&"musculaire", OrganicaHostility.AGRESSION),
		"HRT-01 · cœur musculaire réglé sur l'Agression")
	heart.position = Vector2(320, 320)
	world.add_child(heart)
	heart.set_physics_process(false)
	var hero: Hero = t._spawn_hero(world, SABREUR, 330.0)
	hero.player_slot = 1
	heart.setup_team(1)
	await t._frames(3)
	heart.target = hero
	t.check(heart.health.max_hp == 750 and heart.sweep.damage == 14 and heart.shoots.damage == 11,
		"HRT-01 · PV et dégâts suivent l'hostilité (750 PV, 14 et 11)")
	t.check(heart.boss_title() == "Cœur musculaire" and heart.consequence() == &"effondrements"
		and heart.net_type() == &"organica_heart", "HRT-01 · nom, conséquence et type réseau du cœur")
	t.check(heart.choose_attack() == heart.sweep, "HRT-01 · contraction quand le héros est au contact")
	heart.start_attack(heart.sweep)
	var announced: bool = heart.phase == Enemy.Phase.WINDUP and not heart.telegraph_rects().is_empty()
	var hp_before: int = hero.health.hp
	heart._enter_active()
	hero.health.invulnerable_time = 0.0
	heart._active_process(0.0)
	t.check(announced and hp_before - hero.health.hp == 14,
		"HRT-01 · la contraction est annoncée puis touche une fois")
	heart._enter_recovery()
	hero.global_position.x = 520.0
	await t._frames(2)
	t.check(heart.choose_attack() == heart.shoots, "HRT-01 · ondes quand le héros est loin")
	await t._cleanup(world)
