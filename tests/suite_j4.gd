extends RefCounted
## Tests J4 hors réseau.
## Sous-lot réseau : prédiction locale de l'invité (déterminisme du rejeu, lissage, aucune
## autorité locale), file d'intentions de l'hôte.
## Conflit des communautés : voir les fonctions test_conflict_* (ajoutées au fil du lot).

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const DUMMY_SCENE: PackedScene = preload("res://scenes/enemies/training_dummy.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	t.check(Hero.GUEST_SLOT_ID == NetSync.GUEST_SLOT, "Coherence : slot invite identique dans Hero et NetSync")
	await test_prediction_replay_is_deterministic(SABREUR)
	await test_prediction_replay_is_deterministic(MAGE)
	await test_prediction_never_has_authority()
	await test_visual_offset_smoothing()
	await test_host_input_queue()
	await test_guest_cannot_accelerate()
	await test_guest_invulnerability_uses_host_time()
	await test_predicted_revive_is_local_only()
	await test_reconcile_respects_airborne_state()
	await (preload("res://tests/suite_j4_conflict.gd").new()).run(runner)


func frames(n: int) -> void:
	await t._frames(n)


## Script d'intentions varié : course, saut, attaque, esquive, demi-tour, descente.
func scripted_intent(i: int) -> HeroIntent:
	var it := HeroIntent.new()
	it.move = 1.0 if (i / 40) % 2 == 0 else -1.0
	it.jump_pressed = i % 37 == 5
	it.jump_held = i % 37 < 20
	it.attack_pressed = i % 23 == 3
	it.dodge_pressed = i % 53 == 30
	it.zone_pressed = i == 70
	return it


func test_prediction_replay_is_deterministic(data: HeroData) -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	var host := arena.hero
	host.use_device_input = false
	host.apply_data(data)
	host.global_position = Vector2(480, 320)
	var client: Hero = HERO_SCENE.instantiate()
	client.data = data
	arena.add_child(client)
	client.predicted = true
	await frames(5)
	var start: Array = host.movement_state()
	var dt: float = 1.0 / Engine.physics_ticks_per_second
	# L'hôte simule normalement (ses _physics_process désactivés pour piloter pas à pas).
	host.set_physics_process(false)
	var intents: Array[HeroIntent] = []
	for i: int in 150:
		intents.append(scripted_intent(i))
	for it: HeroIntent in intents:
		host.intent.copy_from(it)
		host.step(dt)
		host.intent.clear_edges()
	# L'invité repart du même état et rejoue les mêmes intentions en mode prédiction.
	client.set_movement_state(start)
	client.refresh_floor()
	for it: HeroIntent in intents:
		client.intent.copy_from(it)
		client.predict_step(dt)
		client.intent.clear_edges()
	var gap: float = client.global_position.distance_to(host.global_position)
	t.check(gap < 0.01 and client.state == host.state and client.facing == host.facing,
		"Prediction %s : 150 pas rejoues depuis l'etat de l'hote -> meme position (ecart %.4f px), meme etat" % [data.display_name, gap])
	arena.queue_free()
	await frames(2)


func test_prediction_never_has_authority() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	var dummy: TrainingDummy = DUMMY_SCENE.instantiate()
	dummy.position = Vector2(520, 320)
	arena.actors.add_child(dummy)
	for data: HeroData in [SABREUR, MAGE]:
		var h: Hero = HERO_SCENE.instantiate()
		h.data = data
		h.position = Vector2(500, 320)
		arena.add_child(h)
		h.predicted = true
		await frames(3)
		var dt: float = 1.0 / Engine.physics_ticks_per_second
		for i: int in 40:
			h.intent.attack_pressed = i % 5 == 0
			h.intent.attack_held = true
			h.intent.zone_pressed = i == 10
			h.predict_step(dt)
			h.intent.clear_edges()
			await frames(1)
		var projectiles: int = arena.get_children().filter(func(n: Node) -> bool: return n is Projectile).size()
		t.check(dummy.total_damage == 0 and projectiles == 0 and h.zone_cd.remaining > 0.0,
			"Prediction %s : attaques et zone jouees localement (recharge, verrou) mais AUCUN degat ni projectile local" % data.display_name)
		h.queue_free()
		await frames(1)
	arena.queue_free()
	await frames(2)


func test_visual_offset_smoothing() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	var h := arena.hero
	h.predicted = true
	await frames(2)
	arena.net.mode = NetSync.Mode.CLIENT
	var auth: Array = h.movement_state()
	auth[0] = h.global_position + Vector2(12, 0)
	arena.net.reconcile(h, auth, 0, false)
	var after_correction: Vector2 = h.global_position + h.visual_offset
	t.check(h.visual_offset.length() > 11.0 and after_correction.distance_to(auth[0] - Vector2(12, 0)) < 0.5,
		"Lissage : correction de 12 px -> l'affichage ne saute pas (ecart absorbe visuellement)")
	await frames(30)
	t.check(h.visual_offset.length() < 0.5, "Lissage : l'ecart visuel disparait en moins de 0,5 s (reste %.2f px)" % h.visual_offset.length())
	var snaps0: int = arena.net.prediction_snaps
	auth = h.movement_state()
	auth[0] = h.global_position + Vector2(120, 0)
	arena.net.reconcile(h, auth, 0, false)
	t.check(h.visual_offset == Vector2.ZERO and arena.net.prediction_snaps == snaps0 + 1,
		"Lissage : ecart enorme (120 px, ex. recul ou reapparition) -> recalage franc, compte comme tel")
	arena.net.mode = NetSync.Mode.SOLO
	h.predicted = false
	arena.queue_free()
	await frames(2)


func test_host_input_queue() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	arena.spawn_guest(&"mage")
	var net := arena.net
	net.mode = NetSync.Mode.HOST
	net._guest_peer = 0
	net._reset_input_tracking()
	# Cinq paquets arrivés d'un coup (à-coup réseau) dont un appui d'attaque au 2e.
	var g := arena.hero_for_slot(2)
	await frames(10)
	var x0: float = g.global_position.x
	for s: int in range(1, 6):
		net._rpc_input(PackedFloat32Array([1, 0, 0, 0, 0, 1 if s >= 2 else 0, 0, 0, s]))
	await frames(1)
	var ack1: int = net._last_applied_seq
	await frames(1)
	var ack2: int = net._last_applied_seq
	await frames(1)
	var ack3: int = net._last_applied_seq
	t.check(ack1 == 3 and ack2 == 4 and ack3 == 5, "File d'intentions : rafale de 5 -> reserve de 3 pas puis 1 par image, rien de perdu (accuses %d, %d, %d)" % [ack1, ack2, ack3])
	t.check(net._last_counts[1] == 1 and g.global_position.x > x0, "File d'intentions : l'appui et le mouvement des paquets rattrapes sont appliques")
	# Paquet perdu (séquence 6 jamais reçue) : le pas manquant est comblé (un pas par intention émise).
	await frames(3)
	var gx: float = g.global_position.x
	var vx: float = absf(g.velocity.x)
	net._rpc_input(PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 7]))
	await frames(1)
	var moved: float = g.global_position.x - gx
	t.check(net._last_applied_seq == 7 and vx > 20.0 and moved > 1.5 * vx / Engine.physics_ticks_per_second,
		"File d'intentions : paquet perdu -> pas comble (2 pas pour la sequence 7, %.1f px)" % moved)
	net.mode = NetSync.Mode.SOLO
	arena.queue_free()
	await frames(2)


