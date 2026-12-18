extends RefCounted

const RunMastery = Hero.RunMastery
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	_thresholds()
	await _sabreur()
	await _mage()
	await _expedition()


func _thresholds() -> void:
	var mastery := RunMastery.new()
	var cases: Array[Array] = [
		[RunMastery.Track.PRIMARY, false, [6, 15, 28]],
		[RunMastery.Track.PRIMARY, true, [10, 24, 45]],
		[RunMastery.Track.ZONE, false, [3, 7, 12]],
		[RunMastery.Track.DODGE, false, [2, 5, 9]],
	]
	for spec: Array in cases:
		var track: int = spec[0]
		var mage: bool = spec[1]
		var thresholds: Array = spec[2]
		mastery.restore(null, mage)
		var count: int = 0
		for level: int in thresholds.size():
			var threshold: int = thresholds[level]
			while count < threshold - 1:
				mastery.record(track, mage)
				count += 1
			t.check(mastery.tier(track, mage) == level, "Maîtrise : avant le seuil %d, piste %d (mage %s)" % [threshold, track, str(mage)])
			mastery.record(track, mage)
			count += 1
			t.check(mastery.tier(track, mage) == level + 1, "Maîtrise : seuil %d, piste %d (mage %s)" % [threshold, track, str(mage)])


func _grunt(world: Node2D, x: float) -> Grunt:
	var enemy: Grunt = GRUNT_SCENE.instantiate()
	enemy.position = Vector2(x, 320.0)
	world.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.health.max_hp = 500
	enemy.health.reset()
	return enemy


