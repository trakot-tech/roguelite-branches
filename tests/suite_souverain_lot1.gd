extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const HERO := preload("res://scenes/heroes/hero.tscn")
const MESURE_GEOLIER := preload("res://tests/mesure_geolier.gd")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	await _zones(t)
	await _bonds(t)
	await _transition(t)
	await _issues(t)
	for v4: bool in [true, false]:
		var arena := _arena(t, &"sabreur", 1, v4)
		var boss := arena.tier_boss as BossCretes
		t.check(is_instance_valid(boss) and boss._souverain == v4,
			"Crêtes : activation du nouveau combat uniquement dans le Bastion V4")
		arena.queue_free()
		await t._frames(2)
	if "--mesure-souverain" in OS.get_cmdline_user_args():
		await _mesure(t)


func _fixture(t: Node, v4: bool = true, duo: bool = false) -> Node2D:
	var salle := Node2D.new()
	t.add_child(salle)
	_solid(salle, Rect2(0, 320, 640, 32))
	_solid(salle, Rect2(-16, 0, 16, 320))
	_solid(salle, Rect2(640, 0, 16, 320))
	var boss := BossCretes.new()
	boss.name = "Boss"
	boss.position = Vector2(220, 320)
	if v4:
		boss.enable_souverain()
	salle.add_child(boss)
	boss.set_physics_process(false)
	_hero(salle, "Premier", 1, Vector2(310, 320))
	if duo:
		_hero(salle, "Second", 2, Vector2(550, 320))
	boss.setup_team(2 if duo else 1)
	await t._frames(3)
	boss.target = salle.get_node("Premier") as Hero
	return salle


func _solid(salle: Node2D, rect: Rect2) -> void:
	var wall := StaticBody2D.new()
	wall.position = rect.get_center()
	var collision := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	collision.shape = shape
	wall.add_child(collision)
	salle.add_child(wall)


func _hero(salle: Node2D, node_name: String, slot: int, feet: Vector2) -> void:
	var hero: Hero = HERO.instantiate()
	hero.name = node_name
	hero.data = SABREUR
	hero.player_slot = slot
	hero.use_device_input = false
	hero.position = feet
	salle.add_child(hero)


func _fire(salle: Node2D, area: Rect2) -> Hazard:
	var fire := Hazard.new()
	fire.setup(area, true, Hazard.FIRE, 10.0, 5.0)
	salle.add_child(fire)
	return fire


func _zones(t: Node) -> void:
	var salle := await _fixture(t)
	var boss := salle.get_node("Boss") as BossCretes
	_solid(salle, Rect2(335, 275, 16, 45))
	boss.global_position = Vector2(250, 320)
	await t._frames(2)
	boss.start_attack(boss.lance)
	var zone: Rect2 = boss.lance_rect()
	t.check(boss.phase == Enemy.Phase.WINDUP and is_equal_approx(zone.end.x, 335.0)
		and boss.telegraph_rects() == [zone], "Souverain : l'estoc annonce son contour jusqu'au pilier")
	var copie := BossCretes.new()
	salle.add_child(copie)
	copie.set_physics_process(false)
	copie.apply_net_state(boss.net_state())
	t.check(copie.telegraph_rects() == boss.telegraph_rects(), "Souverain : même contour de lance chez l'invité")
	copie.free()
	boss._enter_active()
	var hp: int = boss.target.health.hp
	boss._active_process(0.0)
	boss._active_process(0.0)
	t.check(hp - boss.target.health.hp == 16, "Souverain : une seule touche dans la zone de l'estoc")
	salle.queue_free()
	await t._frames(2)

	# L'estoc projette sa cible : la course se vérifie avec un héros intact, sur son appui.
	salle = await _fixture(t)
	boss = salle.get_node("Boss") as BossCretes
	boss.target.position = Vector2(515, 320)
	boss.global_position = Vector2(365, 320)
	await t._frames(2)
	boss.start_attack(boss.trail)
	var course: Array[Rect2] = boss.telegraph_rects()
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.current == boss.trail and course.size() == 1
		and boss._ember_warning.has_area() and course[0].encloses(boss._ember_warning)
		and is_equal_approx(boss._ember_warning.size.y, BossCretes.TRAIL_HEIGHT)
		and course[0].size.y > boss._ember_warning.size.y,
		"Souverain : la course et la bande basse des braises sont annoncées séparément")
	salle.queue_free()
	await t._frames(2)


