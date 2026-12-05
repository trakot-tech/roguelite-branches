extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var guest: Hero = t._spawn_hero(world, MAGE, 400.0)
	guest.set_physics_process(false)
	guest.predicted = true
	var direction := Vector2(1.0, -1.0).normalized()
	var origin := hero.position + Vector2(0.0, MageKit.MUZZLE.y)
	var before_wall := origin + direction * 45.0
	var after_wall := origin + direction * 110.0
	var target: Grunt = GRUNT.instantiate()
	target.position = before_wall + Vector2(0.0, 12.0)
	target.max_hp = 200
	world.add_child(target)
	target.set_physics_process(false)
	var blocked: TrainingDummy = t._spawn_dummy(world, after_wall.x, after_wall.y + 18.0)
	var off_axis: TrainingDummy = t._spawn_dummy(world, 140.0)
	var wall := StaticBody2D.new()
	wall.position = hero.position + Vector2(53.0, -60.0)
	var shape := RectangleShape2D.new()
	shape.size = Vector2(8.0, 120.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	wall.add_child(collision)
	world.add_child(wall)
	await t._frames(5)

	t.check(hero.ultimate_id == &"pluie_d_etoiles" and hero.kit.supports_ultimate(hero.ultimate_id),
		"Mage : la Pluie d'étoiles reste disponible par défaut")
	hero.ultimate_id = &"rayon_bref_oriente"
	hero.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	var ready: Array = hero.movement_state()
	guest.ultimate_id = hero.ultimate_id
	guest.set_movement_state(ready)
	guest.intent.shoot = HeroIntent.encode_aim(direction)
	guest.predicting = true
	var predicted: bool = guest.try_ultimate()
	var predicted_effects: Array = guest.kit.net_state().get("fx", [])
	t.check(predicted and target.health.hp == 200 and predicted_effects.is_empty(),
		"Mage : la prédiction du Rayon simule seulement le verrou")
	guest.predicting = false

	hero.intent.shoot = HeroIntent.encode_aim(direction)
	t.check(hero.ultimate_id == &"rayon_bref_oriente" and hero.try_ultimate(),
		"Mage : le Rayon bref orienté se lance par son identifiant")
	t.check(target.health.hp == 116 and off_axis.total_damage == 0 and blocked.total_damage == 0
		and hero.ultimate_charge == 0.0,
		"Mage : le rayon vise en diagonale, s'arrête au mur et ne recharge pas la jauge")
	guest.apply_net_state(hero.net_state(), Callable())
	var effects: Array = guest.kit.net_state().get("fx", [])
	var effect: Dictionary = effects[0] if not effects.is_empty() else {}
	var end: Variant = effect.get("beam_end", null)
	var start: Variant = effect.get("pos", null)
	t.check(start is Vector2 and end is Vector2 and end.x < wall.position.x
		and end.x > before_wall.x and (end - start).normalized().is_equal_approx(hero.intent.shoot_dir()),
		"Mage : l'invité reçoit les extrémités du rayon résolu par l'hôte")

	hero.ultimate_cd.reset()
	hero.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	hero.ultimate_id = &"pluie_d_etoiles"
	t.check(hero.try_ultimate() and hero.kit.net_state().get("p", []).size() == MageKit.STAR_OFFSETS.size(),
		"Mage : l'ancien identifiant programme encore les étoiles")
	hero.kit.clear_pending()
	guest.kit.clear_pending()
	var host_pending: Array = hero.kit.net_state().get("p", [])
	var host_effects: Array = hero.kit.net_state().get("fx", [])
	var guest_effects: Array = guest.kit.net_state().get("fx", [])
	t.check(host_pending.is_empty() and host_effects.is_empty() and guest_effects.is_empty(),
		"Mage : le nettoyage de secteur retire explosions en attente et rayon répliqué")
	guest.kit.apply_net_state({"p": [], "fx": []})
	await t._frames(70)
	t.check(target.health.hp == 116 and blocked.total_damage == 0 and off_axis.total_damage == 0,
		"Mage : aucune explosion restante après nettoyage, ancien état réseau lisible")
	await t._cleanup(world)