func _sabreur() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR)
	h.mastery_active = true
	var dummy: TrainingDummy = t._spawn_dummy(world, 125.0)
	await t._frames(5)
	h.try_primary()
	await t._frames(6)
	t.check(dummy.total_damage > 0 and h.mastery.snapshot() == [0, 0, 0], "Maîtrise : un pantin ne donne aucun usage")
	dummy.queue_free()
	await t._frames(2)
	h.state = Hero.State.NORMAL
	h.try_primary()
	h.try_zone()
	h.try_dodge()
	await t._frames(16)
	t.check(h.mastery.snapshot() == [0, 0, 0], "Maîtrise : attaque, zone et esquive dans le vide")
	h.global_position = Vector2(100.0, 320.0)
	h.velocity = Vector2.ZERO
	var e := _grunt(world, 125.0)
	await t._frames(5)
	e.health.grant_invulnerability(1.0)
	h.state = Hero.State.NORMAL
	h.kit.clear_links(h)
	h.riposte_time = 0.0
	var hp_immune: int = e.health.hp
	h.try_primary()
	await t._frames(12)
	t.check(h.mastery.snapshot()[0] == 0 and e.health.hp == hp_immune,
		"Maîtrise : un impact sur une cible invulnérable ne compte pas")
	e.health.invulnerable_time = 0.0
	h.kit.clear_links(h)
	var second := _grunt(world, 145.0)
	await t._frames(5)
	for i: int in 6:
		# Attendre chaque verrou réel et tous les contacts ; une commande,
		# même multi-impact ou multi-cible, ne doit créditer qu'un usage.
		var ready: bool = h.try_primary()
		await t._frames(26)
		t.check(ready and h.mastery.snapshot()[0] == i + 1
			and h.mastery_tier(RunMastery.Track.PRIMARY) == (1 if i == 5 else 0),
			"Maîtrise Sabreur : seuil après %d commandes touchées" % (i + 1))
	var hp_first: int = e.health.hp
	var hp_second: int = second.health.hp
	h.zone_cd.reset()
	h.try_zone()
	t.check(h.mastery.snapshot()[1] == 1 and e.health.hp < hp_first and second.health.hp < hp_second,
		"Maîtrise : une zone touchant deux ennemis compte une fois")
	h.state = Hero.State.NORMAL
	h.dodge_cd.reset()
	h.health.invulnerable_time = 0.0
	h.try_dodge()
	e.start_attack(e.lunge)
	e.facing = -1
	e.phase = Enemy.Phase.ACTIVE
	var strike: Rect2 = e.telegraph_rects()[0]
	e.hit_heroes_in(strike)
	e.hit_heroes_in(strike)
	t.check(h.mastery.snapshot()[2] == 1 and h.health.hp == h.health.max_hp, "Maîtrise : un coup bloqué pendant l'esquive compte une fois")
	# Laisse revenir l'esquive et son invulnérabilité avant de tester une sortie de zone.
	await t._frames(16)
	h.global_position = Vector2(100.0, 320.0)
	h.velocity = Vector2.ZERO
	await t._frames(3)
	h.dodge_cd.reset()
	h.try_dodge()
	await t._frames(8)
	e.hit_heroes_in(strike)
	t.check(h.mastery_tier(RunMastery.Track.DODGE) == 1, "Maîtrise : sortir d'une zone de mêlée effectivement frappée compte")
	h.mastery.restore([999, 999, 999], false)
	h.record_mastery(RunMastery.Track.PRIMARY)
	h.record_mastery(RunMastery.Track.ZONE)
	h.record_mastery(RunMastery.Track.DODGE)
	t.check(h.mastery.snapshot() == [28, 12, 9], "Maîtrise : les compteurs saturent au palier 3")
	h.state = Hero.State.NORMAL
	h.combo_step = 0
	# Refonte V4 : juste après une esquive, l'attaque devient la frappe de sortie ou la riposte.
	# Ce test vise le premier coup ordinaire : on referme ces fenêtres.
	h.kit.clear_links(h)
	h.riposte_time = 0.0
	# Les nouveaux effets ne portent plus de rectangle de collision. Deux
	# mannequins (demi-largeur 8) vérifient la portée physique, 36 px.
	h.global_position = Vector2(100.0, 320.0)
	h.velocity = Vector2.ZERO
	h.facing = 1
	var near_edge: TrainingDummy = t._spawn_dummy(world, 148.0)
	var outside: TrainingDummy = t._spawn_dummy(world, 153.0)
	await t._frames(3)
	h.try_primary()
	await t._frames(6)
	t.check(near_edge.total_damage > 0 and outside.total_damage == 0,
		"Maîtrise : portée du premier coup bornée à +6 px")
	h.zone_cd.reset()
	h.try_zone()
	t.check(is_equal_approx(h.zone_cd.duration, h.data.zone_cooldown - 0.36), "Maîtrise : recharge de zone bornée à −0,36 s")
	h.dodge_cd.reset()
	h.health.invulnerable_time = 0.0
	h.try_dodge()
	t.check(is_equal_approx(h.health.invulnerable_time, h.data.dodge_iframes + 0.06), "Maîtrise : protection d'esquive bornée à +0,06 s")
	await t._cleanup(world)


func _mage() -> void:
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, MAGE)
	h.mastery_active = true
	var e := _grunt(world, 160.0)
	await t._frames(5)
	h.try_primary()
	t.check(h.mastery.snapshot()[0] == 0, "Maîtrise Mage : le lancement du tir ne compte pas")
	await t._frames(18)
	t.check(h.mastery.snapshot()[0] == 1 and e.health.hp < e.health.max_hp, "Maîtrise Mage : le projectile compte à l'impact")
	h.try_zone()
	t.check(h.mastery.snapshot()[1] == 0, "Maîtrise Mage : la pose de la zone ne compte pas")
	await t._frames(16)
	t.check(h.mastery.snapshot()[1] == 1, "Maîtrise Mage : l'explosion de zone compte à l'impact")
	h.mastery.restore([45, 0, 0], true)
	h.try_primary()
	var bolt: Projectile
	for node: Node in world.get_children():
		if node is Projectile:
			bolt = node as Projectile
	t.check(bolt != null and is_equal_approx(bolt.velocity.length(), MageKit.PROJ_SPEED + 36.0)
		and is_equal_approx(bolt.velocity.length() * bolt.lifetime, MageKit.PROJ_SPEED * MageKit.PROJ_LIFETIME),
		"Maîtrise Mage : vitesse bornée à +36 px/s et portée nominale conservée")
	await t._cleanup(world)