func _bonds(t: Node) -> void:
	var salle := await _fixture(t)
	var boss := salle.get_node("Boss") as BossCretes
	boss.boss_phase = 2
	boss.start_attack(boss.leap)
	var first: Rect2 = boss.splash_rect()
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.get_threats().size() == 1
		and boss.get_threats()[0].get("rect", Rect2()) == first, "Souverain : zone du premier bond")
	boss._enter_active()
	boss.target.position = Vector2(470, 320)
	await t._frames(2)
	boss._enter_recovery()
	t.check(is_equal_approx(boss.phase_time, boss.leap.recovery), "Souverain : reprise normale entre les deux bonds")
	boss.phase = Enemy.Phase.IDLE
	boss._on_attack_finished()
	boss.move_and_slide()
	await t._frames(2)
	boss.step(0.55)
	if boss.phase != Enemy.Phase.WINDUP:
		boss.step(0.02)
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.splash_rect() != first
		and is_equal_approx(boss.phase_time, boss.leap.windup), "Souverain : le deuxième bond a sa propre annonce complète")
	boss._enter_active()
	boss._enter_recovery()
	t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 1.4),
		"Souverain : 1,4 s d'ouverture dès la réception finale")
	salle.queue_free()
	await t._frames(2)

	salle = await _fixture(t)
	boss = salle.get_node("Boss") as BossCretes
	boss.boss_phase = 2
	boss.start_attack(boss.leap)
	boss._enter_active()
	_fire(salle, Rect2(0, 240, 640, 80))
	boss._enter_recovery()
	t.check(is_equal_approx(boss.phase_time, 1.4) and boss._extra_leaps < 0,
		"Souverain : second bond refusé, ouverture dès la première réception")
	boss.step(1.0)
	t.check(boss.phase == Enemy.Phase.RECOVERY, "Souverain : aucune attaque pendant l'ouverture")
	boss.step(0.41)
	t.check(boss.phase == Enemy.Phase.IDLE and boss._extra_leaps == 0,
		"Souverain : la fin de l'ouverture ne relance pas le bond annulé")
	salle.queue_free()
	await t._frames(2)

	salle = await _fixture(t)
	boss = salle.get_node("Boss") as BossCretes
	boss.boss_phase = 2
	boss.start_attack(boss.leap)
	boss._enter_active()
	boss._enter_recovery()
	boss.step(0.61)
	_fire(salle, Rect2(0, 240, 640, 80))
	await t._frames(2)
	boss.step(0.51)
	t.check(boss.phase == Enemy.Phase.RECOVERY and is_equal_approx(boss.phase_time, 0.28),
		"Souverain : si l'issue se ferme entre les bonds, la fenêtre reste comptée depuis la première réception")
	salle.queue_free()
	await t._frames(2)


func _transition(t: Node) -> void:
	for v4: bool in [true, false]:
		var salle := await _fixture(t, v4, true)
		var boss := salle.get_node("Boss") as BossCretes
		boss.start_attack(boss.leap)
		boss._enter_active()
		boss._enter_recovery()
		boss.phase = Enemy.Phase.IDLE
		boss._on_attack_finished()
		t.check(boss.boss_phase == 1 and boss._extra_leaps == 1
			and is_equal_approx(boss._gap, TierBoss.GAP_FLOOR), "Crêtes : second bond en duo dès la phase 1")
		boss._extra_leaps = 0
		boss.start_attack(boss.lance)
		boss.health.hp = boss.health.max_hp / 2 + 1
		boss.receive_hit(DamageInfo.make(2, &"test", Vector2.ZERO), null)
		t.check(boss.phase == Enemy.Phase.WINDUP and boss.boss_phase == (1 if v4 else 2),
			"Crêtes : seuil différé en V4 et immédiat chez le chef historique")
		boss._enter_active()
		boss._enter_recovery()
		t.check(is_equal_approx(boss.phase_time, boss.lance.recovery), "Crêtes : la récupération de l'estoc est conservée")
		boss.step(boss.lance.recovery + 0.01)
		if v4:
			var reste: float = boss._phase_pose_until - boss._clock
			t.check(boss.boss_phase == 2 and boss.current == null and is_equal_approx(reste, 0.8),
				"Souverain : il finit l'estoc avant de redresser sa lance")
			var etat: Dictionary = boss.net_state()
			boss.apply_net_state(etat)
			boss.step(0.4)
			t.check(boss.current == null and boss._phase_pose_until > boss._clock,
				"Souverain : la pause est répliquée et aucune attaque ne la coupe")
		else:
			t.check(boss._phase_pose_until == 0.0 and not boss.net_state().has("sv"),
				"Chef historique : pas de pause ni de réglage V4")
			boss.start_attack(boss.leap)
			boss._enter_recovery()
			t.check(is_equal_approx(boss.phase_time, 0.6), "Chef historique : récupération du bond inchangée")
		salle.queue_free()
		await t._frames(2)


