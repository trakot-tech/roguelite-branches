extends RefCounted

const DUMMY := preload("res://scenes/enemies/training_dummy.tscn")
const REFUGE := preload("res://scenes/enemies/refuge_training_dummy.tscn")

func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var dummy: TrainingDummy = REFUGE.instantiate()
	dummy.position = Vector2(130, 320)
	world.add_child(dummy)
	var mirror: TrainingDummy = DUMMY.instantiate()
	mirror.position = Vector2(430, 320)
	world.add_child(mirror)
	await t._frames(3)
	var local: Array[int] = []
	var replica: Array[int] = []
	dummy.refuge_impact_presented.connect(func(serial: int) -> void: local.append(serial))
	mirror.refuge_impact_presented.connect(func(serial: int) -> void: replica.append(serial))
	mirror.apply_net_state(dummy.net_state())
	var bound := dummy.global_position
	var speed := Engine.time_scale
	var hp_before: int = dummy.health.hp
	var effects_before: int = GameSettings.effects_mode
	for index: int in range(7):
		GameSettings.effects_mode = 1 if index < 3 else 0
		var amount: int = [8, 9, 5, 5, 5, 5, 6][index]
		var info := DamageInfo.from_player(1, amount, &"sabreur_slash", Vector2(30, 0))
		if index == 6:
			info.tag = &"finisher"
		dummy.receive_hit(info, null)
		await t._frames(2)
		if index % 2 == 0:
			var packet := dummy.net_state()
			mirror.apply_net_state(packet)
			mirror.apply_net_state(packet)
	GameSettings.effects_mode = effects_before
	t.check(local == [1, 2, 3, 4, 5, 6, 7] and dummy.total_damage == 43 and hp_before - dummy.health.hp == 43,
		"CB17-04 · sept impacts acceptés, sept déclenchements audio locaux, 43 dégâts")
	t.check(replica == local and mirror.refuge_impact_feedback and mirror.health.hp == dummy.health.hp,
		"CB17-04 · snapshots groupés puis répétés : sept événements uniques et mêmes PV")
	t.check(dummy.global_position == bound and Engine.time_scale == speed and dummy.net_type() == &"dummy",
		"CB17-04 · recul uniquement visuel, ni vitesse globale ni nouveau type réseau")
	var late: TrainingDummy = DUMMY.instantiate()
	world.add_child(late)
	var stale: Array[int] = []
	late.refuge_impact_presented.connect(func(serial: int) -> void: stale.append(serial))
	late.apply_net_state(dummy.net_state())
	t.check(stale.is_empty() and not late._refuge_visual.is_empty(),
		"CB17-04 · arrivée tardive : pas de son du passé")
	t.check(dummy._refuge_visual.get("kind") == 2, "CB17-04 · accent spécifique au finisseur")
	var before_serial := dummy._refuge_serial
	dummy.health.grant_invulnerability(1.0)
	dummy.receive_hit(DamageInfo.from_player(1, 99, &"sabreur_slash"), null)
	t.check(dummy._refuge_serial == before_serial, "CB17-04 · un dégât refusé ne déclenche aucun impact")
	await t._cleanup(world)
	# Le lot peut se tester seul ; la traversée de toute la chaîne se teste dès que 01 est appliqué.
	if SabreurKit.combo_total() == 43:
		await _real_sabreur(t)


func _real_sabreur(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, preload("res://data/heroes/sabreur.tres"))
	var dummy: TrainingDummy = REFUGE.instantiate()
	dummy.position = Vector2(130, 320)
	world.add_child(dummy)
	var audio: Array[int] = []
	dummy.refuge_impact_presented.connect(func(serial: int) -> void: audio.append(serial))
	await t._frames(5)
	for _c: int in range(4):
		hero.intent.attack_pressed = true
		await t._frames(20)
	t.check(audio == [1, 2, 3, 4, 5, 6, 7] and dummy.total_damage == 43,
		"CB17-04 × 01 · quatre appuis du vrai Sabreur, sept impacts audio et 43 dégâts")
	await t._cleanup(world)