func _arena(dir: String, resume: bool = false) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = dir
	arena.net_config = {"recovery": "resume" if resume else "abandon", "local_guest": true}
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	return arena


func _expedition() -> void:
	var dir := "user://test_maitrise_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var arena := _arena(dir)
	var guest := arena.spawn_guest(&"mage")
	t.check(not arena.hero.mastery_active and not guest.mastery_active, "Maîtrise : désactivée au refuge")
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	t.check(arena.hero.mastery_active and guest.mastery_active, "Maîtrise : active en expédition pour les deux héros")
	arena.hero.mastery.restore([15, 3, 0], false)
	guest.mastery.restore([10, 0, 5], true)
	# La sortie normale capture la maîtrise à l'entrée du secteur suivant.
	arena._take_gate(arena.gate_by_id(&"a1_exit"))
	t.check(arena.hero.mastery.snapshot() == [15, 3, 0] and guest.mastery.snapshot() == [10, 0, 5],
		"Maîtrise : un passage de secteur conserve les compteurs")
	guest.record_mastery(RunMastery.Track.PRIMARY)
	arena.hero.record_mastery(RunMastery.Track.ZONE)
	await t._cleanup(arena)

	arena = _arena(dir, true)
	guest = arena.hero_for_slot(NetSync.GUEST_SLOT)
	t.check(not arena.recovered_from.is_empty() and guest != null and arena.hero.mastery_active
		and guest.mastery_active and arena.hero.mastery.snapshot() == [15, 3, 0] and guest.mastery.snapshot() == [10, 0, 5],
		"Maîtrise : la reprise retrouve les deux compteurs d'entrée, hors gains ultérieurs")
	if guest != null:
		_check_replica(arena)
	var old: Dictionary = arena.hero_snapshot(arena.hero)
	old.erase("mastery")
	arena.apply_hero_snapshot(arena.hero, old)
	t.check(arena.hero.mastery.snapshot() == [0, 0, 0], "Maîtrise : un ancien instantané restaure zéro")
	arena.hero.mastery.restore([6, 0, 0], false)
	arena.load_sector(SectorDefs.START)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	t.check(arena.hero.mastery.snapshot() == [0, 0, 0] and guest != null and guest.mastery.snapshot() == [0, 0, 0],
		"Maîtrise : retour au refuge et nouvelle expédition réinitialisent les deux héros")
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)


func _check_replica(arena: TestArena) -> void:
	var snap := arena.net.build_snapshot()
	var world: Node2D = t._make_world()
	var local: Hero = t._spawn_hero(world, MAGE)
	local.player_slot = NetSync.GUEST_SLOT
	local.predicted = true
	var remote: Hero = t._spawn_hero(world, SABREUR)
	remote.process_mode = Node.PROCESS_MODE_DISABLED
	var old: Dictionary = {}
	for entry: Array in snap["h"]:
		if int(entry[0]) == NetSync.GUEST_SLOT:
			local.apply_net_state(entry[1], TestArena.hero_data_by_id)
			old = entry[1].duplicate()
		else:
			remote.apply_net_state(entry[1], TestArena.hero_data_by_id)
	local.record_mastery(RunMastery.Track.PRIMARY)
	t.check(local.mastery.snapshot() == [10, 0, 5] and remote.mastery.snapshot() == [15, 3, 0],
		"Maîtrise coop hors ligne : compteurs séparés et aucune progression par prédiction")
	if not old.is_empty():
		old.erase("ma")
		local.apply_net_state(old, TestArena.hero_data_by_id)
		t.check(not local.mastery_active and local.mastery.snapshot() == [0, 0, 0], "Maîtrise : ancien état réseau accepté")
	world.queue_free()
