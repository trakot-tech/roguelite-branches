extends RefCounted
## Tests J2 hors réseau (même processus) : logique d'équipe, réanimation, crédit de victoire,
## invité absent, sérialisation des instantanés, coups simultanés, plateforme du Mage,
## et situations défavorables (défaites, équipe à terre).
## Les tests à DEUX VRAIES INSTANCES Godot sont dans tests/net_test_driver.gd (tools/run_net_tests.sh).

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FLOOR_Y: float = 320.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_intent_packing()
	await test_input_loss_tolerance()
	await test_swap_rules()
	await test_no_double_defeat()
	await test_wipe_resets_encounter()
	await test_survivor_real_fight()
	await test_coop_platform_targeting()
	await test_revive_flow()
	await test_revive_is_risky()
	await test_downed_not_targeted()
	await test_team_wipe()
	await test_survivor_victory_credits_team()
	await test_absent_guest()
	await test_snapshot_round_trip()
	await test_simultaneous_hits()
	await test_mage_platform_not_safe()
	await test_unfavourable_situations()


# --- Aides ----------------------------------------------------------------

func coop_arena(enc: StringName = &"training") -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = enc
	arena.auto_respawn = false
	t.add_child(arena)
	await frames(2)
	arena.hero.use_device_input = false
	arena.spawn_guest(&"mage")
	await frames(2)
	return arena


func frames(n: int) -> void:
	await t._frames(n)


func free_arena(arena: Node) -> void:
	arena.queue_free()
	await frames(2)


func place(h: Hero, x: float) -> void:
	h.global_position = Vector2(x, FLOOR_Y)
	h.velocity = Vector2.ZERO


# --- Intentions -----------------------------------------------------------

func test_intent_packing() -> void:
	var a := HeroIntent.new()
	a.move = -1.0
	a.aim = Vector2(0.5, -1)
	a.attack_pressed = true
	a.jump_held = true
	a.interact_held = true
	var b := HeroIntent.new()
	b.merge_packed(a.pack())
	t.check(b.move == -1.0 and b.aim == Vector2(0.5, -1) and b.attack_pressed and b.jump_held and b.interact_held and not b.zone_pressed,
		"Reseau : intention compactee puis restituee a l'identique")
	var c := HeroIntent.new()
	c.dodge_pressed = true
	b.merge_packed(c.pack())
	t.check(b.attack_pressed and b.dodge_pressed, "Reseau : deux paquets avant un pas de l'hote -> aucun appui perdu")
	b.clear_edges()
	t.check(not b.attack_pressed and not b.dodge_pressed and b.move == 0.0, "Reseau : fronts consommes une seule fois")
	var bad := HeroIntent.new()
	bad.merge_packed(PackedFloat32Array([9.0, -7.0, 3.0, 0.0]))
	t.check(bad.move == 1.0 and bad.aim == Vector2(-1, 1), "Reseau : valeurs hors bornes recues de l'invite bornees par l'hote")
	bad.merge_packed(PackedFloat32Array([NAN, INF, -INF, NAN]))
	t.check(bad.move == 0.0 and bad.aim == Vector2.ZERO, "Reseau : NaN / infini recus de l'invite neutralises")


## J4 : l'hôte met les intentions en file (une par image) ; ici on vide la file directement.
func drain_inputs(net: NetSync) -> void:
	while not net._input_queue.is_empty():
		net._apply_input_packet(net._input_queue.pop_front())


