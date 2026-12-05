extends RefCounted

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 250.0)
	var back: TrainingDummy = t._spawn_dummy(world, 285.0)
	var distant: TrainingDummy = t._spawn_dummy(world, 95.0)
	var above: TrainingDummy = t._spawn_dummy(world, 160.0, hero.position.y - 36.0)
	var target: Grunt = GRUNT.instantiate()
	target.position = hero.position + Vector2(-110.0, 0.0)
	target.max_hp = 200
	var second_shape := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(8.0, 10.0)
	second_shape.shape = shape
	second_shape.position = Vector2(4.0, -13.0)
	target.add_child(second_shape)
	world.add_child(target)
	target.set_physics_process(false)
	var hits: Array[DamageInfo] = []
	target.damaged.connect(func(info: DamageInfo) -> void: hits.append(info))
	await t._frames(5)

	t.check(hero.ultimate_id == &"tempete_de_lames" and hero.kit.supports_ultimate(hero.ultimate_id),
		"Sabreur : la Tempête reste disponible par défaut")
	hero.ultimate_id = &"coupe_de_precision"
	hero.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	hero.intent.move = -1.0
	var before: Array = hero.movement_state()
	t.check(hero.ultimate_id == &"coupe_de_precision" and hero.try_ultimate(),
		"Sabreur : la Coupe de précision se lance par son identifiant")
	t.check(hits.size() == 1 and target.health.hp == 122 and hero.ultimate_charge == 0.0,
		"Sabreur : une seule touche à 110 px malgré deux formes, sans crédit de jauge")
	t.check(back.total_damage == 0 and distant.total_damage == 0 and above.total_damage == 0,
		"Sabreur : la Coupe épargne l'arrière, le hors-portée et le hors-axe")
	t.check(target.phase == Enemy.Phase.STAGGER and is_equal_approx(target.phase_time, 0.45),
		"Sabreur : la Coupe brise l'équilibre du fantassin pour 0,45 s")
	_check_guest_precision(t, world, before, hero.net_state())

	var after: Array = hero.movement_state()
	hero.predicted = true
	hero.predicting = true
	hero.replaying = true
	for i: int in 2:
		hero.set_movement_state(before)
		t.check(hero.try_ultimate() and hero.state == Hero.State.LOCKED,
			"Sabreur : le rejeu de la Coupe conserve le verrou")
	hero.replaying = false
	hero.predicting = false
	hero.set_movement_state(after)
	hero.predicted = false
	hero.intent.move = 0.0
	t.check(hits.size() == 1 and target.health.hp == 122,
		"Sabreur : deux rejeux de l'appui ne reproduisent pas l'impact")

	target.set_physics_process(true)
	await t._frames(25)
	t.check(target.phase == Enemy.Phase.STAGGER, "Sabreur : contrôle encore actif à 0,40 s")
	await t._frames(5)
	t.check(target.phase != Enemy.Phase.STAGGER and hits.size() == 1,
		"Sabreur : contrôle terminé vers 0,48 s, sans seconde touche")
	await t._cleanup(world)


func _check_guest_precision(t: Node, world: Node2D, ready: Array, confirmed: Dictionary) -> void:
	var guest: Hero = t._spawn_hero(world, SABREUR, 400.0)
	guest.predicted = true
	guest.ultimate_id = &"coupe_de_precision"
	guest.predicting = true
	guest.replaying = true
	t.check(not guest.try_ultimate(), "Sabreur invité : le rejeu sous le seuil ne lance pas la Coupe")
	guest.replaying = false
	guest.predicting = false
	guest.kit.parry_fx(false)
	var legacy := confirmed.duplicate()
	legacy["k"] = {"fx": [{"rect": Rect2(), "t": 0.2}]}
	guest.apply_net_state(legacy, Callable())
	t.check(guest.kit.net_state()["fx"].size() == 1,
		"Sabreur invité : un ancien instantané préserve les effets locaux")
	guest.apply_net_state(confirmed, Callable())
	var effects: Array = guest.kit.net_state()["fx"]
	t.check(effects.size() == 2 and effects[0].has("spark") and effects[1].has("precision_activation"),
		"Sabreur invité : la Coupe confirmée s'ajoute même si le rejeu l'a omise")
	guest.apply_net_state(confirmed, Callable())
	t.check(guest.kit.net_state()["fx"].size() == 2,
		"Sabreur invité : deux instantanés de la même activation donnent une seule Coupe")
	guest.kit.tick(guest, 1.0)
	guest.apply_net_state(confirmed, Callable())
	t.check(guest.kit.net_state()["fx"].is_empty(),
		"Sabreur invité : un instantané répété ne rallume pas la Coupe après expiration")

	var ready_guest: Hero = t._spawn_hero(world, SABREUR, 450.0)
	ready_guest.predicted = true
	ready_guest.ultimate_id = &"coupe_de_precision"
	ready_guest.set_movement_state(ready)
	ready_guest.predicting = true
	t.check(ready_guest.try_ultimate() and ready_guest.state == Hero.State.LOCKED
		and ready_guest.kit.net_state()["fx"].is_empty(),
		"Sabreur invité : une prédiction réussie applique le verrou sans dessiner la Coupe")
	ready_guest.predicting = false
	ready_guest.apply_net_state(confirmed, Callable())
	t.check(ready_guest.kit.net_state()["fx"].size() == 1,
		"Sabreur invité : la confirmation affiche une seule Coupe après une prédiction réussie")
	guest.queue_free()
	ready_guest.queue_free()
