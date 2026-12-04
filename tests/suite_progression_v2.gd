extends RefCounted
## V2.5 (progression) : carnet permanent, talents, voies et défis, arme, améliorations d'expédition, effets en combat,
## sauvegarde du profil, résumés réseau revalidés, écran du refuge.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")

var t: Node
var world: Node2D
var h: Hero


func run(runner: Node) -> void:
	t = runner
	_check_levels()
	_check_tree()
	_check_paths()
	_check_weapon_and_gold()
	_check_sanitize()
	_check_stats()
	_check_profile_roundtrip()
	_check_net_summary()
	await _check_combat_power()
	await _check_dodge_charges()
	await _check_pierce()
	await _check_bleed()
	await _check_upgrade_pedestal()


func _check_levels() -> void:
	t.check(ProgressDefs.level_for(0) == 1 and ProgressDefs.level_for(99) == 1 and ProgressDefs.level_for(100) == 2 and ProgressDefs.level_for(999999) == 10,
		"Progression : niveaux 1 à 10 selon l'XP")
	t.check(ProgressDefs.TREES[&"sabreur"].size() == 10 and ProgressDefs.TREES[&"mage"].size() == 10, "Progression : un arbre de dix talents par héros")
	var total: int = 0
	for n: Dictionary in ProgressDefs.TREES[&"mage"]:
		total += int(n["cost"])
	t.check(total > ProgressDefs.points_for(ProgressDefs.MAX_LEVEL), "Progression : on ne peut pas tout prendre (%d points pour %d)" % [total, ProgressDefs.points_for(10)])


func _check_tree() -> void:
	var b := ProgressBook.fresh()
	t.check(ProgressBook.free_points(b, &"sabreur") == 1 and ProgressBook.unlock_node(b, &"sabreur", &"maitrise_katana"), "Talents : la racine coûte le premier point")
	t.check(not ProgressBook.unlock_node(b, &"sabreur", &"combo_plus"), "Talents : refusé sans point libre")
	ProgressBook.add_rewards(b, &"sabreur", 250, 0, 0)
	t.check(ProgressBook.level(b, &"sabreur") == 3 and not ProgressBook.unlock_node(b, &"sabreur", &"saignement"), "Talents : refusé sans le talent précédent")
	t.check(ProgressBook.unlock_node(b, &"sabreur", &"combo_plus") and ProgressBook.unlock_node(b, &"sabreur", &"parade_plus") and ProgressBook.free_points(b, &"sabreur") == 0,
		"Talents : deux branches commencées, plus aucun point")
	ProgressBook.reset_nodes(b, &"sabreur")
	t.check(ProgressBook.free_points(b, &"sabreur") == 3, "Talents : remise à zéro gratuite")
	t.check(ProgressBook.level(b, &"mage") == 1, "Talents : l'XP du Sabreur ne fait pas monter le Mage")


func _check_paths() -> void:
	var b := ProgressBook.fresh()
	t.check(not ProgressBook.choose_path(b, &"sabreur", &"duelliste"), "Voies : verrouillée tant que le défi n'est pas réussi")
	var opened := ProgressBook.add_rewards(b, &"sabreur", 0, 0, 0, {&"perfect_guards": 15})
	t.check(opened == [&"duelliste"] and ProgressBook.choose_path(b, &"sabreur", &"duelliste"), "Voies : 15 parades parfaites ouvrent le Duelliste")
	t.check(not ProgressBook.choose_path(b, &"sabreur", &"pyromancien"), "Voies : une voie du Mage refusée au Sabreur")
	t.check(ProgressDefs.paths_of(&"sabreur").size() == 3 and ProgressDefs.paths_of(&"mage").size() == 3, "Voies : trois par héros")


func _check_weapon_and_gold() -> void:
	var b := ProgressBook.fresh()
	t.check(not ProgressBook.upgrade_weapon(b, &"mage"), "Arme : refusée sans essence")
	ProgressBook.add_rewards(b, &"mage", 0, 100, 25)
	t.check(ProgressBook.upgrade_weapon(b, &"mage") and int(b["essence"]) == 5 and int(ProgressBook.hero(b, &"mage")["weapon"]) == 1, "Arme : Éveillé contre 20 essences")
	var lost := ProgressBook.lose_run_gold(b, 60)
	t.check(lost == 30 and int(b["gold"]) == 70, "Or : la moitié de l'or de l'expédition est perdue si l'équipe tombe")


