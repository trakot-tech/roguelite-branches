extends RefCounted

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")


func run(t: Node) -> void:
	await _impact_and_window(t)
	await _combo_without_rewards(t)


func _impact_and_window(t: Node) -> void:
	var world: Node2D = t._make_world()
	var dummy: TrainingDummy = t._spawn_dummy(world, 300.0)
	dummy.set_physics_process(false)
	var saved_effects: int = GameSettings.effects_mode
	GameSettings.effects_mode = GameSettings.EFFECTS_IDS.find("reduit")

	var accepted: bool = dummy.receive_hit(DamageInfo.make(7, &"test"), null)
	t.check(accepted and dummy._popups.size() == 1 and dummy._popups[0]["text"] == "7"
		and dummy.recent_damage() == 7, "Mannequin : chiffre exact et total disponibles dès l'impact en effets réduits")
	var before: Array[Vector2] = dummy.popup_positions()
	dummy._physics_process(TrainingDummy.POPUP_TIME * 0.5)
	var after: Array[Vector2] = dummy.popup_positions()
	t.check(before.size() == 1 and after.size() == 1 and after[0].y < before[0].y,
		"Mannequin : le chiffre monte en effets réduits")
	GameSettings.effects_mode = saved_effects

	var rejected: bool = not dummy.receive_hit(DamageInfo.make(0, &"test"), null)
	t.check(rejected and dummy._popups.size() == 1 and dummy.recent_damage() == 7,
		"Mannequin : un coup refusé ne produit ni chiffre ni dégâts cumulés")
	dummy._physics_process(TrainingDummy.POPUP_TIME)
	t.check(dummy.popup_positions().is_empty() and dummy.recent_damage() == 7,
		"Mannequin : le chiffre disparaît avant que le coup quitte la fenêtre")
	dummy.receive_hit(DamageInfo.make(13, &"test"), null)
	t.check(dummy.recent_damage() == 20, "Mannequin : la fenêtre additionne les deux impacts")
	dummy._physics_process(TrainingDummy.DPS_WINDOW - TrainingDummy.POPUP_TIME)
	t.check(dummy.recent_damage() == 13 and dummy.total_damage == 20,
		"Mannequin : seul le plus ancien impact sort de la fenêtre")
	dummy._physics_process(TrainingDummy.POPUP_TIME + 0.01)
	t.check(dummy.recent_damage() == 0 and dummy.total_damage == 20,
		"Mannequin : le total récent retombe à zéro sans effacer le cumul")
	await t._cleanup(world)


func _combo_without_rewards(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE)
	var dummy: TrainingDummy = t._spawn_dummy(world, 122.0)
	var kit := hero.kit as FaucheuseKit
	hero.facing = 1
	hero.mastery_active = true
	var profile_events: Array[StringName] = []
	hero.progress_stat.connect(func(stat: StringName) -> void: profile_events.append(stat))
	await t._frames(3)
	for step: int in 4:
		hero.intent.attack_pressed = true
		await t._frames(1)
		hero.intent.attack_pressed = false
		await t._frames(18)
	t.check(dummy.recent_damage() == FaucheuseKit.combo_total(),
		"Mannequin : les quatre coups de Moisson alimentent le total récent")
	t.check(hero.mastery.snapshot() == [0, 0, 0], "Mannequin : le combo ne crédite aucune piste de maîtrise")
	t.check(is_zero_approx(kit.soul_gauge().value) and not kit.soul_gauge().awakened,
		"Mannequin : le combo ne charge pas la jauge d'âmes")
	t.check(profile_events.is_empty(), "Mannequin : le combo n'émet aucune statistique de profil")
	await t._cleanup(world)
