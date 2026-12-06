extends RefCounted

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var auto_quit: bool = t.get_tree().auto_accept_quit
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	arena.run[WorldGraph.FINAL_ACCESS] = true
	arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	arena.run["biome"] = String(WorldGraph.FINAL_ID)
	arena.run["boss_id"] = String(WorldGraph.FINAL_ID)
	arena.load_sector(BiomeLayout.FINAL_ROOM, "arrival")
	var boss := arena.tier_boss as BossVeilleur
	t.check(is_instance_valid(boss), "Final 5 : Veilleur disponible")
	if is_instance_valid(boss):
		await _fight(t, arena, boss)
	await t._cleanup(arena)
	t.get_tree().auto_accept_quit = auto_quit
	Sfx.played = sounds


func _fight(t: Node, arena: TestArena, boss: BossVeilleur) -> void:
	boss.set_physics_process(false)
	var host := arena.local_hero()
	host.use_device_input = false
	var guest := arena.spawn_guest(&"mage")
	host.global_position = Vector2(260, 280)
	guest.global_position = Vector2(390, 280)
	await t._frames(4)
	boss._update_team()
	t.check(boss.health.max_hp == 1680 and boss.poise == 208,
		"Final 5 : PV et équilibre hérités en duo")
	boss._on_staggered()
	t.check(boss.poise == 0 and is_equal_approx(boss._guard_until - boss._clock - boss.stagger_time, 1.5),
		"Final 5 : répit de 1,5 s après étourdissement")

	boss.boss_phase = 3
	boss.health.hp = 420
	boss.attacks_on[host.player_slot] = 2
	boss.target = boss._find_target()
	boss.start_attack(boss.valve)
	var zones: Array[Rect2] = []
	zones.assign(boss.telegraph_rects())
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.target == guest and boss.facing == 1
		and not zones.is_empty(), "Final 5 : la Vanne choisit le héros le moins visé")
	if zones.is_empty():
		return
	_check_snapshot(t, boss)
	guest.set_absent(true)
	boss._update_team()
	t.check(boss._find_target() == guest and boss.facing == 1 and boss.telegraph_rects() == zones
		and boss.health.hp == 420 and boss.health.max_hp == 1680, "Final 5 : départ sans déplacer l’annonce")
	boss.step(0.20)
	boss.step(1.0)
	boss.step(0.15)
	t.check(boss.phase == Enemy.Phase.WINDUP and boss.current == boss.drain_sweep
		and boss.target == host and boss.facing == -1, "Final 5 : le Balai choisit sa cible à sa propre annonce")
	t.check(boss.health.hp == 300 and boss.health.max_hp == 1200 and boss.boss_phase == 3 and boss.poise == 130,
		"Final 5 : passage solo entre les coups en gardant la part de PV et la phase")
	guest.set_absent(false)
	boss._update_team()
	t.check(boss.health.max_hp == 1200, "Final 5 : le retour attend la fin du coup")
	boss.step(1.21)
	boss.step(0.13)
	boss.step(1.81)
	boss.step(0.01)
	t.check(boss.health.hp == 420 and boss.health.max_hp == 1680 and boss.boss_phase == 3,
		"Final 5 : retour au duo sans rejouer une phase")
	# 1109/1680 est juste au-dessus de 66 %. Un arrondi simple donne 792/1200.
	boss.health.hp = 1109
	guest.set_absent(true)
	boss._update_team()
	t.check(boss.health.hp == 793 and boss._phase_for_hp() == 1,
		"Final 5 : l’arrondi du passage solo ne franchit pas le seuil de phase")


func _check_snapshot(t: Node, boss: BossVeilleur) -> void:
	var clone := BossVeilleur.new()
	clone.process_mode = Node.PROCESS_MODE_DISABLED
	boss.get_parent().add_child(clone)
	var snapshot: Dictionary = boss.net_state()
	clone.apply_net_state(snapshot)
	t.check(clone.net_state().get("vt", 0) == 2 and clone.telegraph_rects() == boss.telegraph_rects(),
		"Final 5 : la réplique reçoit la cible et l’annonce en cours")
	snapshot.erase("vt")
	clone.apply_net_state(snapshot)
	t.check(clone.net_state().get("vt", -1) == 0, "Final 5 : cible facultative")
	snapshot["vt"] = 99
	snapshot["hp"] = -42
	snapshot["mhp"] = 50000
	clone.apply_net_state(snapshot)
	t.check(clone.net_state().get("vt", -1) == 0 and clone.health.hp == 0 and clone.health.max_hp == 1680,
		"Final 5 : cible et PV reçus bornés")
	clone.free()
