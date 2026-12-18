extends RefCounted

const MAGE: HeroData = preload("res://data/heroes/mage.tres")

func run(t: Node) -> void:
	var pilot: bool = MageKit.pilot_p04
	var effects: int = GameSettings.effects_mode
	MageKit.pilot_p04 = false
	var four: Array = []
	for n: int in range(1, 5):
		var got := await _shots(t, "C".repeat(n))
		t.check(got.size() == [1, 2, 4, 6][n - 1], "CB17-02 · %d Carré : %d tirs" % [n, got.size()])
		if n == 4:
			four = got
	var tap := await _shots(t, "T")
	t.check(tap.is_empty(), "CB17-02 · Triangle bref seul ne tire pas")
	var hold := await _shots(t, "H")
	var combo := await _shots(t, "CCCT")
	t.check(hold.size() == 1 and hold[0][0] == &"mage_charged", "CB17-02 · Triangle maintenu tire une fois")
	t.check(combo.size() == 5 and not hold.is_empty() and combo.back() == hold[0],
		"CB17-02 · CCCT libère le même projectile chargé sans maintien")
	GameSettings.effects_mode = 1
	var pulse := await _nova(t)
	GameSettings.effects_mode = 0
	var pulse_off := await _nova(t)
	var off := await _shots(t, "CCCC")
	t.check(pulse == [1, 1, 0] and pulse_off == pulse and off == four,
		"CB17-02 · nova une fois devant/derrière dans 90 px, inchangée sans effets")
	GameSettings.effects_mode = effects
	MageKit.pilot_p04 = pilot


func _shots(t: Node, sequence: String) -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	await t._frames(5)
	var seen := {}
	var out: Array = []
	var watch := func() -> void:
		for child: Node in world.get_children():
			var shot := child as Projectile
			if shot == null or seen.has(shot.get_instance_id()):
				continue
			seen[shot.get_instance_id()] = true
			out.append([shot.info.ability_id, shot.info.amount, shot.radius, shot.velocity.length(), shot.lifetime])
	t.get_tree().physics_frame.connect(watch)
	await _inputs(t, hero, sequence)
	await t._frames(65)
	t.get_tree().physics_frame.disconnect(watch)
	await t._cleanup(world)
	return out


func _nova(t: Node) -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, MAGE)
	var counts := [0, 0, 0]
	for i: int in range(3):
		var dummy: TrainingDummy = t._spawn_dummy(world, [165.0, 35.0, 213.0][i])
		var target := i
		dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
			if info.ability_id == &"mage_nova":
				counts[target] += 1)
	await t._frames(5)
	await _inputs(t, hero, "CTT")
	await t._frames(50)
	await t._cleanup(world)
	return counts


func _inputs(t: Node, hero: Hero, sequence: String) -> void:
	for key: String in sequence:
		for _frame: int in range(65):
			if hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE and (key != "C" or hero.primary_cd.is_ready()):
				break
			await t.get_tree().physics_frame
		hero.intent.attack_pressed = key == "C"
		hero.intent.attack_held = key == "C"
		hero.intent.heavy_pressed = key != "C"
		hero.intent.heavy_held = key != "C"
		await t._frames(42 if key == "H" else 1)
		hero.intent.attack_held = false
		hero.intent.heavy_held = false
		await t._frames(1)
