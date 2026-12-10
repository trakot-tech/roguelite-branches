extends RefCounted
## P04 · G05 (essai, sous l'interrupteur p04_world_memory de G02) : la poulie des Crêtes dans la vraie
## salle (postes atteignables, sortie toujours libre), boucle des crans, et deux défauts de touche :
## un invité qui revient garde son premier appui ; relever un allié ne tourne aucun cran.

const ARENA_SCENE := preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _postes_accessibles()
	_boucle_des_crans()
	await _touches()


## Vraie salle cretes_remparts : les deux postes sont sur des appuis atteignables depuis l'entrée,
## et la sortie reste atteignable sans toucher à la poulie (la route basse ne change pas).
func _postes_accessibles() -> void:
	for seed_value: int in [12345, 777, 2026]:
		var plan := BiomeLayout.regional_plan(BiomeLayout.CRETES, seed_value)
		var def: Dictionary = BiomeLayout.regional_room_def(BiomeLayout.CRETES_RAMPARTS, plan) if not plan.is_empty() else {}
		if def.is_empty() or not def.get("terrain") is TerrainGrid or not def.get("entries") is Dictionary:
			t.check(false, "G05 · graine %d : la salle cretes_remparts se construit avec sa grille" % seed_value)
			continue
		var arena: TestArena = ARENA_SCENE.instantiate()
		arena.start_encounter = SectorDefs.START
		arena.generated_routes = false
		arena.dug_sites_enabled = false
		(arena.get_node("Hero") as Hero).use_device_input = false
		t.add_child(arena)
		arena.p04_world_memory = true
		arena._attach_poulie_for_room(def)
		if arena.poulie == null:
			t.check(true, "G05 · graine %d : aucune place pour les postes, pas de poulie (repli sûr)" % seed_value)
		else:
			# Même simulateur de déplacement que le validateur de secteurs, sur la grille de la vraie salle.
			var sim := ReachSim.new(def["terrain"])
			sim.run_speed = 130.0
			sim.build()
			var entry_foot: Vector2 = (def["entries"] as Dictionary).values()[0]
			var reach: Dictionary = sim.reachable(sim.nearest_spot(entry_foot))
			var posts: Array[bool] = []
			for spot: Vector2 in arena.poulie.spots:
				posts.append(reach.has(sim.nearest_spot(spot)))
			var gates: Array[bool] = []
			for g: Dictionary in def.get("gates", []):
				var r: Rect2 = g["rect"]
				gates.append(reach.has(sim.nearest_spot(Vector2(r.get_center().x, r.end.y))))
			t.check(not gates.is_empty() and not gates.has(false),
				"G05 · graine %d : toutes les portes restent atteignables sans régler la poulie %s" % [seed_value, gates])
			t.check(posts == [true, true],
				"G05 · graine %d : les deux postes sont atteignables depuis l'entrée %s" % [seed_value, posts])
		arena.queue_free()
		await t.get_tree().process_frame


## 4 appuis sur un poste ramènent au cran de départ : pas besoin de bouton de remise à zéro.
func _boucle_des_crans() -> void:
	var p := PoulieCretes.new()
	p.setup(Vector2.ZERO, Vector2(200, 0), false)
	for i: int in PoulieCretes.CRANS:
		p.turn(0)
	t.check(p.crans == PoulieCretes.START_CRANS and not p.solved,
		"G05 · 4 appuis sur un poste ramènent son contrepoids au départ")
	p.turn(0)
	p.turn(0)
	p.turn(1)
	p.turn(1)
	p.turn(1)
	t.check(p.crans == [PoulieCretes.TARGET, PoulieCretes.TARGET] and p.solved,
		"G05 · en solo, gauche ×2 puis droite ×3 règle la poulie")
	p.free()


func _touches() -> void:
	var world: Node2D = t._make_world()
	var host: Hero = t._spawn_hero(world, SABREUR, 300.0)
	var guest: Hero = t._spawn_hero(world, MAGE, 700.0)
	host.player_slot = NetSync.HOST_SLOT
	guest.player_slot = NetSync.GUEST_SLOT
	var p := PoulieCretes.new()
	p.setup(Vector2(300.0, t.FLOOR_Y), Vector2(700.0, t.FLOOR_Y), false)
	p.authoritative = true
	var both: Array[Hero] = [host, guest]
	p.heroes_source = func() -> Array[Hero]: return both
	world.add_child(p)
	var used: Array = []
	p.post_used.connect(func(slot: int, post: int) -> void: used.append([slot, post]))
	await t._frames(3)

	# L'invité part en tenant la touche, puis revient en la tenant toujours : son appui compte.
	await _hold(guest, 2)
	used.clear()
	guest.absent = true
	await _hold(guest, 3)
	t.check(used.is_empty(), "G05 · un invité absent ne tourne aucun cran")
	guest.absent = false
	await _hold(guest, 2)
	t.check(used == [[NetSync.GUEST_SLOT, 1]],
		"G05 · l'invité qui revient garde son premier appui (une seule fois) %s" % [used])
	guest.intent.interact_held = false

	# Allié à terre tout près : la touche relève, aucun cran ne tourne.
	used.clear()
	guest.global_position = Vector2(310.0, t.FLOOR_Y)
	guest.health.hp = 0
	guest.state = Hero.State.DEAD
	await t._frames(2)
	await _hold(host, 3)
	t.check(used.is_empty(), "G05 · relever un allié à terre ne tourne aucun cran %s" % [used])
	host.intent.interact_held = false
	await t._cleanup(world)


## La touche est remise à chaque image (le jeu relit les commandes à chaque image).
func _hold(h: Hero, frames: int) -> void:
	for i: int in frames:
		h.intent.interact_held = true
		await t.get_tree().physics_frame