## Revue réseau : un invité qui envoie 3 intentions par image (ou des séquences trouées) ne doit
## pas faire avancer son héros plus vite qu'un pas par image de l'hôte en moyenne.
func test_guest_cannot_accelerate() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	arena.spawn_guest(&"mage")
	var net := arena.net
	net.mode = NetSync.Mode.HOST
	net._guest_peer = 0
	net._reset_input_tracking()
	await frames(2)
	var seq: int = 0
	var g := arena.hero_for_slot(2)
	var x0: float = g.global_position.x
	var steps: int = 0
	for f: int in 60:
		for k: int in 3:  # 3 paquets par image, dont des sauts de séquence (+3)
			seq += 3 if k == 2 else 1
			net._rpc_input(PackedFloat32Array([1, 0, 0, 0, 0, 0, 0, 0, seq]))
		var before: int = net._step_tokens
		await frames(1)
		steps += mini(before + 1, NetSync.MAX_INPUT_QUEUE) - net._step_tokens  # jetons consommés = pas simulés
	var dist: float = g.global_position.x - x0
	var max_dist: float = g.data.run_speed * (60.0 + NetSync.MAX_INPUT_QUEUE) / Engine.physics_ticks_per_second + 1.0
	t.check(steps <= 60 + NetSync.MAX_INPUT_QUEUE and dist <= max_dist,
		"Anti-acceleration : 180 intentions forgees en 60 images -> %d pas, %.0f px parcourus (max %.0f px a vitesse normale)" % [steps, dist, max_dist])
	net.mode = NetSync.Mode.SOLO
	arena.queue_free()
	await frames(2)