func _issues(t: Node) -> void:
	var salle := await _fixture(t, true, true)
	var boss := salle.get_node("Boss") as BossCretes
	var autre := salle.get_node("Second") as Hero
	boss.target.position = Vector2(480, 320)
	autre.position = Vector2(595, 320)
	boss.global_position = Vector2(500, 320)
	# Brasier à droite et mur à gauche : le deuxième héros n'a de sortie que sur place.
	_solid(salle, Rect2(573, 286, 12, 34))
	_fire(salle, Rect2(609, 308, 31, 12))
	await t._frames(2)
	var coin := Rect2(567, 296, 42, 24)
	t.check(not boss._heroes_can_escape(coin, boss.lance.windup),
		"Souverain : une lance qui ferme l'issue de l'invité derrière le relief est refusée")
	boss.global_position = Vector2(575, 320)
	boss.target = autre
	boss.start_attack(boss.lance)
	t.check(boss.phase != Enemy.Phase.WINDUP, "Souverain : le contrôle est appliqué avant l'annonce d'estoc")
	var avant: int = t.get_tree().get_nodes_in_group(&"hazards").size()
	boss.global_position = Vector2(608, 320)
	boss._ember_warning = Rect2(567, 308, 42, 12)
	# Déplacement réel le long du mur, depuis la gauche du coin. Vérifier la pose elle-même,
	# même si l'avertissement était sûr quand le premier héros était seul dans la bande.
	boss._trail_from = 408.0
	boss._lay_trail()
	t.check(t.get_tree().get_nodes_in_group(&"hazards").size() == avant,
		"Souverain : les braises ne condamnent pas l'issue restante au moment de se poser")
	salle.queue_free()
	await t._frames(2)


func _arena(t: Node, hero_id: StringName, seed_value: int, v4: bool) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START if v4 else &"chef_cretes"
	arena.net_config = {"mode": "solo", "dev": true, "net_test": true, "hero": hero_id}
	arena.auto_respawn = false
	arena.boss_seed = seed_value
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	if v4:
		arena.biome_rooms_enabled = true
		arena.biome_run = true
		arena.run["biome"] = String(BiomeLayout.CRETES)
		arena.run["boss_id"] = "boss_souverain"
		arena.run["expedition"] = 1
		arena.run["public_cretes"] = true
		arena.load_sector(BiomeLayout.CRETES_BOSS, String(BiomeLayout.CRETES_PASSAGE))
	return arena


## Les deux variantes utilisent la même salle, la même graine et le même départ à découvert.
func _mesure(t: Node) -> void:
	for hero_id: StringName in [&"sabreur", &"mage", &"faucheuse"]:
		for v4: bool in [false, true]:
			for seed_value: int in [1, 2, 3]:
				var arena := _arena(t, hero_id, seed_value, true)
				var boss := arena.tier_boss as BossCretes
				var valide: bool = is_instance_valid(boss) and boss._souverain and arena.hero.data.hero_id == hero_id
				t.check(valide, "Mesure Souverain : Bastion et héros chargés")
				if not valide:
					arena.queue_free()
					await t._frames(2)
					continue
				if not v4:
					boss._souverain = false
					boss.phase_two_enabled = true
				MESURE_GEOLIER.add_bot(arena, seed_value)
				var hero: Hero = arena.hero
				var frames: int = 0
				while frames < 150 * 60 and is_instance_valid(boss) and boss.is_alive() and not hero.is_dead():
					await t.get_tree().physics_frame
					frames += 1
				var resultat: String = "délai"
				if not is_instance_valid(boss) or not boss.is_alive():
					resultat = "victoire"
				elif hero.is_dead():
					resultat = "défaite"
				print("MESURE SOUVERAIN %s %s graine=%d %s duree=%.2f pv_perdus=%d coups_recus=%d" % [
					"lot1" if v4 else "avant", hero_id, seed_value, resultat, frames / 60.0,
					hero.damage_taken, hero.hits_taken])
				arena.queue_free()
				await t._frames(2)