func _check_sanitize() -> void:
	var raw := {"gold": -5, "essence": 10 ** 9, "heroes": {"sabreur": {"xp": 100, "nodes": ["maitrise_katana", "double_dash", "inconnu"], "path": "ombre", "weapon": 99}}}
	var b := ProgressBook.sanitize(raw)
	var hr := ProgressBook.hero(b, &"sabreur")
	t.check(int(b["gold"]) == 0 and int(b["essence"]) == ProgressBook.MAX_ESSENCE and hr["nodes"] == [&"maitrise_katana"] and hr["path"] == &"" and int(hr["weapon"]) == 3,
		"Carnet : un fichier abîmé ou trafiqué est ramené à des valeurs possibles")
	t.check(ProgressBook.sanitize("n'importe quoi")["heroes"].size() == ProgressDefs.TREES.size(), "Carnet : illisible = carnet neuf (tous les héros, Faucheuse comprise en V3.4), sans plantage")


func _check_stats() -> void:
	var all_nodes: Array = []
	for n: Dictionary in ProgressDefs.TREES[&"sabreur"]:
		all_nodes.append(n["id"])
	var s := HeroStats.compute(&"sabreur", {"nodes": all_nodes, "path": &"berserker", "weapon": 3}, ProgressDefs.upgrades_of(&"sabreur"))
	t.check(s[&"power"] <= HeroStats.CAPS[&"power"] and s[&"attack_speed"] <= HeroStats.CAPS[&"attack_speed"] and s[&"kill_heal"] <= HeroStats.CAPS[&"kill_heal"],
		"Statistiques : tout cumulé reste sous les plafonds")
	var perm := HeroStats.compute(&"sabreur", {"nodes": all_nodes, "weapon": 3})
	t.check(perm[&"power"] <= HeroStats.PERMANENT_POWER_CAP + 0.001, "Statistiques : puissance permanente plafonnée à +20 %")
	var wrong := HeroStats.compute(&"mage", {"path": &"berserker"}, [&"lame_aceree"])
	t.check(is_zero_approx(wrong[&"power"]) and is_zero_approx(wrong[&"bleed_chance"]), "Statistiques : voie et amélioration d'un autre héros sans effet")


func _check_profile_roundtrip() -> void:
	var p := PlayerProfile.new()
	ProgressBook.add_rewards(p.progress, &"mage", 300, 40, 7, {&"ultimates": 3})
	ProgressBook.unlock_node(p.progress, &"mage", &"maitrise_grimoire")
	var q := PlayerProfile.from_dict(p.to_dict())
	t.check(str(q.progress) == str(p.progress), "Profil : la progression est sauvegardée et relue à l'identique")
	var old := PlayerProfile.from_dict({"version": 1, "techniques": []})
	t.check(int(ProgressBook.hero(old.progress, &"sabreur")["xp"]) == 0, "Profil : un profil V1 reçoit un carnet neuf")


func _check_net_summary() -> void:
	var raw := {"sabreur": {"nodes": ["maitrise_katana", "combo_plus", "saignement", "frenesie", "parade_plus", "riposte_plus", "contre_absolu", "dash_plus"], "path": "duelliste", "weapon": 7}, "mage": "faux"}
	var s := NetSync.sanitize_summaries(raw)
	var nodes: Array = s[&"sabreur"]["nodes"]
	var cost: int = 0
	for id: Variant in nodes:
		cost += int(ProgressDefs.node(&"sabreur", id)["cost"])
	t.check(cost <= ProgressDefs.points_for(ProgressDefs.MAX_LEVEL) and int(s[&"sabreur"]["weapon"]) == 3 and s[&"sabreur"]["path"] == &"duelliste" and not s.has(&"mage"),
		"Réseau : les talents de l'invité sont revalidés par l'hôte (%d points)" % cost)