## Revue réseau : l'invulnérabilité du héros invité se décompte au temps de l'hôte, même si les
## intentions arrivent au compte-gouttes.
func test_guest_invulnerability_uses_host_time() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	var g := arena.spawn_guest(&"mage")
	var net := arena.net
	net.mode = NetSync.Mode.HOST
	net._guest_peer = 0
	net._reset_input_tracking()
	await frames(2)
	net._rpc_input(PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 1]))
	await frames(1)
	g.health.invulnerable_time = 0.5
	# 0,4 s avec une seule intention reçue toutes les 200 ms.
	for i: int in 24:
		if i % 12 == 0:
			net._rpc_input(PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 2 + i]))
		await frames(1)
	t.check(g.health.invulnerable_time < 0.15, "Invulnerabilite de l'invite decomptee au temps de l'hote (reste %.2f s apres 0,4 s, intentions espacees)" % g.health.invulnerable_time)
	net.mode = NetSync.Mode.SOLO
	arena.queue_free()
	await frames(2)


## Revue réseau : une réanimation PRÉDITE chez l'invité ne touche jamais l'autre héros.
func test_predicted_revive_is_local_only() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	arena.auto_respawn = false  # l'équipe solo à terre ne doit pas réapparaître pendant le test
	var down := arena.hero
	down.receive_hit(DamageInfo.make(9999, &"t"), null)
	await frames(2)
	var p: Hero = HERO_SCENE.instantiate()
	p.data = MAGE
	arena.add_child(p)
	p.global_position = down.global_position + Vector2(10, 0)
	p.predicted = true
	await frames(3)
	var revived: Array[int] = [0]
	down.revived.connect(func() -> void: revived[0] += 1)
	var dt: float = 1.0 / Engine.physics_ticks_per_second
	for i: int in 200:
		p.intent.interact_held = true
		p.predict_step(dt)
		await frames(1)
	t.check(down.is_dead() and down.revive_progress == 0.0 and revived[0] == 0,
		"Prediction : maintenir « relever » chez l'invite ne releve personne localement (decision de l'hote)")
	p.queue_free()
	arena.queue_free()
	await frames(2)


## Revue réseau : l'hôte dit « en l'air » (juste après un saut) alors que la copie locale est au
## sol -> après réconciliation, le héros n'est pas recollé au sol (pas de second saut local).
func test_reconcile_respects_airborne_state() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"refuge"
	t.add_child(arena)
	await frames(2)
	var host := arena.hero
	host.use_device_input = false
	host.global_position = Vector2(480, 320)
	await frames(20)
	var ground: Array = host.movement_state()
	host.intent.jump_pressed = true
	host.intent.jump_held = true
	await frames(2)
	var auth: Array = host.movement_state()
	var client: Hero = HERO_SCENE.instantiate()
	client.data = host.data
	arena.add_child(client)
	client.predicted = true
	client.global_position = Vector2(480, 320)
	await frames(10)
	client.set_movement_state(ground)
	client.refresh_floor()
	var on_floor_before: bool = client.is_on_floor()
	client.set_movement_state(auth)
	client.refresh_floor()
	t.check(on_floor_before and not bool(auth[20]) and not client.is_on_floor() and client.global_position == auth[0],
		"Reconciliation : etat « en l'air » de l'hote respecte (pas de recollage au sol, position exacte)")
	client.queue_free()
	arena.queue_free()
	await frames(2)