## Paquets d'intention non fiables : un paquet perdu ne fait perdre aucun appui,
## un paquet en retard (séquence ancienne) est ignoré. Logique hôte appelée directement.
func test_input_loss_tolerance() -> void:
	var arena := await coop_arena()
	var net := arena.net
	net.mode = NetSync.Mode.HOST
	net._guest_peer = 0  # hors RPC, l'expéditeur vaut 0
	net._reset_input_tracking()
	var p1 := PackedFloat32Array([0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 1])
	var lost := PackedFloat32Array([0, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 2])  # appui attaque… perdu
	var p3 := PackedFloat32Array([1, 0, 0, 0, 0, 1, 0, 0, 0, 0, 0, 0, 0, 0, 3])  # compteur toujours à 1
	net._rpc_input(p1)
	net._rpc_input(p3)
	drain_inputs(net)
	t.check(net._remote_intent.attack_pressed and net._remote_intent.move == 1.0, "Reseau : appui contenu dans un paquet perdu quand meme applique (compteurs cumules)")
	net._remote_intent.clear_edges()
	net._rpc_input(lost)
	drain_inputs(net)
	t.check(not net._remote_intent.attack_pressed and net._remote_intent.move == 1.0, "Reseau : paquet en retard ignore (pas de double appui)")
	net._rpc_input(PackedFloat32Array([0, 0, 0, 0, 0, NAN, 0, 0, 0, 0, 0, 0, 0, 0, 4]))
	drain_inputs(net)
	t.check(not net._remote_intent.attack_pressed, "Reseau : compteur NaN ignore")
	net._rpc_input(PackedFloat32Array([0, 0, 0]))
	t.check(net.inputs_received == 3, "Reseau : paquet de taille invalide rejete")
	net.mode = NetSync.Mode.SOLO
	t.check(NetSync.is_valid_token("abcd1234") and not NetSync.is_valid_token("") and not NetSync.is_valid_token("abc") and not NetSync.is_valid_token("a b c d e f"),
		"Reseau : jetons de reconnexion valides et invalides distingues")
	await free_arena(arena)


func test_swap_rules() -> void:
	var arena := await coop_arena()
	var g := arena.hero_for_slot(2)
	g.receive_hit(DamageInfo.make(50, &"t"), null)
	await frames(50)
	g.intent.zone_pressed = true
	await frames(2)
	await frames(15)  # fin du verrou de la zone : changement autorisé seulement à l'état normal
	var zone_frac: float = g.zone_cd.remaining / g.data.zone_cooldown
	t.check(arena.swap_hero_for_slot(2), "Changement de heros : accepte debout")
	t.check(g.data == SABREUR and g.health.hp == 50 and absf(g.zone_cd.remaining / g.data.zone_cooldown - zone_frac) < 0.02,
		"Changement de heros : aucun soin ni recharge offerts (PV %d, zone %.1f s)" % [g.health.hp, g.zone_cd.remaining])
	t.check(not arena.swap_hero_for_slot(2) and g.data == SABREUR, "Changement de heros : refuse s'il est repete trop vite")
	await free_arena(arena)


func test_no_double_defeat() -> void:
	var arena := await coop_arena(&"grunts")
	arena.hero.receive_hit(DamageInfo.make(500, &"t"), null)
	arena.hero_for_slot(2).receive_hit(DamageInfo.make(500, &"t"), null)
	arena.set_guest_absent(true)
	await frames(2)
	t.check(arena.outcomes.size() == 1, "Equipe : deconnexion apres une defaite -> pas de seconde defaite")
	await free_arena(arena)


# --- Réanimation ------------------------------------------------------------

