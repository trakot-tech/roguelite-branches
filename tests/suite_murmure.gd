extends RefCounted

const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const HERO: StringName = &"faucheuse"


func run(t: Node) -> void:
	_check_purchase(t)
	_check_legacy(t)
	_check_common_weapons(t)
	await _check_combat(t)


func _check_purchase(t: Node) -> void:
	var book := ProgressBook.fresh()
	t.check(ProgressDefs.WEAPON_NAMES[HERO] == "Murmure" and ProgressBook.hero(book, HERO)["weapon"] == 0,
		"Murmure : arme de départ au rang I")
	for rank: int in range(1, 4):
		var cost: int = [0, 20, 50, 100][rank]
		book["essence"] = cost - 1
		t.check(ProgressBook.weapon_cost(book, HERO) == cost and not ProgressBook.upgrade_weapon(book, HERO)
			and ProgressBook.hero(book, HERO)["weapon"] == rank - 1 and book["essence"] == cost - 1,
			"Murmure : rang %d refusé si l'essence manque" % (rank + 1))
		book["essence"] = cost
		t.check(ProgressBook.upgrade_weapon(book, HERO) and book["essence"] == 0
			and ProgressBook.hero(book, HERO)["weapon"] == rank, "Murmure : achat du rang %d" % (rank + 1))
	book["essence"] = 100
	t.check(ProgressBook.weapon_cost(book, HERO) == -1 and not ProgressBook.upgrade_weapon(book, HERO)
		and book["essence"] == 100, "Murmure : rang IV maximal")
	var profile := PlayerProfile.new()
	profile.progress = book
	var reloaded := PlayerProfile.from_dict(profile.to_dict())
	t.check(ProgressBook.combat_summary(reloaded.progress, HERO)["weapon"] == 3, "Murmure : rang IV conservé dans le profil")


func _check_legacy(t: Node) -> void:
	var old := PlayerProfile.from_dict({"version": 1, "techniques": []})
	var old_book := ProgressBook.sanitize({"essence": 20, "heroes": {"faucheuse": {"xp": 100}, "mage": {"weapon": 2}}})
	t.check(ProgressBook.hero(old.progress, HERO)["weapon"] == 0
		and ProgressBook.hero(old_book, HERO)["weapon"] == 0 and ProgressBook.hero(old_book, HERO)["xp"] == 100
		and ProgressBook.hero(old_book, &"mage")["weapon"] == 2 and old_book["essence"] == 20,
		"Murmure : profil ancien et carnet sans champ arme compatibles")
	var summaries := NetSync.sanitize_summaries({"faucheuse": {"weapon": 99}})
	var legacy := NetSync.sanitize_summaries({"faucheuse": {}})
	t.check(summaries[HERO]["weapon"] == 3 and legacy[HERO]["weapon"] == 0,
		"Murmure : l'hôte borne le rang et accepte un résumé ancien")


func _check_common_weapons(t: Node) -> void:
	for id: StringName in [&"sabreur", &"mage"]:
		var stages := ProgressDefs.weapon_stages(id)
		for rank: int in range(4):
			var stats := HeroStats.compute(id, {"weapon": rank}, ProgressDefs.upgrades_of(HERO))
			t.check(stages[rank]["cost"] == [0, 20, 50, 100][rank] and is_equal_approx(stats[&"power"], 0.05 * rank)
				and is_equal_approx(stats[&"guard_power"], 0.30 if rank >= 2 else 0.0)
				and is_equal_approx(stats[&"crit"], 0.08 if rank == 3 else 0.0),
				"Murmure : stade %d de %s inchangé, améliorations de Faucheuse ignorées" % [rank + 1, id])
		var root: StringName = &"maitrise_katana" if id == &"sabreur" else &"maitrise_grimoire"
		var permanent := HeroStats.compute(id, {"weapon": 3, "nodes": [root]})
		t.check(is_equal_approx(permanent[&"power"], 0.20) and HeroStats.PERMANENT_POWER_CAP == 0.20,
			"Murmure : puissance permanente plafonnée à 20 %% pour %s" % id)


func _check_combat(t: Node) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, FAUCHEUSE, 100.0)
	var dummy: TrainingDummy = t._spawn_dummy(world, 122.0)
	hero.facing = 1
	await t._frames(3)
	var kit := hero.kit as FaucheuseKit
	var gauge := kit.soul_gauge()
	for rank: int in range(4):
		hero.progress_summary = {"weapon": rank}
		hero.refresh_stats()
		var damage: float = [1.0, 1.10, 1.20, 1.35][rank]
		var reach: float = [1.0, 1.05, 1.10, 1.15][rank]
		var size := Vector2(100, 20)
		t.check(kit._d(hero, 10.0) == roundi(88.0 * damage) and is_zero_approx(hero.stats[&"power"])
			and kit._reach(hero, size).is_equal_approx(Vector2(100.0 * reach, 20)),
			"Murmure : bonus de combat du rang %d à zéro âme" % (rank + 1))
		t.check(not gauge.awakened and is_zero_approx(gauge.value), "Murmure : le rang %d ne déclenche pas l'Éveil" % (rank + 1))
		gauge.add(100.0)
		t.check(gauge.awakened and hero.weapon_stage() == rank and kit._d(hero, 10.0) == roundi(88.0 * damage * 1.30)
			and kit._reach(hero, size).is_equal_approx(Vector2(125.0 * reach, 20)),
			"Murmure : le rang %d se combine avec l'Éveil" % (rank + 1))
		gauge.reset()
	hero.intent.attack_pressed = true
	await t._frames(2)
	hero.intent.attack_pressed = false
	t.check(dummy.total_damage == 12, "Murmure : la Moisson au rang IV inflige 12 dégâts à zéro âme")
	_check_upgrades(t, hero)
	await t._cleanup(world)


func _check_upgrades(t: Node, hero: Hero) -> void:
	var pool := ProgressDefs.upgrades_of(HERO)
	var expected := {&"power": 0.15, &"attack_speed": 0.20, &"cooldowns": -0.10,
		&"dodge_reach": 0.20, &"guard_cd": -0.15, &"frost_chance": 0.25}
	t.check(pool.size() == 6 and not hero.add_run_upgrade(&"lame_aceree"), "Murmure : six offres propres à la Faucheuse")
	for id: StringName in pool:
		t.check(hero.add_run_upgrade(id) and not hero.add_run_upgrade(id), "Murmure : amélioration %s prenable une seule fois" % id)
	for stat: StringName in HeroStats.CAPS:
		t.check(is_equal_approx(hero.stats[stat], float(expected.get(stat, 0.0))),
			"Murmure : effet cumulé des améliorations sur %s" % stat)