func _setup(data: HeroData) -> void:
	world = t._make_world()
	h = t._spawn_hero(world, data, 100.0)
	h.facing = 1
	await t._frames(2)


func _foe(x: float) -> Enemy:
	var e: Enemy = GRUNT.instantiate()
	e.position = Vector2(x, t.FLOOR_Y)
	world.add_child(e)
	e.set_physics_process(false)
	return e


func _check_combat_power() -> void:
	await _setup(SABREUR)
	var dummy := _foe(300.0)
	await t._frames(1)
	var before: int = dummy.health.hp
	dummy.receive_hit(DamageInfo.from_player(1, 20, &"t"), h)
	var plain: int = before - dummy.health.hp
	h.progress_summary = {"nodes": [&"maitrise_katana"], "weapon": 1}
	h.refresh_stats()
	before = dummy.health.hp
	dummy.receive_hit(DamageInfo.from_player(1, 20, &"t"), h)
	t.check(plain == 20 and before - dummy.health.hp == 22, "Combat : +10 %% de talents et d'arme = 22 dégâts au lieu de 20 (%d)" % (before - dummy.health.hp))
	await t._cleanup(world)


func _check_dodge_charges() -> void:
	await _setup(SABREUR)
	h.progress_summary = {"nodes": [&"maitrise_katana", &"dash_plus", &"lame_fantome", &"double_dash"]}
	h.refresh_stats()
	h.intent.dodge_pressed = true
	await t._frames(2)
	await t._frames(int(SABREUR.dodge_duration * 60.0) + 2)
	h.intent.dodge_pressed = true
	await t._frames(2)
	t.check(h.is_dodging() and h.dodge_spare == 0, "Combat : double dash, une seconde esquive pendant la recharge")
	await t._frames(int(SABREUR.dodge_duration * 60.0) + 2)
	h.intent.dodge_pressed = true
	await t._frames(2)
	t.check(not h.is_dodging(), "Combat : pas de troisième esquive")
	await t._cleanup(world)


func _check_pierce() -> void:
	await _setup(MAGE)
	h.progress_summary = {"nodes": [&"maitrise_grimoire", &"trait_percant"]}
	h.refresh_stats()
	var a: TrainingDummy = t._spawn_dummy(world, 180.0)
	var b: TrainingDummy = t._spawn_dummy(world, 240.0)
	await t._frames(2)
	h.intent.attack_pressed = true
	await t._frames(40)
	t.check(a.total_damage > 0 and b.total_damage > 0, "Combat : trait perçant, deux cibles alignées touchées")
	await t._cleanup(world)


func _check_bleed() -> void:
	await _setup(SABREUR)
	h.progress_summary = {"path": &"berserker"}
	h.run_upgrades = [&"sanglante"]
	h.refresh_stats()
	var dummy := _foe(300.0)
	dummy.health.max_hp = 9999
	dummy.health.reset()
	await t._frames(1)
	var bled: bool = false
	for i: int in 12:
		dummy.receive_hit(DamageInfo.from_player(1, 3 + i, &"t%d" % i), h)
		bled = bled or dummy.has_status(&"saignement")
	t.check(bled, "Combat : Berserker + Sanglante, les coups font saigner")
	await t._cleanup(world)


func _check_upgrade_pedestal() -> void:
	await _setup(MAGE)
	var p := RewardPedestal.new()
	p.setup(1, &"upgrade", &"pages_neant")
	p.position = h.position
	world.add_child(p)
	var wrong := RewardPedestal.new()
	wrong.setup(1, &"upgrade", &"lame_aceree")
	wrong.position = h.position
	await t._frames(2)
	h.intent.interact_held = true
	await t._frames(40)
	h.intent.interact_held = false
	t.check(h.run_upgrades == [&"pages_neant"] and h.stats[&"pierce"] >= 1.0, "Améliorations : prise sur le piédestal, effet immédiat")
	t.check(not h.add_run_upgrade(&"lame_aceree") and not h.add_run_upgrade(&"pages_neant"), "Améliorations : ni celle d'un autre héros, ni deux fois la même")
	wrong.free()
	await t._cleanup(world)