func test_revive_flow() -> void:
	var arena := await coop_arena()
	var host := arena.hero
	var guest := arena.hero_for_slot(2)
	place(host, 400.0)
	place(guest, 420.0)
	await frames(3)
	guest.receive_hit(DamageInfo.make(500, &"t"), null)
	t.check(guest.is_dead() and not host.is_dead(), "Coop : J2 a terre, J1 debout (PV individuels)")
	t.check(arena.outcomes.is_empty(), "Coop : un seul heros a terre n'est pas une defaite d'equipe")
	host.intent.interact_held = true
	await frames(10)
	t.check(host.is_reviving() and guest.revive_progress > 0.0, "Reanimation : maintenir interagir pres de l'allie demarre la reanimation")
	await frames(int(Hero.REVIVE_TIME * 60.0) + 5)
	t.check(not guest.is_dead() and guest.health.hp == ceili(guest.health.max_hp * Hero.REVIVE_HP_RATIO),
		"Reanimation : J2 releve avec %d %% de ses PV (%d)" % [int(Hero.REVIVE_HP_RATIO * 100), guest.health.hp])
	t.check(guest.health.is_invulnerable() and host.state == Hero.State.NORMAL, "Reanimation : courte invulnerabilite du releve, releveur libere")
	host.intent.interact_held = false
	# Trop loin : pas de réanimation.
	guest.receive_hit(DamageInfo.make(500, &"t"), null)
	place(host, 200.0)
	host.intent.interact_held = true
	await frames(30)
	t.check(not host.is_reviving() and guest.revive_progress == 0.0, "Reanimation : impossible hors de portee (%d px)" % int(Hero.REVIVE_RANGE))
	await free_arena(arena)


func test_revive_is_risky() -> void:
	var arena := await coop_arena()
	var host := arena.hero
	var guest := arena.hero_for_slot(2)
	place(host, 400.0)
	place(guest, 420.0)
	await frames(3)
	guest.receive_hit(DamageInfo.make(500, &"t"), null)
	host.intent.interact_held = true
	await frames(30)
	host.intent.attack_pressed = true
	host.intent.zone_pressed = true
	await frames(2)
	t.check(host.is_reviving() and not arena.get_children().any(func(n: Node) -> bool: return n is Projectile) and host.zone_cd.is_ready(),
		"Reanimation risquee : aucune attaque possible pendant la reanimation")
	var x0: float = host.global_position.x
	await frames(10)
	t.check(absf(host.global_position.x - x0) < 0.5, "Reanimation risquee : le releveur est immobile")
	host.receive_hit(DamageInfo.make(10, &"t", Vector2(100, -50)), null)
	await frames(2)
	t.check(not host.is_reviving() and guest.revive_progress == 0.0 and guest.is_dead(), "Reanimation risquee : un coup recu interrompt et remet la jauge a zero")
	await frames(60)
	host.intent.interact_held = true
	await frames(20)
	host.intent.move = 1.0
	await frames(2)
	t.check(not host.is_reviving() and guest.revive_progress == 0.0, "Reanimation : bouger annule la reanimation")
	await free_arena(arena)


func test_downed_not_targeted() -> void:
	var arena := await coop_arena(&"grunts")
	var host := arena.hero
	var guest := arena.hero_for_slot(2)
	var grunt: Grunt = null
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			grunt = n
			break
	place(guest, grunt.global_position.x - 20.0)
	place(host, grunt.global_position.x - 150.0)
	guest.receive_hit(DamageInfo.make(500, &"t"), null)
	await frames(5)
	t.check(grunt.target == host, "Coop : les ennemis ignorent un heros a terre et visent le partenaire debout")
	await free_arena(arena)


func test_team_wipe() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"grunts"
	t.add_child(arena)
	await frames(2)
	arena.hero.use_device_input = false
	arena.spawn_guest(&"sabreur")
	await frames(2)
	arena.hero.receive_hit(DamageInfo.make(500, &"t"), null)
	t.check(arena.outcomes.is_empty(), "Equipe : J1 a terre seul -> pas encore de defaite")
	arena.hero_for_slot(2).receive_hit(DamageInfo.make(500, &"t"), null)
	t.check(arena.outcomes.size() == 1 and arena.outcomes[0]["result"] == "defeat" and arena.outcomes[0]["slots"] == [1, 2],
		"Equipe : tous a terre -> defaite d'equipe enregistree pour J1 et J2")
	await frames(int(TestArena.RESPAWN_DELAY * 60.0) + 10)
	t.check(not arena.hero.is_dead() and not arena.hero_for_slot(2).is_dead() and arena.hero_for_slot(2).health.hp == arena.hero_for_slot(2).health.max_hp,
		"Equipe : reapparition des deux heros dans l'arene de test")
	await free_arena(arena)


