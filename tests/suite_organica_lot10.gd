extends RefCounted
## Lot 10 d'Organica, 1re tranche : le Cœur primordial (récit H-10).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	_test_configure(t)
	_test_powers_from_run(t)
	await _test_fight(t)


func _test_configure(t: Node) -> void:
	var bad := OrganicaPrimordial.new()
	var none: Array[StringName] = []
	var twice: Array[StringName] = [&"nerveux", &"nerveux"]
	var unknown: Array[StringName] = [&"inconnu"]
	var three: Array[StringName] = [&"nerveux", &"blinde", &"corrosif"]
	t.check(not bad.configure_primordial(none, none, OrganicaHostility.AGONIE)
		and not bad.configure_primordial(twice, none, OrganicaHostility.AGONIE)
		and not bad.configure_primordial(unknown, none, OrganicaHostility.AGONIE)
		and not bad.configure_primordial(three, none, OrganicaHostility.AGONIE)
		and not bad.configure_primordial(_list([&"nerveux"]), _list([&"nerveux"]), OrganicaHostility.AGONIE),
		"BOS-01 · refus d'un Cœur primordial sans pouvoir, avec un doublon ou un pouvoir inconnu")
	bad.free()


func _make(world: Node2D, dominant: Array[StringName], inherited: Array[StringName]) -> OrganicaPrimordial:
	var boss := OrganicaPrimordial.new()
	boss.configure_primordial(dominant, inherited, OrganicaHostility.AGONIE)
	boss.position = Vector2(320, 320)
	world.add_child(boss)
	boss.set_physics_process(false)
	return boss


func _test_fight(t: Node) -> void:
	var world: Node2D = t._make_world()
	var inherited: Array[StringName] = [&"nerveux", &"corrosif", &"symbiotique"]
	var boss := _make(world, _list([&"blinde"]), inherited)
	var hero: Hero = t._spawn_hero(world, SABREUR, 330.0)
	hero.player_slot = 1
	boss.setup_team(1)
	await t._frames(3)
	boss.target = hero
	# 600 × 1,5 × 1,40 (Agonie) = 1 260 PV.
	t.check(boss.health.max_hp == 1260 and boss.boss_title() == "Cœur primordial"
		and boss.net_type() == &"organica_primordial" and NetSync.ENTITY_REGISTRY.has(&"organica_primordial"),
		"BOS-01 · Cœur primordial : 1 260 PV en Agonie, nom et type réseau (%d)" % boss.health.max_hp)
	# Phase 1 : le pouvoir dominant seul.
	var phase_one: bool = boss.tier == 1 and boss.has_trait(&"blinde") and not boss.has_trait(&"nerveux")
	var changes: Array[int] = []
	boss.tier_changed.connect(func(new_tier: int) -> void: changes.append(new_tier))
	# Sous 70 % : la moitié des pouvoirs hérités (2 sur 3), dans l'ordre de destruction.
	boss.health.hp = int(boss.health.max_hp * 0.6)
	var to_two: bool = boss.check_tier()
	var phase_two: bool = boss.tier == 2 and boss.has_trait(&"nerveux") and boss.has_trait(&"corrosif") \
		and not boss.has_trait(&"symbiotique")
	t.check(phase_one and to_two and phase_two and not boss.check_tier(),
		"BOS-01 · phase 2 sous 70 %% : la moitié des pouvoirs hérités s'ajoute, une seule fois")
	# Chute brutale sous 33 % : on passe quand même par chaque phase, une à la fois.
	boss.health.hp = 10
	boss.tier = 1
	boss._refresh_traits()
	changes.clear()
	boss.check_tier()
	boss.check_tier()
	t.check(changes == [2, 3] and boss.has_trait(&"symbiotique") and not boss.check_tier(),
		"BOS-01 · jamais de phase sautée, et rien après la phase 3 (%s)" % [changes])
	t.check(Hud.boss_label_text(boss, boss.boss_title()) == "Cœur primordial  —  phase 3/3"
		and Hud.boss_bar_marks(boss).size() == 2 and Hud.boss_bar_marks(boss)[0] == 0.70 and boss.tier_cue() != "",
		"BOS-01 · le bandeau du boss montre la phase sur 3 et les seuils sur la barre")
	t.check(boss.current == null and boss._phase_pose_until > boss._clock,
		"BOS-01 · chaque changement de phase arrête l'attaque et laisse une pause visible")
	# Pouvoir dominant renforcé : l'armure du cœur blindé laisse passer 15 % au lieu de 25 %.
	boss.health.hp = boss.health.max_hp
	boss.phase = Enemy.Phase.IDLE
	boss.health.invulnerable_time = 0.0
	var before: int = boss.health.hp
	boss.receive_hit(DamageInfo.make(40, &"test"), null)
	t.check(before - boss.health.hp == 6, "BOS-01 · le pouvoir dominant est renforcé (armure : 6 dégâts sur 40)")
	await t._cleanup(world)
	# Un pouvoir seulement hérité garde sa force normale.
	var world2: Node2D = t._make_world()
	var plain := _make(world2, _list([&"musculaire"]), _list([&"blinde"]))
	await t._frames(2)
	plain.tier = 3
	plain._refresh_traits()
	plain.phase = Enemy.Phase.IDLE
	before = plain.health.hp
	plain.receive_hit(DamageInfo.make(40, &"test"), null)
	t.check(before - plain.health.hp == 10 and plain.sweep.damage == int(round(12 * 1.25 * 1.2)),
		"BOS-01 · pouvoir hérité à force normale (10 sur 40) ; contraction du dominant musculaire renforcée")
	await t._cleanup(world2)


func _list(values: Array) -> Array[StringName]:
	var result: Array[StringName] = []
	result.assign(values)
	return result


## H-11 : les pouvoirs viennent des cœurs détruits pendant l'expédition.
func _test_powers_from_run(t: Node) -> void:
	for run_seed: int in [51803, 7, 42]:
		var expedition := OrganicaState.begin(run_seed)
		if expedition == null:
			t.check(false, "H-11 · préparation de la graine %d" % run_seed)
			continue
		var plan: Dictionary = expedition.to_dict()["plan"]
		var hearts: Array[int] = []
		for room_id: int in range(plan["rooms"].size()):
			if plan["rooms"][room_id]["heart"] != &"":
				hearts.append(room_id)
		var dir := "user://organica_lot10_%d_%d" % [run_seed, Time.get_ticks_usec()]
		var early: bool = expedition.primordial_powers().is_empty()
		for index: int in range(hearts.size()):
			if expedition.announce_contraction(hearts[index]).is_empty():
				break
			if index + 1 < hearts.size():
				expedition.commit_contraction(dir, {0: {"room": hearts[index], "feet": OrganicaTerrain.ENTRY_FEET}})
		var powers: Dictionary = expedition.primordial_powers()
		var dominant: Array = powers.get("dominant", [])
		var inherited: Array = powers.get("inherited", [])
		var boss := OrganicaPrimordial.new()
		var typed_dominant: Array[StringName] = []
		typed_dominant.assign(dominant)
		var typed_inherited: Array[StringName] = []
		typed_inherited.assign(inherited)
		var usable: bool = boss.configure_primordial(typed_dominant, typed_inherited, expedition.hostility())
		boss.free()
		t.check(early and powers.get("room", -1) == hearts.back() and not dominant.is_empty()
			and inherited.size() <= 5 and usable,
			"H-11 · graine %d : le dernier cœur domine, les autres sont hérités (%s + %s)" % [run_seed, dominant, inherited])
		SaveStore.clear(dir.path_join(OrganicaState.FILE))
		DirAccess.remove_absolute(dir)