func test_survivor_victory_credits_team() -> void:
	var arena := await coop_arena(&"boss")
	var host := arena.hero
	var guest := arena.hero_for_slot(2)
	host.receive_hit(DamageInfo.make(500, &"t"), null)
	place(guest, arena.boss.global_position.x - 60.0)
	arena.boss.health.hp = 5
	arena.boss.receive_hit(DamageInfo.from_player(2, 10, &"mage_bolt"), null)
	await frames(3)
	var last: Dictionary = arena.outcomes[-1] if not arena.outcomes.is_empty() else {}
	t.check(last.get("result", "") == "victory" and last.get("slots", []) == [1, 2],
		"Victoire : le survivant (J2) bat le boss -> victoire creditee a J1 (a terre) ET J2")
	t.check(not host.is_dead(), "Victoire : le heros a terre est releve a la fin du combat")
	t.check(arena.outcomes.size() == 1, "Victoire : un seul resultat enregistre (pas de double credit)")
	await free_arena(arena)


func test_absent_guest() -> void:
	var arena := await coop_arena(&"grunts")
	var guest := arena.hero_for_slot(2)
	guest.receive_hit(DamageInfo.make(30, &"t"), null)
	await frames(50)
	arena.set_guest_absent(true)
	await frames(3)
	t.check(not guest.is_in_group(&"heroes") and not guest.visible and guest.collision_layer == 0, "Deconnexion : heros de l'invite retire du jeu (ni cible, ni visible, ni collision)")
	t.check(arena.outcomes.is_empty(), "Deconnexion : l'hote seul debout -> pas de defaite")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			(n as Enemy).health.hp = 1
			(n as Enemy).receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await frames(3)
	t.check(not arena.outcomes.is_empty() and arena.outcomes[-1]["slots"] == [1, 2], "Deconnexion : l'invite (place reservee) est credite de la victoire")
	arena.set_guest_absent(false)
	t.check(guest.is_in_group(&"heroes") and guest.visible and guest.health.hp == 70, "Reconnexion : heros restitue avec ses PV (70)")
	await free_arena(arena)


# --- Sérialisation ------------------------------------------------------------

func test_snapshot_round_trip() -> void:
	var host_arena := await coop_arena(&"boss")
	host_arena.boss.target = host_arena.boss._find_target()
	host_arena.boss.start_attack(host_arena.boss.volley)
	host_arena.hero_for_slot(2).receive_hit(DamageInfo.make(500, &"t"), null)
	host_arena.hero.intent.attack_pressed = true
	await frames(12)
	var snap: Dictionary = host_arena.net.build_snapshot()
	# Figer l'hôte : la comparaison porte sur l'état au moment de l'instantané.
	host_arena.process_mode = Node.PROCESS_MODE_DISABLED
	var bytes: int = var_to_bytes(snap).size()
	var client_arena: TestArena = ARENA_SCENE.instantiate()
	client_arena.position = Vector2(0, 2000)  # hors de la zone physique du test hôte
	t.add_child(client_arena)
	await frames(2)
	client_arena.net.mode = NetSync.Mode.CLIENT
	client_arena.local_slot = 2
	client_arena.hero.process_mode = Node.PROCESS_MODE_DISABLED
	client_arena.client_apply_snapshot(snap)
	await frames(1)
	var ok_heroes: bool = true
	for slot: int in [1, 2]:
		var a := host_arena.hero_for_slot(slot)
		var b := client_arena.hero_for_slot(slot)
		ok_heroes = ok_heroes and b != null and b.global_position == a.global_position and b.health.hp == a.health.hp and b.state == a.state and b.data == a.data
	if not ok_heroes:
		for slot: int in [1, 2]:
			var a := host_arena.hero_for_slot(slot)
			var b := client_arena.hero_for_slot(slot)
			print("  diag slot ", slot, " hote=", a.global_position, a.health.hp, a.state, a.data.hero_id, " invite=", b.global_position if b else null, b.health.hp if b else -1, b.state if b else -1, b.data.hero_id if b else "")
	t.check(ok_heroes, "Instantane : heros identiques chez l'invite (position, PV, etat, personnage)")
	var host_boss := host_arena.boss
	var cb: BossDraft = null
	for n: Node in client_arena.actors.get_children():
		if n is BossDraft:
			cb = n
	t.check(cb != null and cb.phase == host_boss.phase and cb.current == cb.volley and cb.volley_landings() == host_boss.volley_landings(),
		"Instantane : telegraphe du boss reconstruit a l'identique (phase, attaque, marques)")
	t.check(cb != null and cb.process_mode == Node.PROCESS_MODE_DISABLED, "Instantane : chez l'invite, les ennemis ne sont jamais simules")
	t.check(client_arena.net.client_entity_count(&"proj") == host_arena.get_children().filter(func(n: Node) -> bool: return n is Projectile).size(),
		"Instantane : projectiles du heros repliques")
	t.check(bytes < 16000, "Instantane : taille %d octets (60/s -> %.0f Ko/s)" % [bytes, bytes * 60.0 / 1024.0])
	# Disparition : ce qui n'est plus dans l'instantané est retiré chez l'invité.
	snap["n"] = []
	client_arena.client_apply_snapshot(snap)
	await frames(1)
	t.check(client_arena.net.client_entity_count() == 0, "Instantane : entites disparues retirees chez l'invite")
	await free_arena(client_arena)
	await free_arena(host_arena)


func test_simultaneous_hits() -> void:
	var arena := await coop_arena(&"training")
	var host := arena.hero
	var guest := arena.hero_for_slot(2)
	var dummy: TrainingDummy = null
	for n: Node in arena.actors.get_children():
		if n is TrainingDummy and n.global_position.y == FLOOR_Y:
			dummy = n
			break
	# Deux Sabreurs de part et d'autre du mannequin, coup déclenché dans la MÊME frame physique.
	guest.apply_data(SABREUR)
	place(host, dummy.global_position.x - 22.0)
	place(guest, dummy.global_position.x + 22.0)
	host.facing = 1
	guest.facing = -1
	await frames(5)
	var before: int = dummy.total_damage
	var ticks: Array[int] = []
	dummy.health.damaged.connect(func(_info: DamageInfo, _hp: int) -> void: ticks.append(Engine.get_physics_frames()))
	host.intent.attack_pressed = true
	guest.intent.attack_pressed = true
	await frames(7)  # fenêtre de préparation du Sabreur, contact au tick 5
	var same_frame: int = dummy.total_damage - before
	var hit: int = int(SabreurKit.COMBO[0]["damage"])
	t.check(same_frame == 2 * hit and ticks.size() == 2 and ticks[0] == ticks[1], "Coups simultanes : deux coups dans la meme frame physique, tous deux comptes (%d / %d)" % [same_frame, 2 * hit])
	# Mise à mort simultanée : une seule victoire.
	arena.load_encounter(&"grunts")
	await frames(2)
	var grunts: Array[Enemy] = []
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			grunts.append(n)
	var cleared: Array[int] = [0]
	arena.encounter_cleared.connect(func(_e: StringName) -> void: cleared[0] += 1)
	for g: Enemy in grunts:
		g.health.hp = 1
	for g: Enemy in grunts:
		g.receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
		g.receive_hit(DamageInfo.from_player(2, 5, &"t"), null)
	await frames(3)
	t.check(cleared[0] == 1 and arena.outcomes.size() == 1, "Coups simultanes : deux coups mortels sur la meme cible -> une seule mort, une seule victoire")
	t.check(grunts[0].last_hit_by.has(1) and not grunts[0].last_hit_by.has(2), "Attribution : le coup qui tue est attribue a son auteur ; le coup sur un ennemi deja mort est ignore")
	await free_arena(arena)


# --- Vigilance J1-b : plateforme du Mage --------------------------------------

func test_mage_platform_not_safe() -> void:
	for defended: bool in [false, true]:
		var arena: TestArena = ARENA_SCENE.instantiate()
		arena.start_encounter = &"boss"
		arena.auto_respawn = false
		var h: Hero = arena.get_node("Hero")
		h.data = MAGE
		h.use_device_input = false
		t.add_child(arena)
		await frames(2)
		# Le Mage se poste sur la plateforme droite, au-dessus du boss, et tire vers le bas.
		h.global_position = Vector2(525, 262)
		var boss_hp0: int = arena.boss.health.hp
		var attacks: Dictionary = {}
		var bot: HeroBot = null
		if defended:
			bot = HeroBot.new()
			bot.hero = h
			bot.offense_enabled = false
			arena.add_child(bot)
		for i: int in 900:
			await frames(1)
			var b := arena.boss
			if b != null and b.phase == Enemy.Phase.WINDUP and b.current != null:
				attacks[b.current.id] = int(attacks.get(b.current.id, 0)) + (1 if b.phase_time > b.current.windup - 0.02 else 0)
			if not defended:
				h.intent.aim = Vector2(0, 1)
				h.intent.attack_held = true
		if not defended:
			t.check(h.damage_taken > 0, "Plateforme : un Mage passif poste en hauteur est touche (%d degats en 15 s) -> pas de refuge" % h.damage_taken)
			t.check(int(attacks.get(&"boss_volley", 0)) > int(attacks.get(&"boss_charge", 0)), "Plateforme : le boss privilegie la salve en cloche contre une cible en hauteur %s" % str(attacks))
			# Constat : debout sur la plateforme, les tirs horizontaux passent au-dessus du boss.
			t.check(arena.boss.health.hp == boss_hp0, "Plateforme : posture non offensive — immobile en hauteur, le Mage ne touche pas le boss (%d -> %d PV)" % [boss_hp0, arena.boss.health.hp])
		else:
			# Mesure, pas preuve d'équité : un bot n'est pas un joueur.
			t.check(h.damage_taken < 100, "Plateforme : en reagissant (bot 0,25 s), le Mage survit 15 s sur sa plateforme (%d degats subis) — mesure indicative" % h.damage_taken)
		await free_arena(arena)


# --- Situations défavorables ------------------------------------------------

func test_unfavourable_situations() -> void:
	# Héros passif face au boss : il doit perdre (le boss n'est pas inoffensif).
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"boss"
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	var frames_alive: int = 0
	while not arena.hero.is_dead() and frames_alive < 60 * 90:
		await frames(1)
		frames_alive += 1
	t.check(arena.hero.is_dead() and not arena.outcomes.is_empty() and arena.outcomes[-1]["result"] == "defeat",
		"Defaite : un heros qui ne fait rien tombe face au boss (en %.0f s) -> defaite, aucun credit de victoire" % (frames_alive / 60.0))
	await free_arena(arena)
	# Réflexes très lents (0,8 s) : les dégâts subis doivent devenir réels.
	arena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"boss"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.use_device_input = false
	t.add_child(arena)
	var bot := HeroBot.new()
	bot.hero = h
	bot.reaction_delay = 0.8
	arena.add_child(bot)
	for i: int in 60 * 25:
		await frames(1)
		if h.is_dead() or arena.boss == null or not is_instance_valid(arena.boss) or not arena.boss.is_alive():
			break
	t.check(h.damage_taken > 0, "Difficulte : reflexes lents (0,8 s) -> le joueur est puni (%d degats subis)" % h.damage_taken)
	await free_arena(arena)
	# Encerclement par 4 ennemis sans réagir : défaite.
	arena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"grunts"
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	await frames(2)
	arena.hero.global_position = Vector2(1050, FLOOR_Y)
	for i: int in 60 * 30:
		await frames(1)
		if arena.hero.is_dead():
			break
	t.check(arena.hero.is_dead(), "Defaite : un heros immobile au milieu des ennemis finit a terre")
	await free_arena(arena)


# --- Ajouts après revue -------------------------------------------------------

## Une défaite d'équipe rejoue la rencontre ENTIÈRE : on ne peut pas user le boss par des wipes.
func test_wipe_resets_encounter() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"boss"
	t.add_child(arena)
	await frames(2)
	arena.hero.use_device_input = false
	arena.spawn_guest(&"mage")
	await frames(2)
	var old_boss := arena.boss
	old_boss.health.hp = 10
	arena.hero.receive_hit(DamageInfo.make(500, &"t"), null)
	arena.hero_for_slot(2).receive_hit(DamageInfo.make(500, &"t"), null)
	# Un coup tardif (zone du Mage, projectile) pendant le délai ne doit pas transformer la défaite en victoire.
	old_boss.receive_hit(DamageInfo.from_player(2, 50, &"mage_burst"), null)
	await frames(2)
	t.check(arena.outcomes.size() == 1 and arena.outcomes[0]["result"] == "defeat", "Equipe : boss acheve apres le wipe -> la defaite reste, aucune victoire")
	await frames(int(TestArena.RESPAWN_DELAY * 60.0) + 10)
	t.check(arena.boss != null and arena.boss != old_boss and arena.boss.health.hp == arena.boss.health.max_hp,
		"Equipe : apres un wipe, la rencontre est rejouee (boss neuf, PV pleins)")
	await free_arena(arena)


## Vraie victoire de survivant : J1 tombe d'entrée, J2 (Mage piloté par le bot) affronte seul
## le boss à PV pleins. La victoire doit être créditée aux deux.
func test_survivor_real_fight() -> void:
	var arena := await coop_arena(&"boss")
	arena.hero.receive_hit(DamageInfo.make(500, &"t"), null)
	var guest := arena.hero_for_slot(2)
	var bot := HeroBot.new()
	bot.hero = guest
	arena.add_child(bot)
	var n: int = 0
	while arena.outcomes.is_empty() and n < 60 * 150:
		await frames(1)
		n += 1
	var last: Dictionary = arena.outcomes[-1] if not arena.outcomes.is_empty() else {}
	t.check(last.get("result", "") == "victory" and last.get("slots", []) == [1, 2],
		"Victoire reelle : J2 seul bat le boss a PV pleins en %.0f s -> creditee a J1 (a terre) et J2 (%s)" % [n / 60.0, str(last)])
	await free_arena(arena)


## Coop : un Mage posté en hauteur ne peut pas se faire oublier pendant que le Sabreur
## occupe le boss — le boss répartit ses attaques et la salve atteint la plateforme.
func test_coop_platform_targeting() -> void:
	var arena := await coop_arena(&"boss")
	var sab := arena.hero
	var mage := arena.hero_for_slot(2)
	sab.global_position = Vector2(430, FLOOR_Y)
	mage.global_position = Vector2(115, 262)
	var boss_hp0: int = arena.boss.health.hp
	for i: int in 60 * 20:
		await frames(1)
		mage.intent.attack_held = true
		mage.facing = 1
	var on_mage: int = arena.boss.attacks_on.get(2, 0)
	var on_sab: int = arena.boss.attacks_on.get(1, 0)
	t.check(on_mage >= 2 and absi(on_mage - on_sab) <= 2, "Coop : le boss repartit ses attaques (J1 : %d, J2 sur plateforme : %d)" % [on_sab, on_mage])
	t.check(mage.damage_taken > 0, "Coop : le Mage passif poste en hauteur finit par etre touche (%d degats)" % mage.damage_taken)
	t.check(arena.boss.health.hp == boss_hp0, "Coop : posture non offensive — le Mage immobile en hauteur ne touche pas le boss (%d PV)" % arena.boss.health.hp)
	await free_arena(arena)
