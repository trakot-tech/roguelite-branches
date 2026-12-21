extends Node
## Pilote de test à DEUX VRAIES INSTANCES Godot (processus séparés, ENet en boucle locale).
## Ajouté par le menu (--net-test=SCENARIO) comme enfant de l'arène, au même chemin sur les deux
## instances : il communique par RPC réels. L'hôte orchestre et vérifie ; l'invité exécute ses
## commandes (intentions envoyées par le vrai canal réseau) et rapporte ce qu'IL affiche.
## Lancement groupé : tools/run_net_tests.sh. Temps réel (pas de --fixed-fps).
## Sortie : lignes « NET ok / NET ECHEC », puis « NETRESULT: X ok, Y echec(s) », code 0/1.

const RecetteTrames := preload("res://tests/recette_trames.gd")
const Cb28Ledger := preload("res://tests/cb28_progression_oracle.gd")

const SAFETY_TIMEOUT: float = 90.0
const SCENARIO_WAIT: float = 75.0
const GUEST_PROFILE_TECH: StringName = &"prison_givre"

var scenario: String = ""
var arena: TestArena
var net: NetSync

var _frame_samples: Dictionary = {}
var _frame_tick: int = 0
var _frame_chief: StringName = &""

var _passed: int = 0
var _failed: int = 0
var _reports: Dictionary = {}
# Historique d'observation côté invité, jamais des effets simulés par le test (GPT de Bobby, 17/12).
# Les flashes sont courts et peuvent disparaître entre deux rapports RPC.
var _observed_detonations: Dictionary = {}
var _next_report: int = 1
var _start_ms: int = 0
var _shots_dir: String = ""
var _timeout: float = SAFETY_TIMEOUT
## Relais : intention calculée par le bot de l'invité CÔTÉ HÔTE, envoyée à l'instance invitée qui la
## renvoie par le vrai canal d'entrée (latence totale = un aller-retour, comme un vrai joueur).
var _coop_door_bot: HeroBot
var _coop_door_visit: int = -1
var _relay: HeroIntent
var _relay_counts: Array[int] = NetSync.zero_counts()
var _relay_last: Array[int] = NetSync.zero_counts()
var _g04_local_walk: Dictionary = {}
var _cb05_trace_input := false
var _cb05_last_wire_held := false
var _cb28_before: Dictionary = {}
var _cb28_expected: Dictionary = {"xp": 0, "gold": 0, "essence": 0, "kills": 0, "elites": 0, "count": 0, "known": []}




func _ready() -> void:
	arena = get_parent()
	set_physics_process(false)
	# Enfant de l'arène : attendre qu'elle ait fini son _ready (NetSync, héros, connexion).
	if not arena.is_node_ready():
		await arena.ready
	net = arena.net

	if net.is_host() and _has_arg("--cb28-ledger"):
		arena.actors.child_entered_tree.connect(_cb28_watch_actor)
		for n: Node in arena.actors.get_children():
			_cb28_watch_actor(n)
		arena.sector_entered.connect(func(_sector: StringName, _entry: String) -> void: _cb28_watch_guest())
		net.joined.connect(func(_slot: int) -> void: _cb28_watch_guest())
	var bastion_seed := _arg("--bastion-loss-seed", "")
	if _has_arg("--bastion-fixture") and bastion_seed.is_valid_int():
		net.set_simulated_conditions(net.sim_latency_ms, net.sim_loss,
			int(bastion_seed) + (100000 if net.is_client() else 0))
	net.test_rescue_map_ack_delay_ms = int(_arg("--rescue-hold-map-ms", "0"))
	if net.is_client() and arena.net_config.get("organica_split_trial", false):
		SaveStore.test_count_write_path = arena.profile_path
		SaveStore.test_count_write_calls = 0
	var measure := _has_arg("--recette-trames")
	set_process(measure)
	if measure:
		GameSettings.effects_mode = 0
		Engine.max_fps = 60
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	set_physics_process(true)
	_start_ms = Time.get_ticks_msec()
	# Après les bots (-10) : le relais d'intention part avec la décision de la frame.
	process_physics_priority = Combat.PRIORITY_BOT + 5
	if scenario.begins_with("route") or scenario == "relay_client" or scenario == "chiefs" or scenario == "geolier" or scenario in ["corruption_duo", "ultimes_duo"] or scenario.begins_with("host_crash"):
		_timeout = 330.0
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--shots="):
			_shots_dir = arg.substr(8)
	if _has_arg("--cb16-exit"):
		_timeout = 270.0
	if scenario.contains("guest_profile") or scenario == "j8_previous":
		_timeout = 330.0
	print("NET pilote : scenario=%s" % scenario)
	# J8-b u5 : réglages de test de la carte coop (communs aux deux instances, chacune n'applique que son rôle).
	if _has_arg("--diverge"):
		arena.test_reject_local_map = true  # invité : refuse sa carte locale, réclame la grille de l'hôte
	if _arg("--grid-delay", "") != "":
		net.test_grid_delay_ms = int(_arg("--grid-delay", "0"))  # hôte : réponse de grille retardée
	if _has_arg("--grid-tamper"):
		net.test_grid_tamper_once = true  # hôte : identité falsifiée dans la 1re réponse
	if _has_arg("--stale-reply"):
		net.test_stale_reply = true  # hôte : répond même si la visite a changé
	if _has_arg("--site-shift"):
		arena.test_site_version_shift = 1  # invité : sa version locale des sites creusés diffère de celle de l'hôte
	if _has_arg("--leak-input"):
		net.test_leak_input = true  # invité : envoie ses commandes même en chargement
	if _arg("--load-timeout", "") != "":
		arena.client_load_timeout_s = float(_arg("--load-timeout", "10"))
	net.test_omit_coop_capability = scenario == "coop_biomes_ancien"
	arena.test_coop_plan_difference = _has_arg("--coop-plan-difference")
	if scenario == "client_version":
		# 9 : dernière version avant l’activation du Geôlier en coop.
		net.test_protocol = int(_arg("--protocol", "99"))
	match scenario:
		"relay_client":
			if _has_arg("--rescue-reaper-profile"):
				_lot5_unlock_reaper()
				check(arena.profile.faucheuse_unlocked() and arena.profile.save(arena.profile_path),
					"Secours Faucheuse : vrai profil initial débloqué dans le dossier invité de recette")
		"rescue_restart":
			_verify_rescue_restart.call_deferred()
		"rescue_full_peer":
			# Fixture : le client ne ferme pas lui-même après le refus ; la
			# fermeture observée doit venir du minuteur ENet de l’hôte.
			for connection: Dictionary in net.join_refused.get_connections():
				net.join_refused.disconnect(connection["callable"])
			for connection: Dictionary in net.server_lost.get_connections():
				net.server_lost.disconnect(connection["callable"])
			net.join_refused.connect(func(reason: String) -> void:
				if reason == "Partie complète":
					set_meta("refus_verifie", true)
				else:
					_finish(1))
			net.server_lost.connect(func() -> void:
				print("NET ferme par hote OFF : refus=%s" % get_meta("refus_verifie", false))
				net.close()  # le faux client de recette n’a pas le gestionnaire de fermeture UI
				_finish(0 if get_meta("refus_verifie", false) else 1))
		"rescue_late_peer":
			net.join_refused.connect(func(reason: String) -> void:
				print("NET secours tardif : %s" % reason)
				_finish(0 if reason == TestArena.COOP_RESCUE_EXPIRED else 1))
		"p04_g04_host", "p04_g04_off", "p04_g04_refusal_h":
			_timeout = 150.0
			_host_p04_g04.call_deferred()
		"p04_g04_refusal_c":
			net.join_refused.connect(func(reason: String) -> void:
				check(reason == P04Troncon.DUO_REFUSAL, "G04 : raison du refus lisible côté invité")
				_finish(0 if _failed == 0 else 1))
			net.joined.connect(func(_s: int) -> void: _finish(1))
		"cb05_revive_h":
			_timeout = 330.0
			_host_cb05_revive.call_deferred()
		"g10_solo", "g10_host":
			_timeout = 210.0
			_host_g10.call_deferred()
		"g10_client":
			_timeout = 210.0
			if _arg("--hero", "") == "faucheuse":
				_lot5_unlock_reaper()
		"g08_accueil_host":
			_timeout = 170.0
			_host_g08_accueil.call_deferred()
		"cb07_mode_h":
			_timeout = 60.0
			net.test_omit_g04_mode_offer = _has_arg("--cb07-legacy-host")
			_cb07_mode_host.call_deferred()
		"cb07_mode_c":
			_timeout = 60.0
			_cb07_seed_client_files()
		"cb07_gate_h":
			_timeout = 70.0
			_cb07_gate_host.call_deferred()
		"cb07_gate_c":
			_timeout = 70.0
			arena.test_hold_g04_travel_reply = true
		"coop_rescue":
			process_mode = Node.PROCESS_MODE_ALWAYS
			_timeout = 150.0
			_host_coop_rescue.call_deferred()
		"cb14_c3":
			set_physics_process(false)
			var probe := preload("res://tests/cb14_c3_rewards_probe.gd").new()
			probe.arena = arena
			probe.phase = _arg("--cb14-phase", "")
			probe.marker_dir = _arg("--cb14-markers", "")
			add_child(probe)
		"cb16_reward_replay":
			_host_cb16_reward_replay.call_deferred()
		"core":
			_host_core.call_deferred()
		"disconnect":
			_host_disconnect.call_deferred()
		"crash":
			_host_crash.call_deferred()
		"host_quit":
			_host_quit.call_deferred()
		"visual":
			_host_visual.call_deferred()
		"expect_host_loss":
			net.server_lost.connect(_on_expected_host_loss)
		"client_refused":
			net.join_refused.connect(func(reason: String) -> void:
				print("NET refus recu : %s" % reason)
				_finish(0 if reason.contains("réservée") else 1))
			net.joined.connect(func(_s: int) -> void:
				print("NET ECHEC accepte alors qu'il devait etre refuse")
				_finish(1))
		"route_a":
			_host_route.call_deferred("A")
		"route_b":
			_host_route.call_deferred("B")
		"route_a_cut":
			_host_route.call_deferred("A", true)
		"route_b_cut":
			_host_route.call_deferred("B", true)
		"divergence":
			_host_divergence.call_deferred()
		"chiefs":
			_host_chiefs.call_deferred()
		"geolier":
			_host_geolier.call_deferred()
		"progression":
			_host_progression.call_deferred()
		"ultimes_duo":
			_host_ultimes_duo.call_deferred()
		"corruption_duo":
			_host_corruption_duo.call_deferred()
		"supernatural":
			_host_supernatural.call_deferred()
		"host_crash_1":
			_host_crash_phase1.call_deferred()
		"host_crash_2":
			_host_crash_phase2.call_deferred()
		"j7":
			_host_j7.call_deferred()
		"conflict":
			_host_conflict.call_deferred()
		"latency":
			_host_latency.call_deferred()
		"arbitration":
			_host_arbitration.call_deferred()
		"combo_sim":
			_host_combo_sim.call_deferred()
		"neuf_combos":
			_host_nine_combos.call_deferred()
		"cloche_duo":
			_host_cloche_duo.call_deferred()
		"mage_f4":
			_host_mage_f4.call_deferred()
		"host_guest_profile":
			_host_guest_profile.call_deferred()
		"client_guest_profile", "client_guest_profile_reconnect":
			_client_guest_profile.call_deferred()
		"reconnect_equipped":
			_host_reconnect_equipped.call_deferred()
		"visual_client":
			_client_visual.call_deferred()
		"j8_version":
			_host_j8_version.call_deferred()
		"j8_previous":
			_host_j8_previous.call_deferred()
		"client_version":
			if _arg("--protocol", "") != "":
				net.connection_failed.connect(func() -> void:
					check(false, "Version : hôte injoignable avant le refus")
					_finish(1))
				net.server_lost.connect(func() -> void:
					check(false, "Version : hôte perdu avant le refus")
					_finish(1))
			net.join_refused.connect(func(reason: String) -> void:
				print("NET refus recu : %s" % reason)
				_finish(0 if reason.begins_with("Version incompatible") and reason.contains(str(net.test_protocol)) and reason.contains("même version") else 1))
			net.joined.connect(func(_s: int) -> void:
				print("NET ECHEC accepte avec un autre protocole")
				_finish(1))
		"coop_biomes":
			_host_coop_biomes.call_deferred()
		"coop_biomes_client":
			_client_coop_biomes.call_deferred()
		"coop_c1_absence":
			_host_coop_c1_absence.call_deferred()
		"coop_cb16_wallet_restart":
			_cb16_wallet_restart.call_deferred()
		"coop_biomes_lot2":
			_host_coop_biomes_lot2.call_deferred()
		"coop_biomes_lot3":
			_host_coop_biomes_lot3.call_deferred()
		"coop_biomes_lot4":
			_host_coop_biomes_lot4.call_deferred()
		"coop_biomes_lot5":
			_host_coop_biomes_lot5.call_deferred()
		"coop_biomes_lot5_client":
			net.test_hold_coop_reward_ack = _has_arg("--couper-recu")
			if not arena.profile.faucheuse_unlocked():
				_lot5_unlock_reaper()
				check(arena.profile.save(arena.profile_path), "Gains V4 : profil invité isolé créé")
		"coop_biomes_lot6_coupure", "coop_biomes_lot6_panne", "coop_biomes_lot6_reprise":
			_timeout = 120.0
			_host_coop_biomes_lot6.call_deferred()
		"coop_biomes_lot7":
			_timeout = 290.0
			_host_coop_biomes_lot7.call_deferred()
		"lot7_legacy_record":
			_lot7_legacy_record.call_deferred()
		"lot7_legacy_resume":
			_timeout = 290.0
			_host_route.call_deferred("B", false, true)
		"organica_coop_resume":
			_host_organica_resume.call_deferred()
		"organica_coop_consumed_resume":
			_host_organica_consumed_resume.call_deferred()
		"organica_terminal_cut":
			_organica_terminal_cut.call_deferred()
		"organica_terminal_resume":
			_organica_terminal_resume.call_deferred()
		"organica_ordinary_exit":
			_host_organica_ordinary_exit.call_deferred()
		"organica_mirror_one":
			_timeout = 85.0
			_host_organica_mirror_one.call_deferred()
		"organica_mirror_restarted":
			_host_organica_mirror_restarted.call_deferred()
		"organica_split_one":
			var exit_evidence := _arg("--marker", "")
			if _arg("--organica-split-exit", "") != "" and FileAccess.file_exists(exit_evidence):
				_host_organica_split_exit_resume.call_deferred()
			else:
				_host_organica_split_one.call_deferred()
		"organica_coop":
			_host_organica_coop.call_deferred()
		"final_lot5":
			_host_final_lot5.call_deferred()
		"coop_biomes_ancien":
			net.join_refused.connect(func(reason: String) -> void:
				print("NET refus coop V4 : ", reason)
				_finish(0 if reason.contains("capacité coop V4") else 1))
			net.joined.connect(func(_slot: int) -> void: _finish(1))
		"j8map":
			_host_j8map.call_deferred()
		"j8site":
			_host_j8site.call_deferred()
		"pnj":
			_host_pnj.call_deferred()
		"pnj_cut":
			_host_pnj_cut.call_deferred()
		"j8_resume_1":
			_host_j8_resume_1.call_deferred()
		"j8_resume_2":
			_host_j8_resume_2.call_deferred()


func _process(_delta: float) -> void:
	if not is_instance_valid(arena) or not is_instance_valid(arena.actors):
		return
	var chief := arena.encounter
	if chief not in [&"chef_puits", &"chef_cretes"]:
		_frame_tick = 0
		return
	var boss: TierBoss
	var effects := false
	for node: Node in arena.actors.get_children():
		if node is TierBoss:
			boss = node
		elif node is Hazard or node is EnemyProjectile or node is Projectile:
			effects = true
	var now := Time.get_ticks_usec()
	if is_instance_valid(boss) and boss.is_alive() and not arena._client_loading:
		if not _frame_samples.has(chief):
			_frame_samples[chief] = RecetteTrames.new()
		var probe: RecetteTrames = _frame_samples[chief]
		if _frame_tick > 0 and _frame_chief == chief:
			probe.add_frame((now - _frame_tick) / 1000.0, effects or boss.phase in [Enemy.Phase.WINDUP, Enemy.Phase.ACTIVE])
		_frame_tick = now
		_frame_chief = chief
	else:
		_frame_tick = 0


const SPLIT_FOREIGN_ACTOR := 920016
const MIRROR_TARGET_ACTOR := 920017
const SPLIT_PRIOR := "test-67-recu-avant"
const SPLIT_HOST := "test-67-recu-hote"
const SPLIT_GUEST := "test-67-recu-invite"
var _split_shards_seen: Array[Array] = []
var _split_foreign_actor_seen: bool = false


func _physics_process(_delta: float) -> void:
	if net.is_client() and scenario == "relay_client":
		for node: Node in arena.actors.get_children():
			var fx := node as FxFlash
			if fx != null and fx.kind == &"detonation" and fx.life > 0.0:
				var fx_id: int = int(fx.get_meta(&"net_id", 0))
				if fx_id > 0 and not _observed_detonations.has(fx_id):
					_observed_detonations[fx_id] = {"visit": arena._client_sector_version, "points": fx.points.duplicate()}
					if _observed_detonations.size() > 64:
						_observed_detonations.erase(_observed_detonations.keys()[0])
	_send_relay()
	if not _g04_local_walk.is_empty():
		_g04_step_client_walk()
	if _cb05_trace_input and net.is_client():
		var holds := net.local_intent.pack()
		var wire_held: bool = (int(holds[3]) & HeroIntent.BIT_INTERACT_HELD) != 0
		if wire_held != _cb05_last_wire_held:
			print("CB05 client wire=%s seq=%d visite=%d loading=%s device=%s" %
				[wire_held, net._seq, arena._client_sector_version, arena._client_loading, net.use_device_input])
			_cb05_last_wire_held = wire_held
	if net.is_client() and arena.net_config.get("organica_split_trial", false):
		_split_foreign_actor_seen = _split_foreign_actor_seen or net._client_entities.has(SPLIT_FOREIGN_ACTOR)
		for node: Node in get_tree().get_nodes_in_group(Combat.NET_ENTITY_GROUP):
			var fx := node as FxFlash
			if fx != null and fx.kind == &"shards" and not _split_shards_seen.has(fx.points):
				_split_shards_seen.append(fx.points.duplicate())
				if _split_shards_seen.size() > 16:
					_split_shards_seen.pop_front()
	if is_instance_valid(_coop_door_bot) and net.is_client() and arena._client_sector_version != _coop_door_visit:
		_stop_coop_door_bot()
	if (Time.get_ticks_msec() - _start_ms) / 1000.0 > _timeout:
		print("NET ECHEC delai de securite depasse (%s)" % scenario)
		_finish(2)


# --- Outils ---------------------------------------------------------------

func check(cond: bool, label: String) -> void:
	if net != null and net.is_host():
		var hs := arena.present_heroes().map(func(h: Hero) -> String: return String(h.data.hero_id))
		var camp := String(arena.conflict.alignment) if arena.conflict != null else ""
		label += "\tRECETTE " + JSON.stringify({"seed": str(arena.world.world_seed), "heros": ", ".join(hs),
			"route": arena.run.get("route", ""), "camp": camp if camp != "undecided" else ""})
	if cond:
		_passed += 1
		print("NET ok    ", label)
	else:
		_failed += 1
		print("NET ECHEC ", label)


func wait_s(seconds: float) -> void:
	var end: int = Time.get_ticks_msec() + int(seconds * 1000.0)
	while Time.get_ticks_msec() < end:
		await get_tree().physics_frame


func wait_until(cond: Callable, timeout: float) -> bool:
	var end: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		if cond.call():
			return true
		await get_tree().physics_frame
	return cond.call()


func _finish(code: int) -> void:
	if _has_arg("--bastion-fixture"):
		print("NET Bastion simulation sens=%s lag_ms=%d loss=%.3f drops=%d seed=%s" %
			["invité" if net.is_client() else "hôte", net.sim_latency_ms, net.sim_loss, net.sim_dropped,
				_arg("--bastion-loss-seed", "défaut")])
	if net.is_client() and arena.net_config.get("organica_split_trial", false):
		SaveStore.test_count_write_path = ""
	if _has_arg("--recette-trames"):
		for chief: StringName in [&"chef_puits", &"chef_cretes"]:
			var probe: RecetteTrames = _frame_samples.get(chief, RecetteTrames.new())
			probe.cpu = OS.get_processor_name()
			var result := probe.result()
			result["cpu"] = probe.cpu
			result["chef"] = String(chief)
			result["seed"] = arena.boss_seed
			result["role"] = "hôte" if scenario == "chiefs" else "invité"
			print("RECETTE_TRAMES ", JSON.stringify(result))
			if not result["ok"] and code == 0:
				code = 1
	set_physics_process(false)
	if net.is_host() or scenario in ["core", "disconnect", "host_quit", "p04_g04_refusal_c"]:
		print("NETRESULT: %d ok, %d echec(s)" % [_passed, _failed])
	get_tree().quit(code)


func host_hero() -> Hero:
	return arena.hero_for_slot(1)


func guest_hero() -> Hero:
	return arena.hero_for_slot(2)


func place(h: Hero, x: float, face: int = 1) -> void:
	h.global_position = Vector2(x, 320)
	h.velocity = Vector2.ZERO
	h.facing = face


func reset_host_intent() -> void:
	host_hero().intent = HeroIntent.new()


# --- Commandes hôte → invité (vrai canal RPC) ---------------------------------

@rpc("authority", "call_remote", "reliable")
func c_intent(fields: Dictionary) -> void:
	net.use_device_input = false
	for key: String in fields:
		net.local_intent.set(key, fields[key])


@rpc("authority", "call_remote", "reliable")
func c_split_disconnect() -> void:
	if not net.is_client() or not _has_arg("--organica-split-cut"):
		return
	# Ferme le vrai pair ENet hors de son callback réseau. Ne laisse pas
	# l'ancien client continuer à émettre entre disconnect_peer et close.
	_close_split_test_peer.call_deferred()


func _close_split_test_peer() -> void:
	net.close()
	_finish(0)


@rpc("authority", "call_remote", "reliable")
func c_split_reward_ack(hold: bool) -> void:
	if not arena.net_config.get("organica_split_trial", false):
		return
	net.test_hold_coop_reward_ack = hold
	if not hold and arena.profile.coop_receipts.has(SPLIT_PRIOR):
		net._rpc_zz_clan_roster.rpc_id(1, {"coop_reward_ack": [SPLIT_PRIOR]})


@rpc("authority", "call_remote", "reliable")
func c_swap() -> void:
	net.request_swap()


@rpc("authority", "call_remote", "reliable")
func c_equip_ultimate(id: StringName) -> void:
	arena.ask_equip_ultimate(id)


@rpc("authority", "call_remote", "reliable")
func c_report(id: int) -> void:
	h_report.rpc_id(1, id, client_view())


@rpc("authority", "call_remote", "reliable")
func c_quit(code: int) -> void:
	_finish(code)


## P04 · essai Mage à deux : l'invité joue lui-même une suite d'appuis, image par image,
## comme un vrai joueur (le retard réseau s'applique ensuite à ses commandes).
## Chaque pas : [image, champs de l'intention] ; les champs maintenus sont remis à faux l'image suivante.
@rpc("authority", "call_remote", "reliable")
func c_play(steps: Array) -> void:
	net.use_device_input = false
	var by_frame: Dictionary = {}
	var last: int = 0
	for step: Array in steps:
		by_frame[int(step[0])] = step[1]
		last = maxi(last, int(step[0]))
	for frame: int in last + 2:
		net.local_intent.attack_held = false
		net.local_intent.heavy_held = false
		if by_frame.has(frame):
			var fields: Dictionary = by_frame[frame]
			for key: String in fields:
				net.local_intent.set(key, fields[key])
		await get_tree().physics_frame


@rpc("any_peer", "call_remote", "reliable")
func h_report(id: int, view: Dictionary) -> void:
	_reports[id] = view


## Ce que l'invité affiche réellement (lu dans SES nœuds, pas dans ceux de l'hôte).
func client_view() -> Dictionary:
	var hs: Dictionary = {}
	for slot: int in arena.heroes:
		var h := arena.hero_for_slot(slot)
		if h != null:
			hs[slot] = {"p": h.global_position, "hp": h.health.hp, "s": h.state, "d": h.data.hero_id, "ab": h.absent, "sim": h.process_mode != Node.PROCESS_MODE_DISABLED and not h.predicted, "pred": h.predicted, "ult": h.displayed_ultimate()}
	var dummy_total: int = 0
	var grunts: int = 0
	var simulated: int = 0
	for n: Node in arena.actors.get_children():
		if n is TrainingDummy:
			dummy_total += (n as TrainingDummy).total_damage
		if n is Grunt:
			grunts += 1
		if n.process_mode != Node.PROCESS_MODE_DISABLED:
			simulated += 1
	var lh := arena.local_hero()
	var view := {"slot": net.local_slot, "pred_on": net.prediction_enabled, "heroes": hs, "dummy_total": dummy_total, "grunts": grunts,
		"simulated_entities": simulated, "banner": arena.hud.banner, "enc": arena.encounter,
		"outcomes": arena.outcomes.duplicate(true), "snaps": net.snapshots_received,
		"cam": arena.camera.global_position, "local_pos": lh.global_position if lh != null else Vector2.INF,
		"types": _client_types(), "gates": arena.gates.size(), "hint": arena.gate_hint, "stats": net.stats(),
		"corruption": arena.run_corruption(), "corruption_beasts": _corruption_beasts(),
		"run": arena.run.duplicate(true), "cf": arena.conflict_view.duplicate(true), "fu": _client_faction_units(), "title": arena.hud.encounter_name, "my_relics": (lh.loadout.relics.duplicate() if lh != null else []), "my_loadout": (lh.loadout.to_net() if lh != null else []), "tier_bosses": _client_tier_boss_count(), "boss_factions": _client_boss_factions(), "my_hero": (lh.data.hero_id if lh != null else &""), "stbits": _client_status_bits(), "imp": _client_imprint(), "ehp": _client_enemy_hp(), "heal_used": _client_heal_used(), "grunt_bits": _client_grunt_bits(), "map": map_view(), "npcs": _npc_view(), "talk": _talk_view(), "boss_hp": arena.tier_boss.health.hp if is_instance_valid(arena.tier_boss) else (_client_boss_hp()), "gz": _client_geolier_zones(), "xp": _profile_xp(), "mage_pa": _mage_remote_path()}
	view["jr"] = Juice.replays
	view["cloche"] = _cloche_view()
	view["spk"] = ImpactSparks.requests
	if scenario == "cb07_mode_c":
		var pilot := _has_arg("--cb07-expect-pilot")
		var want := _cb07_profile_path(pilot)
		var other := _cb07_profile_path(not pilot)
		view["cb07_identity_ok"] = arena.profile_path == want \
			and net._join_token == ("cb07-pilot-jeton" if pilot else "cb07-natif-jeton") \
			and FileAccess.get_sha256(other) == String(get_meta("cb07_other_sha")) \
			and P04Troncon.duo_requested(arena.net_config) == pilot
	if _has_arg("--cb16-ledger"):
		var disk := PlayerProfile.from_dict(SaveStore.read(arena.profile_path, PlayerProfile.KIND))
		var mage := ProgressBook.hero(disk.progress, &"mage")
		view["cb16_ledger"] = {"xp": mage["xp"], "gold": disk.progress["gold"], "essence": disk.progress["essence"],
			"kills": mage["stats"][&"kills"], "elites": mage["stats"][&"elites"], "receipts": disk.coop_receipts.keys()}
		view["cb16_ledger_acks"] = net.test_profile_reward_acks.duplicate()
	view["observed_detonations"] = _observed_detonations.duplicate(true)
	view["rescue_frozen"] = net.client_rescue_frozen
	if arena.net_config.get("organica_split_trial", false):
		view["split_profile"] = _split_profile()
		view["split_hold_ack"] = net.test_hold_coop_reward_ack
		view["split_tick"] = net.last_snapshot_tick
		view["split_frozen_receives"] = net.test_split_frozen_receives
		view["split_rewards_frozen"] = net._client_split_rewards_frozen
		view["split_profile_writes"] = SaveStore.test_count_write_calls
		view["split_gain_acks"] = int(net.test_profile_reward_acks.get(SPLIT_GUEST, 0))
		view["split_shards"] = _split_shards_seen.duplicate(true)
		view["split_foreign_actor"] = _split_foreign_actor_seen
		var mirror_target := net._client_entities.get(MIRROR_TARGET_ACTOR) as OrganicaBeast
		if is_instance_valid(mirror_target):
			view["mirror_target_hp"] = mirror_target.health.hp
	if arena.encounter == BiomeLayout.CRETES_BOSS:
		for node: Node in arena.actors.get_children():
			if is_instance_valid(node) and node is BossCretes:
				view["souverain_art"] = _souverain_art_view(node as BossCretes)
	if arena.encounter == BiomeLayout.FINAL_ROOM:
		for node: Node in arena.actors.get_children():
			if is_instance_valid(node) and node is BossVeilleur:
				var veilleur := node as BossVeilleur
				view["veilleur"] = veilleur.net_state()
				view["veilleur_simule"] = veilleur.process_mode != Node.PROCESS_MODE_DISABLED
	if arena.coop_biomes_active:
		view["retenue_note"] = arena.profile.retenue_note
		var report: ExpeditionReport = arena.hud.report_panel
		view["expedition_report_title"] = report.data.get("title", "") if is_instance_valid(report) and report.visible else ""
		view["room_offers"] = _coop_room_offers()
		view["coop_gold"] = arena.coop_gold_view(NetSync.GUEST_SLOT)
		view["coop_gold_text"] = arena.hud.corruption_text
		view["cb16_preserved_gold"] = arena._cb16_client_preserved_gold
		view["profile_gold"] = _coop_profile_gold()
		if scenario == "coop_biomes_lot5_client":
			view["profil_disque"] = _lot5_disk_profile()
			view["gains_recus"] = net.test_coop_reward_deliveries
		if is_instance_valid(arena.biome_merchant):
			var stock := BiomeRoomState.shop(arena.run, NetSync.GUEST_SLOT, true)
			view["shop_sold"] = stock.get(BiomeRoomState.HEAL_SOLD, false)
		var destinations: Array[StringName] = []
		var maps := {
			"world": arena.world_map_context(), "world_destinations": destinations,
			"local": arena.biome_map_chart(), "stations": arena.biome_teleport_stations(),
			"local_destination": arena.biome_teleport_destination(),
		}
		for destination: StringName in WorldGraph.starts():
			if arena.can_travel_world_map(destination):
				destinations.append(destination)
		view["travel_maps"] = maps
		if arena.in_organica_rooms():
			view["organica_chart"] = arena.organica_chart_view()
			view["organica_model_leaked"] = arena.run.has(TestArena.ORGANICA_FIELD)
			view["organica_checked_serial"] = arena._coop_checked_travel
		view["travel_reply"] = arena._coop_travel_reply.duplicate()
		view["travel_pause"] = arena.pause_menu.visible
	return view


func report() -> Dictionary:
	var id: int = _next_report
	_next_report += 1
	c_report.rpc_id(net._guest_peer, id)
	await wait_until(func() -> bool: return _reports.has(id), 5.0)
	return _reports.get(id, {})


func report_until(ready: Callable, timeout: float = 5.0) -> Dictionary:
	var end: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	while Time.get_ticks_msec() < end:
		var view := await report()
		if ready.call(view):
			return view
		await get_tree().physics_frame
	return {}


func client_intent(fields: Dictionary) -> void:
	c_intent.rpc_id(net._guest_peer, fields)


# --- Scénario principal --------------------------------------------------------

## Recette CB16 : vrais Grunts générés dans la route historique et dégâts produits par
## les appuis du Mage invité. Le test neutralise l'IA et place les corps pour être reproductible.
func _host_cb16_reward_replay() -> void:
	var resumed: bool = _has_arg("--cb16-return")
	if not await wait_until(net.guest_connected, 22.0):
		check(false, "CB16 gains : invité connecté")
		_finish(1)
		return
	if not resumed:
		arena._take_gate(arena.gate_by_id(&"exit_a"))
	var checkpoint := SaveStore.recovery_path(arena.save_dir)
	var saved := SaveStore.read(checkpoint, "reprise")
	var digest := FileAccess.get_sha256(checkpoint)
	check(arena.encounter == &"a1" and saved.get("sector") == &"a1" and not digest.is_empty()
		and not arena.coop_biomes_active and (not resumed or not arena.recovered_from.is_empty()),
		"CB16 gains : même seuil historique A1, reprise réelle au deuxième lancement")
	var enemies: Array[Enemy] = []
	for actor: Node in arena.actors.get_children():
		var e := actor as Grunt
		if e != null and e.is_alive():
			e.set_physics_process(false)
			enemies.append(e)
			e.global_position += Vector2(0, -900)
	check(enemies.size() >= 2, "CB16 gains : deux Grunts légitimes et distincts de la même route")
	if _failed > 0:
		_finish(1)
		return
	var initial := await report()
	var one := {"xp": 10, "gold": 3, "essence": 0, "kills": 1}
	var two := {"xp": 20, "gold": 6, "essence": 0, "kills": 2}
	var first := enemies[0]
	var recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
	var shadow_test := _has_arg("--cb16-native-shadow")
	var primary_test := _has_arg("--cb28-primary-replay")
	var primary := arena.profile_path + ".gains"
	var shadow := primary + ".shadow"
	var block := primary + ".tmp"
	var outbox_path: String = shadow if shadow_test else primary
	if (shadow_test or primary_test) and not resumed:
		if shadow_test:
			# La panne n'affecte que l'ouverture du temporaire historique dans ce dossier jetable.
			check(DirAccess.make_dir_absolute(block) == OK, "CB16 P5 natif : temporaire .gains bloqué")
		# Fixture uniquement : réserver la livraison jusqu'à la vraie reconnexion.
		# Le Mage reste l'invité autorisé et tous ses appuis passent par ENet.
		net._guest_durable_legacy_gains = false
		check(await _cb16_game_kill(first), "CB16 P5 natif : première élimination ENet réelle")
		var disk := SaveStore.read(outbox_path, NetSync.COOP_REWARD_KIND)
		var pending: Dictionary = disk.get("pending", {})
		var lot: Dictionary = pending.get(recipient, {})
		var guest := await report()
		check(recipient == "cb16-recette-persistante".sha256_text() and pending.size() == 1
			and lot.size() == 1 and str(lot.keys()[0]).begins_with("legacy:"),
			"CB16 P5 natif : file persistée, reçu borné à son jeton et identité stable")
		check(FileAccess.file_exists(outbox_path) and (FileAccess.file_exists(primary) == primary_test)
			and _cb16_totals(guest.get("cb16_ledger", {}),
			{"xp": 0, "gold": 0, "essence": 0, "kills": 0}, 0),
			"CB16 P5 natif : file attendue présente, invité non crédité avant arrêt")
		if _failed == 0:
			_write_marker(str(lot.keys()[0]))
			await wait_s(18.0)
		_finish(1)
		return
	if shadow_test or primary_test:
		var expected_id := FileAccess.get_file_as_string(_arg("--cb16-native-marker", ""))
		var path_ok := (DirAccess.dir_exists_absolute(block) and net._coop_reward_shadow == shadow) if shadow_test \
			else (not FileAccess.file_exists(shadow) and FileAccess.file_exists(primary))
		check(path_ok and not expected_id.is_empty(), "CB28 : rechargement de la file attendue après l'arrêt hôte")
		initial = await report_until(func(v: Dictionary) -> bool:
			var ledger: Dictionary = v.get("cb16_ledger", {})
			return (_cb16_totals(ledger, one, 1) and expected_id in ledger["receipts"]
				and v.get("cb16_ledger_acks", {}).has(expected_id) and net._coop_pending_batch(recipient).is_empty()), 8.0)
		var acked := SaveStore.read(outbox_path, NetSync.COOP_REWARD_KIND)
		check(not initial.is_empty() and acked == {"pending": {}} and (FileAccess.file_exists(primary) == primary_test),
			"CB28 : même propriétaire, crédit unique sans rejouer la victoire, ACK acquis sur disque")
		if shadow_test:
			check(DirAccess.remove_absolute(block) == OK, "CB16 P5 natif : déblocage du temporaire")
	check(await _cb16_game_kill(first), "CB16 gains : vraie élimination ENet du premier Grunt")
	var paid := await report_until(func(v: Dictionary) -> bool:
		var ledger: Dictionary = v.get("cb16_ledger", {})
		var acks: Dictionary = v.get("cb16_ledger_acks", {})
		var ids: Array = ledger.get("receipts", [])
		return _cb16_totals(ledger, one, 1) and acks.has(ids[0]) and net._coop_pending_batch(recipient).is_empty(), 8.0)
	var after_kill := SaveStore.read(checkpoint, "reprise")
	check(not paid.is_empty() and after_kill.get("sector") == &"a1"
		and after_kill.get("sector_version") == saved.get("sector_version")
		and after_kill.get("run", {}).get(SaveStore.DEFEAT_RUN_ID) == saved.get("run", {}).get(SaveStore.DEFEAT_RUN_ID),
		"CB16 gains : 10 XP, 3 or, 1 élimination, 1 reçu, aucun seuil suivant")
	if not resumed:
		if _failed == 0:
			_write_marker("cb16-arret")
			await wait_s(18.0) # le lanceur provoque le vrai arrêt de l'hôte
		_finish(1)
		return
	var original: Dictionary = initial.get("cb16_ledger", {})
	var replayed: Dictionary = paid.get("cb16_ledger", {})
	check(_cb16_totals(original, one, 1) and replayed == original,
		"CB16 gains : même jeton et même ennemi rejoué, aucun second reçu ni double crédit")
	check(await _cb16_game_kill(enemies[1]), "CB16 gains : vraie élimination ENet d'un deuxième Grunt")
	var distinct := await report_until(func(v: Dictionary) -> bool:
		return _cb16_totals(v.get("cb16_ledger", {}), two, 2), 8.0)
	check(not distinct.is_empty(), "CB16 gains : deuxième Grunt de même type = reçu distinct et crédit nouveau")
	if shadow_test:
		check(not FileAccess.file_exists(shadow) and not FileAccess.file_exists(shadow + ".bak")
			and FileAccess.file_exists(primary), "CB16 P5 natif : retour au fichier historique après réparation")
	c_quit.rpc_id(net._guest_peer, 0 if _failed == 0 else 1)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


func _cb16_totals(ledger: Dictionary, expected: Dictionary, count: int) -> bool:
	for key: String in expected:
		if ledger.get(key, -1) != expected[key]:
			return false
	return (ledger.get("receipts", []) as Array).size() == count


func _cb16_game_kill(enemy: Enemy) -> bool:
	var deaths: Array[int] = [0]
	enemy.defeated.connect(func(e: Enemy) -> void:
		if e.killer_slot == NetSync.GUEST_SLOT:
			deaths[0] += 1)
	place(host_hero(), 250.0)
	place(guest_hero(), 415.0)
	enemy.global_position = Vector2(505, 320)
	enemy.velocity = Vector2.ZERO
	await wait_s(0.22)
	client_intent({"attack_held": true})
	var killed := await wait_until(func() -> bool: return deaths[0] == 1, 10.0)
	client_intent({"attack_held": false})
	return killed


func _host_core() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : l'invite (2e instance) rejoint l'hote")
	await wait_s(0.6)
	var v := await report()
	check(v.get("slot", 0) == 2, "Connexion : l'invite est le joueur 2")
	check(arena.heroes.size() == 2 and guest_hero().data.hero_id == &"mage" and host_hero().data.hero_id == &"sabreur",
		"Deux heros independants : J1 Sabreur (hote), J2 Mage (choisi par l'invite)")
	check(v.get("heroes", {}).size() == 2, "Invite : affiche les deux heros")
	check(not v["heroes"][1]["sim"] and not v["heroes"][2]["sim"] and v.get("simulated_entities", 1) == 0,
		"Invite : aucune simulation autoritaire locale (heros et entites en affichage seul)")
	# J4 : seul SON heros est predit (deplacements), l'autre reste en affichage seul.
	check(not v["heroes"][1]["pred"] and v["heroes"][2]["pred"] == v.get("pred_on", false),
		"Invite : prediction limitee a son propre heros (%s)" % ("active" if v.get("pred_on", false) else "desactivee"))
	check(v.get("local_pos", Vector2.INF).distance_to(v.get("cam", Vector2.ZERO)) < 60.0, "Invite : sa camera suit SON heros (J2)")

	# Déplacements simultanés en sens opposés (l'invité via le vrai canal réseau).
	place(host_hero(), 200.0)
	place(guest_hero(), 330.0, -1)
	await wait_s(0.3)
	host_hero().intent.move = 1.0
	client_intent({"move": -1.0})
	await wait_s(0.9)
	host_hero().intent.move = 0.0
	client_intent({"move": 0.0})
	await wait_s(0.5)
	var hx: float = host_hero().global_position.x
	var gx: float = guest_hero().global_position.x
	check(hx > 260.0 and gx < 270.0, "Deplacements simultanes : J1 avance (x=%.0f), J2 recule (x=%.0f)" % [hx, gx])
	check(hx > gx, "Collisions : les heros se croisent sans se bloquer")
	v = await report()
	var dh: float = Vector2(v["heroes"][1]["p"]).distance_to(host_hero().global_position)
	var dg: float = Vector2(v["heroes"][2]["p"]).distance_to(guest_hero().global_position)
	check(dh < 1.0 and dg < 1.0, "Synchronisation : positions identiques chez l'invite (ecarts %.2f / %.2f px)" % [dh, dg])

	# Attaques simultanées sur la même cible.
	var dummy: TrainingDummy = null
	for n: Node in arena.actors.get_children():
		if n is TrainingDummy and n.global_position.y == 320.0:
			dummy = n
	var before: int = dummy.total_damage
	place(host_hero(), dummy.global_position.x - 22.0)
	place(guest_hero(), dummy.global_position.x - 110.0)
	await wait_s(0.4)
	host_hero().intent.attack_pressed = true
	client_intent({"attack_pressed": true})
	await wait_s(1.0)
	var dealt: int = dummy.total_damage - before
	var expected: int = int(SabreurKit.COMBO[0]["damage"]) + MageKit.PROJ_DAMAGE
	check(dealt == expected, "Attaques simultanees : coup J1 + projectile J2 tous deux comptes (%d / %d)" % [dealt, expected])
	v = await report()
	check(v.get("dummy_total", -1) == dummy.total_damage, "Synchronisation : l'invite affiche les memes degats (%d)" % v.get("dummy_total", -1))

	# Un ennemi blesse le joueur 2 ; l'invite voit ses PV baisser.
	arena.load_encounter(&"grunts")
	await wait_s(0.3)
	place(host_hero(), 80.0)
	place(guest_hero(), 396.0)
	var hit := await wait_until(func() -> bool: return guest_hero().health.hp < 100, 4.0)
	check(hit, "Ennemis : l'ennemi (simule par l'hote) frappe le joueur 2 (PV %d)" % guest_hero().health.hp)
	await wait_s(0.3)
	v = await report()
	check(v["heroes"][2]["hp"] == guest_hero().health.hp and v.get("grunts", 0) == 4, "Synchronisation : PV de J2 et 4 ennemis identiques chez l'invite")

	# Mort et réanimation dans les deux sens (J2 relève J1 par le vrai canal réseau).
	arena.load_encounter(&"training")
	await wait_s(0.3)
	place(host_hero(), 300.0)
	place(guest_hero(), 320.0)
	await wait_s(0.2)
	guest_hero().receive_hit(DamageInfo.make(500, &"t"), null)
	await wait_s(0.3)
	v = await report()
	check(v["heroes"][2]["s"] == Hero.State.DEAD and arena.outcomes.is_empty(), "Mort : J2 a terre (visible chez l'invite), pas de defaite d'equipe")
	host_hero().intent.interact_held = true
	await wait_s(Hero.REVIVE_TIME + 0.4)
	host_hero().intent.interact_held = false
	var revived_hp: int = ceili(guest_hero().health.max_hp * Hero.REVIVE_HP_RATIO)
	check(not guest_hero().is_dead() and guest_hero().health.hp == revived_hp, "Reanimation : J1 releve J2 (%d PV)" % revived_hp)
	await wait_s(1.2)
	host_hero().receive_hit(DamageInfo.make(500, &"t"), null)
	await wait_s(0.2)
	client_intent({"interact_held": true})
	# H-17 : attente bornée plutôt que fixe. Sur une machine chargée, le jeu prend du retard
	# sur l'horloge : la réanimation peut finir un peu après REVIVE_TIME.
	var host_up: bool = await wait_until(func() -> bool: return not host_hero().is_dead(), Hero.REVIVE_TIME + 3.0)
	client_intent({"interact_held": false})
	check(host_up, "Reanimation : J2 releve J1 en maintenant interagir (entree reseau)")
	var revived_view := await report_until(func(v: Dictionary) -> bool:
		var record: Dictionary = v.get("heroes", {}).get(NetSync.HOST_SLOT, {})
		return record.get("hp", 0) > 0 and record.get("s", Hero.State.DEAD) != Hero.State.DEAD)
	check(not arena.organica_split_trial and not revived_view.is_empty(),
		"Réanimation coop standard : l’invité voit l’hôte relevé sans option Organica")
	await wait_s(1.2)

	# Équipe entière à terre.
	host_hero().receive_hit(DamageInfo.make(500, &"t"), null)
	guest_hero().receive_hit(DamageInfo.make(500, &"t"), null)
	await wait_s(0.3)
	v = await report()
	check(arena.outcomes.size() == 1 and arena.outcomes[0]["result"] == "defeat", "Equipe : tous a terre -> defaite d'equipe")
	check(String(v.get("banner", "")).contains("Équipe à terre"), "Synchronisation : l'invite affiche « Équipe à terre »")
	await wait_s(TestArena.RESPAWN_DELAY + 0.5)
	check(not host_hero().is_dead() and not guest_hero().is_dead(), "Equipe : reapparition des deux heros")

	# Changement de héros demandé par l'invité (validé par l'hôte).
	client_intent({})
	c_swap.rpc_id(net._guest_peer)
	await wait_s(0.5)
	v = await report()
	check(guest_hero().data.hero_id == &"sabreur" and v["heroes"][2]["d"] == &"sabreur", "Changement de heros : demande de l'invite appliquee par l'hote et affichee")
	# Abus : l'invité blessé envoie des changements en rafale → ni soin, ni changement trop rapide.
	await wait_s(1.1)
	guest_hero().receive_hit(DamageInfo.make(40, &"t"), null)
	# Fin de l'état « touché » : le changement n'est permis qu'à l'état normal (H-17 : attente bornée).
	await wait_until(func() -> bool: return guest_hero().state == Hero.State.NORMAL, 2.0)
	var hp_before: int = guest_hero().health.hp
	for i: int in 6:
		c_swap.rpc_id(net._guest_peer)
	await wait_until(func() -> bool: return guest_hero().data.hero_id == &"mage", 2.0)
	await wait_s(0.6)  # un 2e changement serait arrivé pendant ce temps
	check(guest_hero().health.hp == hp_before and guest_hero().data.hero_id == &"mage",
		"Anti-abus : 6 demandes de changement en rafale -> 1 seul change, aucun soin (PV %d)" % guest_hero().health.hp)
	# Valeurs corrompues envoyées par le vrai canal : NaN neutralisé par l'hôte.
	client_intent({"move": NAN})
	await wait_s(0.4)
	client_intent({"move": 0.0})
	var gp := guest_hero().global_position
	check(is_finite(gp.x) and is_finite(gp.y), "Anti-abus : intention NaN de l'invite neutralisee (position %s)" % gp)
	await wait_s(1.1)

	# Victoire d'un survivant (J2, par entrée réseau) créditée à toute l'équipe.
	arena.load_encounter(&"boss")
	await wait_s(0.3)
	host_hero().receive_hit(DamageInfo.make(500, &"t"), null)
	arena.boss.health.hp = 5
	arena.boss._gap = 1.0e9
	place(guest_hero(), arena.boss.global_position.x - 26.0)
	await wait_s(0.3)
	client_intent({"attack_pressed": true})
	var won := await wait_until(func() -> bool: return not arena.outcomes.is_empty() and arena.outcomes[-1]["result"] == "victory", 3.0)
	check(won and arena.outcomes[-1]["slots"] == [1, 2], "Victoire : J2 (survivant) bat le boss -> creditee a J1 et J2")
	await wait_s(0.4)
	v = await report()
	var last: Dictionary = v.get("outcomes", [{}])[-1] if not v.get("outcomes", []).is_empty() else {}
	check(last.get("result", "") == "victory" and last.get("slots", []) == [1, 2], "Synchronisation : l'invite voit la victoire et le credit des deux joueurs")
	check(not host_hero().is_dead(), "Victoire : J1 releve a la fin du combat")

	check(v.get("snaps", 0) > 300 and net.inputs_received > 300, "Flux : %d instantanes recus par l'invite, %d intentions recues par l'hote" % [v.get("snaps", 0), net.inputs_received])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- Déconnexion / reconnexion --------------------------------------------------

func _host_disconnect() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite n°1 connecte")
	arena.load_encounter(&"grunts")
	await wait_s(0.4)
	place(host_hero(), 80.0)
	place(guest_hero(), 150.0)  # hors de portée des ennemis
	guest_hero().receive_hit(DamageInfo.make(30, &"t"), null)
	await wait_s(0.8)
	c_quit.rpc_id(net._guest_peer, 0)  # l'invité ferme brutalement son instance
	check(await wait_until(func() -> bool: return not net.guest_connected(), 8.0), "Deconnexion : l'hote detecte le depart de l'invite")
	var g := guest_hero()
	var hp_at_leave: int = g.health.hp
	print("NET info : PV de J2 au depart = %d" % hp_at_leave)
	check(g != null and g.absent and not g.is_in_group(&"heroes"), "Deconnexion : heros de J2 conserve hors jeu (place reservee)")
	var x0: float = host_hero().global_position.x
	host_hero().intent.move = 1.0
	await wait_s(1.0)
	host_hero().intent.move = 0.0
	check(host_hero().global_position.x > x0 + 50.0 and arena.outcomes.is_empty(), "Deconnexion : la partie continue pour l'hote, sans defaite")
	var targets_ok: bool = true
	for n: Node in arena.actors.get_children():
		if n is Enemy and (n as Enemy).target == g:
			targets_ok = false
	check(targets_ok, "Deconnexion : aucun ennemi ne vise le heros absent")
	# Un AUTRE joueur (jeton différent) tente de prendre la place : refusé (instance n°3).
	check(await wait_until(func() -> bool: return net.refusals > 0, 25.0), "Reconnexion : un autre joueur est refuse tant que la place est reservee")
	# Le même joueur revient (instance n°2, même jeton).
	check(await wait_until(net.guest_connected, 25.0), "Reconnexion : l'invite revient avec son jeton")
	await wait_s(0.1)
	check(not g.absent and g.health.hp == hp_at_leave and arena.heroes.size() == 2, "Reconnexion : J2 retrouve son heros et ses PV (%d -> %d)" % [hp_at_leave, g.health.hp])
	var v := await report()
	var seen_hp: int = v.get("heroes", {}).get(2, {}).get("hp", -1)
	check(g.health.is_invulnerable(), "Reconnexion : courte protection au retour en jeu (%.1f s restantes)" % g.health.invulnerable_time)
	check(v.get("slot", 0) == 2 and seen_hp == g.health.hp, "Reconnexion : l'invite revenu voit son heros avec ses PV (%d)" % seen_hp)
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- Perte de l'hôte -----------------------------------------------------------

func _host_quit() -> void:
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte avant la fermeture de l'hote")
	await wait_s(1.5)
	print("NET hote : fermeture brutale")
	_finish(0 if _failed == 0 else 1)


func _on_expected_host_loss() -> void:
	await get_tree().process_frame
	var ok: bool = arena.hud.banner.contains("perdue") and not net.is_client()
	print("NET %s perte de l'hote geree par l'invite (bandeau : %s)" % ["ok   " if ok else "ECHEC", arena.hud.banner])
	_finish(0 if ok else 1)


# --- Captures visuelles (instances avec fenêtre) ---------------------------------

func _host_visual() -> void:
	host_hero().use_device_input = false
	await wait_until(net.guest_connected, 20.0)
	arena.load_encounter(&"boss")
	await wait_s(0.5)
	# Démonstration : les deux héros sont pilotés par le bot de test côté hôte (autorité),
	# l'invité ne fait qu'afficher. Le ressenti humain n'est PAS démontré par ces images.
	arena.hud.toggle_help()
	c_hide_help.rpc_id(net._guest_peer)
	for h: Hero in [host_hero(), guest_hero()]:
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = h.player_slot
		arena.add_child(bot)
	for i: int in 3:
		await wait_s(2.2)
		_shot("hote_combat_%d" % i)
		c_shot.rpc_id(net._guest_peer, "invite_combat_%d" % i)
	# Réanimation : boss mis en pause pour la démonstration, J1 relève J2 à terre.
	for n: Node in arena.get_children():
		if n is HeroBot:
			n.queue_free()
	var b := arena.boss
	b._gap = 1.0e9
	await wait_until(func() -> bool: return b.phase == Enemy.Phase.IDLE, 5.0)
	for n: Node in arena.get_children():
		if n is EnemyProjectile:
			n.queue_free()
	place(guest_hero(), 300.0)
	place(host_hero(), 282.0)
	guest_hero().receive_hit(DamageInfo.make(500, &"t"), null)
	host_hero().intent = HeroIntent.new()
	await wait_s(0.4)
	host_hero().intent.interact_held = true
	await wait_s(1.1)
	_shot("hote_reanimation")
	c_shot.rpc_id(net._guest_peer, "invite_reanimation")
	await wait_s(2.0)
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0)


func _client_visual() -> void:
	pass  # Captures déclenchées par l'hôte (c_shot), au même instant de jeu.


@rpc("authority", "call_remote", "reliable")
func c_shot(capture_name: String) -> void:
	_shot(capture_name)


@rpc("authority", "call_remote", "reliable")
func c_hide_help() -> void:
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()


func _shot(capture_name: String) -> void:
	if _shots_dir == "":
		return
	await RenderingServer.frame_post_draw
	var image := get_viewport().get_texture().get_image()
	image.resize(image.get_width() * 3, image.get_height() * 3, Image.INTERPOLATE_NEAREST)
	DirAccess.make_dir_recursive_absolute(_shots_dir)
	image.save_png(_shots_dir.path_join(capture_name + ".png"))
	print("NET capture ", capture_name)


# --- Plantage brutal de l'invité puis reprise immédiate ---------------------------

func _host_crash() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte avant son plantage")
	await wait_s(0.5)
	place(guest_hero(), 300.0)
	client_intent({"move": 1.0, "attack_held": true})
	await wait_s(0.5)
	var moving: bool = absf(guest_hero().velocity.x) > 10.0
	var returned: Array[int] = [0]
	net.guest_returned.connect(func(_s: int) -> void: returned[0] += 1)
	c_crash.rpc_id(net._guest_peer)  # l'invité tue son propre processus (aucune déconnexion propre)
	await wait_s(0.6)
	check(moving and absf(guest_hero().velocity.x) < 1.0 and not guest_hero().intent.attack_held,
		"Coupure brutale : l'intention « maintenue » de l'invite est neutralisee en < 0,6 s (pas de heros qui court seul)")
	print("NET info : pair invite=%d connecte=%s retours=%d" % [net._guest_peer, net.guest_connected(), returned[0]])
	# Le même joueur relance aussitôt. Critère : l'hôte reconnaît son RETOUR (par son jeton).
	# Note : Godot peut attribuer le même identifiant de pair à deux lancements identiques
	# (identifiant dérivé du temps écoulé depuis le démarrage) — on ne s'y fie donc pas.
	var back := await wait_until(func() -> bool: return net.guest_connected() and returned[0] > 0, 25.0)
	print("NET info : nouveau pair=%d reserve=%.1f" % [net._guest_peer, net.reserve_left()])
	check(back, "Reprise : le joueur qui relance aussitot recupere sa place sans attendre l'expiration")
	await wait_s(0.5)
	check(arena.heroes.size() == 2 and not guest_hero().absent, "Reprise : un seul heros invite, present")
	var v := await report()
	check(v.get("slot", 0) == 2 and v.get("snaps", 0) > 0, "Reprise : la nouvelle instance recoit les instantanes")
	# Les commandes de la nouvelle instance sont bien acceptées (séquence remise à zéro)…
	var x0: float = guest_hero().global_position.x
	client_intent({"move": -1.0})
	await wait_s(0.6)
	client_intent({"move": 0.0})
	check(guest_hero().global_position.x < x0 - 30.0, "Reprise : les commandes de l'instance relancee sont prises en compte")
	# …et l'expiration tardive de l'ancienne connexion ne coupe pas la nouvelle.
	await wait_s(float(NetSync.PEER_TIMEOUT_MAX_MS) / 1000.0 + 2.0)
	check(net.guest_connected() and not guest_hero().absent, "Reprise : toujours connecte apres l'expiration de l'ancienne connexion")
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


@rpc("authority", "call_remote", "reliable")
func c_crash() -> void:
	print("NET invite : plantage simule")
	OS.kill(OS.get_process_id())


# --- J3 : relais d'intention (bot de l'invité calculé côté hôte) -------------------

var _relay_still_until: int = 0  # horloge (ms) : ordres de l'invité suspendus jusque-là

func _send_relay() -> void:
	if _relay == null or not net.is_host() or not net.guest_connected():
		return
	var it := _relay
	if Time.get_ticks_msec() < _relay_still_until:
		# Assistance de porte : l'invité ne reçoit aucun ordre (les vieux ordres encore en route s'épuisent).
		it.clear_edges()
		it = HeroIntent.new()
	var edges: Array[bool] = it.edges()
	for i: int in HeroIntent.EDGE_COUNT:
		_relay_counts[i] += 1 if edges[i] else 0
	var holds := it.pack()
	var data := PackedFloat32Array([holds[0], holds[1], holds[2], holds[3]])
	for c: int in _relay_counts:
		data.append(float(c))
	var peer: int = net._guest_peer
	# Passe par la latence/perte simulée de l'hôte, comme un instantané : le bot de l'invité
	# subit le délai de perception (hôte → invité) PLUS le délai d'entrée (invité → hôte).
	net._emit(func() -> void:
		if peer == net._guest_peer and multiplayer.get_peers().has(peer):
			c_relay.rpc_id(peer, data), true)
	it.clear_edges()


@rpc("authority", "call_remote", "unreliable_ordered")
func c_relay(data: PackedFloat32Array) -> void:
	net.use_device_input = false
	var it := net.local_intent
	it.merge_packed(PackedFloat32Array([data[0], data[1], data[2], float(int(data[3]) & ~HeroIntent.EDGE_BITS)]))
	var edges: Array[bool] = []
	for i: int in HeroIntent.EDGE_COUNT:
		var c: int = int(data[4 + i])
		edges.append(c > _relay_last[i])
		_relay_last[i] = maxi(_relay_last[i], c)
	it.add_edges(edges)


## Le mode avec profils vérifie la même attribution jusque dans le fichier de l'invité.
func _cb28_watch_guest() -> void:
	var guest := guest_hero()
	if guest != null and not guest.progress_stat.is_connected(_cb28_stat):
		guest.progress_stat.connect(_cb28_stat)


func _cb28_stat(_stat: StringName) -> void:
	if arena.encounter != SectorDefs.GEOLIER_TEST:
		_cb28_expected["count"] += 1


func _cb28_watch_actor(node: Node) -> void:
	var enemy := node as Enemy
	if enemy != null and not enemy.defeated.is_connected(_cb28_kill):
		enemy.defeated.connect(_cb28_kill)


## Observe les faits du scénario, pas les calculs de paiement ou la file qui doivent être testés.
func _cb28_kill(enemy: Enemy) -> void:
	if enemy is FactionUnit or arena.encounter in [SectorDefs.GEOLIER_TEST, BiomeLayout.FINAL_ROOM]:
		return
	if not enemy.last_hit_by.has(NetSync.GUEST_SLOT) or enemy._clock - float(enemy.last_hit_by[NetSync.GUEST_SLOT]) > 10:
		return
	var beast := enemy as Beast
	var mini_boss := beast != null and Bestiary.MINIBOSSES.has(beast.species)
	var chief := enemy is TierBoss or enemy is BossDraft or mini_boss
	var elite := chief or (beast != null and beast.variant == Beast.Variant.ELITE)
	var weight := 1.0
	if enemy is TierBoss:
		weight = 6.0
	elif enemy is BossDraft or enemy is BossEsprit:
		weight = 4.0
	elif beast != null:
		weight = Bestiary.threat_of(beast.species) * (2.0 if beast.variant == Beast.Variant.ELITE else 1.0)
	_cb28_expected["xp"] += roundi(weight * ProgressDefs.XP_PER_THREAT)
	_cb28_expected["gold"] += roundi(weight * ProgressDefs.GOLD_PER_THREAT)
	_cb28_expected["essence"] += ProgressDefs.ESSENCE_CHIEF if chief else (ProgressDefs.ESSENCE_ELITE if elite else 0)
	_cb28_expected["kills"] += 1
	_cb28_expected["elites"] += int(elite)
	_cb28_expected["count"] += 1
	var post: String = enemy.get_meta(TestArena.LEGACY_REWARD_POST, "")
	if not post.is_empty() and not arena.biome_run and arena.expedition_live():
		var run_id: String = str(arena.run.get(SaveStore.DEFEAT_RUN_ID, ""))
		var identity := JSON.stringify([str(arena.world.world_seed), arena.run.get("expedition", 0),
			run_id, String(arena.encounter), "kill:" + post]).sha256_text()
		_cb28_expected["known"].append("legacy:" + identity)


func _cb28_disk_complete(view: Dictionary) -> bool:
	return Cb28Ledger.compare(_cb28_before, view.get("cb16_ledger", {}), _cb28_expected).is_empty()


func _cb28_verify(view: Dictionary) -> void:
	var ledger: Dictionary = view.get("cb16_ledger", {})
	var issues := Cb28Ledger.compare(_cb28_before, ledger, _cb28_expected)
	var verified := not _cb28_before.is_empty() and int(_cb28_expected["kills"]) > 0 and not ledger.is_empty() and issues.is_empty()
	check(verified, "CB28 : delta exact et reçus des événements (%s)" % ["conformes" if issues.is_empty() else "; ".join(issues)])
	if verified:
		print("CB28_PROFILE ", JSON.stringify(ledger))


func _check_cb24_guest_xp_disk(view: Dictionary) -> void:
	var ledger: Dictionary = view.get("cb16_ledger", {})
	var xp_disk: int = int(ledger.get("xp", 0))
	var receipts: Array = ledger.get("receipts", [])
	check(xp_disk > 0 and xp_disk == int(view.get("xp", -1)) and not receipts.is_empty(),
		"Progression coop persistante : XP invitée %d, mêmes XP affichées et reçu(s) stocké(s)" % xp_disk)


## V2.8 : XP totale du profil local (l'invité reçoit ses récompenses de l'hôte).
func _profile_xp() -> int:
	var total: int = 0
	if arena.profile != null:
		for k: Variant in arena.profile.progress.get("heroes", {}):
			total += int(arena.profile.progress["heroes"][k].get("xp", 0))
	return total


## Première expédition vue par l'invité (ses propres nœuds).
func _coop_bell_objective_visible() -> bool:
	var label := arena.hud._hint
	return label != null and label.visible and label.text == "Sonner la cloche"


func _cloche_view() -> Dictionary:
	var cab: ExpeditionCloche = arena._cabane if is_instance_valid(arena._cabane) else null
	var pred_visible := false
	var preds := 0
	for n: Node in arena.actors.get_children():
		if n is CabanePredateur and not n.is_queued_for_deletion():
			preds += 1
			pred_visible = pred_visible or (n as CanvasItem).visible
	return {"actif": arena._cloche_essai_actif(), "jour": arena._cloche_jour, "rock": arena._expedition_rock_exit(),
		"cabane": cab != null, "interior": cab.interior if cab != null else false,
		"phase": int(cab.phase) if cab != null else -1, "rang": cab.rang if cab != null else 0,
		"preds": preds, "pred_visible": pred_visible, "hint": arena.gate_hint,
		"bell_objective": _coop_bell_objective_visible(), "bell_font": arena.hud._hint.get_theme_font_size("font_size"),
		"roots_off": cab != null and cab.roots != null and cab.roots.disabled}


func _client_types() -> Dictionary:
	var out: Dictionary = {}
	for n: Node in arena.actors.get_children():
		if n.has_method("net_type") and not n.is_queued_for_deletion():
			out[n.net_type()] = int(out.get(n.net_type(), 0)) + 1
	return out


# --- J3 : expédition complète à deux instances --------------------------------------

## cut = true : l'invité est coupé en pleine expédition (au 2e secteur), la session continue chez l'hôte, puis il revient
## avec son jeton (relancé par tools/run_net_tests.sh dès que le marqueur « coupure » existe) et l'expédition s'achève.
func _host_route(route: String, cut: bool = false, legacy_resume: bool = false) -> void:
	host_hero().use_device_input = false
	var connected := await wait_until(net.guest_connected, 20.0)
	check(connected, "Connexion : invite connecte (route %s, latence simulee %d ms, perte %.0f %%)" % [route, net.sim_latency_ms, net.sim_loss * 100.0])
	if not connected:
		_finish(1)
		return
	await wait_s(0.5)
	if legacy_resume:
		var resume_view := await report()
		check(arena.encounter == &"b1" and arena.recovered_from.get("sector", &"") == &"b1"
			and not arena.coop_biomes_active and arena.conflict != null and guest_hero().data.hero_id == &"mage"
			and resume_view.get("enc", &"") == &"b1", "Ancienne reprise B : secteur, conflit et place retrouvés")
	else:
		check(arena.encounter == SectorDefs.START, "Depart : les deux joueurs au refuge")
	var host_bot := HeroBot.new()
	host_bot.hero = host_hero()
	host_bot.noise_seed = 1
	arena.add_child(host_bot)
	var guest_bot := HeroBot.new()
	guest_bot.hero = guest_hero()
	guest_bot.noise_seed = 2
	_relay = HeroIntent.new()
	guest_bot.out_intent = _relay  # ses décisions passent par l'instance invitée
	arena.add_child(guest_bot)
	var runner := RouteRunner.new()
	runner.route = route
	arena.add_child(runner)
	var transitions: Array[Dictionary] = []
	var start_ms: int = Time.get_ticks_msec()
	var victory_ms: Array[int] = [-1]
	arena.encounter_cleared.connect(func(sector: StringName) -> void:
		if sector == SectorDefs.LAIR:
			victory_ms[0] = Time.get_ticks_msec() - start_ms)
	arena.sector_entered.connect(func(sector: StringName, entry: String) -> void:
		# Le retour d'une reprise historique charge le Refuge bourg, pas l'ancien
		# décor de 960 px. Utiliser l'ancre prévue par la définition réellement chargée.
		var entries: Dictionary = arena.sector_def().get("entries", {})
		var at: Vector2 = entries.get(entry, Vector2.INF)
		var ok: bool = at.is_finite() and arena.heroes.size() == 2
		for h: Hero in arena.present_heroes():
			ok = ok and h.global_position.distance_to(at) < 40.0
		var elapsed: int = Time.get_ticks_msec() - start_ms
		transitions.append({"sector": sector, "together": ok})
		print("NET mesure route %s : %s à %.2f s" % [route, sector, elapsed / 1000.0]))
	runner.start(arena, [host_bot, guest_bot])
	var bestiary_on: bool = Bestiary.active()
	var initial_view := await report() if bestiary_on else {}
	var xp_start: int = int(initial_view.get("xp", 0))
	if _has_arg("--cb28-ledger"):
		_cb28_before = initial_view.get("cb16_ledger", {})
		_cb28_watch_guest()
	var beasts_seen: Dictionary = {}
	var beasts_ok: bool = true
	var checked: Dictionary = {}
	var sync_ok: bool = true
	var cut_done: bool = false
	var deadline: int = start_ms + 1000 * int(_arg("--route-limit", "300"))
	# Au-delà de 120 ms par sens, le bot de l'invité (piloté par relais : ~2 aller-retours de retard, boucle tout-ou-rien)
	# oscille autour de ses points de passage et n'atteint pas la porte : limite du BOT, pas du jeu. Assistance de test :
	# si le secteur ne change pas pendant 15 s, l'invité est replacé à côté de l'hôte (position autoritaire de l'hôte,
	# répliquée normalement) ; le passage de porte à deux (tenir 0,6 s ensemble) reste réellement joué.
	var assist_ms: int = Time.get_ticks_msec()
	var assist_key: String = ""
	var assists: int = 0
	while not runner.done and Time.get_ticks_msec() < deadline:
		await get_tree().physics_frame
		if net.sim_latency_ms >= 120:
			var akey: String = String(arena.encounter) + str(arena.sector_version)
			if akey != assist_key:
				assist_key = akey
				assist_ms = Time.get_ticks_msec()
			elif net.guest_connected() and not guest_hero().absent and Time.get_ticks_msec() - assist_ms > 15000:
				# Hôte dans une porte ouverte : arrêter d'abord les ordres de l'invité et laisser passer ceux déjà en route,
				# sinon il ressort de la porte aussitôt replacé (cause de l'échec intermittent, docs/v2/V2_0_TESTS_INSTABLES.md).
				if arena.gates.any(func(g: SectorGate) -> bool: return g.is_open and g.contains(host_hero())):
					_relay_still_until = Time.get_ticks_msec() + 3000
					await wait_s(1.0)
					if not net.guest_connected() or String(arena.encounter) + str(arena.sector_version) != akey:
						continue
				# Replacé du côté intérieur de la porte où se tient l'hôte : à -6 px fixes, l'invité tombait de la corniche
				# quand l'hôte était au bord gauche (a1_exit : hôte à x=844, cadre dès 840, invité à 838 puis chute).
				var offset := Vector2(-6, 0)
				for g: SectorGate in arena.gates:
					if g.is_open and g.contains(host_hero()):
						offset.x = 6.0 if g.rect().get_center().x > host_hero().global_position.x else -6.0
						break
				guest_hero().global_position = host_hero().global_position + offset
				guest_hero().velocity = Vector2.ZERO
				assists += 1
				_print_stuck(assists)
				assist_ms = Time.get_ticks_msec()
		# Une fois par secteur, 1,5 s après l'entrée : l'invité affiche-t-il la même chose ?
		var key: String = String(arena.encounter) + str(arena.sector_version)
		if checked.has(key) or transitions.is_empty():
			continue
		checked[key] = true
		var sector: StringName = arena.encounter
		await wait_s(1.5)
		if arena.encounter != sector or runner.done:
			continue
		var v := await report()
		var same: bool = v.get("enc", &"") == sector and v.get("heroes", {}).size() == 2 and v.get("gates", -1) == arena.gates.size()
		var ht := _client_types()  # côté hôte, même calcul sur ses propres acteurs
		var ct: Dictionary = v.get("types", {})
		for type: StringName in [&"lanceur", &"boss", &"trouvaille", &"reserve", &"boss_puits", &"boss_cretes", &"geolier", &"breakable"]:
			if int(ht.get(type, 0)) != int(ct.get(type, 0)):
				same = false
		if bestiary_on:
			# Bestiaire (V2.8) : chaque espèce présente chez l'hôte est aussi affichée chez l'invité (les nombres peuvent
			# différer d'une image : le combat a commencé).
			for type: Variant in ht:
				if Bestiary.SPECIES.has(type) or Bestiary.MINIBOSSES.has(type):
					beasts_seen[type] = true
					if int(ct.get(type, 0)) == 0 and int(ht[type]) > 1:
						beasts_ok = false
						print("NET info : espece %s absente chez l'invite (%s)" % [type, sector])
		if not same:
			print("NET info : divergence %s hote=%s invite=%s/%s" % [sector, ht, v.get("enc"), ct])
		sync_ok = sync_ok and same
		if cut and not cut_done and transitions.size() >= 2:
			cut_done = true
			var hp_before: int = guest_hero().health.hp
			c_quit.rpc_id(net._guest_peer, 0)
			check(await wait_until(func() -> bool: return not net.guest_connected(), 15.0), "Coupure : l'hote detecte le depart de l'invite (latence %d ms, perte %.0f %%)" % [net.sim_latency_ms, net.sim_loss * 100.0])
			check(guest_hero().absent and not runner.done, "Coupure : J2 hors jeu, la session et l'expedition continuent chez l'hote")
			_write_marker("coupure")
			var back_ms0: int = Time.get_ticks_msec()
			var back := await wait_until(net.guest_connected, 60.0)
			check(back, "Reprise : l'invite revient avec son jeton en %.1f s" % ((Time.get_ticks_msec() - back_ms0) / 1000.0))
			await wait_s(1.0 + net.sim_latency_ms / 250.0)
			check(not guest_hero().absent and arena.heroes.size() == 2 and guest_hero().data.hero_id == &"mage" and guest_hero().health.hp <= hp_before + 1,
				"Reprise : meme heros (mage), meme place, PV conserves (%d -> %d)" % [hp_before, guest_hero().health.hp])
	check(cut_done or not cut, "Coupure : realisee en cours d'expedition")
	if net.sim_latency_ms >= 120:
		print("NET info : %d regroupements de l'invite assistes (bot relaye trop lent a %d ms par sens)" % [assists, net.sim_latency_ms])
	if not runner.done or victory_ms[0] < 0:
		_print_stuck(-1)
	print("NET mesure route %s : victoire à %.2f s (absence = -1)" % [route, victory_ms[0] / 1000.0 if victory_ms[0] >= 0 else -1.0])
	check(runner.done and victory_ms[0] >= 0, "Expedition route %s a deux instances : %s" % [route, str(runner.visited)])
	var all_together: bool = not transitions.is_empty() and transitions.all(func(tr: Dictionary) -> bool: return tr["together"])
	check(all_together, "Transitions : %d changements de secteur, les deux heros arrivent toujours ensemble" % transitions.size())
	check(sync_ok, "Synchronisation : a chaque secteur, l'invite affiche le meme secteur, les memes sorties et les memes entites")
	var v := await report()
	if legacy_resume and runner.done:
		check(String(SectorDefs.CONVERGENCE) in runner.visited and String(SectorDefs.LAIR) in runner.visited
			and arena.coop_biomes_active and arena.conflict == null and await wait_until(_coop_confirmed, 5.0),
			"Ancienne reprise B : carrefour et chef historiques, puis nouvelle session des biomes au Refuge")
		var refuge := await report()
		var map: Dictionary = refuge.get("map", {})
		check(refuge.get("enc", &"") == SectorDefs.START and map.get("gate_states", {}).has("exit_c")
			and not SaveStore.recovery_exists(arena.save_dir), "Ancienne reprise B : seuil clos et troisième départ répliqué")
	if bestiary_on:
		if _has_arg("--cb28-ledger"):
			v = await report_until(_cb28_disk_complete)
			_cb28_verify(v)
		check(not beasts_seen.is_empty() and beasts_ok, "Bestiaire en coop : especes rencontrees %s, toutes affichees chez l'invite" % str(beasts_seen.keys()))
		check(int(v.get("xp", 0)) > xp_start, "Progression en coop : l'invite recoit son XP de l'hote (%d -> %d)" % [xp_start, int(v.get("xp", 0))])
		if _has_arg("--cb16-ledger"):
			_check_cb24_guest_xp_disk(v)
	var st: Dictionary = v.get("stats", {})
	var hs: Dictionary = net.stats()
	print("NET mesure : RTT invite moy %.0f ms / p95 %.0f / max %.0f ; instantane moy %.0f o / max %d o / transition max %d o ; debit %.0f kbit/s ; pertes simulees %d" % [
		float(st.get("rtt_avg", -1)), float(st.get("rtt_p95", -1)), float(st.get("rtt_max", -1)), float(hs["snap_avg_bytes"]), int(hs["snap_max_bytes"]), int(hs["transition_max_bytes"]), float(hs["kbps_avg"]), int(hs["dropped"]) + int(st.get("dropped", 0))])
	check(int(hs["snap_max_bytes"]) < 6000, "Debit : plus gros instantane %d octets (combats et transitions)" % int(hs["snap_max_bytes"]))
	if cut:
		# Seuils de réactivité (aller-retour mesuré par l'invité) : RTT moyen <= 2 x latence + 120 ms.
		var rtt_max_avg: float = 2.0 * net.sim_latency_ms + 120.0
		check(float(st.get("rtt_avg", 9999)) <= rtt_max_avg, "Reactivite : RTT moyen de l'invite %.0f ms <= %.0f ms" % [float(st.get("rtt_avg", -1)), rtt_max_avg])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


func _host_divergence() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (divergence de sorties)")
	await wait_s(0.5)
	var foot_a := RunGraph.gate_foot(arena.gate_by_id(&"exit_a").data)
	var foot_b := RunGraph.gate_foot(arena.gate_by_id(&"exit_b").data)
	host_hero().global_position = foot_a
	guest_hero().global_position = foot_b
	await wait_s(3.0)
	var v := await report()
	check(arena.encounter == &"refuge" and v.get("enc", &"") == &"refuge", "Divergence : J1 a la sortie A, J2 a la sortie B -> personne ne part (hote et invite au refuge)")
	guest_hero().global_position = Vector2(480, 320)
	await wait_s(1.0)
	v = await report()
	check(String(v.get("hint", "")).contains("attend"), "Divergence : l'invite voit la consigne « %s »" % v.get("hint", ""))
	# L'invité rejoint J1 par SES commandes réseau (bot relayé : marche + escalade).
	var gb := HeroBot.new()
	gb.hero = guest_hero()
	_relay = HeroIntent.new()
	gb.out_intent = _relay
	gb.nav_arena = arena
	gb.set_plan([], &"exit_a")
	arena.add_child(gb)
	var moved := await wait_until(func() -> bool: return arena.encounter == &"a1", 60.0)
	await wait_s(1.0)
	v = await report()
	check(moved and v.get("enc", &"") == &"a1" and v.get("heroes", {}).size() == 2, "Divergence : J2 rejoint J1 a la sortie A -> transition commune, l'invite est en route A")
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- J3 : latence ressentie par l'invité -----------------------------------------------

func _host_latency() -> void:
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (mesure de latence, %d ms simules par sens)" % net.sim_latency_ms)
	await wait_s(1.0)
	c_measure_latency.rpc_id(net._guest_peer)
	var ok := await wait_until(func() -> bool: return _reports.has(-1), 40.0)
	var r: Dictionary = _reports.get(-1, {})
	print("NET mesure latence : commande -> mouvement affiche chez l'invite : moy %.0f ms, max %.0f ms (%d essais) ; RTT moy %.0f ms" % [float(r.get("avg", -1)), float(r.get("max", -1)), int(r.get("n", 0)), float(r.get("rtt", -1))])
	check(ok and int(r.get("n", 0)) >= 5, "Latence : %d mesures commande -> affichage realisees" % int(r.get("n", 0)))
	print("NET mesure prediction : %s ; corrections %d (moy %.1f px, max %.1f px) ; recalages francs %d ; pas rejoues %d ; plus grand deplacement affiche par image %.1f px ; sauts > 16 px : %d ; pertes simulees hote %d ; hote : intentions fusionnees %d, pas combles %d, images sans intention %d" % [
		"ACTIVE" if r.get("pred", false) else "desactivee", int(r.get("corr", 0)), float(r.get("corr_avg", 0)), float(r.get("corr_max", 0)),
		int(r.get("snaps", 0)), int(r.get("replayed", 0)), float(r.get("max_step", 0)), int(r.get("teleports", 0)), net.sim_dropped, net.inputs_merged, net.steps_gap_filled, net.starved_frames])
	if r.get("pred", false):
		# Seuils de réactivité (prédiction active) : commande -> mouvement affiché chez l'invité.
		check(float(r.get("avg", 9999)) <= 120.0 and float(r.get("max", 9999)) <= 300.0,
			"Reactivite : commande -> affichage moy %.0f ms (<= 120) max %.0f ms (<= 300) a %d ms par sens et %.0f %% de pertes" % [float(r.get("avg", -1)), float(r.get("max", -1)), net.sim_latency_ms, net.sim_loss * 100.0])
	var final_gap: float = (r.get("final", Vector2.INF) as Vector2).distance_to(guest_hero().global_position)
	print("NET mesure divergence (indice de champ -> fois) : %s" % str(r.get("diverge", {})))
	check(final_gap < 2.0, "Latence : a l'arret, position affichee chez l'invite = position autoritaire de l'hote (ecart %.2f px)" % final_gap)
	check(int(r.get("snaps", 0)) == 0, "Latence : aucun recalage franc pendant la sequence course/saut/esquive")
	if r.get("pred", false):
		# J5 : réconciliation dans le pas de physique -> la prédiction ne diverge plus (hors paquets perdus).
		# J6 : critère corrigé — une moyenne en px échouait sur UNE seule correction de 5 px après un paquet
		# volontairement perdu (instable aussi avant J6). On exige : peu de corrections, toutes petites.
		check(int(r.get("corr", 999)) <= 40 and float(r.get("corr_max", 99)) <= 12.0,
			"Latence : prediction quasi exacte (%d corrections, moy %.1f px, max %.1f px)" % [int(r.get("corr", 0)), float(r.get("corr_avg", 0)), float(r.get("corr_max", 0))])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


## Côté invité : appuie sur une direction et chronomètre jusqu'à voir SON héros bouger à l'écran.
@rpc("authority", "call_remote", "reliable")
func c_measure_latency() -> void:
	net.use_device_input = false
	var samples: Array[float] = []
	for i: int in 8:
		var me := arena.local_hero()
		await wait_s(0.6)
		# Position AFFICHÉE (avec l'écart de lissage de la prédiction), pas la position simulée.
		var x0: float = me.global_position.x + me.visual_offset.x
		var t0: int = Time.get_ticks_msec()
		net.local_intent.move = 1.0 if i % 2 == 0 else -1.0
		var seen := await wait_until(func() -> bool: return absf(me.global_position.x + me.visual_offset.x - x0) > 0.5, 3.0)
		if seen:
			samples.append(float(Time.get_ticks_msec() - t0))
		net.local_intent.move = 0.0
	var total: float = 0.0
	var mx: float = 0.0
	for s: float in samples:
		total += s
		mx = maxf(mx, s)
	# J4 : séquence mixte (course, sauts, esquives, demi-tours) pour mesurer les corrections
	# de la prédiction et les sauts visuels (« téléportations ») image par image.
	var me2 := arena.local_hero()
	var last: Vector2 = me2.global_position + me2.visual_offset
	var max_step: float = 0.0
	var teleports: int = 0
	var t_start: int = Time.get_ticks_msec()
	var k: int = 0
	while Time.get_ticks_msec() - t_start < 6000:
		await get_tree().physics_frame
		k += 1
		net.local_intent.move = 1.0 if (k / 70) % 2 == 0 else -1.0
		net.local_intent.jump_held = k % 45 < 18
		net.local_intent.jump_pressed = k % 45 == 0
		net.local_intent.dodge_pressed = k % 97 == 50
		me2 = arena.local_hero()
		var shown: Vector2 = me2.global_position + me2.visual_offset
		var d: float = shown.distance_to(last)
		max_step = maxf(max_step, d)
		if d > 16.0:
			teleports += 1
		last = shown
	net.local_intent.move = 0.0
	net.local_intent.jump_held = false
	await wait_s(1.5)
	var st: Dictionary = net.stats()
	h_report.rpc_id(1, -1, {"avg": total / maxf(samples.size(), 1), "max": mx, "n": samples.size(), "rtt": st["rtt_avg"],
		"pred": st["prediction"], "corr": st["corrections"], "snaps": st["snaps"], "corr_avg": st["correction_avg"],
		"corr_max": st["correction_max"], "replayed": st["replayed"], "diverge": st["diverge"], "max_step": max_step, "teleports": teleports,
		"final": arena.local_hero().global_position + arena.local_hero().visual_offset})


# --- J4 : conflit des communautés à deux instances -------------------------------------

## Combattants vus par l'invité : [communauté, rôle, attitude affichée, PV].
func _client_faction_units() -> Array:
	var out: Array = []
	for n: Node in arena.actors.get_children():
		if n is FactionUnit and not n.is_queued_for_deletion():
			var u := n as FactionUnit
			out.append([u.faction, u.role, u.mark, u.health.hp])
	return out


func _host_faction_units() -> Array:
	return _client_faction_units()


func _host_conflict() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (conflit, latence simulee %d ms, perte %.0f %%)" % [net.sim_latency_ms, net.sim_loss * 100.0])
	await wait_s(0.5)
	# Arrivée réelle d'expédition par la route A (sorties de groupe sautées pour aller à l'essentiel).
	arena.load_sector(&"a1")
	await wait_s(0.3)
	arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	var st: ConflictState = arena.conflict
	await wait_s(1.5)
	var v := await report()
	var hu: Array = _host_faction_units()
	var cu: Array = v.get("fu", [])
	check(v.get("enc", &"") == SectorDefs.CONVERGENCE and int((v.get("types", {}) as Dictionary).get(&"reserve", 0)) == 1 and cu.size() == hu.size() and hu.size() > 0,
		"Conflit : l'invite voit la bataille en cours (reserve + %d combattants, hote %d)" % [cu.size(), hu.size()])
	var cf: Dictionary = v.get("cf", {})
	check(cf.get("al", &"") == ConflictState.UNDECIDED and not st.is_engaged() and cu.all(func(u: Array) -> bool: return int(u[2]) == 0),
		"Conflit : equipe indecise chez l'hote et l'invite, aucune communaute hostile, aucun choix propose")
	# L'invité frappe les défenseurs avec SES commandes réseau (bot relayé par son instance).
	place(guest_hero(), 200.0)
	var gb := HeroBot.new()
	gb.hero = guest_hero()
	gb.noise_seed = 2
	gb.engage_faction = st.defender
	_relay = HeroIntent.new()
	gb.out_intent = _relay
	arena.add_child(gb)
	var engaged := await wait_until(func() -> bool: return st.is_engaged(), 25.0)
	check(engaged and st.alignment == st.attacker and int(st.first_engagement.get("slot", 0)) == 2,
		"Conflit : premier coup de J2 (invite) valide par l'hote -> toute l'equipe soutient les assaillants")
	# J1 frappe ensuite l'autre camp : agression constatée, mais le camp ne change plus.
	var host_bot := HeroBot.new()
	host_bot.hero = host_hero()
	host_bot.engage_faction = st.attacker
	place(host_hero(), 560.0)
	arena.add_child(host_bot)
	var later := await wait_until(func() -> bool: return int(st.team_hits.get(st.attacker, 0)) > 0, 20.0)
	host_bot.queue_free()
	check(later and st.alignment == st.attacker, "Conflit : J1 frappe ensuite les assaillants -> agression memorisee, camp d'equipe inchange")
	await wait_s(1.0)
	v = await report()
	cf = v.get("cf", {})
	cu = v.get("fu", [])
	var def_hostile: bool = cu.any(func(u: Array) -> bool: return u[0] == st.defender and int(u[2]) == -1) or cu.all(func(u: Array) -> bool: return u[0] != st.defender)
	check(cf.get("al", &"") == st.attacker and cf.get("bf", &"") == st.defender and def_hostile,
		"Conflit : l'invite recoit le camp (assaillants), le futur boss (chef des defenseurs) et voit les defenseurs hostiles")
	var hs: Dictionary = net.stats()
	check(int(hs["snap_max_bytes"]) < 6000, "Conflit : plus gros instantane %d octets (bataille complete repliquee)" % int(hs["snap_max_bytes"]))
	# Retraite : l'équipe file au repaire, la bataille se termine sans elle.
	gb.queue_free()
	_relay = null
	# Le bot relayé n'envoie plus rien : relâcher les touches maintenues chez l'invité (sinon sa
	# dernière direction le ferait ressortir de la porte, comme un joueur qui garde le doigt appuyé).
	client_intent({"move": 0.0, "attack_held": false, "jump_held": false, "interact_held": false})
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	var foot := RunGraph.gate_foot(arena.gate_by_id(&"to_lair").data)
	# Avec latence et pertes simulées, un instantané en retard peut ramener l'invité : on repose les
	# deux héros devant la porte jusqu'au passage de groupe (le test porte sur l'issue, pas sur la marche).
	var moved := await wait_until(func() -> bool:
		if arena.encounter != SectorDefs.LAIR:
			host_hero().global_position = foot
			guest_hero().global_position = foot + Vector2(-8, 0)
		return arena.encounter == SectorDefs.LAIR, 15.0)
	await wait_s(1.5)
	v = await report()
	check(moved and st.resolved and st.resolved_where == "offscreen" and st.alignment == st.attacker,
		"Conflit : retraite -> issue calculee hors presence (%s l'emporte), camp inchange" % st.winner)
	check(v.get("enc", &"") == SectorDefs.LAIR and String(v.get("title", "")).contains(WorldState.chief_label(st.defender)),
		"Conflit : repaire chez l'invite = chef du camp oppose (%s)" % v.get("title", ""))
	print("NET mesure conflit : instantane moy %.0f o / max %d o ; debit %.0f kbit/s ; RTT invite %.0f ms" % [
		float(hs["snap_avg_bytes"]), int(hs["snap_max_bytes"]), float(hs["kbps_avg"]), float((v.get("stats", {}) as Dictionary).get("rtt_avg", -1))])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- J5-a : chefs de faction à deux instances ------------------------------------------

## Les deux chefs, l'un après l'autre : J1 (hôte) et J2 (invité, commandes relayées par son
## instance) combattent jusqu'à la victoire. Vérifie : même chef et mêmes PV chez l'invité,
## piliers/caisses et sol brûlant répliqués, victoire créditée aux deux, volume réseau.
func _host_chiefs() -> void:
	net.test_prediction_probe = true
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (chefs, latence simulee %d ms, perte %.0f %%)" % [net.sim_latency_ms, net.sim_loss * 100.0])
	await wait_s(0.5)
	if _has_arg("--cb28-ledger"):
		var initial_view := await report()
		_cb28_before = initial_view.get("cb16_ledger", {})
		_cb28_watch_guest()
	for chief: StringName in [&"chef_puits", &"chef_cretes"]:
		arena.load_sector(chief)
		await wait_s(1.0)
		var b := arena.tier_boss
		var v := await report_until(func(view: Dictionary) -> bool:
			var local: Dictionary = (view.get("heroes", {}) as Dictionary).get(NetSync.GUEST_SLOT, {})
			return view.get("enc", &"") == chief and bool(local.get("pred", false)))
		var prediction_start: Dictionary = v.get("stats", {})
		var hits_start: int = guest_hero().hits_taken
		var ct: Dictionary = v.get("types", {})
		var want: StringName = &"boss_puits" if chief == &"chef_puits" else &"boss_cretes"
		if _has_arg("--recette-trames"):
			check(String(arena.current_gen.get("p", "")) == "site:repaire"
				and bool(v.get("map", {}).get("has_terrain", false)) and v.get("enc") == chief,
				"%s : repaire creuse dans les deux instances" % chief)
		check(int(ct.get(want, 0)) == 1 and int(ct.get(&"breakable", 0)) == 3 and int(ct.get(&"lair_decor", 0)) == 1,
			"%s : l'invite voit le meme chef, les 3 blocs fragiles et le decor du repaire" % chief)
		var host_bot := HeroBot.new()
		host_bot.hero = host_hero()
		host_bot.noise_seed = 1
		arena.add_child(host_bot)
		var guest_bot := HeroBot.new()
		guest_bot.hero = guest_hero()
		guest_bot.noise_seed = 2
		_relay = HeroIntent.new()
		guest_bot.out_intent = _relay
		arena.add_child(guest_bot)
		var fire_seen: Array[bool] = [false]
		if chief == &"chef_cretes":
			# Traînée provoquée volontairement (avant le combat libre) : le sol brûlant doit apparaître
			# chez l'invité pendant qu'il existe chez l'hôte.
			var bc := b as BossCretes
			place(host_hero(), 470.0)
			place(guest_hero(), 460.0)
			bc.global_position = Vector2(500.0 if _has_arg("--recette-trames") else 600.0, 320)
			bc.target = host_hero()
			bc.start_attack(bc.trail)
			var lit := await wait_until(func() -> bool: return arena.actors.get_children().any(func(n: Node) -> bool: return n is Hazard), 4.0)
			await wait_s(0.5 + net.sim_latency_ms / 500.0)  # l'instantané doit d'abord arriver chez l'invité
			var fv := await report()
			check(lit and int((fv.get("types", {}) as Dictionary).get(&"hazard", 0)) > 0, "chef_cretes : le sol brulant pose par le chef est replique chez l'invite")
		var hp_gap: Array[int] = [0]
		var won := false
		var t0: int = Time.get_ticks_msec()
		while Time.get_ticks_msec() - t0 < 150000:
			await wait_s(1.0)
			if arena.outcomes.size() > 0 and arena.outcomes[-1]["enc"] == chief and arena.outcomes[-1]["result"] == "victory":
				won = true
				break
			if arena.present_heroes().all(func(h: Hero) -> bool: return h.is_dead()):
				break
			if is_instance_valid(b) and b.is_alive():
				var rv := await report()
				var tv: Dictionary = rv.get("types", {})
				if int(tv.get(&"hazard", 0)) > 0:
					fire_seen[0] = true
				hp_gap[0] = maxi(hp_gap[0], absi(int(rv.get("boss_hp", -1)) - b.health.hp))
		host_bot.queue_free()
		guest_bot.queue_free()
		_relay = null
		client_intent({"move": 0.0, "attack_held": false, "jump_held": false, "interact_held": false})
		await wait_s(1.0)
		v = await report()
		check(won and arena.outcomes[-1]["slots"] == [1, 2], "%s : vaincu a deux instances, victoire creditee a J1 et J2" % chief)
		var hs: Dictionary = net.stats()
		print("NET mesure %s : instantane moy %.0f o / max %d o ; debit %.0f kbit/s ; ecart PV du chef hote/invite max %d" % [chief, float(hs["snap_avg_bytes"]), int(hs["snap_max_bytes"]), float(hs["kbps_avg"]), hp_gap[0]])
		check(int(hs["snap_max_bytes"]) < 6000, "%s : plus gros instantane %d octets" % [chief, int(hs["snap_max_bytes"])])
		var gs: Dictionary = v.get("stats", {})
		var hits_taken: int = guest_hero().hits_taken - hits_start
		var corrections: int = int(gs.get("corrections", -1)) - int(prediction_start.get("corrections", 0))
		var snaps: int = int(gs.get("snaps", -1)) - int(prediction_start.get("snaps", 0))
		var disrupted: int = int(gs.get("disrupted_corrections", 0)) - int(prediction_start.get("disrupted_corrections", 0))
		var samples: int = int(gs.get("regular_samples", 0)) - int(prediction_start.get("regular_samples", 0))
		# En connexion dégradée, une correction douce peut suivre un trou ou une fusion d'entrées.
		# Seul le premier instantané réconcilié qui porte ce nouvel incident peut en bénéficier.
		var unexplained: int = corrections - (disrupted if net.sim_loss > 0.0 else 0)
		check(not prediction_start.is_empty() and v.get("enc", &"") == chief and samples >= 30
			and disrupted >= 0 and disrupted <= corrections
			and unexplained <= 2 * hits_taken + 5 and snaps >= 0 and snaps <= hits_taken + 1,
			"%s : prediction de l'invite stable au repaire (%d corrections, dont %d avec trou/fusion, %d recalages francs, %d coups recus, %d echantillons reguliers)" %
			[chief, corrections, disrupted, snaps, hits_taken, samples])
	if not _has_arg("--recette-trames"):
		await _check_live_geolier()
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


## Le repaire de l'expédition, après résolution du conflit sans intervention.
func _check_live_geolier() -> void:
	arena.load_sector(SectorDefs.START)
	arena.load_sector(SectorDefs.CONVERGENCE)
	arena.load_sector(SectorDefs.LAIR)
	var boss := arena.tier_boss as Geolier
	var gate := arena.gate_by_id(&"lair_return")
	await wait_s(1.0 + net.sim_latency_ms / 500.0)
	var view := await report()
	var types: Dictionary = view.get("types", {})
	check(boss != null and boss.coop and boss.faction == WorldState.PUITS
		and int(types.get(&"geolier", 0)) == 1 and int(types.get(&"boss_puits", 0)) == 0
		and int(types.get(&"lair_decor", 0)) == 1
		and int(view.get("boss_hp", -1)) == boss.health.max_hp
		and view.get("enc", &"") == SectorDefs.LAIR,
		"Repaire des Puits : Geôlier coop et décor répliqués, mêmes PV dans les deux instances")
	check(gate != null and not gate.is_open, "Repaire des Puits : sortie fermée avant la victoire")
	if boss == null or gate == null:
		return
	var xp_before: int = int(view.get("xp", 0))
	var host_xp_before := _profile_xp()
	# Les deux héros participent au coup de grâce simulé par l’hôte.
	boss.last_hit_by[NetSync.HOST_SLOT] = boss._clock
	boss.last_hit_by[NetSync.GUEST_SLOT] = boss._clock
	boss._die()
	var offers: Array[int] = []
	for n: Node in arena.actors.get_children():
		var p := n as RewardPedestal
		if p != null and p.offer_kind == &"bonus" and p.offer_id == &"clef_du_geolier":
			offers.append(p.owner_slot)
	offers.sort()
	await wait_s(1.0 + net.sim_latency_ms / 500.0)
	view = await report()
	types = view.get("types", {})
	check(offers == [NetSync.HOST_SLOT, NetSync.GUEST_SLOT] and int(types.get(&"pedestal", 0)) == 2,
		"Repaire des Puits : une Clef personnelle par héros, deux socles répliqués")
	check(_profile_xp() > host_xp_before and int(view.get("xp", 0)) > xp_before,
		"Repaire des Puits : progression accordée aux deux héros par l’hôte")
	if _has_arg("--cb28-ledger"):
		view = await report_until(_cb28_disk_complete)
		_cb28_verify(view)
	if _has_arg("--cb16-ledger"):
		_check_cb24_guest_xp_disk(view)
	check(gate.is_open and arena.outcomes[-1].get("slots", []) == [NetSync.HOST_SLOT, NetSync.GUEST_SLOT],
		"Repaire des Puits : victoire créditée aux deux héros, sortie ouverte")
	var foot := RunGraph.gate_foot(gate.data)
	host_hero().global_position = foot
	guest_hero().global_position = foot + Vector2(-4, 0)
	arena._process_gates(SectorGate.HOLD_TIME)
	await wait_s(1.0 + net.sim_latency_ms / 500.0)
	view = await report()
	check(arena.encounter == SectorDefs.START and view.get("enc", &"") == SectorDefs.START,
		"Repaire des Puits : retour effectif des deux joueurs au Refuge")


## Lot 5 du Geôlier (salle de test, hôte en mode développeur) : annonces identiques chez l'invité,
## combat à deux jusqu'à la victoire, une offre par héros, puis retour aux réglages solo au départ de l'invité.
func _host_geolier() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (Geolier, latence simulee %d ms, perte %.0f %%)" % [net.sim_latency_ms, net.sim_loss * 100.0])
	await wait_s(0.5)
	arena.load_sector(SectorDefs.GEOLIER_TEST)
	await wait_s(1.0)
	var g := arena.tier_boss as Geolier
	var v := await report()
	var ct: Dictionary = v.get("types", {})
	check(g != null and int(ct.get(&"geolier", 0)) == 1, "Geolier : l'invite voit le meme Geolier")
	if g == null:
		await _geolier_end()
		return
	check(g.coop and g.health.max_hp == int(round(g.max_hp * TierBoss.COOP_HP_MULT)),
		"Geolier : points de vie a deux (x1,4) : %d" % g.health.max_hp)
	# Annonce provoquée : l'invité doit voir exactement les zones calculées par l'hôte.
	# Revue ChatGPT : boss à son point d'apparition, héros sur le sol dégagé du même côté du pilier (x = 412).
	var spawn: Vector2 = g.global_position
	place(host_hero(), 440.0)
	place(guest_hero(), 430.0)
	g.target = host_hero()
	g.start_attack(g.falling_grid)
	await wait_s(0.25 + net.sim_latency_ms / 500.0)
	var host_zones: Array[Rect2] = g.telegraph_rects()
	v = await report()
	var guest_zones: Array = v.get("gz", [])
	var same: bool = not host_zones.is_empty() and guest_zones.size() == host_zones.size()
	for i: int in range(mini(guest_zones.size(), host_zones.size())):
		same = same and guest_zones[i] == host_zones[i]
	check(same,
		"Geolier : l'invite voit la meme zone de grille annoncee que l'hote (%d / %d)" % [guest_zones.size(), host_zones.size()])
	# Combat libre à deux jusqu'à la victoire.
	g.global_position = spawn
	var host_bot := HeroBot.new()
	host_bot.hero = host_hero()
	host_bot.noise_seed = 1
	arena.add_child(host_bot)
	var guest_bot := HeroBot.new()
	guest_bot.hero = guest_hero()
	guest_bot.noise_seed = 2
	_relay = HeroIntent.new()
	guest_bot.out_intent = _relay
	arena.add_child(guest_bot)
	var targets: Dictionary = {}
	var won := false
	var t0: int = Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < 60000:
		await wait_s(0.5)
		if not is_instance_valid(g) or g.health.is_dead():
			won = true
			break
		if arena.present_heroes().all(func(h: Hero) -> bool: return h.is_dead()):
			break
		if g.target != null:
			targets[g.target.player_slot] = true
	var alive: int = arena.present_heroes().filter(func(h: Hero) -> bool: return not h.is_dead()).size()
	var left_hp: int = g.health.hp if is_instance_valid(g) else 0
	print("NET mesure Geolier : apres %.0f s de combat par robots, PV restants %d / %d, heros debout %d" % [(Time.get_ticks_msec() - t0) / 1000.0, left_hp, g.health.max_hp if is_instance_valid(g) else 0, alive])
	host_bot.queue_free()
	guest_bot.queue_free()
	_relay = null
	client_intent({"move": 0.0, "attack_held": false, "jump_held": false, "interact_held": false})
	check(left_hp < (g.health.max_hp if is_instance_valid(g) else 0) or won,
		"Geolier : les robots lui infligent de vrais degats (PV %d)" % left_hp)
	# Les robots ne sont pas réglés pour ce boss : l'hôte l'achève, la victoire reste décidée par l'hôte.
	if not won and is_instance_valid(g) and not g.health.is_dead():
		# Héros tombés pendant le combat des robots : relevés, pour vérifier les récompenses de chacun.
		for h: Hero in arena.present_heroes():
			if h.is_dead():
				h.revive_in_place()
		g._die()
		won = true
	await wait_s(1.0 + net.sim_latency_ms / 500.0)
	v = await report()
	check(won and int((v.get("types", {}) as Dictionary).get(&"pedestal", 0)) == 2,
		"Geolier : victoire repliquee, l'invite voit les 2 socles de recompense")
	check(targets.has(1) and targets.has(2), "Geolier : il vise tour a tour les deux heros (cibles vues : %s)" % str(targets.keys()))
	var offers: Dictionary = {}
	for n: Node in arena.actors.get_children():
		if n is RewardPedestal and not n.is_queued_for_deletion():
			offers[(n as RewardPedestal).owner_slot] = int(offers.get((n as RewardPedestal).owner_slot, 0)) + 1
	check(int(offers.get(1, 0)) == 1 and int(offers.get(2, 0)) == 1, "Geolier : une seule offre par heros apres la victoire (%s)" % str(offers))
	# Départ de l'invité en plein combat : réglages solo, même part de vie.
	arena.load_sector(SectorDefs.GEOLIER_TEST)
	await wait_s(1.0)
	g = arena.tier_boss as Geolier
	if g == null:
		check(false, "Geolier : la salle se recharge pour le test de depart")
		await _geolier_end()
		return
	g.health.hp = g.health.max_hp / 2
	var share: float = float(g.health.hp) / float(g.health.max_hp)
	c_quit.rpc_id(net._guest_peer, 0)
	var solo := await wait_until(func() -> bool: return is_instance_valid(g) and not g.coop, 15.0)
	check(solo and g.health.max_hp == g.max_hp and absf(float(g.health.hp) / float(g.health.max_hp) - share) < 0.01,
		"Geolier : depart de l'invite, retour aux reglages solo avec la meme part de vie (%d / %d)" % [g.health.hp, g.health.max_hp])
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


func _geolier_end() -> void:
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(1)


func _client_geolier_zones() -> Array:
	for n: Node in arena.actors.get_children():
		if n is Geolier and not n.is_queued_for_deletion():
			return (n as Geolier).telegraph_rects()
	return []


func _client_tier_boss_count() -> int:
	var c: int = 0
	for n: Node in arena.actors.get_children():
		if n is TierBoss and not n.is_queued_for_deletion():
			c += 1
	return c


func _client_boss_factions() -> Array:
	var out: Array = []
	for n: Node in arena.actors.get_children():
		if n is TierBoss and not n.is_queued_for_deletion():
			out.append((n as TierBoss).faction)
	return out


func _client_boss_hp() -> int:
	for n: Node in arena.actors.get_children():
		if n is TierBoss:
			return (n as TierBoss).health.hp
	return -1


func _client_status_bits() -> int:
	var bits: int = 0
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			bits |= (n as Enemy)._status_bits_view  # uniquement ce que l'hôte a transmis (aucun calcul local)
	return bits


# --- J5-b/c : butin individuel et synergie à deux instances ------------------------------

func _host_progression() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (butin et synergies, latence simulee %d ms)" % net.sim_latency_ms)
	await wait_s(0.5)
	arena.load_sector(&"grunts")
	await wait_s(0.5)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	# 1) Butin individuel : un piédestal pour J2, pris par SES commandes (maintenir interagir).
	place(guest_hero(), 300.0)
	var p := RewardPedestal.new()
	p.setup(2, &"relic", &"grimoire_reactions")
	p.position = Vector2(300, 320)
	arena.actors.add_child(p)
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	client_intent({"interact_held": true})
	var got := await wait_until(func() -> bool: return guest_hero().loadout.has(&"grimoire_reactions"), 6.0)
	client_intent({"interact_held": false})
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	var v := await report()
	check(got and (v.get("my_relics", []) as Array).has(&"grimoire_reactions"),
		"Butin : J2 prend SA relique par ses commandes ; l'hote valide, l'invite voit son equipement")
	# 2) Synergie Mage (invité) -> Sabreur (hôte) : marque posée par la vraie zone de l'invité.
	var g: Grunt = preload("res://scenes/enemies/grunt.tscn").instantiate()
	g.position = Vector2(420, 320)
	g.max_hp = 600
	g.poise = 0
	g.move_speed = 0.0
	arena.actors.add_child(g)
	await wait_s(0.2)
	g._rest = 1.0e9
	place(guest_hero(), 360.0, 1)
	place(host_hero(), 600.0, -1)
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	client_intent({"zone_pressed": true})
	var marked := await wait_until(func() -> bool: return g.has_status(&"marque"), 4.0)
	await wait_s(0.3 + net.sim_latency_ms / 500.0)
	v = await report()
	check(marked and (int(v.get("stbits", 0)) & 4) != 0, "Synergie : la marque posee par la zone de l'invite est validee par l'hote et visible chez l'invite")
	place(host_hero(), 398.0, 1)
	await wait_s(0.1)
	var hp0: int = g.health.hp
	var seen_before: Dictionary = v.get("observed_detonations", {})
	var detonation_visit: int = arena.sector_version
	var detonation_at: Vector2 = g.global_position
	host_hero().intent.attack_pressed = true
	# Contacts du Sabreur différés depuis les combos du 17/12 : on attend la détonation au lieu d'un délai fixe.
	var detonated := await wait_until(func() -> bool:
		return not g.has_status(&"marque") and hp0 - g.health.hp >= Synergies.DETONATION_DAMAGE, 2.0)
	check(detonated, "Synergie : le Sabreur (hote) fait detoner la marque de l'invite (%d degats)" % (hp0 - g.health.hp))
	var fv := await report_until(func(view: Dictionary) -> bool:
		var observed: Dictionary = view.get("observed_detonations", {})
		for fx_id: Variant in observed:
			if not seen_before.has(fx_id) and observed[fx_id].get("visit", -1) == detonation_visit \
					and not observed[fx_id].get("points", []).is_empty():
				var point: Vector2 = observed[fx_id]["points"][0]
				if point.distance_to(detonation_at) <= 48.0:
					return true
		return false, 3.0)
	check(not fv.is_empty(), "Synergie : une nouvelle detonation reelle a ete affichee chez l'invite durant cette visite")
	# Changement de héros demandé par l'invité via le réseau : refusé en expédition, accepté au refuge.
	arena.load_sector(&"a1")
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	c_swap.rpc_id(net._guest_peer)
	await wait_s(0.8 + net.sim_latency_ms / 250.0)
	var refused_in_run: bool = guest_hero().data.hero_id == &"mage"
	arena.load_sector(SectorDefs.START)
	await wait_s(1.2 + net.sim_latency_ms / 500.0)
	c_swap.rpc_id(net._guest_peer)
	var swapped := await wait_until(func() -> bool: return guest_hero().data.hero_id == &"sabreur", 4.0)
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	var sv := await report()
	var mine: Dictionary = (sv.get("heroes", {}) as Dictionary).get(2, {})
	check(refused_in_run and swapped and mine.get("d", &"") == &"sabreur", "Changement de heros (RPC de l'invite) : refuse en expedition, accepte au refuge, vu par l'invite")
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- J6 : phénomène surnaturel et réactions élémentaires à deux instances ------------------

func _host_ultimes_duo() -> void:
	var connected := await wait_until(net.guest_connected, 20.0)
	check(connected, "Ultimes duo : invité connecté")
	if not connected:
		_finish(1)
		return
	var host := host_hero()
	var guest := guest_hero()
	host.use_device_input = false
	var host_id: StringName = &"coupe_de_precision"
	var guest_id: StringName = &"rayon_bref_oriente"
	var refuge := await _guest_map_ready(15.0)
	check(refuge.get("enc", &"") == SectorDefs.START, "Ultimes duo : invité au Refuge")
	arena.ask_equip_ultimate(host_id)
	c_equip_ultimate.rpc_id(net._guest_peer, guest_id)
	var guest_confirmed := await wait_until(func() -> bool: return guest.ultimate_id == guest_id, 5.0)
	check(guest_confirmed and host.ultimate_id == host_id, "Ultimes duo : l’hôte confirme des choix distincts")
	check(await _wait_ultimate_view(host, guest),
		"Ultimes duo : les choix confirmés sont visibles au Refuge")

	host.ultimate_charge = 31.25
	guest.ultimate_charge = 62.5
	host.ultimate_cd.start(18.0)
	guest.ultimate_cd.start(19.0)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	check(arena.encounter == &"a1" and host.ultimate_id == host_id and guest.ultimate_id == guest_id,
		"Ultimes duo : choix conservés au seuil")
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(120.0)
	var route := await _guest_map_ready(15.0)
	check(route.get("enc", &"") == &"a1" and _ultimate_view_matches(route, host, guest)
		and host.ultimate_charge == 31.25 and guest.ultimate_charge == 62.5
		and host.ultimate_cd.remaining > 0.0 and guest.ultimate_cd.remaining > 0.0,
		"Ultimes duo : jauges partielles et recharges actives répliquées après le changement de secteur")

	c_quit.rpc_id(net._guest_peer, 0)
	var cut := await wait_until(func() -> bool: return not net.guest_connected(), 15.0)
	check(cut, "Ultimes duo : coupure détectée")
	if not cut:
		_finish(1)
		return
	guest.ultimate_charge = 83.75
	guest.ultimate_cd.start(17.0)
	_write_marker("coupure")
	var back := await wait_until(net.guest_connected, 60.0)
	check(back, "Ultimes duo : retour du même jeton")
	if back:
		var returned := await _guest_map_ready(15.0)
		check(returned.get("enc", &"") == &"a1" and _ultimate_view_matches(returned, host, guest)
			and guest.ultimate_id == guest_id and guest.ultimate_charge == 83.75 and guest.ultimate_cd.remaining > 0.0,
			"Ultimes duo : l’invité retrouve l’état courant de sa place après reconnexion")
		c_quit.rpc_id(net._guest_peer, 0)
		await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


func _wait_ultimate_view(host: Hero, guest: Hero) -> bool:
	for attempt: int in 8:
		if _ultimate_view_matches(await report(), host, guest):
			return true
		await wait_s(0.25)
	return false


func _ultimate_view_matches(view: Dictionary, host: Hero, guest: Hero) -> bool:
	var heroes_view: Dictionary = view.get("heroes", {})
	for h: Hero in [host, guest]:
		var entry: Dictionary = heroes_view.get(h.player_slot, {})
		var equipped: Dictionary = entry.get("ult", {})
		var id: Variant = equipped.get("id", &"")
		var charge: Variant = equipped.get("charge", -1.0)
		var left: Variant = equipped.get("remaining", -1.0)
		if not id is StringName or id != h.ultimate_id or not charge is float or charge != h.ultimate_charge:
			return false
		if not left is float or left < 0.0 or absf(left - h.ultimate_cd.remaining) > 1.5:
			return false
	return true


## Ce que l'invité affiche du phénomène (lu dans SES nœuds) et PV des ennemis répliqués.
# Les salles V4 sont solo. Seules les données de test sont injectées sur la route classique.
func _host_corruption_duo() -> void:
	var connected := await wait_until(net.guest_connected, 20.0)
	check(connected, "Corruption duo : invité connecté")
	if not connected:
		_finish(1)
		return
	host_hero().use_device_input = false
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	var classic := arena.encounter == &"a1" and not arena.biome_run and not arena._solo_biome_rooms()
	check(classic, "Corruption duo : départ du Refuge sur la route classique A")
	if not classic:
		c_quit.rpc_id(net._guest_peer, 1)
		_finish(1)
		return
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(120.0)
	var fixture := Bestiary.create(&"rat_geant", Beast.Variant.GIVRE)
	fixture.position = host_hero().position + Vector2(32, 0)
	fixture.process_mode = Node.PROCESS_MODE_DISABLED
	arena.actors.add_child(fixture)

	var v := await _guest_map_ready(15.0)
	var id: int = fixture.get_meta(&"net_id", 0)
	var old_run: Dictionary = v.get("run", {})
	check(not old_run.has("corruption") and _corruption_view_matches(v, id, true),
		"Corruption duo : méta sans compteur et instantané sans ct lisibles, cible non marquée")

	fixture.corruption_target = true
	arena.run["corruption"] = 15
	arena.run["biome_gold"] = 10
	check(await _wait_corruption_view(id),
		"Corruption duo : même compteur, même solde et même cible unique (identifiant, espèce, élément)")

	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, 0)
	var cut := await wait_until(func() -> bool: return not net.guest_connected(), 15.0)
	check(cut, "Corruption duo : coupure détectée par l’hôte")
	if not cut:
		_finish(1)
		return
	# Le client relancé doit recevoir l’état courant, y compris les valeurs modifiées pendant l’absence.
	arena.run["corruption"] = 30
	arena.run["biome_gold"] = 15
	_write_marker("coupure")
	var back := await wait_until(net.guest_connected, 60.0)
	check(back, "Corruption duo : retour du même invité avec son jeton")
	if back:
		check(await _wait_corruption_view(id),
			"Corruption duo : compteur, cible et solde courant reçus après reconnexion")
		if net.guest_connected():
			c_quit.rpc_id(net._guest_peer, 0)
			await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


func _corruption_beasts() -> Dictionary:
	var beasts: Dictionary = {}
	for node: Node in arena.actors.get_children():
		if not is_instance_valid(node) or node.is_queued_for_deletion() or not node is Beast:
			continue
		var beast := node as Beast
		var id: int = beast.get_meta(&"net_id", 0)
		if id > 0:
			beasts[id] = [beast.species, beast.variant, beast.corruption_target, beast.corruption_element_label()]
	return beasts


func _corruption_view_matches(view: Dictionary, id: int, legacy: bool = false) -> bool:
	var sector: Variant = view.get("enc", &"")
	var score: Variant = view.get("corruption", -1)
	var guest_run: Dictionary = view.get("run", {})
	var balance: Variant = guest_run.get("biome_gold", 0)
	var map: Dictionary = view.get("map", {})
	var visit: Variant = map.get("sv", -1)
	var seen: Dictionary = view.get("corruption_beasts", {})
	var host_state: Variant = _corruption_beasts().get(id, null)
	var guest_state: Variant = seen.get(id, null)
	var marked := seen.values().filter(func(state: Array) -> bool: return state[2])
	return sector is StringName and sector == arena.encounter and visit is int and visit == arena.sector_version \
		and score is int and score == arena.run_corruption() \
		and balance is int and balance == int(arena.run.get("biome_gold", 0)) \
		and host_state is Array and guest_state is Array and guest_state == host_state \
		and marked.size() == (0 if legacy else 1)


func _wait_corruption_view(id: int) -> bool:
	var end := Time.get_ticks_msec() + 15000
	while net.guest_connected() and Time.get_ticks_msec() < end:
		if _corruption_view_matches(await report(), id):
			return true
		await wait_s(0.2)
	return false


func _client_imprint() -> Dictionary:
	for n: Node in arena.actors.get_children():
		var imp := n as Imprint
		if imp != null and not imp.is_queued_for_deletion():
			var ghosts_on: int = 0
			for b: StaticBody2D in imp._ghost_bodies:
				if b.collision_layer != 0:
					ghosts_on += 1
			var present_off: int = 0
			for b: StaticBody2D in imp._present_blocks:
				if is_instance_valid(b) and b.collision_layer == 0:
					present_off += 1
			return {"ph": imp.phase, "ghosts_on": ghosts_on, "present_off": present_off, "layout": imp.layout_id, "intro": imp.intro}
	return {}


func _client_enemy_hp() -> int:
	var total: int = 0
	for n: Node in arena.actors.get_children():
		if n is Enemy and not (n is FactionUnit):
			total += (n as Enemy).health.hp
	return total


func _host_supernatural() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (surnaturel, latence simulee %d ms)" % net.sim_latency_ms)
	await wait_s(0.5)
	# Monde : premier palier déjà franchi -> la prochaine expédition porte l'introduction.
	arena.world.record_tier_boss_victory()
	arena.load_sector(SectorDefs.START)
	await wait_s(0.8 + net.sim_latency_ms / 500.0)
	check(arena.run["phenomena"] == PhenomenaDefs.intro_plan(), "Introduction programmee sur les deux routes (hote)")
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	await wait_s(0.3)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	await wait_s(1.0 + net.sim_latency_ms / 500.0)
	var v := await report()
	var ci: Dictionary = v.get("imp", {})
	check(not ci.is_empty() and int(ci["ph"]) == Imprint.Phase.DORMANT and ci["intro"] and int(ci["ghosts_on"]) == 0,
		"Invite : le phenomene est replique (introduction, en attente de l'equipe, structures intangibles)")
	# Seul l’hôte entre dans la zone. L’invité reste à l’entrée et reçoit la phase et le texte.
	host_hero().global_position = Vector2(170, 262)
	guest_hero().global_position = Vector2(60, 320)
	guest_hero().velocity = Vector2.ZERO
	var surfaced := await wait_until(func() -> bool: return arena.imprint.phase == Imprint.Phase.SURFACED, 5.0)
	await wait_s(0.4 + net.sim_latency_ms / 400.0)
	v = await report()
	ci = v.get("imp", {})
	check(surfaced and int(ci.get("ph", -1)) == Imprint.Phase.SURFACED and int(ci.get("ghosts_on", 0)) == (arena.imprint.layout["ghosts"] as Array).size() and int(ci.get("present_off", 0)) == (arena.imprint.layout["fading"] as Array).size(),
		"Invite : affleurement applique chez lui aussi (toutes les structures tangibles, tous les appuis effaces du present)")
	var guest_run: Dictionary = v.get("run", {})
	check(String(v.get("banner", "")) == TestArena.INTRO_TEXT and guest_run.get("supernatural_intro_seen", false)
		and arena.world.phenomena_witnessed == 1,
		"Invite : meme texte d'introduction ; manifestation comptee une seule fois par l'hote")
	# Prédiction de l'invité sur une structure de l'empreinte : il s'y pose comme chez l'hôte.
	var c0: int = int((v.get("stats", {}) as Dictionary).get("corrections", 0))
	guest_hero().global_position = Vector2(500, -30)
	guest_hero().velocity = Vector2.ZERO
	await wait_s(1.0 + net.sim_latency_ms / 400.0)
	v = await report()
	var mine: Dictionary = (v.get("heroes", {}) as Dictionary).get(2, {})
	var gy: float = (mine.get("p", Vector2.ZERO) as Vector2).y
	var host_y: float = guest_hero().global_position.y
	check(arena.imprint.is_tangible() and absf(host_y - 4.0) < 2.0 and absf(gy - host_y) < 3.0,
		"Prediction : l'invite se tient sur la structure de l'empreinte comme chez l'hote (hote y=%.1f, invite y=%.1f)" % [host_y, gy])
	# Fin d'affleurement : il retombe, les deux instances restent d'accord.
	await wait_until(func() -> bool: return arena.imprint.phase == Imprint.Phase.LATENT, 9.0)
	await wait_s(1.0 + net.sim_latency_ms / 400.0)
	v = await report()
	mine = (v.get("heroes", {}) as Dictionary).get(2, {})
	gy = (mine.get("p", Vector2.ZERO) as Vector2).y
	host_y = guest_hero().global_position.y
	var c1: int = int((v.get("stats", {}) as Dictionary).get("corrections", 0))
	check(host_y > 10.0 and absf(gy - host_y) < 3.0 and int((v.get("imp", {}) as Dictionary).get("ghosts_on", -1)) == 0,
		"Fin d'affleurement : l'invite retombe comme chez l'hote (hote y=%.1f, invite y=%.1f) ; corrections de prediction pendant le phenomene : %d" % [host_y, gy, c1 - c0])
	print("NET mesure : corrections de prediction pendant l'affleurement = %d" % (c1 - c0))
	# Réactions élémentaires et effets secondaires en réseau : Braise captive (brûlure) et
	# Grimoire portés par l'invité (Mage), décidés par l'hôte, vus par l'invité.
	arena.load_sector(&"grunts")
	await wait_s(0.6 + net.sim_latency_ms / 500.0)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	var g: Grunt = preload("res://scenes/enemies/grunt.tscn").instantiate()
	g.position = Vector2(460, 320)
	g.max_hp = 600
	g.poise = 0
	g.move_speed = 0.0
	arena.actors.add_child(g)
	await wait_s(0.2)
	g._rest = 1.0e9
	guest_hero().loadout.add(&"braise_captive")
	guest_hero().loadout.add(&"grimoire_reactions")
	place(guest_hero(), 340.0, 1)
	place(host_hero(), 700.0, -1)
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	client_intent({"attack_held": true})
	var burned := await wait_until(func() -> bool: return g.has_status(&"brulure"), 4.0)
	await wait_s(2.5)
	client_intent({"attack_held": false})
	await wait_s(4.5)  # brûlures éteintes : PV stables des deux côtés
	var host_hp: int = g.health.hp
	await wait_s(0.3 + net.sim_latency_ms / 250.0)
	v = await report()
	check(burned and g.health.hp < 600, "Effets secondaires : la brulure de la relique de l'invite est appliquee par l'hote (PV 600 -> %d)" % g.health.hp)
	check(int(v.get("ehp", -1)) == host_hp, "Effets secondaires : l'invite affiche exactement les memes PV une fois les effets termines (hote %d, invite %d)" % [host_hp, int(v.get("ehp", -1))])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- J6 : panne de l'hôte (processus tué) puis reprise au début du dernier secteur -------------

func _host_crash_phase1() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Panne hote (1) : invite connecte")
	await wait_s(0.6)
	# Au refuge : états distincts des deux joueurs à l'entrée du prochain secteur.
	host_hero().loadout.add(&"lame_remanente")
	host_hero().health.hp = 55
	guest_hero().loadout.add(&"fer_leste")
	guest_hero().health.hp = 37
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	await wait_s(0.5)
	var snap := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	check(not snap.is_empty() and snap["sector"] == &"a1" and (snap["heroes"] as Dictionary).size() == 2 and String(snap["guest_token"]) != "",
		"Panne hote (1) : point de reprise ecrit a l'entree de a1 (deux joueurs, jeton de l'invite)")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	# Acquisitions APRÈS l'entrée : trouvaille et relique de l'invité, par ses commandes.
	guest_hero().global_position = Vector2(160, 38)
	await wait_s(0.5)
	var p := RewardPedestal.new()
	p.setup(2, &"relic", &"echo_frappe")
	p.position = Vector2(300, 320)
	arena.actors.add_child(p)
	place(guest_hero(), 300.0)
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	client_intent({"interact_held": true})
	var got := await wait_until(func() -> bool: return guest_hero().loadout.has(&"echo_frappe"), 6.0)
	client_intent({"interact_held": false})
	check(got and int(arena.run["trouvailles"].get(2, 0)) == 1, "Panne hote (1) : l'invite a pris une trouvaille et une relique apres l'entree")
	print("NETRESULT: %d ok, %d echec(s)" % [_passed, _failed])
	print("NET hote : PLANTAGE SIMULE (processus tue, aucune sauvegarde de sortie)")
	await wait_s(0.3)
	OS.kill(OS.get_process_id())


func _host_crash_phase2() -> void:
	host_hero().use_device_input = false
	var g := guest_hero()
	check(arena.encounter == &"a1" and String(arena.recovered_from.get("sector", "")) == "a1", "Reprise hote (2) : relance au debut du secteur a1 (dernier point de reprise)")
	check(host_hero().loadout.relics == ([&"lame_remanente"] as Array[StringName]) and host_hero().health.hp == 55,
		"Reprise hote (2) : heros de l'hote restaure (relique, PV 55)")
	check(g != null and g.absent and g.data.hero_id == &"mage" and g.loadout.relics == ([&"fer_leste"] as Array[StringName]) and g.health.hp == 37 and int(arena.run["trouvailles"].get(2, 0)) == 0,
		"Reprise hote (2) : place de l'invite reservee, son heros a l'etat d'entree (Fer leste, PV 37), sans la trouvaille ni la relique du futur")
	var returned: Array[int] = [0]
	net.guest_returned.connect(func(_s: int) -> void: returned[0] += 1)
	var back := await wait_until(func() -> bool: return net.guest_connected() and returned[0] > 0, 40.0)
	check(back and not guest_hero().absent and arena.heroes.size() == 2, "Reprise hote (2) : l'invite revient avec SON jeton et reprend sa place (un intrus a ete refuse entre-temps)")
	await wait_s(1.0 + net.sim_latency_ms / 500.0)
	var v := await report()
	var mine: Dictionary = (v.get("heroes", {}) as Dictionary).get(2, {})
	check(v.get("enc", &"") == &"a1" and mine.get("d", &"") == &"mage" and (v.get("my_relics", []) as Array) == [&"fer_leste"] and int(mine.get("hp", 0)) == 37,
		"Reprise hote (2) : l'invite voit le meme secteur, son heros et SES reliques d'entree")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	guest_hero().global_position = Vector2(160, 38)
	await wait_s(0.6)
	check(int(arena.run["trouvailles"].get(2, 0)) == 1, "Reprise hote (2) : reprendre la trouvaille ne la double pas (1)")
	# Avance groupée vers le carrefour : nouveau point de reprise, deux joueurs.
	arena._take_gate(arena.gate_by_id(&"a1_exit"))
	await wait_s(0.5)
	var snap2 := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	check(not snap2.is_empty() and snap2["sector"] == &"carrefour" and (snap2["heroes"] as Dictionary).size() == 2,
		"Reprise hote (2) : la partie continue, nouveau point de reprise au carrefour (deux joueurs)")
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- J7 : soin rare, trouvaille et entraide des ennemis à deux instances --------------------

func _client_heal_used() -> Array:
	for n: Node in arena.actors.get_children():
		if n is HealSource:
			return (n as HealSource).used_by.keys()
	return []


func _client_grunt_bits() -> int:
	var b: int = 0
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			b |= (n as Grunt)._tactic_view
	return b


func _host_j7() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (J7, latence simulee %d ms)" % net.sim_latency_ms)
	await wait_s(0.5)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	await wait_s(0.4)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	# 1) Soin rare pris par l'invité avec SES commandes.
	var src: HealSource = null
	for n: Node in arena.actors.get_children():
		if n is HealSource:
			src = n
	guest_hero().health.hp = 40
	guest_hero().global_position = src.global_position
	guest_hero().velocity = Vector2.ZERO
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	client_intent({"interact_held": true})
	var healed := await wait_until(func() -> bool: return src.used_by.has(2), 4.0)
	client_intent({"interact_held": false})
	await wait_s(0.4 + net.sim_latency_ms / 400.0)
	var v := await report()
	var expected: int = mini(40 + HealSource.heal_amount(guest_hero().health.max_hp), guest_hero().health.max_hp)
	var mine: Dictionary = (v.get("heroes", {}) as Dictionary).get(2, {})
	check(healed and guest_hero().health.hp == expected and int(mine.get("hp", 0)) == expected and (v.get("heal_used", []) as Array).has(2),
		"Soin rare : l'invite boit a la source par ses commandes (+25 %% : %d PV), valide par l'hote, vu chez l'invite (une fois)" % expected)
	client_intent({"interact_held": true})
	await wait_s(1.0)
	client_intent({"interact_held": false})
	check(guest_hero().health.hp == expected, "Soin rare : deuxieme tentative de l'invite refusee (une seule fois par heros)")
	# 2) Trouvaille : l'invité la ramasse et prend SA récompense.
	guest_hero().global_position = Vector2(160, 38)
	await wait_s(0.6 + net.sim_latency_ms / 500.0)
	var ped_ok: bool = arena.actors.get_children().any(func(n: Node) -> bool: return n is RewardPedestal and (n as RewardPedestal).owner_slot == 2)
	var before: int = guest_hero().loadout.relics.size() + (1 if guest_hero().loadout.technique != &"" else 0)
	client_intent({"interact_held": true})
	var took := await wait_until(func() -> bool: return guest_hero().loadout.relics.size() + (1 if guest_hero().loadout.technique != &"" else 0) == before + 1, 5.0)
	client_intent({"interact_held": false})
	check(ped_ok and took and arena.world.discoveries.size() == 1, "Trouvaille : l'invite la ramasse, SA recompense apparait et il la prend ; decouverte memorisee par l'hote")
	# 3) Entraide : icônes d'alerte / attente / garde visibles chez l'invité.
	arena.load_sector(&"grunts")
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	place(host_hero(), 640.0, 1)
	place(guest_hero(), 300.0, 1)
	var seen_bits: int = 0
	var host_bits: int = 0
	for i: int in 12:
		await wait_s(0.25)
		for n: Node in arena.actors.get_children():
			if n is Grunt:
				host_bits |= (n as Grunt).tactic_bits()
		var r := await report()
		seen_bits |= int(r.get("grunt_bits", 0))
	check(host_bits != 0 and (seen_bits & host_bits) != 0, "Entraide : les signaux des grunts (alerte, attente de son tour) decides par l'hote sont affiches chez l'invite (hote %d, invite %d)" % [host_bits, seen_bits])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- T-06 / T-15 / T-16 (cadrage V1) : un geste par processus ---------------------------------

## T-06 : deux attaques physiques quasi simultanées sur des camps opposés, chacune partant de SON
## processus (J1 : entrée de l'hôte ; J2 : entrée envoyée par l'instance invitée). Un seul camp,
## un seul chef, identiques chez l'invité (état répliqué ET chef instancié au repaire).
func _host_arbitration() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (arbitrage, latence simulee %d ms)" % net.sim_latency_ms)
	await wait_s(0.5)
	arena.load_sector(&"a1")
	await wait_s(0.3)
	arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	await wait_s(1.0)
	var st: ConflictState = arena.conflict
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	var att: Array[FactionUnit] = []
	var dfn: Array[FactionUnit] = []
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u) and u.is_alive():
			(att if u.faction == st.attacker else dfn).append(u)
	check(not st.is_engaged() and att.size() > 0 and dfn.size() > 0, "Arbitrage : equipe indecise, les deux camps presents (%d assaillants, %d defenseurs)" % [att.size(), dfn.size()])
	var ua: FactionUnit = att[0]
	var ud: FactionUnit = dfn[0]
	# Impacts joueur réellement portés (auteur, camp touché, image physique) : premier de chaque joueur.
	var impacts: Dictionary = {}
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u):
			u.damaged.connect(func(info: DamageInfo) -> void:
				if info.source_slot > 0 and not info.derived and not impacts.has(info.source_slot):
					impacts[info.source_slot] = {"camp": u.faction, "frame": Engine.get_physics_frames()})
	# J1 (hôte) vise un assaillant, J2 (invité) un défenseur : mêmes images, deux processus.
	host_hero().global_position = ua.global_position + Vector2(-22, 0)
	host_hero().velocity = Vector2.ZERO
	host_hero().facing = 1
	guest_hero().global_position = ud.global_position + Vector2(-60, 0)
	guest_hero().velocity = Vector2.ZERO
	guest_hero().facing = 1
	await wait_s(0.3 + net.sim_latency_ms / 500.0)
	host_hero().intent.attack_pressed = true
	client_intent({"attack_pressed": true})
	var engaged := await wait_until(func() -> bool: return st.is_engaged(), 6.0)
	await wait_s(1.0 + net.sim_latency_ms / 250.0)
	var slot: int = int(st.first_engagement.get("slot", 0))
	check(engaged and (slot == 1 or slot == 2) and (st.alignment == st.attacker or st.alignment == st.defender),
		"Arbitrage : un seul camp fixe par l'hote (%s, premier engagement J%d)" % [st.alignment, slot])
	var i1: Dictionary = impacts.get(1, {})
	var i2: Dictionary = impacts.get(2, {})
	check(not i1.is_empty() and not i2.is_empty() and i1["camp"] == st.attacker and i2["camp"] == st.defender,
		"Arbitrage : les deux impacts physiques ont porte, J1 sur les assaillants (image %d), J2 sur les defenseurs (image %d)" % [int(i1.get("frame", -1)), int(i2.get("frame", -1))])
	# Règle : même image -> priorité à J1 ; sinon le premier arrivé fixe le camp et l'autre n'écrit rien.
	var f1: int = int(i1.get("frame", 0))
	var f2: int = int(i2.get("frame", 0))
	var rule_ok: bool
	var rule_txt: String
	if f1 <= f2:
		rule_ok = slot == 1 and st.first_engagement["target"] == st.attacker and st.alignment == st.defender
		rule_txt = "J1 d'abord ou a image egale -> J1 fixe le camp"
	else:
		rule_ok = slot == 2 and st.first_engagement["target"] == st.defender and st.alignment == st.attacker
		rule_txt = "J2 arrive strictement avant -> J2 fixe le camp"
	check(rule_ok, "Arbitrage : %s (ecart J2-J1 = %d image(s), camp %s)" % [rule_txt, f2 - f1, st.alignment])
	# Un contraire n'est journalisé (jamais réécrit) que s'il est arbitré dans la même image que le premier.
	check(st.overruled.size() <= 1 and (st.overruled.is_empty() or int(st.overruled[0]["slot"]) != slot),
		"Arbitrage : aucune reecriture du camp (%d engagement(s) contraire(s) journalise(s))" % st.overruled.size())
	if f1 == f2:
		check(slot == 1 and st.overruled.size() == 1 and int(st.overruled[0]["slot"]) == 2, "Arbitrage : meme image -> l'engagement de J2 est journalise comme ecarte")
	check(int(st.team_hits.get(st.attacker, 0)) >= 1 and int(st.team_hits.get(st.defender, 0)) >= 1 and st.boss_faction() == WorldState.opposing(st.alignment),
		"Arbitrage : agressions constatees des deux camps (%d / %d), chef prevu = camp oppose (%s)" % [int(st.team_hits.get(st.attacker, 0)), int(st.team_hits.get(st.defender, 0)), st.boss_faction()])
	var v := await report()
	var cf: Dictionary = v.get("cf", {})
	check(cf.get("al", &"") == st.alignment and cf.get("bf", &"") == st.boss_faction(),
		"Arbitrage : l'invite recoit le meme camp (%s) et le meme chef prevu (%s)" % [cf.get("al", &""), cf.get("bf", &"")])
	# Retraite au repaire : le chef réellement instancié est le même des deux côtés.
	_relay = null
	client_intent({"move": 0.0, "attack_held": false, "jump_held": false, "interact_held": false})
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	var foot := RunGraph.gate_foot(arena.gate_by_id(&"to_lair").data)
	host_hero().global_position = foot
	guest_hero().global_position = foot + Vector2(-8, 0)
	var moved := await wait_until(func() -> bool: return arena.encounter == SectorDefs.LAIR, 15.0)
	await wait_s(1.5 + net.sim_latency_ms / 250.0)
	v = await report()
	var host_chief: String = WorldState.chief_label(st.boss_faction())
	var host_boss_hp: int = arena.tier_boss.health.hp if is_instance_valid(arena.tier_boss) else -1
	check(moved and v.get("enc", &"") == SectorDefs.LAIR and is_instance_valid(arena.tier_boss), "Arbitrage : repaire atteint chez l'hote et l'invite")
	check(String(arena.hud.encounter_name).contains(host_chief) and String(v.get("title", "")) == String(arena.hud.encounter_name),
		"Arbitrage : meme chef chez l'invite (%s)" % v.get("title", ""))
	check(host_boss_hp > 0 and int(v.get("boss_hp", -2)) == host_boss_hp and int(v.get("tier_bosses", 0)) == 1 and _client_tier_boss_count() == 1,
		"Arbitrage : un seul chef instancie chez l'invite, memes PV que l'hote (%d)" % host_boss_hp)
	# Faction RÉELLE des instances (pas la valeur déduite de l'arbitrage) : chef du camp opposé à celui soutenu.
	var host_factions: Array = _client_boss_factions()
	var guest_factions: Array = v.get("boss_factions", [])
	check(host_factions == [st.attacker if st.alignment == st.defender else st.defender] and guest_factions == host_factions and not host_factions.has(st.alignment),
		"Arbitrage : faction reelle du chef instancie = %s des deux cotes (camp soutenu : %s)" % [host_factions, st.alignment])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


## T-15 : combo élémentaire (marque posée par la zone du Mage de l'invité, détonation par le
## Sabreur de l'hôte) + coup du Mage envoyé au même instant par l'invité. PV EXACTS identiques
## chez l'hôte et l'invité, et la chaîne s'arrête (une détonation, aucun coup en cascade).
func _host_combo_sim() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Connexion : invite connecte (combo simultane, latence simulee %d ms)" % net.sim_latency_ms)
	await wait_s(0.5)
	arena.load_sector(&"grunts")
	await wait_s(0.5)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	var g: Grunt = preload("res://scenes/enemies/grunt.tscn").instantiate()
	g.position = Vector2(420, 320)
	g.max_hp = 600
	g.poise = 0
	g.move_speed = 0.0
	arena.actors.add_child(g)
	await wait_s(0.2)
	g._rest = 1.0e9
	var lag: float = net.sim_latency_ms / 500.0
	# 1) Marque posée par la zone du Mage, lancée depuis le processus de l'invité.
	place(guest_hero(), 360.0, 1)
	place(host_hero(), 600.0, -1)
	await wait_s(0.5 + lag)
	client_intent({"zone_pressed": true})
	var marked := await wait_until(func() -> bool: return g.has_status(&"marque"), 4.0)
	await wait_s(0.3 + lag)
	check(marked, "Combo simultane : la zone du Mage (processus invite) marque la cible")
	var burst_hp: int = g.health.hp
	await wait_s(0.5)
	# 2) Quasi simultané : coup du Sabreur (hôte) -> détonation ; trait du Mage (invité).
	place(host_hero(), 398.0, 1)
	place(guest_hero(), 340.0, 1)
	await wait_s(0.2 + lag)
	var hp0: int = g.health.hp
	var log_hits: Array[Dictionary] = []
	g.damaged.connect(func(info: DamageInfo) -> void:
		log_hits.append({"slot": info.source_slot, "ab": info.ability_id, "amt": info.amount, "derived": info.derived, "frame": Engine.get_physics_frames()}))
	host_hero().intent.attack_pressed = true
	client_intent({"attack_pressed": true})
	await wait_until(func() -> bool: return log_hits.size() >= 3, 3.0)
	await wait_s(0.6 + lag)
	var expected: int = int(SabreurKit.COMBO[0]["damage"]) + Synergies.DETONATION_DAMAGE + MageKit.PROJ_DAMAGE
	var dealt: int = hp0 - g.health.hp
	check(dealt == expected, "Combo simultane : degats exacts chez l'hote (coup %d + detonation %d + trait %d = %d, mesure %d)" % [
		int(SabreurKit.COMBO[0]["damage"]), Synergies.DETONATION_DAMAGE, MageKit.PROJ_DAMAGE, expected, dealt])
	# Chaque impact : source, action, dégâts et image (la détonation naît dans le coup du Sabreur : même image).
	var slash: Dictionary = {}
	var deto: Dictionary = {}
	var bolt: Dictionary = {}
	for h: Dictionary in log_hits:
		if h["ab"] == &"synergie_detonation":
			deto = h
		elif h["slot"] == 1:
			slash = h
		elif h["slot"] == 2:
			bolt = h
	check(not slash.is_empty() and slash["slot"] == 1 and not slash["derived"] and slash["amt"] == int(SabreurKit.COMBO[0]["damage"]),
		"Combo simultane : impact du Sabreur (J1, hote) = %d degats" % int(slash.get("amt", -1)))
	check(not deto.is_empty() and deto["slot"] == 1 and deto["derived"] and deto["amt"] == Synergies.DETONATION_DAMAGE and int(deto["frame"]) == int(slash.get("frame", -99)),
		"Combo simultane : detonation attribuee a J1, %d degats, meme image que le coup (ecart %d)" % [int(deto.get("amt", -1)), int(deto.get("frame", 0)) - int(slash.get("frame", 0))])
	var gap: int = absi(int(bolt.get("frame", 9999)) - int(slash.get("frame", 0)))
	check(not bolt.is_empty() and bolt["slot"] == 2 and not bolt["derived"] and bolt["amt"] == MageKit.PROJ_DAMAGE and gap <= 30,
		"Combo simultane : trait du Mage (J2, invite) = %d degats, a %d image(s) du coup du Sabreur (<= 30)" % [int(bolt.get("amt", -1)), gap])
	# 3) La chaîne s'arrête : aucun coup supplémentaire ensuite, marque consommée, PV stables.
	var hp_final: int = g.health.hp
	await wait_s(2.0 + lag)
	check(log_hits.size() == 3 and not g.has_status(&"marque") and g.health.hp == hp_final,
		"Combo simultane : la chaine s'arrete (%d coups au total, PV stables %d)" % [log_hits.size(), g.health.hp])
	var v := await report()
	var hh: Dictionary = (v.get("heroes", {}) as Dictionary)
	check(int(v.get("ehp", -1)) == g.health.hp and hh.get(1, {}).get("hp", -1) == host_hero().health.hp and hh.get(2, {}).get("hp", -1) == guest_hero().health.hp,
		"Combo simultane : PV finaux EXACTS identiques chez l'invite (cible %d, J1 %d, J2 %d ; apres zone : %d)" % [int(v.get("ehp", -1)), host_hero().health.hp, guest_hero().health.hp, burst_hp])
	# 4) Branche principale Sabreur : l'autorité enregistre sept contacts, le client observe les mêmes PV.
	# La cible reste stable (pas de poise), et le Mage n'envoie plus de commandes.
	place(host_hero(), g.position.x - 26.0, 1)
	place(guest_hero(), g.position.x - 100.0, 1)
	await wait_s(0.45 + lag)
	host_hero().reset_combo()
	log_hits.clear()
	var sabreur_hp: int = g.health.hp
	for _press: int in range(4):
		var free := await wait_until(func() -> bool:
			return host_hero().state == Hero.State.NORMAL and host_hero().act == Hero.Act.NONE, 1.0)
		if not free:
			break
		host_hero().intent.attack_pressed = true
		await get_tree().physics_frame
		await get_tree().physics_frame
	await wait_s(0.7 + lag)
	var amounts: Array = log_hits.filter(func(h: Dictionary) -> bool:
		return h["slot"] == 1 and h["ab"] == &"sabreur_slash" and not h["derived"]).map(func(h: Dictionary) -> int:
		return int(h["amt"]))
	var final_report: Dictionary = await report_until(func(v: Dictionary) -> bool: return int(v.get("ehp", -1)) == g.health.hp, 5.0)
	check(amounts == [8, 9, 5, 5, 5, 5, 6] and log_hits.size() == 7 and sabreur_hp - g.health.hp == 43,
		"CB17-01 ENet : 4 commandes hôte, 7 contacts sans doublon (%s)" % [amounts])
	check(int(final_report.get("ehp", -1)) == g.health.hp, "CB17-01 ENet : PV de la cible identiques sur les deux processus")
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


## P04 · B03/B04 : Mage de l'invité sous 150 ms par sens et 5 % de pertes. L'invité tape C, C, C puis T.
## L'hôte mesure la préparation et les dégâts de F4 avec voie et de la lourde normale sans voie.
## L'invité reçoit la voie (« pa ») uniquement dans le premier essai.
func _host_mage_f4() -> void:
	host_hero().use_device_input = false
	var connected := await wait_until(net.guest_connected, 20.0)
	check(connected, "Connexion : invite connecte (Mage F4, latence simulee %d ms, perte %.0f %%)" % [net.sim_latency_ms, net.sim_loss * 100.0])
	if not connected:
		_finish(1)
		return
	await wait_s(0.5)
	arena.load_sector(&"grunts")
	await wait_s(0.5)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	var mage_ready := guest_hero() != null and guest_hero().kit is MageKit
	check(mage_ready, "Mage F4 : l'invite joue le Mage")
	if not mage_ready:
		if net.guest_connected():
			c_quit.rpc_id(net._guest_peer, 1)
			await wait_s(0.5)
		_finish(1)
		return
	var p04: bool = MageKit.pilot_p04
	var b04: bool = MageKit.pilot_b04
	MageKit.pilot_p04 = true
	MageKit.pilot_b04 = true
	var with_path: Dictionary = await _mage_f4_run(&"pyromancien")
	var no_path: Dictionary = await _mage_f4_run(&"")
	MageKit.pilot_p04 = p04
	MageKit.pilot_b04 = b04
	print("NET mesure Mage F4 a %d ms : avec voie %s ; sans voie %s" % [net.sim_latency_ms, JSON.stringify(with_path), JSON.stringify(no_path)])
	check(with_path["bolts"] == 3 and with_path["heavies"] == 1 and no_path["bolts"] == 3 and no_path["heavies"] == 1,
		"Mage F4 : chez l'hote, 3 tirs puis 1 tir lourd de l'invite, avec et sans voie (%d+%d, %d+%d)" % [with_path["bolts"], with_path["heavies"], no_path["bolts"], no_path["heavies"]])
	check(with_path["fired"] == 1 and with_path["pilot"],
		"Mage F4 : avec voie, un seul déclenchement du coup final")
	check(no_path["fired"] == 1 and not no_path["pilot"],
		"Mage F4 : sans voie, un seul déclenchement de la lourde normale")
	check(with_path["delay"] == 10 and no_path["delay"] == 10,
		"Mage F4 : même préparation moteur que la lourde normale (%d = %d, attendu 10 = 10)" %
		[with_path["delay"], no_path["delay"]])
	check(with_path["damage"] > 0 and with_path["damage"] == no_path["damage"],
		"Mage F4 : mêmes dégâts que la lourde normale (%d = %d)" %
		[with_path["damage"], no_path["damage"]])
	check(with_path["pa"] == "pyromancien" and no_path["pa"] == "",
		"Mage F4 : l'invite recoit la voie de son Mage (%s), et plus rien sans voie (%s)" % [with_path["pa"], no_path["pa"]])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


## Un essai : règle la voie du Mage de l'invité (chez l'hôte), l'invité tape C C C T, l'hôte relève
## ses tirs et l'image où la préparation du tir lourd commence.
func _mage_f4_run(path: StringName) -> Dictionary:
	var g := guest_hero()
	g.progress_summary["path"] = path
	place(g, 260.0, 1)
	place(host_hero(), 600.0, -1)
	var lag: float = net.sim_latency_ms / 500.0
	await wait_s(0.8 + lag)
	var r := {"bolts": 0, "heavies": 0, "delay": -1, "pa": "?", "wall_frames": -1,
		"steps": 0, "fired": 0, "pilot": false, "holds_at_windup": 0, "charge_ms": -1, "damage": -1}
	# NetSync applique zéro, un ou plusieurs pas de ce héros par image hôte.
	var kit := g.kit as MageKit
	kit.test_charge_sample = func(elapsed: float, windup: float, held: bool, pilot: bool, fires: bool) -> void:
		r["steps"] += 1
		if elapsed >= windup and held:
			r["holds_at_windup"] += 1
		if fires:
			r["fired"] += 1
			r["delay"] = roundi(elapsed * Engine.physics_ticks_per_second)
			r["pilot"] = pilot
			r["charge_ms"] = roundi(elapsed * 1000.0)
	var seen: Dictionary = {}
	var charge_frame: Array = [-1]
	var heavy_frame: Array = [-1]
	var watcher := func() -> void:
		if not is_instance_valid(g):
			return
		if charge_frame[0] < 0 and g.act == Hero.Act.CHARGE:
			charge_frame[0] = Engine.get_physics_frames()
		for child: Node in g.get_parent().get_children():
			if child is Projectile and not seen.has(child.get_instance_id()):
				seen[child.get_instance_id()] = true
				var p := child as Projectile
				if p.info == null or p.info.source_slot != NetSync.GUEST_SLOT:
					continue
				if p.info.ability_id == &"mage_heavy":
					r["heavies"] += 1
					r["damage"] = p.info.amount
					if heavy_frame[0] < 0:
						heavy_frame[0] = Engine.get_physics_frames()
				else:
					r["bolts"] += 1
	get_tree().physics_frame.connect(watcher)
	var tap := {"attack_pressed": true, "attack_held": true}
	c_play.rpc_id(net._guest_peer, [[0, tap], [15, tap], [30, tap], [40, {"heavy_pressed": true, "heavy_held": true}]])
	await wait_s(1.5 + 2.0 * lag)
	get_tree().physics_frame.disconnect(watcher)
	kit.test_charge_sample = Callable()
	if charge_frame[0] >= 0 and heavy_frame[0] >= 0:
		r["wall_frames"] = heavy_frame[0] - charge_frame[0]
	var v := await report()
	r["pa"] = str(v.get("mage_pa", "?"))
	await wait_s(0.5)
	return r


## T-16 : l'invité équipé (relique prise par ses commandes + une relique donnée) perd SEUL sa
## connexion ; la session continue chez l'hôte ; il revient avec son jeton : identité et inventaire
## identiques avant/après, vus de l'hôte ET de l'invité. (Deux instances invitées successives.)
## Signal à l'orchestrateur (script) : fichier marqueur posé APRÈS la vérification faite par l'hôte.
func _write_marker(text: String) -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--marker="):
			var f := FileAccess.open(arg.substr(9), FileAccess.WRITE)
			if f != null:
				f.store_string(text)
				f.close()
				print("NET info : marqueur pose (%s)" % text)


func _compat_host_ready() -> bool:
	check(net.is_host(), "Réseau : hôte en écoute")
	if not net.is_host():
		_finish(1)
		return false
	print("NET info : hote pret")
	return true


func _host_guest_profile() -> void:
	if not _compat_host_ready():
		return
	var connected := await wait_until(net.guest_connected, SCENARIO_WAIT)
	check(connected, "Profil : première connexion")
	if not connected:
		_finish(1)
		return
	check(net.guest_techniques.is_empty(), "Profil : catalogue invité initialement vide")
	# L'hôte possède déjà la technique du chef.
	arena.world.techniques_unlocked.assign([GUEST_PROFILE_TECH])
	arena.run["boss_faction"] = String(WorldState.CRETES)
	arena.load_sector(SectorDefs.LAIR)
	var boss := arena.tier_boss
	var correct_boss := boss != null and boss.faction == WorldState.CRETES
	check(correct_boss, "Profil : chef des Crêtes chargé dans le repaire")
	if not correct_boss:
		_finish(1)
		return
	var hit: bool = boss.receive_hit(DamageInfo.make(boss.health.hp, &"test"), host_hero())
	var won: bool = hit and not arena.outcomes.is_empty() and arena.outcomes[-1]["enc"] == SectorDefs.LAIR \
		and arena.outcomes[-1]["result"] == "victory" and arena.outcomes[-1]["slots"] == [1, 2]
	check(won, "Profil : victoire au repaire créditée aux deux joueurs")
	if not won:
		_finish(1)
		return
	var left := await wait_until(func() -> bool: return not net.guest_connected(), SCENARIO_WAIT)
	check(left, "Profil : départ du premier invité")
	if not left:
		_finish(1)
		return
	_write_marker("profil_reconnexion")
	var returned := await wait_until(net.guest_connected, SCENARIO_WAIT)
	check(returned, "Profil : reconnexion avec le même jeton")
	if returned:
		check(net.guest_techniques == [GUEST_PROFILE_TECH], "Profil : catalogue du même invité retrouvé")
		check(await wait_until(func() -> bool: return not net.guest_connected(), SCENARIO_WAIT),
			"Profil : départ du second invité")
	_finish(0 if _failed == 0 else 1)


func _client_guest_profile() -> void:
	var reconnecting := scenario == "client_guest_profile_reconnect"
	var loaded := arena.profile != null and not arena.profile_path.is_empty()
	check(loaded, "Profil : profil local chargé")
	if not loaded:
		_finish(1)
		return
	if reconnecting:
		var reloaded := arena.profile.techniques == [GUEST_PROFILE_TECH] and _guest_profile_is_persisted()
		check(reloaded, "Profil : gain relu au redémarrage")
		if not reloaded:
			_finish(1)
			return
		# Après l'annonce du catalogue et avant le RPC de renvoi, effacer le gain en mémoire seule.
		net.joined.connect(func(_slot: int) -> void: arena.profile.techniques.clear(), CONNECT_ONE_SHOT)
	var responded := await wait_until(func() -> bool:
		return not net.is_client() or (net.local_slot == NetSync.GUEST_SLOT and
			arena.profile.techniques == [GUEST_PROFILE_TECH]), SCENARIO_WAIT)
	var saved := responded and net.is_client() and net.local_slot == NetSync.GUEST_SLOT \
		and arena.profile.techniques == [GUEST_PROFILE_TECH] and _guest_profile_is_persisted()
	check(saved, "Profil : gain renvoyé et écrit après reconnexion" if reconnecting else "Profil : gain de la victoire écrit sur disque")
	_finish(0 if _failed == 0 else 1)


func _guest_profile_is_persisted() -> bool:
	var payload := SaveStore.read(arena.profile_path, PlayerProfile.KIND)
	return SaveStore.last_error.is_empty() and payload.get("techniques", []) == [GUEST_PROFILE_TECH]


func _host_reconnect_equipped() -> void:
	host_hero().use_device_input = false
	check(await wait_until(net.guest_connected, 20.0), "Equipe : invite connecte")
	arena.load_sector(&"grunts")
	await wait_s(0.5)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
	guest_hero().loadout.add(&"fer_leste")
	var p := RewardPedestal.new()
	p.setup(2, &"relic", &"echo_frappe")
	p.position = Vector2(300, 320)
	arena.actors.add_child(p)
	place(guest_hero(), 300.0)
	await wait_s(0.5)
	client_intent({"interact_held": true})
	var got := await wait_until(func() -> bool: return guest_hero().loadout.has(&"echo_frappe"), 6.0)
	client_intent({"interact_held": false})
	await wait_s(0.5)
	var g := guest_hero()
	g.health.hp = 77
	await wait_s(0.5)
	var relics_before: Array[StringName] = g.loadout.relics.duplicate()
	var net_before: Array = g.loadout.to_net()
	var hero_before: StringName = g.data.hero_id
	var v := await report()
	check(got and relics_before.size() >= 2 and (v.get("my_relics", []) as Array) == relics_before and (v.get("my_loadout", []) as Array) == net_before,
		"Equipe : l'invite porte %d reliques (%s), identiques chez lui et chez l'hote" % [relics_before.size(), relics_before])
	c_quit.rpc_id(net._guest_peer, 0)  # coupure de l'invité SEUL
	check(await wait_until(func() -> bool: return not net.guest_connected(), 8.0), "Coupure : l'hote detecte le depart de l'invite seul")
	check(g.absent and g.loadout.relics == relics_before and g.loadout.to_net() == net_before, "Coupure : heros de J2 conserve hors jeu avec tout son inventaire")
	var x0: float = host_hero().global_position.x
	host_hero().intent.move = 1.0
	await wait_s(1.0)
	host_hero().intent.move = 0.0
	check(host_hero().global_position.x > x0 + 50.0 and arena.outcomes.is_empty() and not host_hero().is_dead(),
		"Coupure : la session continue chez l'hote (sans defaite ni arret)")
	_write_marker("hote_seul")
	check(await wait_until(net.guest_connected, 25.0), "Retour : l'invite revient avec son jeton")
	await wait_s(0.6)
	var g2 := guest_hero()
	check(g2 == g and not g2.absent and g2.data.hero_id == hero_before and arena.heroes.size() == 2 and g2.health.hp == 77,
		"Retour : meme heros (%s), meme place, PV 77 conserves" % g2.data.hero_id)
	check(g2.loadout.relics == relics_before and g2.loadout.to_net() == net_before, "Retour : inventaire identique cote hote (%s)" % [g2.loadout.relics])
	v = await report()
	check(v.get("slot", 0) == 2 and v.get("my_hero", &"") == hero_before and (v.get("my_relics", []) as Array) == relics_before and (v.get("my_loadout", []) as Array) == net_before,
		"Retour : l'invite revenu voit le meme heros et le meme inventaire (%s)" % [v.get("my_relics", [])])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- J8-b u5 : carte de l'hôte et de l'invité (identité, surfaces, placements) ------------------

func _has_arg(name: String) -> bool:
	return OS.get_cmdline_user_args().has(name)


func _arg(name: String, default: String) -> String:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with(name + "="):
			return a.substr(name.length() + 1)
	return default


## Ce que CETTE instance joue réellement : identité, empreinte complète de la définition, collisions posées
## dans l'arbre, portes, trouvailles, état de chargement (invité).
func map_view() -> Dictionary:
	var rects: Array[String] = []
	for n: Node in get_tree().get_nodes_in_group(&"terrain_blocks"):
		if not n.is_queued_for_deletion() and n.has_meta(&"rect"):
			rects.append(str(n.get_meta(&"rect")))
	rects.sort()
	var d: Dictionary = arena.sector_def()
	var finds: Array[String] = []
	var enemies: Array[String] = []
	for n: Node in arena.actors.get_children():
		if n.is_queued_for_deletion() or not n.has_method("net_type"):
			continue
		if n.net_type() == &"trouvaille":
			finds.append(str((n as Node2D).position))
	finds.sort()
	var gate_rects: Array[String] = []
	for g: SectorGate in arena.gates:
		gate_rects.append(str(g.data["rect"]))
	var lh := arena.local_hero()
	var geom: String = ""
	if arena.coop_biomes_active and arena._room_entry != "" and d.has("terrain"):
		geom = MapPool.fingerprint(BiomeLayout.coop_geometry(d))
	return {"coop_plan": arena.coop_client_fingerprint, "coop_geometry": geom, "coop_entry": arena._room_entry,
		"gate_states": arena.coop_gates_state() if arena.coop_biomes_active else {},
		"enc": arena.encounter, "ident": arena.current_gen.duplicate(true) if arena.coop_biomes_active else arena.map_identity(),
		"has_terrain": d.has("terrain"),
		"dfp": MapPool.def_fingerprint(d) if d.has("terrain") and not arena.coop_biomes_active else "", "blocks": hash("|".join(rects)), "nblocks": rects.size(),
		"gates": gate_rects, "finds": finds, "types": _client_types(), "loading": arena._client_loading, "failed": arena.client_load_failed, "intent_move": net.local_intent.move,
		"hero_frozen": lh != null and lh.process_mode == Node.PROCESS_MODE_DISABLED, "req": net.grids_requested, "recv": net.grids_received,
		"ignored": net.grid_ignored_by.duplicate(), "refused": net.grids_refused, "sv": arena._client_sector_version,
		"announced_visit": arena._client_announced_visit, "banner": arena.hud.banner}


## Compare la carte de l'hôte (cette instance) à ce que l'invité rapporte.
func same_map(label: String, v: Dictionary) -> void:
	var m: Dictionary = v.get("map", {})
	var h := map_view()
	var ident: Dictionary = h["ident"]
	check(not ident.is_empty() and h["has_terrain"] and m.get("has_terrain", false), "%s : carte du reservoir J8 des deux cotes (pas de J7) %s" % [label, ident])
	check(m.get("ident", {}) == ident, "%s : meme identite (secteur, version, index, empreinte)" % label)
	check(m.get("dfp", "x") == h["dfp"] and h["dfp"] != "", "%s : meme definition complete (grille, origine, portes, entrees, placements, phenomene)" % label)
	check(m.get("blocks", 1) == h["blocks"] and m.get("nblocks", 0) == h["nblocks"] and int(h["nblocks"]) > 0, "%s : memes surfaces posees (%d collisions)" % [label, int(h["nblocks"])])
	check(m.get("gates", []) == h["gates"], "%s : memes portes %s" % [label, h["gates"]])
	var ht: Dictionary = h["types"]
	var ct: Dictionary = m.get("types", {})
	var ents_ok: bool = true
	for type: StringName in [&"grunt", &"lanceur", &"trouvaille", &"reserve", &"boss", &"breakable", &"heal_source"]:
		if int(ht.get(type, 0)) != int(ct.get(type, 0)):
			ents_ok = false
	check(ents_ok and m.get("finds", []) == h["finds"], "%s : memes ennemis (%s) et trouvailles %s" % [label, ht, h["finds"]])


## Diagnostic d'un parcours bloqué (V2.0) : où sont les héros, les portes et les ennemis ?
func _print_stuck(n: int) -> void:
	var parts: PackedStringArray = []
	for h: Hero in arena.heroes.values():
		parts.append("J%d %s etat=%d pv=%d absent=%s" % [h.player_slot, h.global_position.round(), h.state, h.health.hp, h.absent])
	for g: SectorGate in arena.gates:
		parts.append("porte %s %s ouverte=%s tenue=%.1f" % [g.data.get("id", "?"), g.global_position.round(), g.is_open, g.hold])
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e != null:
			parts.append("%s %s phase=%d pv=%d" % [e.name, e.global_position.round(), e.phase, e.health.hp])
	print("NET blocage %d t=%.0f s %s : %s" % [n, (Time.get_ticks_msec() - _start_ms) / 1000.0, arena.encounter, " | ".join(parts)])


func _guest_map_ready(timeout: float) -> Dictionary:
	var end: int = Time.get_ticks_msec() + int(timeout * 1000.0)
	var v: Dictionary = {}
	while Time.get_ticks_msec() < end:
		v = await report()
		var m: Dictionary = v.get("map", {})
		if v.get("enc", &"") == arena.encounter and not m.get("loading", true) and m.get("sv", -2) == arena.sector_version:
			await wait_s(0.6)  # les entites de la nouvelle carte arrivent par les instantanes suivants
			return await report()
		await wait_s(0.3)
	return v


## Chargement de l'invité : aucun terrain, aucune porte, aucun passage J7, héros figé.
func _check_waiting(label: String, v: Dictionary) -> void:
	var m: Dictionary = v.get("map", {})
	check(m.get("loading", false) and not m.get("has_terrain", true) and int(m.get("nblocks", -1)) == 0 and (m.get("gates", [1]) as Array).is_empty() and m.get("hero_frozen", false),
		"%s : l'invite attend en chargement (0 collision, 0 porte, heros fige, aucun J7) : %s" % [label, m.get("banner", "")])


func _host_j8map() -> void:
	host_hero().use_device_input = false
	var route: String = _arg("--route", "A")
	var mode: String = _arg("--mode", "normal")
	var label: String = "J8 route %s (%s)" % [route, mode]
	check(await wait_until(net.guest_connected, 20.0), "%s : invite connecte" % label)
	check(arena.map_mode_j8(), "%s : expedition en carte J8 (reservoir)" % label)
	await wait_s(0.5)
	var target: StringName = &"a1" if route == "A" else &"b1"
	arena._take_gate(arena.gate_by_id(&"exit_a" if route == "A" else &"exit_b"))
	check(await wait_until(func() -> bool: return arena.encounter == target, 5.0), "%s : l'equipe entre dans %s" % [label, target])
	var v: Dictionary
	match mode:
		"normal":
			v = await _guest_map_ready(15.0)
			check(int(v["map"]["req"]) == 0, "%s : reconstruction normale, aucune grille demandee (%d)" % [label, int(v["map"]["req"])])
		"gate":
			await wait_s(0.6)
			var x0: float = guest_hero().global_position.x
			client_intent({"move": 1.0})
			await wait_s(1.5)
			v = await report()
			_check_waiting(label + " [commandes]", v)
			if _has_arg("--leak-input"):
				check(net.inputs_gated > 0, "%s : l'hote ignore les commandes de l'invite tant que sa carte n'est pas confirmee (%d paquets ecartes)" % [label, net.inputs_gated])
			else:
				check(is_zero_approx(float(v["map"]["intent_move"])), "%s : l'invite n'envoie aucune commande pendant le chargement" % label)
			check(absf(guest_hero().global_position.x - x0) < 2.0, "%s : le heros de l'invite n'a pas bouge pendant son chargement (%.1f px)" % [label, guest_hero().global_position.x - x0])
			v = await _guest_map_ready(30.0)
			client_intent({"move": 0.0})
		"timeout":
			await wait_s(4.5)
			v = await report()
			var mt: Dictionary = v.get("map", {})
			check(mt.get("failed", false) and String(mt.get("banner", "")).contains("indisponible") and String(mt.get("banner", "")).contains("Réessayer"),
				"%s : delai depasse -> erreur claire avec Reessayer / Quitter : %s" % [label, String(mt.get("banner", "")).replace("\n", " ")])
			_check_waiting(label + " [apres le delai]", v)
			net.test_grid_delay_ms = 0
			c_retry.rpc_id(net._guest_peer)
			v = await _guest_map_ready(20.0)
		"prefirst":
			check(await wait_until(func() -> bool: return net.grid_requests_accepted >= 1, 10.0), "%s : la requete de grille de l'invite est arrivee (reponse retardee)" % label)
			var old_visit: int = arena.sector_version
			net.test_hold_snapshots(15000)
			arena.load_sector(arena.encounter)
			var announced_visit: int = arena.sector_version
			v = await report_until(func(view: Dictionary) -> bool:
				var m: Dictionary = view.get("map", {})
				return int(m.get("announced_visit", -1)) == announced_visit and int(m.get("sv", -1)) == old_visit, 4.0)
			_check_waiting(label + " [avant le 1er instantane de la nouvelle visite]", v)
			v = await report_until(func(view: Dictionary) -> bool:
				var m: Dictionary = view.get("map", {})
				return int(m.get("announced_visit", -1)) == announced_visit and int(m.get("sv", -1)) == old_visit \
					and int(m.get("ignored", {}).get("announced", 0)) >= 1, 6.0)
			check(announced_visit == old_visit + 1 and not v.is_empty(),
				"%s : reponse perimee rejetee par annonce fiable, avant tout instantane de la nouvelle visite" % label)
			net.test_hold_snapshots(0)
			v = await _guest_map_ready(30.0)
		"diverge", "late", "tamper":
			check(await wait_until(func() -> bool: return net.grid_requests_accepted >= 1, 10.0), "%s : la requete de grille de l'invite est arrivee" % label)
			await wait_s(0.3)
			v = await report()
			if mode != "tamper":
				_check_waiting(label + " [avant la reponse]", v)
			if mode == "late":
				var visit1: int = arena.sector_version
				arena.load_sector(arena.encounter)  # NOUVELLE visite du meme secteur pendant que la reponse est en route
				check(arena.sector_version == visit1 + 1, "%s : nouvelle visite du meme secteur (%d -> %d)" % [label, visit1, arena.sector_version])
				await wait_s(0.8)
				v = await report()
				_check_waiting(label + " [apres la nouvelle visite]", v)
			v = await _guest_map_ready(30.0)
			var m: Dictionary = v.get("map", {})
			check(int(m.get("req", 0)) >= 1 and int(m.get("recv", 0)) >= 1, "%s : l'invite a demande (%d) et recu (%d) la grille de l'hote" % [label, int(m.get("req", 0)), int(m.get("recv", 0))])
			var ig: Dictionary = m.get("ignored", {})
			if mode == "late":
				check(net.grids_refused >= 1, "%s : l'hote n'envoie pas une reponse devenue perimee (visite changee pendant l'attente) : %d refus" % [label, net.grids_refused])
			if mode == "tamper":
				check(int(ig.get("identity", 0)) >= 1, "%s : reponse d'une autre identite ignoree (%s), la suivante est acceptee" % [label, ig])
	check(v.get("enc", &"") == target, "%s : l'invite est dans %s" % [label, target])
	same_map(label, v)
	check(int(v["map"]["sv"]) == arena.sector_version, "%s : meme visite (%d)" % [label, arena.sector_version])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


@rpc("authority", "call_remote", "reliable")
func c_retry() -> void:
	arena.client_retry_load()


## J8-b u8-10 : sites fixes creusés (refuge, carrefour, repaire) en coop. Carte fixe : l'invité reconstruit la grille
## localement ; identité {p, c, v} annoncée par l'hôte, empreinte de la définition complète comparée, aucune grille
## demandée. Mode « shift » : l'invité a une autre version des sites : erreur claire, aucun terrain jouable.
func _host_j8site() -> void:
	host_hero().use_device_input = false
	var mode: String = _arg("--mode", "normal")
	var label: String = "J8 sites creuses (%s)" % mode
	check(await wait_until(net.guest_connected, 20.0), "%s : invite connecte" % label)
	check(arena.map_mode_j8() and String(arena.current_gen.get("p", "")) == "site:refuge", "%s : refuge creuse, identite annoncee %s" % [label, arena.current_gen])
	if mode == "shift":
		await wait_s(2.0)
		var vs: Dictionary = await report()
		var ms: Dictionary = vs.get("map", {})
		check(ms.get("loading", false) and ms.get("failed", false) and not ms.get("has_terrain", true) and int(ms.get("nblocks", -1)) == 0 and ms.get("hero_frozen", false),
			"%s : l'invite refuse un refuge d'une autre version (chargement en erreur, 0 collision, heros fige) : %s" % [label, String(ms.get("banner", "")).replace("\n", " ")])
		check(int(ms.get("req", 0)) == 0 and net.grids_refused == 0, "%s : aucune grille demandee pour un site fixe" % label)
		c_quit.rpc_id(net._guest_peer, 0)
		await wait_s(0.5)
		_finish(0 if _failed == 0 else 1)
		return
	for target: StringName in [&"refuge", &"carrefour", &"refuge"]:
		if arena.encounter != target:
			arena.load_sector(target)
		var v: Dictionary = await _guest_map_ready(15.0)
		var m: Dictionary = v.get("map", {})
		var h := map_view()
		check(v.get("enc", &"") == target and m.get("has_terrain", false) and h["has_terrain"], "%s : %s : carte creusee des deux cotes" % [label, target])
		check(m.get("dfp", "x") == h["dfp"] and h["dfp"] != "", "%s : %s : meme definition complete (grille, origine, entrees, portes, placements, identite)" % [label, target])
		check(m.get("blocks", 1) == h["blocks"] and m.get("nblocks", 0) == h["nblocks"] and int(h["nblocks"]) > 0, "%s : %s : memes surfaces posees (%d collisions)" % [label, target, int(h["nblocks"])])
		check(m.get("gates", []) == h["gates"], "%s : %s : memes portes %s" % [label, target, h["gates"]])
		var ht: Dictionary = h["types"]
		var ct: Dictionary = m.get("types", {})
		check(int(ht.get(&"reserve", 0)) == int(ct.get(&"reserve", 0)), "%s : %s : memes acteurs (%s contre %s)" % [label, target, ht, ct])
		check(int(m.get("req", 0)) == 0, "%s : %s : aucune grille demandee (%d)" % [label, target, int(m.get("req", 0))])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


func _host_j8_version() -> void:
	check(await wait_until(func() -> bool: return net.refusals >= 1, 20.0), "Version : un invite d'un autre protocole est refuse (refus propre)")
	await wait_s(1.0)
	check(not net.guest_connected() and arena.heroes.size() == 1, "Version : aucune place invitee prise, la partie de l'hote est intacte")
	_finish(0 if _failed == 0 else 1)


func _host_j8_previous() -> void:
	if not _compat_host_ready():
		return
	check(await wait_until(func() -> bool: return net.refusals == 3, SCENARIO_WAIT * 2),
		"Version : les trois invités d'un ancien protocole sont refusés")
	check(await wait_until(func() -> bool: return multiplayer.get_peers().is_empty(), SCENARIO_WAIT),
		"Version : les pairs refusés sont partis")
	check(not net.guest_connected() and arena.heroes.size() == 1,
		"Version : aucune place invitée prise, la partie de l'hôte est intacte")
	_finish(0 if _failed == 0 else 1)


func _host_j8_resume_1() -> void:
	host_hero().use_device_input = false
	var route: String = _arg("--route", "A")
	check(await wait_until(net.guest_connected, 20.0), "Panne J8 (1) : invite connecte")
	await wait_s(0.6)
	arena._take_gate(arena.gate_by_id(&"exit_a" if route == "A" else &"exit_b"))
	var target: StringName = &"a1" if route == "A" else &"b1"
	check(await wait_until(func() -> bool: return arena.encounter == target, 5.0), "Panne J8 (1) : l'equipe entre dans %s" % target)
	var v := await _guest_map_ready(15.0)
	same_map("Panne J8 (1)", v)
	var snap := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	check(not snap.is_empty() and snap["sector"] == target and not (snap.get("gen", {}) as Dictionary).is_empty(), "Panne J8 (1) : point de reprise ecrit avec l'identite de la carte")
	var mv := map_view()
	_write_marker(var_to_str({"ident": mv["ident"], "dfp": mv["dfp"], "blocks": mv["blocks"], "gates": mv["gates"], "finds": mv["finds"]}).replace("\n", " "))
	print("NETRESULT: %d ok, %d echec(s)" % [_passed, _failed])
	print("NET hote : PLANTAGE SIMULE (processus tue, aucune sauvegarde de sortie)")
	await wait_s(0.3)
	OS.kill(OS.get_process_id())


func _host_j8_resume_2() -> void:
	host_hero().use_device_input = false
	var f := FileAccess.open(_arg("--marker", ""), FileAccess.READ)
	var saved: Dictionary = str_to_var(f.get_as_text()) if f != null else {}
	var mv := map_view()
	check(not saved.is_empty() and mv["ident"] == saved.get("ident") and mv["dfp"] == saved.get("dfp") and mv["blocks"] == saved.get("blocks"),
		"Reprise J8 (2) : l'hote relance rejoue EXACTEMENT la carte d'avant la panne %s" % [mv["ident"]])
	check(mv["gates"] == saved.get("gates") and mv["finds"] == saved.get("finds"), "Reprise J8 (2) : memes portes et trouvailles qu'avant la panne")
	var returned: Array[int] = [0]
	net.guest_returned.connect(func(_s: int) -> void: returned[0] += 1)
	check(await wait_until(func() -> bool: return net.guest_connected() and returned[0] > 0, 40.0), "Reprise J8 (2) : l'invite revient avec son jeton")
	var v := await _guest_map_ready(30.0)
	check(int(v.get("map", {}).get("req", 0)) >= 1 or not _has_arg("--diverge"), "Reprise J8 (2) : l'invite revenu valide la carte (grille de l'hote demandee : %d)" % int(v.get("map", {}).get("req", 0)))
	same_map("Reprise J8 (2)", v)
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- PNJ : vus par l'invité, conversation locale chez lui ---------------------------------------

## PNJ affichés ici : {id: [pieds, animation, réplique principale, reprises]}.
## Voie du Mage reçue de l'hôte, lue chez l'invité (P04 B04).
func _mage_remote_path() -> String:
	var h := arena.hero_for_slot(NetSync.GUEST_SLOT)
	if h == null or not h.kit is MageKit:
		return ""
	return String((h.kit as MageKit)._remote_path)


func _npc_view() -> Dictionary:
	var out: Dictionary = {}
	for n: Node in arena.actors.get_children():
		if n is NpcActor and not n.is_queued_for_deletion():
			var a := n as NpcActor
			out[String(a.npc_id)] = [a.global_position, String(a.current_anim()), a.main_line, Array(a.repeat_lines)]
	return out


func _talk_view() -> Dictionary:
	var tk: NpcTalk = arena.npc_talk
	if tk == null:
		return {}
	return {"open": tk.is_open(), "speaker": tk.box.speaker, "line": tk.line_id, "lines": tk.box.current_lines().size(),
		"device": net.use_device_input, "intent": Array(net.local_intent.pack()),
		"page": tk.box.page, "seq": net._seq, "talking": net.local_intent.talking,
		"cancel_held": tk.pressed(&"ui_cancel"), "dodge_held": tk.pressed(&"dodge"), "zone_held": tk.pressed(&"zone"),
		"jump_held": tk.pressed(&"jump") or bool(tk._prev.get(&"jump", false)),
		"prompt": (tk.target.prompt_text() if tk.target != null and is_instance_valid(tk.target) else "")}


## Commande de l'invité : appui court sur interact (simulé dans SON contrôleur de conversation), ou boîte suivante.
@rpc("authority", "call_remote", "reliable")
func c_talk(action: String) -> void:
	var tk: NpcTalk = arena.npc_talk
	if action == "pad_b_down" or action == "pad_b_up":
		# Rond réel : ui_cancel ferme la boîte, le même événement est aussi mappé sur dodge.
		tk.read_device = true
		var ev := InputEventJoypadButton.new()
		ev.device = 0
		ev.button_index = JOY_BUTTON_B
		ev.pressed = action == "pad_b_down"
		Input.parse_input_event(ev)
		return
	tk.read_device = false
	tk.press(StringName(action))
	for i: int in 3:
		await get_tree().physics_frame
	tk.release(StringName(action))


func _host_g08_accueil() -> void:
	var paired := await wait_until(_coop_confirmed, 105.0)
	check(paired and arena.encounter == SectorDefs.START, "G08 accueil : deux processus ENet au Refuge V4")
	if not paired:
		await _lot7_finish()
		return
	var native: Vector2 = NpcPlacer.placements(SectorDefs.START, arena.sector_def()).get(&"vernelle", Vector2.INF)
	var enabled := _has_arg("--p04-g08-accueil")
	var unique := await _g08_same_vernelle(native)
	check(unique and is_instance_valid(arena._g08_welcome) == enabled,
		"G08 accueil : un seul PNJ à sa position native, le mode vient de l'hôte")
	if unique:
		var visitor := guest_hero()
		visitor.global_position = native - Vector2(44, 0)
		visitor.velocity = Vector2.ZERO
		if enabled:
			var host_greeted := await wait_until(func() -> bool:
				var p: Array = _npc_view().get("vernelle", [])
				return p.size() == 4 and p[1] == "cane_tap" and arena._g08_welcome == null, 2.0)
			check(host_greeted and await _g08_same_vernelle(native, "cane_tap"),
				"G08 accueil : l'hôte déclenche le geste à l'approche de l'invité qui le voit sans flag")
		else:
			var guest_off := await _g08_same_vernelle(native, "idle")
			check(guest_off and arena._g08_welcome == null and not arena.npc_talk.is_open(),
				"G08 accueil : un flag invité seul ne change pas le comportement natif")
	arena.world.tension = 9
	var gate := arena.gate_by_id(&"exit_a")
	check(is_instance_valid(gate) and gate.is_open, "G08 accueil : sortie des Puits ouverte")
	if is_instance_valid(gate) and gate.is_open:
		arena.smoke_gate_filter = func(id: StringName) -> bool: return id == &"exit_a"
		_coop_travel_place(RunGraph.gate_foot(gate.data))
		var crossed := await wait_until(func() -> bool:
			return arena.encounter == BiomeLayout.ENTRY and _coop_confirmed(), 12.0)
		var arrived := {}
		if crossed:
			arrived = await report_until(func(v: Dictionary) -> bool: return v.get("enc") == BiomeLayout.ENTRY)
		check(crossed and not arrived.is_empty() and arena.conflict == null and arena.run_corruption() == 0
			and arena.world.tension == 9 and _npc_view().is_empty()
			and (arrived.get("npcs", {}) as Dictionary).is_empty()
			and (arrived.get("cf", {}) as Dictionary).is_empty() and arrived.get("corruption", -1) == 0,
			"G08 accueil : vrai départ V4 en duo, sans conflit, corruption ni PNJ supplémentaire")
		if crossed:
			arena._arrival_reason = "abandon"
			arena.load_sector(SectorDefs.START)
			check(await _g08_same_vernelle(native) and is_instance_valid(arena._g08_welcome) == enabled,
				"G08 accueil : retour partagé au Refuge, même place, aucune duplication")
	await _lot7_finish()


func _g08_same_vernelle(expected: Vector2, anim: String = "") -> bool:
	var local := _npc_view()
	if local.size() != 1 or int(_client_types().get(&"npc", 0)) != 1:
		return false
	var host: Array = local.get("vernelle", [])
	if host.is_empty() or host[0] != expected:
		return false
	var view := await report_until(func(v: Dictionary) -> bool:
		var actors: Dictionary = v.get("npcs", {})
		var guest: Array = actors.get("vernelle", [])
		return v.get("enc") == SectorDefs.START and actors.size() == 1 and guest.size() == 4 \
			and int((v.get("types", {}) as Dictionary).get(&"npc", 0)) == 1 \
			and (guest[0] as Vector2).is_equal_approx(expected) and guest[2] == host[2] and guest[3] == host[3] \
			and (anim.is_empty() or guest[1] == anim))
	return not view.is_empty()


func _host_pnj() -> void:
	host_hero().use_device_input = false
	var label: String = "PNJ (%s)" % ("J8" if arena.map_mode_j8() else "J7")
	check(await wait_until(net.guest_connected, 20.0), "%s : invite connecte" % label)
	await wait_s(1.0)
	var host_npcs: Dictionary = _npc_view()
	var v: Dictionary = await report()
	var seen: Dictionary = v.get("npcs", {})
	var same: bool = seen.size() == 3 and host_npcs.size() == 3
	for id: String in host_npcs:
		var a: Array = host_npcs[id]
		var b: Array = seen.get(id, [])
		same = same and b.size() == 4 and (a[0] as Vector2).distance_to(b[0]) < 1.0 and a[2] == b[2] and a[3] == b[3]
	check(same, "%s : l'invite voit les 3 PNJ du refuge aux memes places, memes repliques choisies par l'hote %s" % [label, seen.keys()])
	check(int((v.get("types", {}) as Dictionary).get(&"npc", 0)) == 3 or int((v.get("types", {}) as Dictionary).get("npc", 0)) == 3,
		"%s : entites « npc » repliquees chez l'invite" % label)
	# L'invité s'approche de Vernelle (position imposée par l'hôte) et lui parle avec SA commande.
	var vern: NpcActor = null
	for n: Node in arena.actors.get_children():
		if n is NpcActor and (n as NpcActor).npc_id == &"vernelle":
			vern = n
	var gh := guest_hero()
	gh.global_position = vern.global_position + Vector2(-16, 0)
	gh.velocity = Vector2.ZERO
	await wait_s(0.8 + net.sim_latency_ms / 400.0)
	v = await report()
	check(String((v.get("talk", {}) as Dictionary).get("prompt", "")).ends_with(": parler"), "%s : invite « %s » chez l'invite" % [label, (v.get("talk", {}) as Dictionary).get("prompt", "")])
	c_talk.rpc_id(net._guest_peer, "interact")
	v = await report_until(func(view: Dictionary) -> bool: return bool(view.get("talk", {}).get("open", false)))
	var tv: Dictionary = v.get("talk", {})
	check(tv.get("open", false) and tv.get("speaker", "") == "Vernelle" and String(tv.get("line", "")) == "vernelle.premiere.accueil" and int(tv.get("lines", 0)) == 2,
		"%s : l'invite ouvre SA boite (Vernelle, %s)" % [label, tv.get("line", "")])
	check(not tv.get("device", true), "%s : pendant la boite, l'invite n'envoie plus de commandes (heros immobile)" % label)
	check(not arena.npc_talk.is_open() and vern.current_anim() != &"talk", "%s : rien ne s'ouvre chez l'hote, la partie continue" % label)
	var gx: float = gh.global_position.x
	var hx: float = host_hero().global_position.x
	var max_drift: float = 0.0
	# Le RPC de recette (boîte ouverte côté invité) ne confirme pas l'intention
	# de jeu non fiable : celle-ci voyage avec la latence et passe par la file hôte.
	# Pendant cette convergence, aucune poussée artificielle ; le vrai mouvement
	# reste mesuré, depuis la même origine, y compris avant le premier drapeau.
	var await_lock_until := Time.get_ticks_msec() + 5000
	var lock_wait_frames: int = 0
	while not gh.intent.talking and lock_wait_frames < 40 and Time.get_ticks_msec() < await_lock_until:
		await get_tree().physics_frame
		lock_wait_frames += 1
		max_drift = maxf(max_drift, absf(gh.global_position.x - gx))
	var lock_observed: bool = gh.intent.talking
	var before_lock_drift: float = max_drift
	var talking_frames: int = 0
	var missing_frames: PackedStringArray = []
	var first_move: int = -1
	for i: int in 40:
		host_hero().intent.move = 1.0
		if i == 10:
			gh.velocity.x = 180.0  # même poussée forcée, une fois la réception du verrou observée
		if gh.intent.talking:
			talking_frames += 1
		else:
			missing_frames.append("%d:age=%dms,seq=%d,file=%d,peer=%s,garde=%s" %
				[i, Time.get_ticks_msec() - net._last_input_ms, net._last_applied_seq,
					net._input_queue.size(), net.guest_connected(), net._guest_gated()])
		await get_tree().physics_frame
		var drift: float = absf(gh.global_position.x - gx)
		max_drift = maxf(max_drift, drift)
		if first_move < 0 and drift >= 1.0:
			first_move = i
	host_hero().intent.move = 0.0
	if not missing_frames.is_empty():
		print("NET mesure %s : images sans drapeau [%s]" % [label, "; ".join(missing_frames)])
	check(lock_observed and talking_frames == 40,
		"%s : l'hote recoit et conserve le drapeau de conversation de l'invite (%d images d’attente, puis %d sur 40)" % [label, lock_wait_frames, talking_frames])
	check(max_drift < 1.0,
		"%s : l'hote immobilise le heros de l'invite, meme pousse (ecart max %.2f px, avant verrou %.2f px, 1re image en mouvement %d, drapeau %d/40)"
		% [label, max_drift, before_lock_drift, first_move, talking_frames])
	check(host_hero().global_position.x > hx + 5.0,
		"%s : pendant ce temps l'hote se deplace (%.1f px)" % [label, host_hero().global_position.x - hx])
	c_talk.rpc_id(net._guest_peer, "jump")
	v = await report_until(func(view: Dictionary) -> bool:
		var talk: Dictionary = view.get("talk", {})
		return int(talk.get("page", -1)) == 1 and not bool(talk.get("jump_held", true)))
	check(not v.is_empty(), "%s : seconde page atteinte et premier saut relache" % label)
	c_talk.rpc_id(net._guest_peer, "jump")
	v = await report_until(func(view: Dictionary) -> bool:
		var talk: Dictionary = view.get("talk", {})
		return not bool(talk.get("open", true)) and bool(talk.get("device", false)))
	var unlocked := await wait_until(func() -> bool: return not gh.intent.talking, 5.0)
	check(not v.is_empty() and unlocked, "%s : boite fermee chez l'invite, commandes rendues" % label)
	# Le bouton reste enfoncé tant que l'invité n'a pas confirmé la fermeture verrouillée.
	c_talk.rpc_id(net._guest_peer, "interact")
	v = await report_until(func(view: Dictionary) -> bool:
		var talk: Dictionary = view.get("talk", {})
		return bool(talk.get("open", false)) and bool(talk.get("talking", false)))
	var host_talking := await wait_until(func() -> bool: return gh.intent.talking, 5.0)
	var reopened: bool = not v.is_empty() and host_talking
	gx = gh.global_position.x
	var dodge_ready: bool = gh.dodge_cd.is_ready() and gh.is_on_floor() and gh.state == Hero.State.NORMAL
	var dodges: Array[int] = [0]
	var count_dodge := func(kind: StringName) -> void:
		if kind == &"dash":
			dodges[0] += 1
	gh.gesture.connect(count_dodge)
	c_talk.rpc_id(net._guest_peer, "pad_b_down")
	v = await report_until(func(view: Dictionary) -> bool:
		var talk: Dictionary = view.get("talk", {})
		return not bool(talk.get("open", true)) and bool(talk.get("cancel_held", false)))
	tv = v.get("talk", {})
	var held_seq: int = int(tv.get("seq", -1)) + 1
	var applied_held := await wait_until(func() -> bool: return net._last_applied_seq >= held_seq, 5.0)
	# 21/12 : Rond = ui_cancel ET zone (esquive passée sur R1) ; l'action de jeu partagée reste tenue, sans effet.
	var held_locked: bool = applied_held and bool(tv.get("zone_held", false)) and not bool(tv.get("device", true)) and gh.intent.talking
	c_talk.rpc_id(net._guest_peer, "pad_b_up")
	v = await report_until(func(view: Dictionary) -> bool:
		var talk: Dictionary = view.get("talk", {})
		return not bool(talk.get("open", true)) and not bool(talk.get("cancel_held", true)) and bool(talk.get("device", false)))
	tv = v.get("talk", {})
	var released_seq: int = int(tv.get("seq", -1)) + 1
	var applied_release := await wait_until(func() -> bool: return net._last_applied_seq >= released_seq, 5.0)
	gh.gesture.disconnect(count_dodge)
	check(reopened and dodge_ready and held_locked and applied_release and not gh.intent.talking
		and not tv.is_empty() and dodges[0] == 0 and absf(gh.global_position.x - gx) < 1.0,
		"%s : Rond ferme la boite de l'invite sans esquive chez l'hote (rouverte=%s, esquive disponible=%s, verrou tenu=%s, relachement applique=%s, esquives=%d, deplacement=%.2f)" %
		[label, reopened, dodge_ready, held_locked, applied_release, dodges[0], gh.global_position.x - gx])
	# P04 · G06 : après deux ouvertures et fermetures, aucun PNJ en double (ni chez l'hôte, ni chez l'invité).
	v = await report()
	var after: Dictionary = v.get("npcs", {})
	check(_npc_view().size() == 3 and after.size() == 3,
		"%s : toujours 3 PNJ apres les conversations, aucun en double (hote %d, invite %d)" % [label, _npc_view().size(), after.size()])
	# P04 · G06 : taille des messages réseau au refuge (plus gros instantané envoyé), même seuil que les autres scénarios.
	var hs: Dictionary = net.stats()
	print("NET mesure %s : instantane moy %.0f o / max %d o" % [label, float(hs["snap_avg_bytes"]), int(hs["snap_max_bytes"])])
	check(int(hs["snap_max_bytes"]) < 6000, "%s : plus gros instantane %d octets" % [label, int(hs["snap_max_bytes"])])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


## P04 · G06 : l'invité perd la connexion en pleine conversation, puis revient avec son jeton.
## Rien ne doit rester à moitié appliqué : héros de l'invité libre, aucune boîte ouverte, aucun PNJ en double.
func _host_pnj_cut() -> void:
	host_hero().use_device_input = false
	var label: String = "PNJ coupure"
	check(await wait_until(net.guest_connected, 20.0), "%s : invite connecte" % label)
	await wait_s(1.0)
	var vern: NpcActor = null
	for n: Node in arena.actors.get_children():
		if n is NpcActor and (n as NpcActor).npc_id == &"vernelle":
			vern = n
	check(vern != null, "%s : Vernelle est au refuge" % label)
	if vern == null:
		c_quit.rpc_id(net._guest_peer, 1)
		_finish(1)
		return
	var gh := guest_hero()
	gh.global_position = vern.global_position + Vector2(-16, 0)
	gh.velocity = Vector2.ZERO
	await wait_s(0.8 + net.sim_latency_ms / 400.0)
	c_talk.rpc_id(net._guest_peer, "interact")
	var talking := await wait_until(func() -> bool: return gh.intent.talking, 5.0)
	check(talking, "%s : l'hote voit l'invite en conversation avant la coupure" % label)
	var npcs_before: int = _npc_view().size()
	# Coupure en pleine conversation.
	c_quit.rpc_id(net._guest_peer, 0)
	check(await wait_until(func() -> bool: return not net.guest_connected(), 15.0), "%s : l'hote detecte le depart de l'invite" % label)
	check(guest_hero().absent, "%s : heros de l'invite hors jeu" % label)
	check(not guest_hero().intent.talking, "%s : heros de l'invite parti, plus en conversation" % label)
	check(not arena.npc_talk.is_open(), "%s : aucune boite ouverte chez l'hote" % label)
	_write_marker("coupure")
	check(await wait_until(net.guest_connected, 60.0), "%s : l'invite revient avec son jeton" % label)
	await wait_s(1.0 + net.sim_latency_ms / 250.0)
	gh = guest_hero()
	var v: Dictionary = await report()
	var tv: Dictionary = v.get("talk", {})
	check(not gh.absent and not gh.intent.talking and not bool(tv.get("open", true)),
		"%s : au retour, l'invite n'est plus en conversation et sa boite est fermee (ouverte=%s)" % [label, tv.get("open", "?")])
	# Ses commandes passent de nouveau : il peut marcher.
	var gx: float = gh.global_position.x
	client_intent({"move": 1.0})
	var moved := await wait_until(func() -> bool: return absf(gh.global_position.x - gx) > 5.0, 3.0)
	client_intent({"move": 0.0})
	check(moved, "%s : au retour, les commandes de l'invite passent (deplacement %.1f px)" % [label, gh.global_position.x - gx])
	v = await report()
	check(npcs_before > 0 and _npc_view().size() == npcs_before and (v.get("npcs", {}) as Dictionary).size() == npcs_before,
		"%s : autant de PNJ qu'avant la coupure chez l'hote et chez l'invite, aucun en double (avant %d ; hote %d, invite %d)" % [label, npcs_before, _npc_view().size(), (v.get("npcs", {}) as Dictionary).size()])
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


class CoopDoorBot extends HeroBot:
	# La géométrie du Bourg est construite en polygones, absents du graphe
	# rectangulaire historique du bot. Pour la route de la Forêt, franchir le
	# puits avec les mêmes commandes que le joueur : une margelle à la fois.
	var _well_landing_x: float = NAN

	func _go_to(goal: Vector2, delta: float) -> void:
		if nav_arena.encounter != SectorDefs.START or not nav_arena.sector_def().get("bourg", false):
			_well_landing_x = NAN
			super._go_to(goal, delta)
			return
		var p := hero.global_position
		var center: float = RefugeBourg.WELL_X
		var rim: float = (RefugeBourg.WELL_OPEN + RefugeBourg.WELL_OUTER) * 0.5
		if not is_nan(_well_landing_x):
			if hero.is_on_floor() and _jump_hold <= 0.0:
				_well_landing_x = NAN
			else:
				var dx: float = _well_landing_x - p.x
				_out.move = clampf(dx / 6.0, -1.0, 1.0) if absf(dx) > 2.0 else 0.0
				last_action = "navigation (saut du puits)"
				return
		var direction: float = signf(goal.x - center)
		var side: float = (p.x - center) * direction
		if absf(goal.x - center) > RefugeBourg.WELL_OUTER and side < 0.0 \
				and absf(p.x - center) <= RefugeBourg.WELL_OUTER + 24.0 and hero.is_on_floor():
			if p.y > RefugeBourg.RIM_Y + 5.0:
				_well_landing_x = center - direction * rim
			else:
				_well_landing_x = center + direction * rim
			_out.move = direction
			_jump()
			last_action = "navigation (saut du puits)"
			return
		super._go_to(goal, delta)

	func _navigate(delta: float) -> void:
		super._navigate(delta)
		if nav_arena.in_organica_rooms() and last_action == "attend (sortie)":
			var gate := nav_arena.gate_by_id(nav_gate)
			if is_instance_valid(gate) and gate.is_open and gate.contains(hero):
				_out.interact_held = true


func _coop_refuge_bot(h: Hero, gate_id: StringName, intent: HeroIntent = null) -> HeroBot:
	var bot := CoopDoorBot.new()
	bot.hero = h
	bot.out_intent = intent
	bot.nav_arena = arena
	bot.offense_enabled = false
	bot.defense_enabled = false
	bot.noise_seed = h.player_slot
	bot.set_plan([], gate_id)
	arena.add_child(bot)
	return bot


func _client_coop_biomes() -> void:
	var ready := await wait_until(func() -> bool:
		return arena.coop_biomes_active and not arena._client_loading and is_instance_valid(arena.local_hero()), 20.0)
	if not ready:
		_finish(1)
		return
	net.use_device_input = false
	var gate_id := StringName(_arg("--biome-exit", "exit_c"))
	var bot := _coop_refuge_bot(arena.local_hero(), gate_id, net.local_intent)
	await wait_until(func() -> bool: return arena.encounter != SectorDefs.START, 25.0)
	bot.set_physics_process(false)
	net.local_intent.copy_from(HeroIntent.new())


func _host_coop_biomes() -> void:
	arena.world.world_seed = 12345
	var ready := await wait_until(func() -> bool: return net.guest_connected() and not net._guest_gated(), 20.0)
	check(ready, "Coop V4 : invité compatible, Refuge confirmé")
	if not ready:
		_finish(1)
		return
	var gate_id := StringName(_arg("--biome-exit", "exit_c"))
	var gate := arena.gate_by_id(gate_id)
	if not is_instance_valid(gate):
		check(false, "Coop V4 : sortie du Refuge disponible")
		c_quit.rpc_id(net._guest_peer, 1)
		await wait_s(0.5)
		_finish(1)
		return
	var target: StringName = gate.data["to"]
	var bot := _coop_refuge_bot(host_hero(), gate_id)
	var entered := await wait_until(func() -> bool: return arena.encounter == target, 25.0)
	bot.set_physics_process(false)
	reset_host_intent()
	check(entered and not SectorDefs.SECTORS.has(target), "Coop V4 : les deux robots franchissent %s vers %s" % [gate_id, target])
	if not entered or SectorDefs.SECTORS.has(target):
		c_quit.rpc_id(net._guest_peer, 1)
		await wait_s(0.5)
		_finish(1)
		return
	var mode: String = _arg("--mode", "normal")
	if mode in ["grid", "plan"]:
		var x: float = guest_hero().global_position.x
		var received: int = net.inputs_received
		var gated: int = net.inputs_gated
		var waiting := await report_until(func(view: Dictionary) -> bool:
			var map: Dictionary = view.get("map", {})
			return map.get("loading", false) and map.get("sv", -1) == arena.sector_version, 4.0)
		_check_waiting("Coop V4 %s" % mode, waiting)
		client_intent({"move": 1.0, "jump_pressed": true})
		await wait_s(0.65)
		check(net._guest_gated() and net.inputs_gated > gated and net.inputs_received == received
			and absf(guest_hero().global_position.x - x) < 2.0,
			"Coop V4 : commandes de la visite écartées par l’hôte pendant le chargement")
		client_intent({"move": 0.0, "jump_pressed": false})
		if mode == "plan":
			var blocked: Dictionary = (await report()).get("map", {})
			check(blocked.get("failed", false) and blocked.get("req", -1) == 0
				and String(blocked.get("banner", "")).contains("Plan du biome incompatible") and net._guest_gated(),
				"Coop V4 : empreinte de plan différente, aucune demande de grille et motif visible")
			c_quit.rpc_id(net._guest_peer, 0 if _failed == 0 else 1)
			await wait_s(0.5)
			_finish(0 if _failed == 0 else 1)
			return
	if mode == "late":
		check(await wait_until(func() -> bool: return net.grid_requests_accepted > 0, 10.0),
			"Coop V4 : requête reçue avant le changement de visite")
		net.test_hold_snapshots(2300)
		arena.load_sector(target, "arrival")
		net.test_grid_delay_ms = 0
	var view := await _guest_map_ready(18.0)
	var confirmed := await wait_until(func() -> bool: return not net._guest_gated(), 5.0)
	var client_map: Dictionary = view.get("map", {})
	var local_map := map_view()
	var plan_fp: String = arena.current_gen.get("plan", "")
	check(confirmed and not plan_fp.is_empty() and client_map.get("coop_plan", "") == plan_fp,
		"Coop V4 %s : empreintes du plan égales et visite confirmée" % target)
	check(client_map.get("coop_geometry", "") == local_map["coop_geometry"]
		and client_map.get("blocks", -1) == local_map["blocks"] and client_map.get("nblocks", 0) > 0
		and client_map.get("gate_states", {}) == local_map["gate_states"]
		and client_map.get("coop_entry", "") == local_map["coop_entry"],
		"Coop V4 %s : géométrie, collisions, portes et seuil d’arrivée égaux" % target)
	if mode == "normal":
		check(client_map.get("req", -1) == 0, "Coop V4 : reconstruction locale sans transfert")
	elif mode == "grid":
		check(client_map.get("recv", 0) > 0 and net.grid_requests_accepted > 0,
			"Coop V4 : grille autoritaire reçue et appliquée")
	elif mode == "late":
		var ignored: Dictionary = client_map.get("ignored", {})
		check(ignored.get("announced", 0) > 0, "Coop V4 : grille tardive ignorée avant l’instantané de la nouvelle visite")
	var before: int = net.inputs_received
	check(await wait_until(func() -> bool: return net.inputs_received > before, 3.0),
		"Coop V4 : commandes de la visite acceptées après confirmation")
	c_quit.rpc_id(net._guest_peer, 0 if _failed == 0 else 1)
	if mode == "capability":
		var visit: int = arena.sector_version
		var token: String = net._guest_token
		var refused := await wait_until(func() -> bool:
			return net.refusals > 0 and not net.guest_connected(), 15.0)
		check(refused and not net.guest_connected() and net._guest_token == token
			and arena.sector_version == visit and arena.encounter == target,
			"Coop V4 : retour au même jeton sans capacité refusé, place et visite conservées")
		await wait_s(0.8)
	else:
		await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


@rpc("authority", "call_remote", "reliable")
func c_coop_door(gate_id: StringName, visit: int) -> void:
	if arena._client_loading or arena._client_sector_version != visit or not is_instance_valid(arena.local_hero()):
		return
	net.use_device_input = false
	_stop_coop_door_bot()
	if gate_id != &"":
		_coop_door_visit = visit
		_coop_door_bot = _coop_refuge_bot(arena.local_hero(), gate_id, net.local_intent)


func _stop_coop_door_bot() -> void:
	if is_instance_valid(_coop_door_bot):
		_coop_door_bot.set_physics_process(false)
		_coop_door_bot.queue_free()
		_coop_door_bot = null
	if net.is_client():
		net.local_intent.copy_from(HeroIntent.new())
	else:
		host_hero().intent.copy_from(HeroIntent.new())


func _coop_room_offers() -> Dictionary:
	var offers: Dictionary = {}
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is RewardPedestal:
			var pedestal := node as RewardPedestal
			if not pedestal.is_taken and not pedestal.is_queued_for_deletion():
				var key := str([pedestal.owner_slot, pedestal.offer_kind, pedestal.offer_id, pedestal.position])
				offers[key] = true
	return offers


func _coop_confirmed() -> bool:
	return net.guest_connected() and not net._guest_gated()


func _coop_guest_door(gate_id: StringName) -> void:
	c_coop_door.rpc_id(net._guest_peer, gate_id, arena.sector_version)


func _coop_host_door(gate_id: StringName) -> void:
	_stop_coop_door_bot()
	_coop_door_bot = _coop_refuge_bot(host_hero(), gate_id)


func _coop_wait_crossing(target: StringName, entry: String, visit: int, guest_bot: HeroBot = null) -> bool:
	var descente_assist: bool = is_instance_valid(guest_bot) and arena.encounter == BiomeLayout.DESCENTE
	var changed := await wait_until(func() -> bool: return arena.sector_version != visit,
		12.0 if descente_assist else 18.0)
	if not changed and is_instance_valid(guest_bot):
		var gate := arena.gate_by_id(guest_bot.nav_gate)
		if is_instance_valid(gate):
			print("NET porte bloquée %s : ouverte=%s, maintien=%.2f, duo prêt=%s, zone=%s, J1=%s (%s), J2=%s (%s)" %
				[gate.id(), gate.is_open, gate.hold, _coop_confirmed(), gate.rect(),
				host_hero().global_position, _coop_door_bot.last_action, guest_hero().global_position, guest_bot.last_action])
			if descente_assist and gate.is_open and gate.visible and _coop_confirmed():
				_coop_door_bot.set_physics_process(false)
				reset_host_intent()
				guest_bot.set_physics_process(false)
				# Envoyer des intentions neutres pendant que les dernières commandes en transit s’appliquent.
				_relay = HeroIntent.new()
				await wait_s(1.0)
				if arena.sector_version == visit and is_instance_valid(gate) and _coop_confirmed():
					print("NET scénario 60 : duo replacé au pied de la porte %s. La traversée de la Descente n’est pas l’objet de ce test." % gate.id())
					_coop_travel_place(RunGraph.gate_foot(gate.data))
				changed = await wait_until(func() -> bool: return arena.sector_version != visit, 5.0)
	_stop_coop_door_bot()
	if is_instance_valid(guest_bot):
		guest_bot.set_physics_process(false)
		guest_bot.queue_free()
		_relay = null
		if not changed and net.guest_connected():
			_coop_guest_door(&"")
	var arrived: bool = changed and arena.encounter == target and arena.sector_version == visit + 1 and arena._room_entry == entry
	check(arrived, "Portes V4 : un passage vers %s au seuil %s" % [target, entry])
	if not arrived:
		return false
	var confirmed := await wait_until(_coop_confirmed, 5.0)
	var view := await report_until(func(v: Dictionary) -> bool:
		var map: Dictionary = v.get("map", {})
		return v.get("enc", &"") == target and map.get("sv", -1) == visit + 1 and \
			map.get("coop_entry", "") == entry and not map.get("loading", true) and \
			map.get("gate_states", {}) == arena.coop_gates_state())
	check(confirmed and not view.is_empty(), "Portes V4 : seuil, visite et états des portes confirmés chez l'invité")
	return confirmed and not view.is_empty()


func _coop_cross(gate_id: StringName, target: StringName, entry: String) -> bool:
	var visit: int = arena.sector_version
	_coop_host_door(gate_id)
	_coop_guest_door(gate_id)
	return await _coop_wait_crossing(target, entry, visit)


@rpc("authority", "call_remote", "reliable")
func c_rescue_cut() -> void:
	print("NET COUPURE SECOURS : invité interrompu")
	OS.kill(OS.get_process_id())


@rpc("authority", "call_remote", "reliable")
func c_rescue_duplicate_join() -> void:
	net._rpc_request_join.rpc_id(1, NetSync.PROTOCOL, net._join_token, &"mage", net._join_techniques())


func _verify_rescue_restart() -> void:
	var path := SaveStore.recovery_path(arena.save_dir)
	var closed := await wait_until(func() -> bool:
		return (arena.encounter == SectorDefs.START
			and not SaveStore.recovery_exists(arena.save_dir) and not FileAccess.file_exists(path + ".defaite")), 5.0)
	check(closed, "Secours panne : nouveau processus, ancien seuil non rejouable, reçu purgé après clôture durable")
	var persisted: Dictionary = SaveStore.read(SaveStore.world_path(arena.save_dir), "monde").get("world", {})
	var exp: int = int(persisted.get("expeditions_started", -1))
	var entries := WorldState._dicts(persisted.get("expedition_log")).filter(
		func(e: Dictionary) -> bool: return e.get("expedition") == exp)
	check(entries.size() == 1 and entries[0].get("outcome") == "abandon" and entries[0].get("volontaire") == true,
		"Secours panne : exactement un abandon volontaire, pas une défaite inventée")
	if not closed:
		print("NET diagnostic relance : secteur=%s active=%s reprise=%s reçu=%s journal=%s" %
			[arena.encounter, arena.expedition_live(), SaveStore.recovery_exists(arena.save_dir),
			FileAccess.file_exists(path + ".defaite"), entries])
	_finish(0 if _failed == 0 else 1)


func _rescue_check_off_peers() -> void:
	var former := net._guest_peer
	var refusals := net.refusals
	_write_marker("prêt au refus OFF")
	var rejected := await wait_until(func() -> bool: return net.refusals == refusals + 1 and multiplayer.get_peers().size() == 1, 10.0)
	check(rejected and net._guest_peer == former and not arena.coop_rescue_waiting(),
		"Secours OFF : le pair étranger est réellement fermé sans toucher à la place actuelle")
	_write_marker("prêt au remplacement OFF")
	var replaced := await wait_until(func() -> bool:
		return (_coop_confirmed() and net._guest_peer != former and not multiplayer.get_peers().has(former)), 12.0)
	check(replaced and not arena.coop_rescue_waiting() and not get_tree().paused,
		"Secours OFF : autre processus, même jeton, ancien pair physiquement fermé")
	if replaced:
		var peer := net._guest_peer
		c_rescue_duplicate_join.rpc_id(peer)
		await wait_s(0.65)
		check(_coop_confirmed() and net._guest_peer == peer and net.refusals == refusals + 1,
			"Secours OFF : doublon de connexion ignoré sans dégradation des capacités")


func _rescue_count_defeats() -> int:
	return arena.outcomes.filter(func(o: Dictionary) -> bool: return o.get("result") == "defeat").size()


func _rescue_lethal(h: Hero) -> void:
	h.health.invulnerable_time = 0.0
	h.receive_hit(DamageInfo.make(h.health.max_hp + 5, &"recette_secours"), null)


func _host_coop_rescue() -> void:
	await _exercise_coop_rescue()
	await _lot7_finish()


func _exercise_coop_rescue() -> void:
	arena.world.world_seed = 12345
	if _arg("--rescue-case", "") == "abandon_fault":
		var seed_ok := SaveStore.write(SaveStore.world_path(arena.save_dir), "monde", {"world": arena.world.to_dict()})
		check(seed_ok, "Secours panne : monde du Refuge et prochain seuil de même graine")
		if not seed_ok:
			return
	arena.auto_respawn = false  # lire l'issue et ses octets avant le bilan
	var ready := await wait_until(_coop_confirmed, 18.0)
	check(ready, "Secours : deux instances invité/hôte avec carte confirmée au Refuge")
	if not ready or not await _coop_cross(&"exit_a", BiomeLayout.ENTRY, "arrival"):
		return
	var host := host_hero()
	var guest := guest_hero()
	var mode := _arg("--rescue-case", "expiry")
	if mode == "replace_off":
		await _rescue_check_off_peers()
		return
	var lock_reaper := mode == "hero_lock"
	if lock_reaper:
		check(net.guest_faucheuse_unlocked and guest.data.hero_id == &"faucheuse",
			"Secours Faucheuse : l’invité joue réellement la Faucheuse avant la coupure")
		guest.health.hp = 37
		guest.loadout.add(&"echo_frappe")
	var visit: int = arena.sector_version
	var path := SaveStore.recovery_path(arena.save_dir)
	var before := _split_disk_fingerprints()
	var defeats := _rescue_count_defeats()
	var on_disconnect: Array[int] = []
	net.guest_left.connect(func(_slot: int) -> void: on_disconnect.append(Time.get_ticks_msec()))
	# Un vrai ennemi et un projectile dont la durée de vie tomberait à zéro
	# bien avant l’échéance. Le chronomètre est enfant de la salle, pas du HUD.
	var enemy := Bestiary.create(&"mini_boss_puits")
	enemy.position = host.position + Vector2(190.0, -75.0)
	arena.actors.add_child(enemy)
	# Témoin de phase de l’hôte seulement : ce mini-boss injecté dans la
	# mauvaise salle n’a pas d’équivalent dans le registre du client.
	enemy.remove_from_group(NetSync.ENTITY_GROUP)
	var clock := Timer.new()
	clock.wait_time = 30.0
	clock.one_shot = true
	arena.actors.add_child(clock)
	clock.start()
	if mode == "down":
		_rescue_lethal(guest)
		check(guest.is_dead() and not host.is_dead(), "Secours : l’invité était déjà à terre avant la coupure")
	else:
		_rescue_lethal(host)
		check(host.is_dead() and not guest.is_dead() and not arena._resolved,
			"Secours : hôte à terre, invité vivant, pas encore de défaite")
	guest.health.invulnerable_time = 0.0
	var peer := net._guest_peer
	c_rescue_cut.rpc_id(peer)
	var cut := await wait_until(func() -> bool: return not net.guest_connected(), 12.0)
	check(cut and guest.absent, "Secours : l’hôte constate la vraie disparition du pair")
	if not cut:
		return
	if mode in ["down", "off"]:
		check(not arena.coop_rescue_waiting() and not get_tree().paused,
			"Secours : aucun gel si essai OFF ou invité déjà à terre")
		if mode == "down":
			check(_rescue_count_defeats() == defeats, "Secours : l’hôte debout empêche toujours la défaite")
			_rescue_lethal(host)
		check(arena._resolved and _rescue_count_defeats() == defeats + 1
			and SaveStore.read(path, "reprise").get("failed", false),
			"Secours : la défaite normale reste immédiate et marquée une fois")
		return
	check(arena.coop_rescue_waiting() and get_tree().paused and not arena._resolved
		and _rescue_count_defeats() == defeats and not SaveStore.read(path, "reprise").get("failed", false)
		and _split_disk_fingerprints() == before,
		"Secours : aucune défaite ni écriture de reprise pendant l’attente")
	if not arena.coop_rescue_waiting():
		return
	var deadline := arena._coop_rescue_deadline_ms
	check(on_disconnect.size() == 1 and abs(deadline - on_disconnect[0] - 60000) <= 25,
		"Secours : échéance fixée à 60 000 ms de l’événement ENet")
	var missile := Projectile.new()
	missile.setup(Vector2(160, 0), DamageInfo.make(1, &"probe_secours"), 2.0, Color.WHITE)
	missile.position = host.position + Vector2(30, -85)
	arena.actors.add_child(missile)
	var foot := guest.global_position
	var enemy_foot := enemy.global_position
	var phase := enemy.phase
	var phase_time := enemy.phase_time
	var clock_left := clock.time_left
	var missile_foot := missile.global_position
	var hp := host.health.hp
	var reserve := net._reserve_left
	var reaper_hp := guest.health.hp
	var reaper_max := guest.health.max_hp
	var reaper_gear := guest.loadout.to_net()
	# Laisser le vrai versement arriver à échéance pendant le gel. L’écriture
	# est déjà bloquée par le candidat ; restaurer uniquement cette fixture.
	const PROBE_GAIN := "recette-secours-gel"
	var rewards_before := net._coop_reward_outbox.duplicate(true)
	var retry_before := net._coop_reward_retry_ms
	var dirty_before := net._coop_reward_dirty
	var host_xp := _split_profile()
	var staged := {"host": {PROBE_GAIN: {"hero": "sabreur", "xp": 7}}}
	var queued := net.queue_coop_profile_rewards(staged)
	# Retenir l’arrivée d’un remplaçant jusqu’à ce que l’hôte soit vraiment gelé.
	_write_marker("attente confirmée")
	await wait_s(2.4)
	check(is_instance_valid(missile) and missile.global_position == missile_foot and missile.lifetime == 2.0
		and enemy.global_position == enemy_foot and enemy.phase == phase and enemy.phase_time == phase_time
		and clock.time_left == clock_left and host.health.hp == hp and _split_disk_fingerprints() == before,
		"Secours : après 2,4 s, projectile, ennemi, phase, chrono, PV et fichiers sont figés")
	check(not queued and net._coop_pending_batch("host").has(PROBE_GAIN)
		and _split_profile() == host_xp and net._coop_reward_retry_ms == 0,
		"Secours : un reçu prêt à verser n’est ni écrit, ni payé, ni consommé pendant le gel")
	if mode not in ["return", "hero_lock"]:
		net._coop_reward_outbox = rewards_before
		net._coop_reward_retry_ms = retry_before
		net._coop_reward_dirty = dirty_before
	var refused := await wait_until(func() -> bool: return net.refusals > 0, 8.0)
	check(refused and not net.guest_connected() and net._reserve_left == reserve
		and deadline == arena._coop_rescue_deadline_ms and arena.sector_version == visit,
		"Secours : ENet accepte le dialogue mais refuse un autre jeton ; échéance et réserve inchangées")
	if mode == "crash":
		# Laisser l’autre pair recevoir le refus fiable avant de tuer l’hôte.
		await wait_s(0.65)
		if _failed == 0:
			_write_marker(JSON.stringify({"crash": true, "recovery_sha256": FileAccess.get_sha256(path),
				"world_sha256": FileAccess.get_sha256(SaveStore.world_path(arena.save_dir))}))
			OS.kill(OS.get_process_id())
		arena._end_coop_rescue()
		return
	if mode in ["abandon", "abandon_fault"]:
		await wait_s(0.65)  # laisser sortir le refus fiable avant de fermer la recette
		var h := arena.hud
		check(h._rescue_panel.is_visible_in_tree() and h._rescue_start.text == "Abandonner"
			and h._rescue_message.text.begins_with("Partenaire déconnecté – attente"),
			"Secours : le panneau réel annonce la coupure et propose Abandonner")
		h._rescue_start.pressed.emit()
		check(h._rescue_cancel.has_focus() and h._rescue_cancel.text == "Annuler",
			"Secours : la confirmation met Annuler en focus par défaut")
		h._rescue_cancel.pressed.emit()
		check(arena.coop_rescue_waiting() and get_tree().paused and not h._rescue_confirmation.visible
			and deadline == arena._coop_rescue_deadline_ms and _split_disk_fingerprints() == before,
			"Secours : Annuler ne modifie ni la fenêtre ni le disque")
		var closes: int = arena.world.expedition_log.size()
		var old_recovery := FileAccess.get_sha256(path)
		if mode == "abandon_fault":
			var world_tmp := SaveStore.world_path(arena.save_dir) + ".tmp"
			check(DirAccess.make_dir_absolute(world_tmp) == OK and DirAccess.make_dir_absolute(path + ".tmp") == OK,
				"Secours panne : obstacles réels à monde.sav et au principal de reprise")
		h._rescue_start.pressed.emit()
		h._rescue_confirm.pressed.emit()
		arena._abandon_coop_rescue()  # clic/report doublé : pas de deuxième clôture
		if mode == "abandon_fault":
			var principal := SaveStore.read(path, "reprise")
			var terminal := SaveStore.apply_recovery_defeat(path, principal)
			check(not arena.coop_rescue_waiting() and not get_tree().paused and arena.encounter == SectorDefs.START
				and FileAccess.get_sha256(path) == old_recovery and not principal.get("failed", false)
				and terminal.get("failed", false) and terminal.get("rescue_abandon", false)
				and FileAccess.file_exists(path + ".defaite"),
				"Secours panne : reçu autonome, ancien fichier encore sain mais non rejouable")
			return
		check(not arena.coop_rescue_waiting() and not get_tree().paused and not h._rescue_panel.visible
			and arena.encounter == SectorDefs.START and not SaveStore.recovery_exists(arena.save_dir)
			and arena.world.expedition_log.size() == closes + 1 and arena.world.expedition_log.back().get("outcome") == "abandon",
			"Secours : Abandonner confirmé lève le gel et clôture une seule fois")
		return
	if mode == "menu":
		await wait_s(0.65)  # laisser sortir le refus fiable avant de fermer l’hôte
		arena.hud._rescue_menu.pressed.emit()
		check(arena.pause_menu.visible and arena.pause_menu.to_menu
			and arena.pause_menu._confirmed_quit_effect == &"abandon" and arena.pause_menu._btn_a.has_focus(),
			"Secours menu : vrai bouton, abandon annoncé, Annuler par défaut")
		arena.pause_menu._btn_a.pressed.emit()
		arena.pause_menu._btn_a.pressed.emit()  # de retour dans Pause, Reprendre donne le focus au secours
		await wait_s(0.25)
		check(arena.coop_rescue_waiting() and get_tree().paused and _split_disk_fingerprints() == before
			and deadline == arena._coop_rescue_deadline_ms and arena.hud._rescue_menu.is_visible_in_tree(),
			"Secours menu : Annuler conserve le gel, la limite et les fichiers")
		arena.hud._rescue_menu.pressed.emit()
		var tree := get_tree()
		var root_save := arena.save_dir
		var world_file := SaveStore.world_path(root_save)
		var run_id: String = arena.run[SaveStore.DEFEAT_RUN_ID]
		var closes: int = arena.world.expedition_log.size()
		var passed := _passed
		var failed := _failed
		GameSettings.intro_seen = true  # fixture : tester le vrai menu, pas le premier accueil
		tree.scene_changed.connect(func() -> void:
			await tree.create_timer(0.25).timeout
			var menu := tree.current_scene as MainMenu
			var history: Array = SaveStore.read(world_file, "monde").get("world", {}).get("expedition_log", [])
			var count := history.filter(func(e: Dictionary) -> bool:
				return e.get("outcome") == "abandon" and e.get(SaveStore.DEFEAT_RUN_ID) == run_id).size()
			var ok := menu != null and not tree.paused and not SaveStore.recovery_exists(root_save)
			ok = ok and history.size() == closes + 1 and count == 1
			print("NET %s Secours menu : vrai écran principal, moteur dégelé, abandon durable unique" % ["ok   " if ok else "ECHEC"])
			print("NETRESULT: %d ok, %d echec(s)" % [passed + int(ok), failed + int(not ok)])
			tree.quit(0 if ok and failed == 0 else 1), CONNECT_ONE_SHOT)
		arena.pause_menu._btn_b.pressed.emit()
		await tree.create_timer(5.0).timeout
		check(false, "Secours menu : la confirmation n’a pas ouvert le menu")
		return
	if mode == "quit":
		var closes: int = arena.world.expedition_log.size()
		arena.quit_after_abandon = false
		arena.request_quit()
		check(arena.pause_menu.visible and arena.pause_menu._confirmed_quit_effect == &"abandon"
			and arena.pause_menu._btn_a.has_focus(), "Secours : fermeture volontaire, confirmation d’abandon avec Annuler par défaut")
		arena.pause_menu._btn_a.pressed.emit()
		await wait_s(0.25)
		check(arena.coop_rescue_waiting() and get_tree().paused and _split_disk_fingerprints() == before,
			"Secours : annuler la fermeture ne dégèle pas la salle et n’écrit rien")
		arena.request_quit()
		arena.pause_menu._btn_b.pressed.emit()
		check(not arena.coop_rescue_waiting() and not get_tree().paused
			and arena.encounter == SectorDefs.START and not SaveStore.recovery_exists(arena.save_dir)
			and arena.world.expedition_log.size() == closes + 1 and arena.world.expedition_log.back().get("outcome", "") == "abandon",
			"Secours : fermeture confirmée déverrouille le moteur et clôt l’expédition en abandon")
		return
	if mode in ["return", "late", "hero_lock"]:
		# Fixture : exiger un registre de clan jamais reçu, pour que son
		# arrivée soit capable de réécrire la reprise sans le gel.
		arena._guest_roster_received = false
		if mode in ["return", "hero_lock"]:
			_write_marker("premier retour interrompu")
			var first := await wait_until(net.guest_connected, 9.0)
			check(first and net._guest_gated() and arena._coop_rescue_countdown_until == -1,
				"Secours : premier retour accepté au transport mais carte en attente")
			if not first:
				return
			var returning_peer := net._guest_peer
			var refusal_count := net.refusals
			c_rescue_duplicate_join.rpc_id(returning_peer)
			await wait_s(0.7)
			check(net._guest_peer == returning_peer and net.refusals == refusal_count and net._guest_gated()
				and deadline == arena._coop_rescue_deadline_ms,
				"Secours : doublon après acceptation ne change ni pair ni échéance")
			c_rescue_cut.rpc_id(returning_peer)
			var recut := await wait_until(func() -> bool: return not net.guest_connected(), 12.0)
			check(recut and arena.coop_rescue_waiting() and get_tree().paused and not arena._resolved
				and arena._coop_rescue_countdown_until == -1 and deadline == arena._coop_rescue_deadline_ms
				and _split_disk_fingerprints() == before,
				"Secours : recoupure avant ACK ne provoque ni défaite ni nouveau budget")
			if not recut:
				return
		_write_marker("même jeton autorisé")
		var accepted := await wait_until(net.guest_connected, 10.0)
		if not accepted:
			check(false, "Secours : le même jeton doit regagner le transport")
			return
		check(arena.coop_rescue_waiting() and net._guest_gated() and get_tree().paused
			and arena._coop_rescue_countdown_until == -1 and guest.global_position == foot,
			"Secours : même jeton accepté, même pied ; aucune reprise avant ACK de carte")
		if lock_reaper:
			check(not net.guest_faucheuse_unlocked and guest.data.hero_id == &"faucheuse"
				and guest.health.hp == reaper_hp and guest.health.max_hp == reaper_max and guest.loadout.to_net() == reaper_gear,
				"Secours Faucheuse : profil revenu verrouillé, héros/PV/équipement intacts avant l’ACK")
		if mode == "late":
			arena._coop_rescue_deadline_ms = Time.get_ticks_msec() + 750  # fixture : tester le bord séparément
			var expired := await wait_until(func() -> bool: return not arena.coop_rescue_waiting(), 3.0)
			check(expired and not get_tree().paused and not net.guest_connected() and guest.absent
				and arena._resolved and _rescue_count_defeats() == defeats + 1
				and SaveStore.read(path, "reprise").get("failed", false),
				"Secours : même jeton sans carte à l’échéance ne masque pas l’unique défaite")
			await wait_s(0.65)
			return
		await wait_s(0.55)
		check(net._guest_gated() and arena._coop_rescue_countdown_until == -1 and not arena._resolved
			and arena.hud._rescue_message.text.begins_with("Vérification de la carte"),
			"Secours : carte volontairement retardée ; compteur de reprise pas encore lancé")
		var started := await wait_until(func() -> bool: return arena._coop_rescue_countdown_until > 0, 9.0)
		check(started and _coop_confirmed() and arena.hud._rescue_message.text == "Reprise dans 3"
			and guest.health.invulnerable_time <= 0.0,
			"Secours : preuve de carte puis 3, pas d’invulnérabilité de retour")
		if not started:
			return
		var ready_at := arena._coop_rescue_countdown_until
		var guest_view := await report()
		check(guest_view.get("rescue_frozen", false) and guest_view.get("local_pos", Vector2.INF) == foot,
			"Secours : le vrai client reçoit le gel, reste au pied exact et ne prédit pas")
		if lock_reaper:
			var remote: Dictionary = guest_view.get("heroes", {}).get(NetSync.GUEST_SLOT, {})
			check(guest_view.get("my_hero", &"") == &"faucheuse" and remote.get("hp") == reaper_hp
				and guest_view.get("my_loadout", []) == reaper_gear and guest.data.hero_id == &"faucheuse",
				"Secours Faucheuse : le client voit aussi son héros intact pendant le 3")
		check(net._rescue_roster_peer == net._guest_peer and not arena._guest_roster_received and _split_disk_fingerprints() == before,
			"Secours : arrivée du vrai registre de clan différée sans écriture")
		for digit: int in [2, 1]:
			var seen := await wait_until(func() -> bool: return arena.hud._rescue_message.text == "Reprise dans %d" % digit, 1.55)
			check(seen and get_tree().paused and guest.global_position == foot
				and guest.health.invulnerable_time <= 0.0 and _split_disk_fingerprints() == before,
				"Secours : %d affiché, simulation et disque toujours gelés" % digit)
			if lock_reaper:
				check(guest.data.hero_id == &"faucheuse" and guest.health.hp == reaper_hp
					and guest.health.max_hp == reaper_max and guest.loadout.to_net() == reaper_gear,
					"Secours Faucheuse : héros/PV/équipement restent figés pendant le %d" % digit)
		var back := await wait_until(func() -> bool: return not arena.coop_rescue_waiting(), 2.0)
		check(back and not get_tree().paused and Time.get_ticks_msec() >= ready_at
			and Time.get_ticks_msec() - ready_at <= 150 and guest.health.invulnerable_time <= 0.0
			and arena.sector_version == visit and guest.global_position.distance_to(foot) < 10.0
			and _rescue_count_defeats() == defeats and not arena._resolved,
			"Secours : dégel après 3 secondes monotones, sans défaite ni invulnérabilité")
		if not back:
			arena._end_coop_rescue()
			return
		if lock_reaper:
			var scaled := floori(float(reaper_hp) * guest.health.max_hp / reaper_max)
			check(guest.data.hero_id == &"sabreur" and guest.health.max_hp == 100
				and guest.health.hp == scaled and guest.loadout.to_net() == reaper_gear,
				"Secours Faucheuse : premier instant dégelé déjà en Sabreur, PV proportionnels et relique compatible conservée")
		var resumed := await report_until(func(v: Dictionary) -> bool: return not v.get("rescue_frozen", true), 2.0)
		check(not resumed.is_empty() and arena._guest_roster_received and net._rescue_roster_peer == 0,
			"Secours : le client confirme sa sortie de gel ; registre appliqué une fois")
		if lock_reaper:
			check(resumed.get("my_hero", &"") == &"sabreur" and resumed.get("my_loadout", []) == reaper_gear,
				"Secours Faucheuse : le vrai client ne récupère les commandes qu’en Sabreur")
		var want_xp := int(host_xp.get("xp", 0)) + 7
		var paid := await wait_until(func() -> bool: return not net._coop_pending_batch("host").has(PROBE_GAIN), 3.0)
		check(paid and _profile_xp() == want_xp, "Secours : le vrai reçu en attente verse 7 XP une fois au dégel")
		net.queue_coop_profile_rewards(staged)  # même ID, même gain déjà acquitté
		var replayed := await wait_until(func() -> bool: return not net._coop_pending_batch("host").has(PROBE_GAIN), 3.0)
		check(replayed and _profile_xp() == want_xp, "Secours : rejouer le reçu n’ajoute pas de XP")
		guest.global_position = host.global_position + Vector2(16.0, 0.0)
		guest.velocity = Vector2.ZERO
		client_intent({"interact_held": true})
		var revived := await wait_until(func() -> bool: return not host.is_dead(), Hero.REVIVE_TIME + 2.0)
		client_intent({"interact_held": false})
		check(revived and _rescue_count_defeats() == defeats, "Secours : l’invité relève vraiment l’hôte après son retour")
		if not revived:
			return
		_rescue_lethal(host)
		c_rescue_cut.rpc_id(net._guest_peer)
		var cut_again := await wait_until(func() -> bool: return not net.guest_connected(), 12.0)
		check(cut_again and not arena.coop_rescue_waiting() and arena._resolved and _rescue_count_defeats() == defeats + 1,
			"Secours : la deuxième coupure dans la même visite ne rouvre pas de fenêtre")
		return
	# L’essai utilise le vrai délai, volontairement sous une échelle moteur
	# différente. Le temps monotone ne doit pas suivre les secondes de jeu.
	Engine.time_scale = 1.75
	var ended := await wait_until(func() -> bool: return not arena.coop_rescue_waiting(), 65.0)
	var measured := Time.get_ticks_msec() - deadline + 60_000
	Engine.time_scale = 1.0
	check(ended and measured >= 60000 and measured < 60500
		and arena._resolved and _rescue_count_defeats() == defeats + 1 and not get_tree().paused
		and arena.hud.banner == TestArena.COOP_RESCUE_EXPIRED
		and SaveStore.read(path, "reprise").get("failed", false),
		"Secours : expiration en %d ms réels et une seule issue durable" % measured)
	arena._on_hero_died()
	check(_rescue_count_defeats() == defeats + 1, "Secours : répéter le signal de défaite n’écrit pas une seconde issue")



## C1 : coupe vraiment le processus invité après le seuil de la salle précédant le boss,
## puis passe par les deux vraies portes. La mise à mort du boss est une fixture, pas
## une preuve de combat. Le jeton, les ACK de carte et les gains restent ceux du jeu.
func _host_coop_c1_absence() -> void:
	arena.world.world_seed = 12345
	var ready := await wait_until(_coop_confirmed, 25.0)
	check(ready and arena.coop_biomes_active, "C1 : départ V4 depuis le Refuge avec deux processus")
	if not ready or not arena.coop_biomes_active:
		_finish(1)
		return
	if not await _coop_cross(&"exit_c", BiomeLayout.FORET_ENTRY, "arrival") \
			or not await _coop_cross(BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_ROOTS, String(BiomeLayout.FORET_ENTRY)):
		_finish(1)
		return
	if _has_arg("--cb16-exit"):
		arena.award(NetSync.GUEST_SLOT, guest_hero().data.hero_id, 9, 0, 0, {})
	if not await _coop_cross(BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_PASSAGE, String(BiomeLayout.FORET_ROOTS)):
		_finish(1)
		return
	var initial := await report_until(func(v: Dictionary) -> bool: return v.get("xp", 0) >= 9) \
		if _has_arg("--cb16-exit") else await report()
	var initial_xp: int = initial.get("xp", -1)
	arena.award(NetSync.GUEST_SLOT, guest_hero().data.hero_id, 0, 7, 0, {})
	var gold := arena.coop_gold_view(NetSync.GUEST_SLOT).x
	var reserved_token := net._guest_token
	var present := await report_until(func(v: Dictionary) -> bool:
		return v.get("coop_gold", Vector2i.ZERO).x == gold)
	check(gold >= 7 and not present.is_empty() and initial_xp >= 0, "C1 : part déjà acquise par l'invité avant coupure")
	c_rescue_cut.rpc_id(net._guest_peer)
	var absent := await wait_until(arena._coop_c1_guest_absent, 30.0)
	check(absent and net._guest_token == reserved_token, "C1 : coupure réelle ; la place reste réservée")
	if not absent:
		_finish(1)
		return
	if _has_arg("--cb16-soul"):
		# Rejoue l'impact tardif d'une action du vrai invité après sa coupure.
		# Le callback de mort est celui du mini-boss normal et le jeton reste réservé.
		var absent_recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
		arena._spawn_biome_miniboss(host_hero().global_position + Vector2(70.0, 0.0))
		var delayed_target := arena.biome_miniboss
		check(is_instance_valid(delayed_target) and not absent_recipient.is_empty(),
			"C16 : vrai mini-boss et propriétaire réservé avant le dernier impact différé")
		if is_instance_valid(delayed_target):
			var delayed := DamageInfo.from_player(NetSync.GUEST_SLOT, delayed_target.health.hp + 500, &"cb16_retard", Vector2.ZERO)
			var accepted := delayed_target.receive_hit(delayed, guest_hero())
			await wait_s(0.16)
			var soul_receipt_id := "%s:%s:ame:%s" % [arena._coop_reward_expedition(), NetSync.GUEST_SLOT, BiomeLayout.FORET]
			var pending: Dictionary = net._coop_reward_outbox.get(absent_recipient, {})
			var saved_pending: Dictionary = SaveStore.read(net._coop_reward_path, "gains_coop_v4").get("pending", {}).get(absent_recipient, {})
			check(accepted and arena.biome_miniboss == null and not pending.has(soul_receipt_id) and not saved_pending.has(soul_receipt_id),
				"C16 : mort différée réelle ; pas d’âme mise en file pour le partenaire absent")
		_finish(0)
		return
	check(not arena.teleport_in_biome(BiomeLayout.FORET_ENTRY) and arena.hud.banner == TestArena.COOP_C1_EXIT_HINT,
		"C1 : commande voyage rapide refusée avec message")
	if not await _coop_c1_cross(BiomeLayout.FORET_BOSS):
		_finish(1)
		return
	check(is_instance_valid(arena.tier_boss), "C1 : vrai boss à l'arrivée, raccourci de test interdit pour les portes")
	if not is_instance_valid(arena.tier_boss):
		_finish(1)
		return
	arena.award(NetSync.GUEST_SLOT, guest_hero().data.hero_id, 57, 13, 9, {&"kills": 1})
	var host_gold := arena.coop_gold_view(NetSync.HOST_SLOT).x
	arena._route_corruption_target = true  # fixture d'un nettoyage qui verse le crédit d'or normal
	arena._credit_route_corruption()
	arena._route_corruption_target = false
	var host_delta := arena.coop_gold_view(NetSync.HOST_SLOT).x - host_gold
	var gold_saved: Dictionary = SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise").get("run", {})
	check(host_delta in [2, 3] and BiomeRoomState.valid_coop_economy(gold_saved)
		and BiomeRoomState.coop_gold(gold_saved, NetSync.HOST_SLOT) == host_gold + host_delta
		and BiomeRoomState.coop_gold(gold_saved, NetSync.GUEST_SLOT) == gold,
		"C1 : au nettoyage, part hôte normale et aucun or invité, également dans le seuil")
	arena.tier_boss._die()
	await wait_s(0.25)
	var guest_offers := _coop_room_offers().keys().filter(func(key: String) -> bool:
		return key.begins_with("[%d," % NetSync.GUEST_SLOT))
	check(guest_offers.is_empty() and arena.coop_gold_view(NetSync.GUEST_SLOT).x == gold
		and arena._coop_sector_profile_rewards.is_empty(),
		"C1 : aucun nouveau piédestal, or ou XP pour l’invité absent")
	if _has_arg("--cb16-exit"):
		# Fixture dédiée : le dernier passage interne C1 est un témoin séparé.
		# Charger le vrai secteur de sortie, sans simuler la porte de retour ni son action.
		arena.load_sector(BiomeLayout.FORET_EXIT, String(BiomeLayout.FORET_BOSS))
		await get_tree().physics_frame
		check(arena.encounter == BiomeLayout.FORET_EXIT, "CB16 : fixture de préparation, vraie salle de sortie chargée après le boss")
		if arena.encounter != BiomeLayout.FORET_EXIT:
			_finish(1)
			return
	elif not await _coop_c1_cross(BiomeLayout.FORET_EXIT):
		_finish(1)
		return
	var locked_visit := arena.sector_version
	check(not arena.travel_world_map(BiomeLayout.PUITS) and arena.hud.banner == TestArena.COOP_C1_EXIT_HINT,
		"C1 : demande de changement de biome refusée avec message")
	var exit_gate := arena.gate_by_id(&"retour_refuge")
	if not is_instance_valid(exit_gate):
		for candidate: SectorGate in arena.gates:
			if candidate.data.get("to") == SectorDefs.START:
				exit_gate = candidate
				break
	check(is_instance_valid(exit_gate) and exit_gate.is_open, "C1 : porte physique de sortie présente et ouverte")
	if is_instance_valid(exit_gate):
		_coop_host_door(exit_gate.id())
		var at_exit := await wait_until(func() -> bool: return exit_gate.contains(host_hero()), 15.0)
		await wait_s(SectorGate.HOLD_TIME + 0.3)
		check(at_exit and arena.sector_version == locked_visit and exit_gate.hold == 0.0
			and arena.gate_hint.begins_with(TestArena.COOP_C1_EXIT_HINT),
			"C1 : sortie physique refusée malgré maintien")
		_stop_coop_door_bot()
	if _has_arg("--cb16-exit"):
		if is_instance_valid(exit_gate):
			await _cb16_wallet_exit(exit_gate, reserved_token, gold, initial_xp)
		else:
			_finish(1)
		return
	if _has_arg("--c1-return"):
		net.test_grid_delay_ms = 2500
	var marker := _arg("--marker", "")
	if marker != "":
		var done := FileAccess.open(marker, FileAccess.WRITE)
		if done != null:
			done.store_line("C1:DEUX_SEUILS")
			done.close()
	if _has_arg("--c1-return"):
		var loading := await wait_until(func() -> bool:
			return net.guest_connected() and net._guest_gated(), 35.0)
		if loading:
			arena.award(NetSync.GUEST_SLOT, guest_hero().data.hero_id, 57, 13, 9, {&"kills": 1})
		check(loading and not arena._coop_c1_guest_absent() and arena._coop_c1_reward_excluded(NetSync.GUEST_SLOT)
			and arena.coop_gold_view(NetSync.GUEST_SLOT).x == gold and arena._coop_sector_profile_rewards.is_empty(),
			"C1 : invité reconnecté sans ACK carte : ni traversée solo ni nouveau gain")
		var reconnect := await wait_until(_coop_confirmed, 35.0)
		check(reconnect and net._guest_token == reserved_token, "C1 : même jeton et carte confirmée au retour")
		if reconnect:
			var view := await report_until(func(v: Dictionary) -> bool:
				var map: Dictionary = v.get("map", {})
				return v.get("enc") == BiomeLayout.FORET_EXIT and map.get("sv") == locked_visit)
			check(not view.is_empty() and view.get("coop_gold", Vector2i.ZERO).x == gold
				and view.get("xp", -1) == initial_xp and not guest_hero().absent,
				"C1 : revenu dans la salle actuelle, or conservé et aucun XP nouveau")
	else:
		await wait_s(1.0)
		check(not net.guest_connected() and arena.sector_version == locked_visit
			and arena.coop_gold_view(NetSync.GUEST_SLOT).x == gold,
			"C1 : sans retour, l'hôte reste à la dernière salle de son biome")
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _cb16_send_interact() -> void:
	var press := InputEventAction.new()
	press.action = &"interact"
	press.pressed = true
	Input.parse_input_event(press)
	Input.flush_buffered_events()
	var release := InputEventAction.new()
	release.action = &"interact"
	release.pressed = false
	Input.parse_input_event(release)
	Input.flush_buffered_events()
	await get_tree().physics_frame


func _cb16_wallet_exit(gate: SectorGate, token: String, gold: int, initial_xp: int) -> void:
	var visit := arena.sector_version
	var path := arena._cb16_exit_wallet_path(token)
	var absent_ms := net.cb16_guest_absent_ms()
	await _cb16_send_interact()
	check(absent_ms >= 0 and absent_ms < TestArena.CB16_EXIT_MIN_MS
		and arena.sector_version == visit and net._guest_token == token and not FileAccess.file_exists(path)
		and arena.gate_hint.contains("Continuer seul dans"),
		"CB16 : vrai appui avant l’échéance sans retour ni écriture (%d ms)" % absent_ms)
	var before_deadline := await wait_until(func() -> bool:
		return net.cb16_guest_absent_ms() >= TestArena.CB16_EXIT_MIN_MS - 1800, 130.0)
	var near_ms := net.cb16_guest_absent_ms()
	await _cb16_send_interact()
	check(before_deadline and near_ms < TestArena.CB16_EXIT_MIN_MS and arena.sector_version == visit,
		"CB16 : deuxième appui avant 120 s également refusé (%d ms)" % near_ms)
	var elapsed := await wait_until(func() -> bool: return arena._cb16_exit_gate_ready(gate), 8.0)
	var after_ms := net.cb16_guest_absent_ms()
	# La boucle de mesure tourne avant la mise à jour des invites de la même image.
	await get_tree().physics_frame
	check(elapsed and after_ms >= 120000 and arena.sector_version == visit and net._guest_token == token
		and not FileAccess.file_exists(path) and arena.gate_hint.contains("Continuer seul :"),
		"CB16 : à %d ms, choix visible après l’image suivante, visite/place/avoir inchangés sans appui" % after_ms)
	if not elapsed:
		_finish(1)
		return
	gate.is_open = false
	await _cb16_send_interact()
	check(arena.sector_version == visit, "CB16 : porte fermée, même après l'échéance")
	gate.is_open = true
	var tmp := ProjectSettings.globalize_path(path + ".tmp")
	var blocked := DirAccess.make_dir_absolute(tmp) == OK
	await _cb16_send_interact()
	check(blocked and arena.sector_version == visit and net._guest_token == token
		and arena.coop_gold_view(NetSync.GUEST_SLOT).x == gold and arena.hud.banner.contains("place reste réservée"),
		"CB16 : I/O refusée, l'ancien jeton et le solde restent réservés")
	if blocked:
		DirAccess.remove_absolute(tmp)
	await _cb16_send_interact()
	var record := arena._cb16_read_wallet(token)
	var held: bool = record.get("holds", {}).values().any(func(row: Dictionary) -> bool: return row["gold"] == gold)
	var archived_hash := FileAccess.get_sha256(path)
	check(held and not archived_hash.is_empty() and arena.encounter == SectorDefs.START
		and arena.sector_version == visit + 1 and net._guest_token.is_empty() and guest_hero() == null,
		"CB16 : vrai choix → Refuge, ancien avoir relu, place libre (%d or)" % gold)
	var marker := _arg("--marker", "")
	if marker != "":
		var done := FileAccess.open(marker, FileAccess.WRITE)
		if done != null:
			done.store_line("%d %d %s" % [gold, initial_xp, archived_hash])
			done.close()
	var new_ready := await wait_until(_coop_confirmed, 25.0)
	var new_wallet := await report()
	check(new_ready and net._guest_token != token and new_wallet.get("enc") == SectorDefs.START
		and new_wallet.get("cb16_preserved_gold", -9) == -1 and new_wallet.get("coop_gold") == Vector2i.ZERO
		and not str(new_wallet.get("coop_gold_text", "")).contains("Or conservé"),
		"CB16 : autre jeton accepté au Refuge, solde d’expédition zéro et pas d’avoir de l’ancien")
	var code := 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _cb16_wallet_restart() -> void:
	var ready := await wait_until(_coop_confirmed, 25.0)
	var wallet_gold := int(_arg("--cb16-gold", "-1"))
	var profile_xp := int(_arg("--cb16-xp", "-1"))
	var wallet_hash := _arg("--cb16-wallet-hash", "")
	var view := await report_until(func(v: Dictionary) -> bool:
		return v.get("cb16_preserved_gold", -1) == wallet_gold and str(v.get("coop_gold_text", "")).contains("non dépensable ici"))
	var old_path := arena._cb16_exit_wallet_path(net._guest_token)
	check(ready and wallet_gold > 0 and not wallet_hash.is_empty() and FileAccess.get_sha256(old_path) == wallet_hash
		and not view.is_empty() and view.get("enc") == SectorDefs.START and view.get("coop_gold") == Vector2i.ZERO
		and view.get("xp", -2) == profile_xp,
		"CB16 : nouvel hôte lancé → ancien jeton retrouve %d or au Refuge, fichier inchangé et XP du même profil préservés" % wallet_gold)
	var code := 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _coop_c1_cross(target: StringName) -> bool:
	var visit: int = arena.sector_version
	_coop_host_door(target)
	var moved := await wait_until(func() -> bool: return arena.sector_version != visit, 25.0)
	_stop_coop_door_bot()
	var path := SaveStore.recovery_path(arena.save_dir)
	var checkpoint := SaveStore.read(path, "reprise")
	var exact: bool = moved and arena.encounter == target and arena.sector_version == visit + 1 \
		and checkpoint.get("sector") == target and int(checkpoint.get("sector_version", -1)) == visit + 1
	check(exact, "C1 : porte interne %s réellement franchie, seuil écrit" % target)
	return exact


func _host_coop_biomes_lot2() -> void:
	arena.world.world_seed = 12345
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready, "Portes V4 : les deux places sont actives au Refuge")
	var forest_entered := false
	if ready:
		forest_entered = await _coop_cross(&"exit_c", BiomeLayout.FORET_ENTRY, "arrival")
	if forest_entered:
		var delayed: bool = _has_arg("--portes-critiques")
		var crossed: bool
		if delayed:
			crossed = await _coop_delayed_entry()
		else:
			crossed = await _coop_cross(BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_ROOTS, String(BiomeLayout.FORET_ENTRY))
		if crossed:
			if delayed:
				await _coop_split_and_revive()
			else:
				await _coop_gallery_round_trip()
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _coop_delayed_entry() -> bool:
	var visit: int = arena.sector_version
	var door := arena.gate_by_id(BiomeLayout.FORET_ROOTS)
	_coop_host_door(BiomeLayout.FORET_ROOTS)
	var waiting := await wait_until(func() -> bool: return door.contains(host_hero()), 12.0)
	await wait_s(SectorGate.HOLD_TIME + 0.4)
	var held: bool = waiting and arena.sector_version == visit and door.contains(host_hero()) \
		and not door.contains(guest_hero()) and door.hold == 0.0
	check(held, "Portes V4 : un héros arrivé seul attend au-delà de la durée du maintien")
	if not held:
		_stop_coop_door_bot()
		return false
	_coop_guest_door(BiomeLayout.FORET_ROOTS)
	return await _coop_wait_crossing(BiomeLayout.FORET_ROOTS, String(BiomeLayout.FORET_ENTRY), visit)


func _coop_split_and_revive() -> void:
	var visit: int = arena.sector_version
	var west := arena.gate_by_id(BiomeLayout.FORET_ENTRY)
	var east := arena.gate_by_id(BiomeLayout.FORET_PASSAGE)
	_coop_host_door(BiomeLayout.FORET_ENTRY)
	_coop_guest_door(BiomeLayout.FORET_PASSAGE)
	var split := await wait_until(func() -> bool:
		return arena.sector_version == visit and west.contains(host_hero()) and east.contains(guest_hero()), 15.0)
	await wait_s(SectorGate.HOLD_TIME + 0.4)
	var held: bool = split and arena.sector_version == visit and west.contains(host_hero()) and east.contains(guest_hero()) \
		and west.hold == 0.0 and east.hold == 0.0
	check(held, "Portes V4 : deux portes visées simultanément, aucun départ")
	if not held:
		_stop_coop_door_bot()
		return
	_coop_host_door(BiomeLayout.FORET_PASSAGE)
	var together := await wait_until(func() -> bool:
		return arena.sector_version == visit and east.contains(host_hero()) and east.contains(guest_hero()) and \
			host_hero().global_position.distance_to(guest_hero().global_position) <= Hero.REVIVE_RANGE and \
			host_hero().is_on_floor() and guest_hero().is_on_floor(), 15.0)
	check(together and arena.sector_version == visit, "Portes V4 : les héros ont rejoint la même porte avant le départ")
	if not together or arena.sector_version != visit:
		return
	_stop_coop_door_bot()
	_coop_guest_door(&"")
	host_hero().receive_hit(DamageInfo.make(500, &"test_portes"), null)
	await wait_s(SectorGate.HOLD_TIME + 0.4)
	var down := await report_until(func(v: Dictionary) -> bool:
		var slots: Dictionary = v.get("heroes", {})
		var host: Dictionary = slots.get(NetSync.HOST_SLOT, {})
		return host.get("s", -1) == Hero.State.DEAD, 2.0)
	check(arena.sector_version == visit and east.hold == 0.0 and host_hero().is_dead() and not down.is_empty(),
		"Portes V4 : le héros à terre interdit le passage, même dans l'ouverture")
	client_intent({"interact_held": true})
	var revived := await wait_until(func() -> bool: return not host_hero().is_dead(), Hero.REVIVE_TIME + 2.0)
	client_intent({"interact_held": false})
	check(revived and host_hero().health.hp == ceili(host_hero().health.max_hp * Hero.REVIVE_HP_RATIO),
		"Portes V4 : l'invité relève l'hôte par la commande réseau ordinaire")
	if revived:
		await _coop_wait_crossing(BiomeLayout.FORET_PASSAGE, String(BiomeLayout.FORET_ROOTS), visit)


func _coop_gallery_round_trip() -> void:
	# La salle de bifurcation est paisible. Deux offres déterministes isolent leur retour de leur tirage.
	host_hero().health.hp = 63
	guest_hero().health.hp = 47
	host_hero().ultimate_charge = 31.0
	guest_hero().ultimate_charge = 42.0
	arena.run["corruption"] = 15
	var anchor: Vector2 = host_hero().global_position
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		arena._add_reward(slot, {"kind": &"bonus", "id": RelicStats.ALL[0]["id"]}, anchor + Vector2(16.0 * slot, 0.0))
	var offers := _coop_room_offers()
	check(offers.size() == 2, "Portes V4 : deux offres distinctes créées pour le test")
	var outward := await _coop_cross(BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_PASSAGE, String(BiomeLayout.FORET_ROOTS))
	if not outward:
		return
	check(_coop_room_offers().is_empty() and host_hero().health.hp == 63 and guest_hero().health.hp == 47,
		"Portes V4 : la galerie conserve les PV et les offres restent dans leur salle")
	var returned := await _coop_cross(BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_ROOTS, String(BiomeLayout.FORET_PASSAGE))
	if not returned:
		return
	var view := await report_until(func(v: Dictionary) -> bool:
		var snapshot_run: Dictionary = v.get("run", {})
		return v.get("room_offers", {}) == offers and snapshot_run.get("corruption", -1) == 15)
	var slots: Dictionary = view.get("heroes", {})
	var host: Dictionary = slots.get(NetSync.HOST_SLOT, {})
	var guest: Dictionary = slots.get(NetSync.GUEST_SLOT, {})
	var host_ultimate: Dictionary = host.get("ult", {})
	var guest_ultimate: Dictionary = guest.get("ult", {})
	check(_coop_room_offers() == offers and not view.is_empty(),
		"Portes V4 : mêmes offres, places et positions au retour sur les deux pairs")
	check(host.get("hp", -1) == 63 and guest.get("hp", -1) == 47 \
		and host_ultimate.get("charge", -1.0) == 31.0 and guest_ultimate.get("charge", -1.0) == 42.0 \
		and host_hero().health.hp == 63 and guest_hero().health.hp == 47 \
		and arena.run.get("corruption", -1) == 15,
		"Portes V4 : PV, charges d'ultime et corruption conservés au retour")


## Le scénario injecte les commandes obsolètes et interdites sur le flux du jeu.
## Les demandes autorisées passent par les boutons de la pause de l'invité.
@rpc("authority", "call_remote", "reliable")
func c_coop_travel(world_travel: bool, destination: StringName, visit: int, from_map: bool,
		replay: bool = false) -> void:
	if replay:
		var request := {"travel": {"world": world_travel, "destination": String(destination),
			"visit": visit, "id": net._travel_request_id}}
		net._emit(func() -> void: net._rpc_guest_progress.rpc_id(1, request), false)
	elif not from_map:
		net.request_coop_travel(world_travel, destination, visit)
	elif visit == arena.coop_travel_visit() and not arena._client_loading:
		if not arena.pause_menu.visible:
			arena.toggle_pause()
		if world_travel:
			arena.pause_menu._show_world_map()
			arena.pause_menu._on_world_destination(destination)
		else:
			arena.pause_menu._show_biome_map()
			arena.pause_menu._on_teleport()


@rpc("authority", "call_remote", "reliable")
func c_coop_travel_plan_fault(enabled: bool) -> void:
	arena.test_coop_plan_difference = enabled


@rpc("authority", "call_remote", "reliable")
func c_hold_organica_travel_reply() -> void:
	arena.test_hold_organica_travel_reply = true


@rpc("authority", "call_remote", "reliable")
func c_coop_travel_walk(foot: Vector2, visit: int) -> void:
	if arena._client_loading or arena.coop_travel_visit() != visit or not is_instance_valid(arena.local_hero()):
		return
	net.use_device_input = false
	_stop_coop_door_bot()
	_coop_door_visit = visit
	_coop_door_bot = _coop_refuge_bot(arena.local_hero(), &"", net.local_intent)
	_coop_door_bot.set_plan([foot], &"")


func _host_coop_biomes_lot3() -> void:
	var mode: String = _arg("--travel-case", "secret")
	arena.world.world_seed = 12345
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready, "Voyages V4 : les deux places ont vérifié le Refuge")
	if ready:
		match mode:
			"secret", "critical":
				if await _coop_cross(&"exit_b", BiomeLayout.CRETES_ENTRY, "arrival"):
					await _coop_world_travel_case(mode == "critical")
			"puits":
				if await _coop_cross(&"exit_a", BiomeLayout.ENTRY, "arrival"):
					await _coop_station_round_trip(false)
			"foret", "foret_combat":
				if await _coop_cross(&"exit_c", BiomeLayout.FORET_ENTRY, "arrival"):
					await _coop_station_round_trip(true, mode == "foret_combat")
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


## Isole la validation des voyages du temps passé à parcourir les salles intermédiaires.
## Les portes suivent le maintien normal et les victoires passent par les dégâts et signaux du jeu.
func _coop_travel_fixture_door(gate_id: StringName) -> bool:
	# Sous forte latence, la porte s'ouvre parfois quelques images après la dernière victoire.
	await wait_until(func() -> bool:
		var waiting := arena.gate_by_id(gate_id)
		return is_instance_valid(waiting) and waiting.is_open and waiting.visible, 5.0)
	var gate := arena.gate_by_id(gate_id)
	if not is_instance_valid(gate) or not gate.is_open or not gate.visible:
		check(false, "Voyages V4 : porte ouverte %s" % gate_id)
		_print_closed_gate(gate)
		return false
	var visit: int = arena.sector_version
	var destination: StringName = gate.data["to"]
	var entry: String = gate.data["entry"]
	_coop_travel_place(RunGraph.gate_foot(gate.data))
	var intent := host_hero().intent
	var was_held := intent.interact_held
	if arena.in_organica_rooms():
		intent.interact_held = true
	arena._process_gates(SectorGate.HOLD_TIME)
	intent.interact_held = was_held
	return await _coop_wait_crossing(destination, entry, visit)


## H-17 : échec rare sous latence. Note l'état de la salle pour trouver la cause au prochain échec.
func _print_closed_gate(gate: SectorGate) -> void:
	var alive: Array[String] = []
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is Enemy and not (node as Enemy).health.is_dead():
			alive.append("%s %s" % [node.get_class(), node.name])
	print("NET diag porte : existe=%s ouverte=%s visible=%s restants=%d résolue=%s rencontre=%s vivants=%s" % [
		is_instance_valid(gate), is_instance_valid(gate) and gate.is_open, is_instance_valid(gate) and gate.visible,
		arena._remaining, arena._resolved, arena.encounter, alive])


func _coop_travel_place(foot: Vector2) -> void:
	for hero: Hero in [host_hero(), guest_hero()]:
		hero.global_position = foot
		hero.velocity = Vector2.ZERO


func _coop_match_travel_maps() -> bool:
	var maps := arena.coop_maps()
	var visit: int = arena.sector_version
	var view := await report_until(func(v: Dictionary) -> bool:
		var map_view_data: Dictionary = v.get("map", {})
		return map_view_data.get("sv", -1) == visit and v.get("travel_maps", {}) == maps)
	check(not view.is_empty(), "Voyages V4 : cartes, repères et destinations identiques dans la visite %d" % visit)
	return not view.is_empty()


func _souverain_art_view(boss: BossCretes) -> Dictionary:
	var id: StringName = boss.art_id()
	var anim: StringName = boss.art_anim()
	return {"pose": anim, "cell": SpriteArt.frame_source(id, anim, boss.art_time(anim)),
		"facing": boss.facing, "zones": boss.telegraph_rects(),
		"ember": boss._ember_warning if boss.current == boss.trail else Rect2(),
		"landing": boss.splash_rect() if boss.current == boss.leap else Rect2()}


## Fige chaque instant du coup assez longtemps pour l'observer après le relais réseau.
func _coop_souverain_art(boss: BossCretes) -> void:
	boss.set_physics_process(false)
	var feet: Vector2 = boss.global_position
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var hero: Hero = arena.hero_for_slot(slot)
		var offset: float = -72.0 if slot == NetSync.HOST_SLOT else 62.0
		hero.global_position = Vector2(feet.x + offset, boss.surface_below(feet + Vector2(offset, -24)))
		hero.velocity = Vector2.ZERO
	boss._phase_pose_until = 0.0
	boss._leap_to = guest_hero().global_position
	boss._trail_from = feet.x
	boss._trail_to = boss._trail_end(-1)
	boss._ember_warning = boss._ember_rect(boss._trail_to)
	boss._lance_zone = boss._lance_rect_at(1, boss._lance_reach(1, 0.0))
	for spec: AttackSpec in [boss.leap, boss.lance, boss.trail]:
		boss.current = spec
		boss.facing = -1 if spec == boss.trail else 1
		for pose_phase: Enemy.Phase in [Enemy.Phase.WINDUP, Enemy.Phase.ACTIVE, Enemy.Phase.RECOVERY]:
			boss.phase = pose_phase
			boss.phase_time = spec.active * 0.6
			boss._land_pose_cutoff = boss.phase_time - BossCretes.LAND_POSE_TIME
			var expected: Dictionary = _souverain_art_view(boss)
			var received := await report_until(func(view: Dictionary) -> bool:
				var art: Dictionary = view.get("souverain_art", {})
				return art.get("pose", &"") == expected["pose"])
			check(received.get("souverain_art", {}) == expected,
				"Souverain en duo : image, sens et zones reçus (%s)" % expected["pose"])
	boss.current = null
	boss.phase = Enemy.Phase.IDLE
	boss.set_physics_process(true)


func _coop_world_travel_case(critical: bool) -> void:
	var world_state := arena.world_map_context()
	check(not WorldGraph.has_secret_victory(world_state, WorldGraph.CRETES_SECRET_BOSS),
		"Carte du monde V4 : liaison secrète masquée au départ")
	if not await _coop_match_travel_maps():
		return
	if not await _coop_travel_fixture_door(BiomeLayout.CRETES_RAMPARTS):
		return
	if not await _coop_travel_fixture_door(BiomeLayout.CRETES_CAVE):
		return
	var guardian: Enemy
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is Enemy:
			guardian = node as Enemy
			break
	check(is_instance_valid(guardian), "Carte du monde V4 : le gardien secret est présent dans la cave")
	if not is_instance_valid(guardian):
		return
	guardian.receive_hit(DamageInfo.make(10000, &"test_voyage"), null)
	world_state = arena.world_map_context()
	check(WorldGraph.has_secret_victory(world_state, WorldGraph.CRETES_SECRET_BOSS)
		and not arena.can_travel_world_map(BiomeLayout.PUITS), "Carte du monde V4 : liaison révélée, départ encore fermé")
	if not await _coop_match_travel_maps():
		return
	for door: StringName in [BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS]:
		if not await _coop_travel_fixture_door(door):
			return
	var visit: int = arena.sector_version
	if critical:
		await _coop_expect_travel_refusal(true, BiomeLayout.PUITS, visit, "combat")
	check(is_instance_valid(arena.tier_boss), "Carte du monde V4 : le Souverain est présent")
	if not is_instance_valid(arena.tier_boss):
		return
	if critical and arena.tier_boss is BossCretes:
		await _coop_souverain_art(arena.tier_boss as BossCretes)
	arena.tier_boss.receive_hit(DamageInfo.make(10000, &"test_voyage"), null)
	check(not arena.can_travel_world_map(BiomeLayout.PUITS), "Carte du monde V4 : victoire acquise, départ à la sortie")
	if not await _coop_travel_fixture_door(BiomeLayout.CRETES_EXIT):
		return
	visit = arena.sector_version
	_coop_travel_place(arena._coop_travel_marker(arena.sector_def(), true))
	check(arena.can_travel_world_map(BiomeLayout.PUITS) and arena.can_travel_world_map(BiomeLayout.FORET),
		"Carte du monde V4 : la route secrète et la route normale sont ouvertes après le Souverain")
	if not await _coop_match_travel_maps():
		return
	if critical:
		await _coop_expect_travel_refusal(true, WorldGraph.FINAL_ID, visit, "verrouillée")
		await _coop_expect_travel_refusal(true, BiomeLayout.PUITS, visit - 1, "expiré")
		c_coop_travel_plan_fault.rpc_id(net._guest_peer, true)
		c_coop_travel.rpc_id(net._guest_peer, true, BiomeLayout.PUITS, visit, true)
		var failed_load := await report_until(func(v: Dictionary) -> bool:
			return v.get("enc", &"") == BiomeLayout.CRETES_EXIT and v.get("travel_pause", false) and \
				String(v.get("banner", "")).contains("Chargement impossible"))
		check(not failed_load.is_empty() and arena.sector_version == visit and arena._coop_travel_pending.is_empty(),
			"Carte du monde V4 : un plan divergent annule le chargement chez les deux pairs")
		c_coop_travel_plan_fault.rpc_id(net._guest_peer, false)

		# L'invité envoie l'autre route pendant la préparation de celle de l'hôte.
		var request_before: int = net._last_travel_request
		arena.toggle_pause()
		arena.pause_menu._show_world_map()
		arena.pause_menu._on_world_destination(BiomeLayout.PUITS)
		check(not arena._coop_travel_pending.is_empty() and not get_tree().paused,
			"Carte du monde V4 : l'hôte peut proposer sa liaison depuis la pause en ligne")
		c_coop_travel.rpc_id(net._guest_peer, true, BiomeLayout.FORET, visit, true)
		check(await wait_until(func() -> bool: return net._last_travel_request > request_before, 3.0),
			"Carte du monde V4 : la demande concurrente a bien atteint l'hôte")
	else:
		c_coop_travel.rpc_id(net._guest_peer, true, BiomeLayout.PUITS, visit, true)
	if not await _coop_verify_travel(BiomeLayout.ENTRY, "arrival", visit):
		return
	check(arena.run.get("completed_biomes", []) == [String(BiomeLayout.CRETES)],
		"Carte du monde V4 : les Crêtes sont inscrites une seule fois dans le trajet")
	if critical:
		var reply_before := arena._coop_travel_reply.duplicate()
		c_coop_travel.rpc_id(net._guest_peer, true, BiomeLayout.FORET, visit, false, true)
		await wait_s(0.6)
		check(arena.sector_version == visit + 1 and arena._coop_travel_reply == reply_before,
			"Carte du monde V4 : l'opposition et la répétition ne déclenchent qu'un voyage")
		await _coop_travel_disconnected()


func _coop_expect_travel_refusal(world_travel: bool, destination: StringName, visit: int, reason: String) -> void:
	var current: int = arena.sector_version
	var previous_id: int = net._last_travel_request
	c_coop_travel.rpc_id(net._guest_peer, world_travel, destination, visit, false)
	var view := await report_until(func(v: Dictionary) -> bool:
		var reply: Dictionary = v.get("travel_reply", {})
		return int(reply.get("id", 0)) > previous_id and String(reply.get("reason", "")).contains(reason))
	check(not view.is_empty() and arena.sector_version == current,
		"Voyages V4 : refus communiqué à l'invité (%s) dans la même visite" % reason)


func _coop_station_round_trip(forest: bool, test_combat: bool = false) -> void:
	var start_room: StringName = BiomeLayout.FORET_ENTRY if forest else BiomeLayout.ENTRY
	var other_room: StringName = BiomeLayout.FORET_GLADE if forest else BiomeLayout.RESERVE
	var doors: Array[StringName] = []
	doors.assign([BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_GLADE] if forest
		else [&"puits_passage", &"puits_detour"])
	for door: StringName in doors:
		if not await _coop_travel_fixture_door(door):
			return
	if forest:
		# Le bot rallie les racines depuis le seuil d’arrivée, sur les deux pairs.
		var foot := arena._coop_travel_marker(arena.sector_def(), false)
		_coop_door_bot = _coop_refuge_bot(host_hero(), &"")
		_coop_door_bot.set_plan([foot], &"")
		c_coop_travel_walk.rpc_id(net._guest_peer, foot, arena.sector_version)
		var together := await wait_until(func() -> bool:
			return host_hero().position.distance_to(foot) < 18.0 and \
				guest_hero().position.distance_to(foot) < 18.0, 10.0)
		_stop_coop_door_bot()
		_coop_guest_door(&"")
		check(together, "Voyage rapide V4 : les deux robots rejoignent la racine en arche")
		if not together:
			return
		check(is_instance_valid(arena.biome_miniboss), "Voyage rapide V4 : la Souche garde le repère")
		if not is_instance_valid(arena.biome_miniboss):
			return
		if test_combat:
			await _coop_expect_travel_refusal(false, start_room, arena.sector_version, "combat")
		if is_instance_valid(arena.biome_miniboss):
			arena.biome_miniboss.receive_hit(DamageInfo.make(10000, &"test_voyage"), null)
	var entry: String = "root_station" if forest else "arrival"
	for destination: StringName in [start_room, other_room]:
		var visit: int = arena.sector_version
		_coop_travel_place(arena._coop_travel_marker(arena.sector_def(), false))
		if not await _coop_match_travel_maps():
			return
		c_coop_travel.rpc_id(net._guest_peer, false, destination, visit, true)
		if not await _coop_verify_travel(destination, entry, visit):
			return


func _coop_verify_travel(destination: StringName, entry: String, visit: int) -> bool:
	if not await _coop_wait_crossing(destination, entry, visit):
		return false
	var view := await report_until(func(v: Dictionary) -> bool: return not v.get("travel_pause", true))
	var entries: Dictionary = arena.sector_def().get("entries", {})
	var foot: Vector2 = entries.get(entry, Vector2.INF)
	var safe: bool = not view.is_empty() and not arena.pause_menu.visible \
		and host_hero().position.distance_to(foot) < 4.0 and guest_hero().position.distance_to(foot) < 4.0
	for gate: SectorGate in arena.gates:
		safe = safe and not gate.contains(host_hero()) and not gate.contains(guest_hero()) and gate.hold == 0.0
	check(safe and arena.sector_version == visit + 1, "Voyages V4 : arrivée au repère prévu, hors portes, pause refermée")
	if not safe:
		return false
	return await _coop_match_travel_maps()


func _coop_travel_disconnected() -> void:
	# Active un trajet rapide plausible avant la coupure de la vraie connexion.
	var seen_rooms: Dictionary = arena.run.get("rooms_visited", {})
	seen_rooms[String(BiomeLayout.RESERVE)] = true
	var visit: int = arena.sector_version
	check(arena.biome_teleport_destination() == BiomeLayout.RESERVE,
		"Voyages V4 : le voyage rapide serait possible avec le partenaire")
	var peer: int = net._guest_peer
	c_quit.rpc_id(peer, 0)
	arena.teleport_in_biome(BiomeLayout.RESERVE)
	check(not arena._coop_travel_pending.is_empty(), "Voyages V4 : une préparation est active à la coupure")
	if not await wait_until(func() -> bool: return not net.guest_connected() and \
			arena._coop_travel_pending.is_empty(), 8.0):
		check(false, "Voyages V4 : l'hôte détecte la déconnexion et annule le chargement")
		return
	check(not arena.teleport_in_biome(BiomeLayout.RESERVE) and arena._coop_travel_pending.is_empty(),
		"Voyages V4 : voyage rapide refusé après déconnexion, sans nouvelle préparation")
	check(arena.sector_version == visit, "Voyages V4 : le refus du voyage rapide laisse la visite inchangée")
	check(arena.hud.banner.contains("partenaire est absent"), "Voyages V4 C1 : avis d’absence pour le voyage rapide")
	# Place ensuite l'hôte dans la situation d'une sortie gagnée pendant l'absence.
	arena.run["biome_boss_defeated"] = String(WorldGraph.biome(BiomeLayout.PUITS)["boss_id"])
	BiomeRoomState.edit(arena.run, BiomeLayout.BOSS)["cleared"] = true
	arena.load_sector(BiomeLayout.EXIT)
	host_hero().position = arena._coop_travel_marker(arena.sector_def(), true)
	visit = arena.sector_version
	check(arena.can_travel_world_map(BiomeLayout.FORET), "Voyages V4 : la route vers la Forêt est ouverte")
	check(not arena.travel_world_map(BiomeLayout.FORET) and arena._coop_travel_pending.is_empty(),
		"Voyages V4 : changement de biome refusé après déconnexion, sans nouvelle préparation")
	check(arena.sector_version == visit, "Voyages V4 : le refus du changement de biome laisse la visite inchangée")
	check(arena.hud.banner.contains("partenaire est absent"), "Voyages V4 C1 : avis d’absence pour le changement de biome")


func _coop_profile_gold() -> int:
	return int(arena.profile.progress.get("gold", 0)) if arena.profile != null else 0


func _host_coop_biomes_lot4() -> void:
	arena.world.world_seed = 12345
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready, "Or V4 : les deux places sont actives au Refuge")
	if ready:
		if await _coop_cross(&"exit_a", BiomeLayout.ENTRY, "arrival"):
			await _coop_gold_route()
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _coop_gold_route() -> void:
	var unmarked := _has_arg("--sans-cible")
	var initial_gold := _coop_profile_gold()
	var initial_view := await report()
	if not unmarked:
		_pin_gold_encounter(BiomeLayout.CACHOT, Vector2(320, 320))
	if not await _coop_cross(&"puits_passage", BiomeLayout.CACHOT, "arrival"):
		return
	if not await _clear_gold_encounter(not unmarked):
		return
	var host_view := Vector2i.ZERO if unmarked else Vector2i(3, 3)
	var guest_view := Vector2i.ZERO if unmarked else Vector2i(2, 2)
	if not await _match_coop_gold(host_view, guest_view):
		return
	if unmarked:
		check(not arena.run.has(BiomeRoomState.COOP_WALLET),
			"Or V4 : aucun reçu et aucune alternance sur une route sans cible")
		return

	var plan := BiomeLayout.coop_plan(arena._coop_plan_params())
	if plan.is_empty():
		check(false, "Or V4 : plan des Puits disponible")
		return
	var descent := BiomeLayout.coop_room_def(BiomeLayout.DESCENTE, plan)
	var posts: Array = descent.get("grunts", [])
	check(not posts.is_empty(), "Or V4 : la Descente possède un poste de rencontre")
	if posts.is_empty():
		return
	_pin_gold_encounter(BiomeLayout.DESCENTE, posts[0])
	if not await _coop_travel_fixture_door(&"puits_passage"):
		return
	if not await _clear_gold_encounter(true):
		return
	if not await _match_coop_gold(Vector2i(5, 2), Vector2i(5, 3)):
		return
	var second_view := await report()
	check(_coop_profile_gold() == initial_gold and not second_view.is_empty()
		and second_view.get("profile_gold", -1) == initial_view.get("profile_gold", -2),
		"Or V4 : les parts n’entrent dans aucun portefeuille permanent")

	var paid: Dictionary = arena.run.get(BiomeRoomState.COOP_WALLET, {}).duplicate(true)
	check(arena._credit_route_corruption() == Vector2i.ZERO and arena.run.get(BiomeRoomState.COOP_WALLET, {}) == paid,
		"Or V4 : un doublon ne modifie ni les soldes ni l’alternance")
	if not await _coop_travel_fixture_door(&"puits_retour"):
		return
	check(arena.encounter == BiomeLayout.CACHOT and arena._remaining == 0,
		"Or V4 : le Cachot reste nettoyé à la revisite")
	if not await _match_coop_gold(Vector2i(5, 3), Vector2i(5, 2)):
		return
	await _coop_take_guest_offer()
	if await _coop_travel_fixture_door(BiomeLayout.MERCHANT_GATE):
		await _coop_gold_shop()


func _pin_gold_encounter(sector: StringName, post: Vector2) -> void:
	var records: Dictionary = arena.run.get_or_add(TestArena.ROUTE_ENCOUNTERS, {})
	records[arena._biome_route_key(sector)] = {
		"grunts": [post + Vector2(16.0, 0.0)], "beasts": [{
			"kind": &"chauve_souris", "pos": post, "variant": Beast.Variant.GIVRE, "corruption_target": true,
		}], "horde": false,
	}


func _clear_gold_encounter(marked: bool, verify_remote: bool = true) -> bool:
	var target: Beast
	var enemies: Array[Enemy] = []
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is Enemy:
			enemies.append(node)
			if node is Beast and node.corruption_target:
				target = node
	var spawned := not enemies.is_empty() and is_instance_valid(target) == marked
	check(spawned, "Or V4 : rencontre réelle, cible attendue %s" % marked)
	if not spawned:
		return false
	if marked and verify_remote:
		var view := await report_until(func(v: Dictionary) -> bool:
			var beasts: Dictionary = v.get("corruption_beasts", {})
			return v.get("enc", &"") == arena.encounter and beasts.values().any(
				func(state: Array) -> bool: return state[2] == true))
		check(not view.is_empty(), "Or V4 : l’invité identifie la cible de corruption")
	if marked:
		var before := arena.coop_gold_view(NetSync.HOST_SLOT)
		target.receive_hit(DamageInfo.make(10000, &"test_or"), null)
		check(arena._remaining > 0 and arena.coop_gold_view(NetSync.HOST_SLOT) == before,
			"Or V4 : vaincre la cible seule ne verse rien")
	# Dégâts sans participant pour isoler les cinq pièces du bonus des gains ordinaires.
	for enemy: Enemy in enemies:
		if enemy.is_alive():
			enemy.receive_hit(DamageInfo.make(10000, &"test_or"), null)
	check(arena._remaining == 0 and arena._resolved, "Or V4 : le dernier ennemi déclenche le nettoyage complet")
	return arena._remaining == 0 and arena._resolved


func _match_coop_gold(host_view: Vector2i, guest_view: Vector2i) -> bool:
	var view := await report_until(func(v: Dictionary) -> bool:
		var label: String = v.get("coop_gold_text", "")
		return v.get("enc", &"") == arena.encounter and v.get("coop_gold", Vector2i(-1, -1)) == guest_view and \
			("Or d’expédition %d" % guest_view.x) in label and \
			(guest_view.y == 0 or ("Votre part du nettoyage +%d" % guest_view.y) in label))
	var matched: bool = not view.is_empty() and arena.coop_gold_view(NetSync.HOST_SLOT) == host_view
	check(matched, "Or V4 : hôte %d (+%d), invité %d (+%d) dans %s" % [
		host_view.x, host_view.y, guest_view.x, guest_view.y, arena.encounter])
	return matched


func _coop_take_guest_offer() -> void:
	var offer: RewardPedestal
	for node: Node in arena.actors.get_children():
		if is_instance_valid(node) and node is RewardPedestal and node.owner_slot == NetSync.GUEST_SLOT:
			offer = node
			break
	check(is_instance_valid(offer), "Offres V4 : l’offre de l’invité existe après la revisite")
	if not is_instance_valid(offer):
		return
	var before := _coop_room_offers()
	var host := host_hero()
	var guest := guest_hero()
	host.use_device_input = false
	host.global_position = offer.global_position
	host.velocity = Vector2.ZERO
	host.intent.interact_held = true
	await wait_s(RewardPedestal.TAKE_TIME + 0.2)
	host.intent.interact_held = false
	check(is_instance_valid(offer) and _coop_room_offers() == before,
		"Offres V4 : l’hôte ne peut pas prendre l’offre de l’invité")
	if not is_instance_valid(offer):
		return
	guest.global_position = offer.global_position
	guest.velocity = Vector2.ZERO
	client_intent({"interact_held": true})
	var taken := await wait_until(func() -> bool: return not is_instance_valid(offer), 5.0)
	client_intent({"interact_held": false})
	var after := _coop_room_offers()
	var view := await report_until(func(v: Dictionary) -> bool: return v.get("room_offers", {}) == after)
	check(taken and before.size() == after.size() + 1 and not view.is_empty(),
		"Offres V4 : l’invité prend son offre et les deux pairs voient la même disparition")


func _coop_gold_shop() -> void:
	var merchant := arena.biome_merchant
	check(is_instance_valid(merchant), "Or V4 : Cabre présent")
	if not is_instance_valid(merchant):
		return
	var host := host_hero()
	var guest := guest_hero()
	host.use_device_input = false
	_coop_travel_place(merchant.global_position)
	host.health.hp -= 20
	guest.health.hp -= 20
	var host_hp: int = host.health.hp
	var guest_hp: int = guest.health.hp
	# Provisionne seulement l’hôte. L’invité tient la vraie commande réseau devant le même soin.
	BiomeRoomState.add_coop_gold(arena.run, NetSync.HOST_SLOT, BiomeMerchant.PRICE)
	client_intent({"interact_held": true})
	var held := await wait_until(func() -> bool: return guest.intent.interact_held, 5.0)
	await wait_s(HealSource.USE_TIME + 0.3)
	check(held and guest.health.hp == guest_hp and arena.coop_gold_view(NetSync.HOST_SLOT).x == BiomeMerchant.PRICE + 5
		and arena.coop_gold_view(NetSync.GUEST_SLOT).x == 5,
		"Or V4 : l’invité sans fonds ne peut pas dépenser l’or de l’hôte")
	client_intent({"interact_held": false})
	check(await wait_until(func() -> bool: return not guest.intent.interact_held, 5.0),
		"Or V4 : relâchement de l’invité appliqué")
	host.intent.interact_held = true
	var host_bought := await wait_until(func() -> bool: return host.health.hp > host_hp, 5.0)
	host.intent.interact_held = false
	check(host_bought and guest.health.hp == guest_hp and arena.coop_gold_view(NetSync.HOST_SLOT).x == 5,
		"Or V4 : l’hôte dépense uniquement son solde")
	BiomeRoomState.add_coop_gold(arena.run, NetSync.GUEST_SLOT, BiomeMerchant.PRICE)
	client_intent({"interact_held": true})
	var guest_bought := await wait_until(func() -> bool: return guest.health.hp > guest_hp, 5.0)
	client_intent({"interact_held": false})
	var view := await report_until(func(v: Dictionary) -> bool: return v.get("shop_sold", false) == true)
	check(guest_bought and not view.is_empty(), "Or V4 : l’invité achète son propre soin et voit son stock épuisé")
	await _match_coop_gold(Vector2i(5, 0), Vector2i(5, 0))


@rpc("authority", "call_remote", "reliable")
func c_lot5_crash() -> void:
	if scenario == "coop_biomes_lot5_client" and net.test_hold_coop_reward_ack:
		print("NET lot 5 : profil écrit, coupure avant confirmation")
		OS.kill(OS.get_process_id())


func _lot5_disk_profile() -> Dictionary:
	var saved := SaveStore.read(arena.profile_path, PlayerProfile.KIND)
	if saved.is_empty():
		return {}
	var reread := PlayerProfile.from_dict(saved)
	var reaper := ProgressBook.hero(reread.progress, &"faucheuse")
	return {"xp": reaper.get("xp", 0), "receipts": reread.coop_receipts,
		"kills": reaper.get("stats", {}).get(&"kills", 0)}


func _lot5_unlock_reaper() -> void:
	var quest := ReaperQuest.new()
	for biome: StringName in ReaperQuest.MINIBOSS_BY_BIOME:
		quest.record_miniboss(biome, ReaperQuest.MINIBOSS_BY_BIOME.get(biome, &""))
	quest.record_secret_boss()
	arena.profile.reaper_quest = quest.to_dict()


func _host_coop_biomes_lot5() -> void:
	arena.world.world_seed = 12345
	_lot5_unlock_reaper()
	host_hero().swap_data(TestArena.FAUCHEUSE)
	check(arena.profile.save(arena.profile_path), "Gains V4 : profil hôte isolé créé")
	if await wait_until(_coop_confirmed, 20.0):
		var both_reapers: bool = host_hero().data.hero_id == &"faucheuse" and guest_hero().data.hero_id == &"faucheuse"
		check(both_reapers, "Gains V4 : deux places jouent la Faucheuse")
		if both_reapers and await _coop_cross(&"exit_a", BiomeLayout.ENTRY, "arrival"):
			_pin_gold_encounter(BiomeLayout.CACHOT, Vector2(320, 320))
			if await _coop_cross(&"puits_passage", BiomeLayout.CACHOT, "arrival"):
				await _lot5_play_rewards()
	else:
		check(false, "Gains V4 : invité connecté et chargé")
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _lot5_play_rewards() -> void:
	var marked: Beast
	var other: Grunt
	for node: Node in arena.actors.get_children():
		if not is_instance_valid(node):
			continue
		if node is Beast and node.corruption_target:
			marked = node
		elif node is Grunt:
			other = node
	var spawned: bool = is_instance_valid(marked) and is_instance_valid(other)
	check(spawned, "Gains V4 : une cible corrompue et un fantassin")
	if not spawned:
		return
	# Immobilise les cibles au poste pour exercer les coups via les commandes normales.
	marked.set_physics_process(false)
	other.set_physics_process(false)
	var post: Vector2 = marked.get_meta(TestArena.ROOM_POST, marked.global_position)
	marked.global_position = post
	# Deux postes fixes et hors de portée l'un de l'autre. Le fantassin reste à l'est du pilier.
	# H-17 : à +130, l'attaquant se tenait à x = 474, dans la porte de l'autel (x 450 à 490) :
	# les deux joueurs y restaient plus de 0,6 s et partaient dans la salle de l'autel (diag du 08/12).
	other.global_position = post + Vector2(90, 0)
	await get_tree().physics_frame
	var host_gauge := host_hero().kit.soul_gauge()
	var guest_gauge := guest_hero().kit.soul_gauge()
	for h: Hero in [host_hero(), guest_hero()]:
		h.health.grant_invulnerability(30.0)
	var marked_xp: int = roundi(TestArena.kill_threat(marked) * ProgressDefs.XP_PER_THREAT)
	var other_xp: int = roundi(TestArena.kill_threat(other) * ProgressDefs.XP_PER_THREAT)
	var marked_soul: float = SoulGauge.kill_gain(marked)
	var other_soul: float = SoulGauge.kill_gain(other)
	if not await _lot5_strike(marked, NetSync.GUEST_SLOT, false):
		return
	if not await _lot5_strike(marked, NetSync.HOST_SLOT, true):
		return
	arena._award_kill(marked)  # même notification rejouée
	check(is_equal_approx(host_gauge.value, marked_soul) and is_zero_approx(guest_gauge.value),
		"Gains V4 : âme de la créature corrompue au dernier coup seulement, même en cas de doublon")
	if not await _lot5_strike(other, NetSync.HOST_SLOT, false, -1):
		return
	# Vieillit le vrai impact à l'horloge de la cible immobilisée.
	other._clock += 10.1
	if not await _lot5_strike(other, NetSync.GUEST_SLOT, true, -1):
		return
	check(is_equal_approx(host_gauge.value, marked_soul) and is_equal_approx(guest_gauge.value, other_soul),
		"Gains V4 : l'invité reçoit l'âme de son propre dernier coup")
	var before := await report()
	check(_lot5_disk_profile().get("xp", -1) == 0 and before.get("profil_disque", {}).get("xp", -1) == 0,
		"Gains V4 : les profils attendent le seuil suivant")
	if not await _coop_travel_fixture_door(BiomeLayout.MERCHANT_GATE):
		return
	var ready := await report_until(func(v: Dictionary) -> bool:
		return v.get("profil_disque", {}).get("xp", -1) == marked_xp + other_xp)
	var local := _lot5_disk_profile()
	var guest: Dictionary = ready.get("profil_disque", {})
	check(local.get("xp", -1) == marked_xp and local.get("kills", -1) == 1
		and guest.get("kills", -1) == 2,
		"Gains V4 : aide récente créditée, aide de plus de dix secondes écartée, profils distincts")
	if guest.is_empty():
		return
	var recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
	if not _has_arg("--coupure-recu"):
		check(await wait_until(func() -> bool: return net._coop_pending_batch(recipient).is_empty(), 8.0),
			"Gains V4 : réception confirmée, file de l’hôte vidée")
		return
	check(not net._coop_pending_batch(recipient).is_empty(), "Gains V4 : gains conservés sans confirmation")
	var disconnected := [false]
	net.guest_left.connect(func(_slot: int) -> void: disconnected[0] = true, CONNECT_ONE_SHOT)
	c_lot5_crash.rpc_id(net._guest_peer)
	var cut := await wait_until(func() -> bool: return disconnected[0], 15.0)
	check(cut, "Gains V4 : coupure avant confirmation observée")
	if not cut or not await wait_until(_coop_confirmed, 20.0):
		check(false, "Gains V4 : invité redémarré et reconnecté")
		return
	var replay := await report_until(func(v: Dictionary) -> bool: return v.get("gains_recus", 0) > 0)
	var acked := await wait_until(func() -> bool: return net._coop_pending_batch(recipient).is_empty(), 8.0)
	check(acked and replay.get("profil_disque", {}) == guest and _lot5_disk_profile() == local,
		"Gains V4 : renvoi confirmé après redémarrage, deux profils relus à l'identique")


func _lot5_strike(target: Enemy, slot: int, lethal: bool, facing: int = 1) -> bool:
	var h := arena.hero_for_slot(slot)
	h.use_device_input = false
	var ready := await wait_until(func() -> bool: return h.state == Hero.State.NORMAL, 3.0)
	if not ready or not is_instance_valid(target) or not target.is_alive():
		check(false, "Gains V4 : attaquant J%d disponible et cible vivante avant la frappe" % slot)
		return false
	h.global_position = target.global_position - Vector2(24 * facing, 0)
	h.velocity = Vector2.ZERO
	h.facing = facing
	if lethal:
		target.health.hp = 1
	var before: int = target.health.hp
	if slot == NetSync.HOST_SLOT:
		h.intent.attack_pressed = true
	else:
		client_intent({"attack_pressed": true})
	var hit := await wait_until(func() -> bool:
		return is_instance_valid(target) and target.health.hp < before and target.last_hero_hit_slot == slot, 3.0)
	if is_instance_valid(target) and (not hit or target.is_alive() == lethal):
		print("NET frappe J%d : PV %d → %d, dernier coup J%d, attaquant=%s, cible=%s" %
			[slot, before, target.health.hp, target.last_hero_hit_slot, h.global_position, target.global_position])
	check(hit and target.is_alive() != lethal, "Gains V4 : frappe J%d, létale %s" % [slot, lethal])
	await wait_s(0.35)
	return hit and is_instance_valid(target) and target.is_alive() != lethal


@rpc("authority", "call_remote", "reliable")
func c_lot6_cut() -> void:
	if scenario == "relay_client" and _has_arg("--couper-au-seuil"):
		print("NET lot 6 : invité coupé au seuil")
		OS.kill(OS.get_process_id())


func _host_coop_biomes_lot6() -> void:
	if scenario == "coop_biomes_lot6_reprise":
		await _lot6_resume()
	else:
		await _lot6_enter()
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _lot6_enter() -> void:
	arena.world.world_seed = 12345
	# Le monde normal reste celui du Refuge et doit porter la même graine que le seuil de test.
	var world_path := SaveStore.world_path(arena.save_dir)
	var saved_world := SaveStore.read(world_path, "monde")
	if not saved_world.is_empty():
		saved_world["world"]["world_seed"] = arena.world.world_seed
	var seeded := not saved_world.is_empty() and SaveStore.write(world_path, "monde", saved_world)
	check(seeded, "Reprise V4 : graine fixe dans le monde du Refuge")
	if not seeded or not await wait_until(_coop_confirmed, 20.0):
		check(false, "Reprise V4 : invité chargé au Refuge")
		return
	if not await _coop_cross(&"exit_a", BiomeLayout.ENTRY, "arrival"):
		return
	_pin_gold_encounter(BiomeLayout.CACHOT, Vector2(320, 320))
	host_hero().health.hp = 55
	guest_hero().health.hp = 37
	for fighter: Hero in arena.present_heroes():
		fighter.health.grant_invulnerability(60.0)
	if scenario == "coop_biomes_lot6_coupure":
		# Reçu d'une salle précédente, pour vérifier la conservation d'un solde non nul.
		BiomeRoomState.credit_coop_clear(arena.run, arena._biome_route_key(BiomeLayout.ENTRY), 5)
		if not await _match_coop_gold(Vector2i(3, 3), Vector2i(2, 2)):
			return
		await _lot6_cut_during_crossing()
		return
	if not await _coop_cross(&"puits_passage", BiomeLayout.CACHOT, "arrival"):
		return
	if not await _clear_gold_encounter(true) or not await _match_coop_gold(Vector2i(3, 3), Vector2i(2, 2)):
		return
	var path := SaveStore.recovery_path(arena.save_dir)
	var snap := SaveStore.read(path, "reprise")
	var backup := SaveStore.read(path + ".bak", "reprise")
	var wallet: Dictionary = snap.get("run", {})
	var receipt := BiomeRoomState.coop_receipt(wallet, arena._biome_route_key(arena.encounter))
	check(not snap.is_empty() and snap == backup and receipt == Vector2i(3, 2)
		and arena.recovery_problem(snap) == "", "Reprise V4 : seuil, deux places et reçu valides dans les deux copies")
	if _failed == 0:
		print("NET lot 6 : crédit 3/2 écrit, panne de l’hôte")
		OS.kill(OS.get_process_id())


func _lot6_cut_during_crossing() -> void:
	var visit: int = arena.sector_version + 1
	var token: String = net._guest_token
	var partner := guest_hero()
	var peer: int = net._guest_peer
	arena.sector_entered.connect(func(sector: StringName, _entry: String) -> void:
		check(sector == BiomeLayout.CACHOT and net._guest_gated(),
			"Reconnexion V4 : coupure au nouveau seuil avant confirmation de la carte")
		c_lot6_cut.rpc_id(peer), CONNECT_ONE_SHOT)
	_coop_host_door(&"puits_passage")
	_coop_guest_door(&"puits_passage")
	var crossed := await wait_until(func() -> bool: return arena.sector_version == visit, 18.0)
	_stop_coop_door_bot()
	var absent := await wait_until(func() -> bool: return not net.guest_connected(), 12.0)
	check(crossed and absent and is_instance_valid(partner) and partner.absent and net._guest_token == token,
		"Reconnexion V4 : la même place est réservée dans la nouvelle visite")
	if not crossed or not absent or not await _clear_gold_encounter(true, false):
		return
	var offers := _coop_room_offers()
	var guest_offer := offers.keys().any(func(key: String) -> bool:
		return key.begins_with("[%d," % NetSync.GUEST_SLOT))
	check(not offers.is_empty(), "Reconnexion V4 : le nettoyage crée une offre pour l’hôte")
	check(not guest_offer, "Reconnexion V4 C1 : aucune offre pour la place absente")
	check(arena.coop_gold_view(NetSync.HOST_SLOT) == Vector2i(5, 2),
		"Reconnexion V4 C1 : l’hôte reçoit sa part du nettoyage")
	check(arena.coop_gold_view(NetSync.GUEST_SLOT) == Vector2i(2, 0),
		"Reconnexion V4 C1 : l’absent conserve ses deux pièces et ne reçoit aucune nouvelle part")
	var rapid := arena._coop_travel_refusal(false, BiomeLayout.RESERVE, visit)
	var world := arena._coop_travel_refusal(true, BiomeLayout.CRETES, visit)
	check(rapid.contains("partenaire est absent"), "Reconnexion V4 C1 : voyage rapide refusé pendant l’absence")
	check(world.contains("partenaire est absent"), "Reconnexion V4 C1 : changement de biome refusé pendant l’absence")
	check(arena.sector_version == visit, "Reconnexion V4 : les refus laissent la visite inchangée")
	var gate := arena.gate_by_id(&"puits_passage")
	check(is_instance_valid(gate) and gate.is_open and gate.visible,
		"Reconnexion V4 : le combat continue et ouvre la porte interne")
	if not is_instance_valid(gate) or not gate.is_open or not gate.visible:
		return
	var plan := BiomeLayout.coop_plan(arena._coop_plan_params())
	var descent := BiomeLayout.coop_room_def(BiomeLayout.DESCENTE, plan)
	var posts: Array = descent.get("grunts", [])
	check(not posts.is_empty(), "Reconnexion V4 : la Descente possède un poste de rencontre")
	if posts.is_empty():
		return
	_pin_gold_encounter(BiomeLayout.DESCENTE, posts[0])
	var entry: String = gate.data["entry"]
	host_hero().global_position = RunGraph.gate_foot(gate.data)
	host_hero().velocity = Vector2.ZERO
	arena._process_gates(SectorGate.HOLD_TIME)
	visit += 1
	var advanced := arena.sector_version == visit and arena.encounter == BiomeLayout.DESCENTE \
		and arena._room_entry == entry and not net.guest_connected()
	check(advanced, "Reconnexion V4 C1 : l’hôte franchit seul la porte interne en une visite")
	if not advanced:
		return
	var marker := FileAccess.open(_arg("--marker", ""), FileAccess.WRITE)
	if marker == null:
		check(false, "Reconnexion V4 : synchronisation de la relance")
		return
	marker.store_string("prêt")
	marker.close()
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready and guest_hero() == partner and not partner.absent, "Reconnexion V4 : le jeton retrouve son héros")
	if ready:
		var view := await report_until(func(v: Dictionary) -> bool:
			return v.get("enc", &"") == BiomeLayout.DESCENTE and _lot6_map_matches(v.get("map", {}), visit))
		check(not view.is_empty(), "Reconnexion V4 : l’invité confirme la carte de la salle atteinte sans lui")
		if not await _match_coop_gold(Vector2i(5, 0), Vector2i(2, 0)):
			return
		if not await _clear_gold_encounter(true):
			return
		var resumed_offers := _coop_room_offers()
		var guest_reward := resumed_offers.keys().any(func(key: String) -> bool:
			return key.begins_with("[%d," % NetSync.GUEST_SLOT))
		view = await report_until(func(v: Dictionary) -> bool:
			return _lot6_map_matches(v.get("map", {}), visit) and v.get("room_offers", {}) == resumed_offers)
		check(guest_reward and not view.is_empty(),
			"Reconnexion V4 : une nouvelle offre individuelle est créée et synchronisée après le retour")
		await _match_coop_gold(Vector2i(8, 3), Vector2i(4, 2))


func _lot6_map_matches(map: Dictionary, visit: int) -> bool:
	return map.get("sv", -1) == visit and map.get("ident", {}) == arena.current_gen \
		and map.get("coop_geometry", "") == arena.current_gen.get("geometry", "") \
		and not map.get("loading", true)


func _lot6_resume() -> void:
	var path := SaveStore.recovery_path(arena.save_dir)
	var snap := SaveStore.read(path, "reprise")
	var hs: Dictionary = snap.get("heroes", {})
	var resumed: bool = arena.encounter == BiomeLayout.CACHOT and arena._room_entry == "arrival" \
		and arena.recovered_from.get("sector", &"") == BiomeLayout.CACHOT \
		and arena.sector_version == snap.get("sector_version", -1) \
		and arena.current_gen == snap.get("biome_layout", {}) and arena._remaining > 0
	check(resumed, "Reprise V4 : même visite, même plan et combat à rejouer")
	if not resumed:
		return
	if _has_arg("--secours"):
		check(arena.hud.banner.contains("Copie de secours"), "Reprise V4 : le secours est annoncé")
	var partner := guest_hero()
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var fighter := arena.hero_for_slot(slot)
		if is_instance_valid(fighter):
			fighter.health.grant_invulnerability(60.0)
	check(is_instance_valid(partner) and partner.absent and net._guest_token == snap.get("guest_token", ""),
		"Reprise V4 : la place est réservée avant la reconnexion")
	if not await wait_until(_coop_confirmed, 20.0):
		check(false, "Reprise V4 : invité reconnecté avec son jeton")
		return
	var view := await report_until(func(v: Dictionary) -> bool:
		var map: Dictionary = v.get("map", {})
		return _lot6_map_matches(map, arena.sector_version) and v.get("heroes", {}).size() == 2)
	var remote_heroes: Dictionary = view.get("heroes", {})
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var expected: Dictionary = hs.get(slot, {})
		var remote: Dictionary = remote_heroes.get(slot, {})
		check(not expected.is_empty() and remote.get("hp", -1) == expected.get("hp", -2)
			and remote.get("d", &"") == expected.get("hero", &""),
			"Reprise V4 : héros J%d et PV au seuil confirmés par l’invité" % slot)
	if not await _match_coop_gold(Vector2i(3, 3), Vector2i(2, 2)):
		return
	var wallet: Dictionary = arena.run.get(BiomeRoomState.COOP_WALLET, {}).duplicate(true)
	if not await _clear_gold_encounter(true):
		return
	check(arena.run.get(BiomeRoomState.COOP_WALLET, {}) == wallet, "Reprise V4 : rejouer le secteur ne repaie pas")
	var plan := BiomeLayout.coop_plan(arena._coop_plan_params())
	var descent := BiomeLayout.coop_room_def(BiomeLayout.DESCENTE, plan)
	var posts: Array = descent.get("grunts", [])
	check(not posts.is_empty(), "Reprise V4 : poste du deuxième nettoyage")
	if posts.is_empty():
		return
	_pin_gold_encounter(BiomeLayout.DESCENTE, posts[0])
	if await _coop_travel_fixture_door(&"puits_passage") and await _clear_gold_encounter(true):
		await _match_coop_gold(Vector2i(5, 2), Vector2i(5, 3))


## Recette publique : les bots franchissent les seuils et gagnent les combats avec les intentions de jeu.
func _host_coop_biomes_lot7() -> void:
	arena.world.world_seed = 12345
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(arena.coop_biomes_active and ready and arena.encounter == SectorDefs.START
		and not arena.net_config.get("coop_biomes_trial", false), "Recette V4 : ouverture publique au Refuge")
	if _failed == 0:
		match _arg("--biome-exit", "exit_a"):
			"exit_a":
				await _lot7_round_trip(&"exit_a", BiomeLayout.ENTRY,
					[&"puits_passage", &"puits_passage", &"puits_passage", &"puits_passage", &"puits_passage"],
					BiomeLayout.BOSS)
			"exit_b":
				if _has_arg("--bastion-fixture"):
					await _bastion_fixture()
				else:
					await _lot7_round_trip(&"exit_b", BiomeLayout.CRETES_ENTRY,
						[BiomeLayout.CRETES_RAMPARTS, BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS,
							BiomeLayout.CRETES_EXIT, &"retour_refuge"], BiomeLayout.CRETES_BOSS)
			"exit_c":
				if _has_arg("--lot7-detour"):
					await _lot7_forest_detour()
				else:
					await _lot7_round_trip(&"exit_c", BiomeLayout.FORET_ENTRY,
						[BiomeLayout.FORET_ROOTS, BiomeLayout.FORET_PASSAGE, BiomeLayout.FORET_BOSS,
							BiomeLayout.FORET_EXIT, &"retour_refuge"], BiomeLayout.FORET_BOSS)
			_:
				check(false, "Recette V4 : départ de test inconnu")
	await _lot7_finish()


## Recette ciblée : vraie entrée publique, puis chargement de fixture pour ne pas tester les
## Remparts/Corniche. Arrivée, empreinte et portes vérifiées dans les deux instances.
func _bastion_fixture() -> void:
	if not await _lot7_cross(&"exit_b", BiomeLayout.CRETES_ENTRY):
		return
	arena.smoke_gate_filter = func(_gate: StringName) -> bool: return false
	var visit := arena.sector_version
	arena.load_sector(BiomeLayout.CRETES_BOSS, String(BiomeLayout.CRETES_PASSAGE))
	if not await _coop_wait_crossing(BiomeLayout.CRETES_BOSS, String(BiomeLayout.CRETES_PASSAGE), visit):
		return
	var gate := arena.gate_by_id(BiomeLayout.CRETES_EXIT)
	if not is_instance_valid(gate):
		check(false, "Bastion ciblé : sortie présente")
		return
	if not await _lot7_fight(BiomeLayout.CRETES_EXIT, func() -> bool:
			return is_instance_valid(gate) and gate.is_open, 95.0):
		return
	var last: Dictionary = arena.outcomes.back() if not arena.outcomes.is_empty() else {}
	check(last.get("enc") == BiomeLayout.CRETES_BOSS and last.get("result") == "victory"
		and last.get("slots") == [NetSync.HOST_SLOT, NetSync.GUEST_SLOT], "Bastion ciblé : victoire créditée aux deux places")
	var view := await report_until(func(v: Dictionary) -> bool:
		return v.get("enc", &"") == BiomeLayout.CRETES_BOSS and v.get("map", {}).get("gate_states", {}) == arena.coop_gates_state())
	check(not view.is_empty(), "Bastion ciblé : sortie de victoire répliquée côté invité")


func _lot7_round_trip(exit_id: StringName, first_room: StringName, doors: Array[StringName],
		boss_room: StringName) -> void:
	if not await _lot7_cross(exit_id, first_room):
		return
	var initial_expedition: int = arena.run.get("expedition", 0)
	var biome: StringName = StringName(arena.run.get("biome", ""))
	for door: StringName in doors:
		if not await _lot7_cross(door):
			return
	var defeated: bool = false
	for outcome: Dictionary in arena.outcomes:
		if outcome.get("enc", &"") == boss_room and outcome.get("result", "") == "victory" \
				and outcome.get("slots", []) == [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
			defeated = true
	var last: Dictionary = arena.world.expedition_log.back() if not arena.world.expedition_log.is_empty() else {}
	check(defeated and last.get("outcome", "") == "fin_contenu"
		and int(arena.run.get("expedition", 0)) == initial_expedition + 1 and arena.encounter == SectorDefs.START,
		"Recette V4 : victoire à deux et retour au Refuge depuis %s" % biome)
	if not arena.save_dir.is_empty():
		check(not SaveStore.recovery_exists(arena.save_dir), "Recette V4 : seuil clos au Refuge")


func _lot7_cross(id: StringName, expected: StringName = &"") -> bool:
	var gate := arena.gate_by_id(id)
	if not is_instance_valid(gate):
		check(false, "Recette V4 : porte %s présente en %s" % [id, arena.encounter])
		return false
	var target: StringName = gate.data.get("to", &"")
	var entry: String = gate.data.get("entry", "")
	if expected != &"" and target != expected:
		check(false, "Recette V4 : destination publique %s attendue pour %s" % [expected, id])
		return false
	if not gate.is_open:
		arena.smoke_gate_filter = func(_gate: StringName) -> bool: return false
		var cleared := await _lot7_fight(id, func() -> bool:
			return is_instance_valid(gate) and gate.is_open, 95.0)
		if not cleared:
			return false
	arena.smoke_gate_filter = func(candidate: StringName) -> bool: return candidate == id
	var visit: int = arena.sector_version
	_coop_host_door(id)
	var guest_bot: HeroBot
	if arena.encounter == BiomeLayout.DESCENTE:
		# Sur la Descente, le relais observe les appuis autoritaires pour les sauts de précision.
		_relay = HeroIntent.new()
		guest_bot = _coop_refuge_bot(guest_hero(), id, _relay)
		# Deux trajets simulés, plus la marge d'application des entrées en physique.
		guest_bot.nav_input_delay = 2.0 * net.sim_latency_ms / 1000.0 + 0.1
		return await _coop_wait_crossing(BiomeLayout.BOSS, "arrival", visit, guest_bot)
	_coop_guest_door(id)
	return await _coop_wait_crossing(target, "" if target == SectorDefs.START else entry, visit)


func _lot7_fight(door: StringName, won: Callable, limit: float) -> bool:
	host_hero().use_device_input = false
	var host_bot := _coop_refuge_bot(host_hero(), door)
	host_bot.offense_enabled = true
	host_bot.defense_enabled = true
	host_bot.approach_locked_gate_enemies = true
	var guest_bot: HeroBot
	if net.guest_connected():
		# Le bot de combat lit les acteurs autoritaires. L’invité renvoie ses intentions par ENet.
		_relay = HeroIntent.new()
		guest_bot = _coop_refuge_bot(guest_hero(), door, _relay)
		guest_bot.offense_enabled = true
		guest_bot.defense_enabled = true
		guest_bot.approach_locked_gate_enemies = true
	var visit: int = arena.sector_version
	var bastion := arena.encounter == BiomeLayout.CRETES_BOSS
	var started_ms := Time.get_ticks_msec()
	var started_tick := Engine.get_physics_frames()
	var boss := arena.tier_boss if bastion else null
	var samples: Array[String] = []
	var next_sample: Array[int] = [started_ms]
	await wait_until(func() -> bool:
		if bastion and Time.get_ticks_msec() >= next_sample[0]:
			next_sample[0] = Time.get_ticks_msec() + 2000
			samples.append(_bastion_diag(boss, host_bot, guest_bot, started_ms, started_tick))
		return arena.sector_version != visit or won.call() or arena._resolved and arena._respawn_timer >= 0.0, limit)
	var victory: bool = arena.sector_version == visit and won.call()
	if bastion and (not victory or _has_arg("--bastion-fixture")):
		print("NET Bastion issue=%s" % ("victoire" if victory else ("visite changée" if arena.sector_version != visit
			else ("défaite" if arena._resolved and arena._respawn_timer >= 0.0 else "délai"))))
		for sample: String in samples:
			print(sample)
		print(_bastion_diag(boss, host_bot, guest_bot, started_ms, started_tick))
	check(victory, "Recette V4 : combat gagné par les commandes ordinaires en %s" % arena.encounter)
	host_bot.set_physics_process(false)
	host_bot.queue_free()
	if is_instance_valid(guest_bot):
		guest_bot.set_physics_process(false)
		guest_bot.queue_free()
	_relay = null
	reset_host_intent()
	if net.guest_connected():
		await wait_s(0.55)
		_coop_guest_door(&"")
	return victory


func _bastion_diag(boss: TierBoss, host: HeroBot, guest: HeroBot, start_ms: int, start_tick: int) -> String:
	return "NET Bastion ms=%d ticks=%d pv=%d position=%s hôte=%s invité=%s drops=%d entrées fusionnées=%d" % [
		Time.get_ticks_msec() - start_ms, Engine.get_physics_frames() - start_tick,
		boss.health.hp if is_instance_valid(boss) else -1, boss.global_position if is_instance_valid(boss) else Vector2.ZERO,
		_bastion_diag_bot(host), _bastion_diag_bot(guest), net.sim_dropped, net.inputs_merged]


func _bastion_diag_bot(bot: HeroBot) -> String:
	if not is_instance_valid(bot) or not is_instance_valid(bot.hero):
		return "absent"
	var h := bot.hero
	return "%s:%d:%s:%s" % [h.data.hero_id, h.health.hp, h.global_position, bot.last_action]


func _lot7_forest_detour() -> void:
	if not await _lot7_cross(&"exit_c", BiomeLayout.FORET_ENTRY) 			or not await _lot7_cross(BiomeLayout.FORET_ROOTS) or not await _lot7_cross(BiomeLayout.FORET_GLADE):
		return
	arena.smoke_gate_filter = func(_id: StringName) -> bool: return false
	var visit: int = arena.sector_version
	var partner := guest_hero()
	var token: String = net._guest_token
	c_quit.rpc_id(net._guest_peer, 0)
	var absent := await wait_until(func() -> bool: return not net.guest_connected(), 12.0)
	check(absent and partner.absent and arena.sector_version == visit, "Recette V4 : invité absent, détour conservé")
	if not absent:
		return
	check(not arena.teleport_in_biome(BiomeLayout.FORET_ENTRY) and arena._coop_travel_pending.is_empty(),
		"Recette V4 : voyage rapide refusé pendant la coupure, sans nouvelle préparation")
	check(arena.sector_version == visit, "Recette V4 : le refus du voyage rapide laisse la visite inchangée")
	check(arena.hud.banner.contains("partenaire est absent"), "Recette V4 C1 : avis d’absence pour le voyage rapide")
	var guardian := arena.biome_miniboss
	check(is_instance_valid(guardian), "Recette V4 : Souche présente dans le détour")
	if not is_instance_valid(guardian) or not await _lot7_fight(&"", func() -> bool:
		return not is_instance_valid(guardian) or not guardian.is_alive(), 55.0):
		return
	_write_marker("détour dégagé")
	var back := await wait_until(_coop_confirmed, 25.0)
	check(back and guest_hero() == partner and net._guest_token == token and arena.sector_version == visit,
		"Recette V4 : même héros, même jeton et même clairière après reconnexion")
	if not back or not await _coop_match_travel_maps():
		return
	var foot := arena._coop_travel_marker(arena.sector_def(), false)
	_coop_host_door(&"")
	_coop_door_bot.set_plan([foot], &"")
	c_coop_travel_walk.rpc_id(net._guest_peer, foot, visit)
	var together := await wait_until(func() -> bool:
		return host_hero().global_position.distance_to(foot) < 18.0 			and guest_hero().global_position.distance_to(foot) < 18.0, 15.0)
	_stop_coop_door_bot()
	_coop_guest_door(&"")
	check(together, "Recette V4 : regroupement à la racine en arche")
	if together:
		c_coop_travel.rpc_id(net._guest_peer, false, BiomeLayout.FORET_ENTRY, visit, true)
		await _coop_verify_travel(BiomeLayout.FORET_ENTRY, "root_station", visit)


func _lot7_legacy_record() -> void:
	arena.world.world_seed = 12345
	var ready := await wait_until(net.guest_connected, 20.0)
	if ready:
		var refuge := await report_until(func(view: Dictionary) -> bool:
			return view.get("enc", &"") == SectorDefs.START and view.get("heroes", {}).size() == 2)
		ready = not refuge.is_empty()
	check(ready and not arena.coop_biomes_active, "Ancienne reprise B : session historique créée")
	if ready and _failed == 0:
		var visit: int = arena.sector_version
		_coop_host_door(&"exit_b")
		_coop_guest_door(&"exit_b")
		var crossed := await wait_until(func() -> bool: return arena.sector_version != visit, 18.0)
		_stop_coop_door_bot()
		var path := SaveStore.recovery_path(arena.save_dir)
		var snap := SaveStore.read(path, "reprise")
		check(crossed and snap.get("sector", &"") == &"b1" and snap.get("heroes", {}).size() == 2,
			"Ancienne reprise B : seuil historique produit par le jeu")
		if _failed == 0:
			snap.erase("flow")
			snap.erase("gen")
			snap["run"].erase("map_mode")
			check(SaveStore.write(path, "reprise", snap), "Ancienne reprise B : fichier sans champs facultatifs récents")
	await _lot7_finish()


func _lot7_finish() -> void:
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _host_final_lot5() -> void:
	await _final_lot5_fight()
	var code: int = 0 if _failed == 0 else 1
	if net.guest_connected():
		c_quit.rpc_id(net._guest_peer, code)
		await wait_s(0.5)
	_finish(code)


func _final_lot5_fight() -> void:
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(arena.coop_biomes_active and ready and net.guest_supports_final(),
		"Final 5 : duo V4 compatible au Refuge")
	if not ready or not await _coop_cross(&"exit_a", BiomeLayout.ENTRY, "arrival"):
		return
	# Le parcours des trois biomes est couvert par le lot 1. Préparer son résultat au seuil.
	check(WorldGraph.final_enabled(arena.run), "Final 7 : l’expédition publique autorise la Retenue")
	arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	arena.run["biome"] = String(WorldGraph.FINAL_ID)
	arena.run["boss_id"] = String(WorldGraph.FINAL_ID)
	var entered: bool = arena._travel_to_sector(BiomeLayout.FINAL_ROOM, "arrival")
	var boss := arena.tier_boss as BossVeilleur
	var gate := arena.gate_by_id(BiomeLayout.FINAL_EXIT)
	var valid: bool = entered and is_instance_valid(boss) and is_instance_valid(gate)
	check(valid, "Final 5 : seuil de la Retenue et sortie présents")
	if not valid:
		return
	boss.set_physics_process(false)
	var confirmed := await wait_until(_coop_confirmed, 12.0)
	check(confirmed and boss.health.max_hp == 1680 and not gate.is_open,
		"Final 5 : carte confirmée, 1 680 PV et sortie fermée")
	if not confirmed:
		return
	var host := host_hero()
	var guest := guest_hero()
	host.global_position = Vector2(260, 280)
	guest.global_position = Vector2(390, 280)
	host.velocity = Vector2.ZERO
	guest.velocity = Vector2.ZERO
	await wait_s(0.3)
	boss.target = boss._find_target()
	boss.start_attack(boss.valve)
	var expected: Dictionary = boss.net_state()
	check(boss.phase == Enemy.Phase.WINDUP and not boss.telegraph_rects().is_empty(),
		"Final 5 : annonce réelle de la Vanne")
	if boss.phase != Enemy.Phase.WINDUP:
		return
	await _final_lot5_check_announcement(expected, "avant coupure")
	check(arena._coop_travel_refusal(false, BiomeLayout.ENTRY, arena.sector_version).contains("combat"),
		"Final 5 : voyage rapide refusé pendant le combat")

	# Immobiliser le compte à rebours pendant le redémarrage du processus de test.
	var token: String = net._guest_token
	c_quit.rpc_id(net._guest_peer, 0)
	var absent := await wait_until(func() -> bool: return not net.guest_connected(), 15.0)
	check(absent and guest.absent and boss._find_target() == host and boss.net_state() == expected,
		"Final 5 : départ pendant l'annonce, place et coup conservés")
	if not absent:
		return
	boss.step(0.25)
	expected = boss.net_state()
	check(boss.phase == Enemy.Phase.WINDUP and boss.health.max_hp == 1680,
		"Final 5 : l'hôte avance l'annonce pendant l'absence")
	_write_marker("final_lot5_reconnexion")
	var returned := await wait_until(_coop_confirmed, 20.0)
	check(returned and guest == guest_hero() and not guest.absent and net._guest_token == token,
		"Final 5 : retour par le même jeton pendant le coup")
	if not returned:
		return
	await _final_lot5_check_announcement(expected, "après reconnexion")

	# Un héros dans la colonne et l'autre à l'abri. Seul l'hôte avance jusqu'à l'impact.
	host.health.hp = boss.valve.damage
	host.health.invulnerable_time = 0.0
	var guest_hp: int = guest.health.hp
	boss.step(boss.phase_time + 0.01)
	var hit := await report_until(func(view: Dictionary) -> bool:
		var team: Dictionary = view.get("heroes", {})
		var first: Dictionary = team.get(NetSync.HOST_SLOT, {})
		var second: Dictionary = team.get(NetSync.GUEST_SLOT, {})
		return first.get("s", -1) == Hero.State.DEAD and second.get("hp", -1) == guest_hp)
	check(host.is_dead() and guest.health.hp == guest_hp and not hit.is_empty(),
		"Final 5 : seule la cible dans la colonne tombe, même résultat chez l'invité")

	boss.receive_hit(DamageInfo.make(boss.health.hp, &"test_final"), null)
	var won := await wait_until(func() -> bool: return arena._final_confirmed(arena.run), 5.0)
	check(won and gate.is_open and boss.telegraph_rects().is_empty(),
		"Final 5 : victoire confirmée et zones effacées")
	if not won:
		return
	await wait_until(func() -> bool: return arena._final_delay < 0.0, 4.0)
	if is_instance_valid(arena.hud.final_carton):
		arena.hud.final_carton.close()

	var foot := RunGraph.gate_foot(gate.data)
	_coop_travel_place(foot)
	await wait_s(SectorGate.HOLD_TIME + 0.2)
	check(arena.encounter == BiomeLayout.FINAL_ROOM and host.is_dead() and gate.hold == 0.0,
		"Final 5 : seuil commun refusé avec un héros à terre")
	if arena.encounter != BiomeLayout.FINAL_ROOM:
		return
	var visit: int = arena.sector_version
	client_intent({"interact_held": true})
	var revived := await wait_until(func() -> bool: return not host.is_dead(), 5.0)
	client_intent({"interact_held": false})
	check(revived, "Final 5 : commande de l'invité, relève décidée par l'hôte")
	if not revived or not await _coop_wait_crossing(SectorDefs.START, "", visit):
		return
	var credited := await report_until(func(view: Dictionary) -> bool:
		return view.get("enc", &"") == SectorDefs.START and view.get("retenue_note", false) and view.get("expedition_report_title", "") == "Hautcreux traversé")
	var report: ExpeditionReport = arena.hud.report_panel
	check(not credited.is_empty() and arena.profile.retenue_note and arena.world.expeditions_completed == 1
		and is_instance_valid(report) and report.visible and report.data.get("title", "") == "Hautcreux traversé",
		"Final 7 : sortie à deux, bilan affiché et relevé crédité aux deux profils")


func _final_lot5_check_announcement(expected: Dictionary, moment: String) -> void:
	var matching := await report_until(func(view: Dictionary) -> bool:
		var state: Dictionary = view.get("veilleur", {})
		if view.get("veilleur_simule", true):
			return false
		for field: String in ["a", "bp", "ph", "f", "pt", "vz", "vt", "hp", "mhp"]:
			if state.get(field, null) != expected.get(field, null):
				return false
		return true)
	check(not matching.is_empty(), "Final 5 : phase, coup, sens, zones, temps et PV identiques " + moment)

func _host_organica_coop() -> void:
	await _organica_coop_crossings()
	await _lot7_finish()


func _organica_coop_crossings() -> void:
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready and arena.organica_rooms and WorldGraph.extended_enabled(arena.run),
		"Organica duo : essai activé au Refuge et invité connecté")
	if not ready or not await _coop_cross(&"exit_a", BiomeLayout.ENTRY, "arrival"):
		return
	arena.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	arena.run["biome"] = String(WorldGraph.FINAL_ID)
	arena.run["boss_id"] = String(WorldGraph.FINAL_ID)
	var entered := arena._travel_to_sector(BiomeLayout.FINAL_ROOM, "arrival")
	var boss := arena.tier_boss as BossVeilleur
	check(entered and is_instance_valid(boss), "Organica duo : Veilleur au seuil")
	if not is_instance_valid(boss):
		return
	boss.receive_hit(DamageInfo.make(boss.health.hp, &"test_final"), null)
	var victory := await wait_until(func() -> bool: return is_instance_valid(arena.hud.report_panel), 10.0)
	check(victory, "Organica duo : bilan de la Retenue")
	if not victory:
		return
	arena.hud.report_panel.close()
	if not await _coop_cross(BiomeLayout.FINAL_EXIT, BiomeLayout.ORGANICA_WAITING, "arrival"):
		return
	var entry_room: int = arena.organica_state().entry_room()
	var host_only := _organica_host_only_room()
	# Fixture avant le seuil et avant la première méta de la salle : l'invité n'en sait rien.
	arena.organica.observe(OrganicaState.MAP_HOST_SLOT, host_only)
	var target := StringName("organica_%d" % entry_room)
	var before_ack: Dictionary = {}
	arena.sector_entered.connect(func(sector: StringName, _entry: String) -> void:
		if sector == target:
			(func() -> void:
				if net._guest_gated():
					var path := SaveStore.recovery_path(arena.save_dir)
					before_ack["saved"] = SaveStore.read(path, "reprise")
					host_hero().health.hp = maxi(1, host_hero().health.hp - 5)
			).call_deferred(), CONNECT_ONE_SHOT)
	if not await _coop_cross(&"organica_entree", target, "arrival"):
		return
	var pin := arena.current_gen.duplicate(true)
	var visit := arena.sector_version
	var token := net._guest_token
	var room := TestArena._organica_room_id(target)
	var checkpoint_path := SaveStore.recovery_path(arena.save_dir)
	var saved := SaveStore.read(checkpoint_path, "reprise")
	var checkpoint_bytes := FileAccess.get_file_as_string(checkpoint_path)
	var pre_ack: Dictionary = before_ack.get("saved", {})
	check(not pre_ack.is_empty() and _without_organica_guest_observation(pre_ack) == _without_organica_guest_observation(saved)
		and pre_ack.get("heroes", {}).get(NetSync.HOST_SLOT, {}).get("hp", 0) > host_hero().health.hp,
		"Organica duo : le premier ACK complète la carte sans capturer les dégâts survenus depuis le seuil")
	var model: Dictionary = saved.get("run", {}).get(TestArena.ORGANICA_FIELD, {})
	var memory: Dictionary = model.get("memory", {})
	var host_anchor := arena.organica.safe_position(OrganicaState.MAP_HOST_SLOT)
	var guest_anchor := arena.organica.safe_position(OrganicaState.MAP_GUEST_SLOT)
	var anchors: Dictionary = model.get("positions", {})
	check(host_anchor.get("room", -1) == room and guest_anchor.get("room", -1) == room
		and anchors.get(OrganicaState.MAP_HOST_SLOT, {}) == host_anchor
		and anchors.get(OrganicaState.MAP_GUEST_SLOT, {}) == guest_anchor,
		"Organica duo : chaque place possède son appui confirmé dans la sauvegarde")
	check(memory.get(OrganicaState.MAP_HOST_SLOT, {}).get("rooms", {}).has(room) \
		and memory.get(OrganicaState.MAP_GUEST_SLOT, {}).get("rooms", {}).has(room),
		"Organica duo : les deux observations d’entrée sont sauvegardées après confirmation")
	check(memory.get(OrganicaState.MAP_HOST_SLOT, {}).get("rooms", {}).has(host_only)
		and not memory.get(OrganicaState.MAP_GUEST_SLOT, {}).get("rooms", {}).has(host_only),
		"Organica duo : deux cartes distinctes sont présentes sur disque avant la coupure")
	await _check_organica_distinct_charts(room, host_only, visit)
	# Modifier le combat vivant sans franchir de nouveau seuil.
	var hp_at_entry: int = host_hero().health.hp
	host_hero().health.hp = maxi(1, hp_at_entry - 7)
	check(saved.get("sector") == BiomeLayout.ORGANICA_WAITING and arena._room_recovery_problem(saved) == "",
		"Organica duo : reprise hôte validée au seuil avec le modèle conservé")
	var held_gate: SectorGate = _first_organica_interior_gate()
	var held_serial: int = -1
	if held_gate != null:
		c_hold_organica_travel_reply.rpc_id(net._guest_peer)
		await wait_s(0.35)
		held_serial = await _start_organica_gate_test(held_gate)
	var pending_client := await report_until(func(v: Dictionary) -> bool:
		return held_serial > 0 and v.get("organica_checked_serial", -1) == held_serial, 2.0)
	check(not pending_client.is_empty() and arena._coop_travel_pending.get("id", -1) == held_serial,
		"Organica duo : le client a reçu la préparation mais n'a pas répondu avant la coupure")
	var cancellation := {}
	var deadline: int = arena._coop_travel_pending.get("deadline", -1)
	var record := func(serial: int, pending_visit: int, disconnected: bool) -> void:
		cancellation.assign({"serial": serial, "visit": pending_visit, "cut": disconnected,
			"time": Time.get_ticks_msec()})
	arena.coop_travel_cancelled.connect(record, CONNECT_ONE_SHOT)
	c_quit.rpc_id(net._guest_peer, 0)
	var absent := await wait_until(func() -> bool:
		return not net.guest_connected() and arena._coop_travel_pending.is_empty(), 15.0)
	if arena.coop_travel_cancelled.is_connected(record):
		arena.coop_travel_cancelled.disconnect(record)
	check(absent and cancellation.get("cut", false) and cancellation.get("serial", -1) == held_serial
		and cancellation.get("visit", -1) == visit and cancellation.get("time", deadline) < deadline
		and arena.sector_version == visit and FileAccess.get_file_as_string(checkpoint_path) == checkpoint_bytes,
		"Organica duo : la coupure annule le bon numéro avant l’échéance, sans visite ni écriture")
	check(absent, "Organica duo : déconnexion observée")
	var absent_foot: Vector2 = guest_hero().global_position
	check(arena.organica.safe_position(OrganicaState.MAP_GUEST_SLOT) == guest_anchor,
		"Organica duo : une coupure ne libère pas l'appui de l'invité")
	_write_marker("organica_reconnexion")
	var returned := await wait_until(_coop_confirmed, 20.0)
	check(returned and net._guest_token == token and arena.current_gen == pin and arena.sector_version == visit,
		"Organica duo : même visite et même terrain après le retour du même invité")
	check(returned and arena.organica.safe_position(OrganicaState.MAP_GUEST_SLOT) == guest_anchor,
		"Organica duo : le même invité retrouve son appui réservé")
	check(returned and guest_hero().global_position.distance_to(absent_foot) <= 3.0,
		"Organica duo : au retour, le héros invité retrouve physiquement l'appui de la coupure")
	check(returned and host_hero().health.hp < hp_at_entry and not checkpoint_bytes.is_empty()
		and FileAccess.get_file_as_string(checkpoint_path) == checkpoint_bytes,
		"Organica duo : reconnexion en combat, le point de reprise reste identique octet pour octet")
	if returned:
		await _stash_organica_hall_offer()

func _host_organica_resume() -> void:
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready and arena.recovered_from.get("sector") == BiomeLayout.ORGANICA_WAITING
		and arena.encounter == BiomeLayout.ORGANICA_WAITING and arena.organica != null,
		"Organica duo : redémarrage hôte, seuil restauré et invité confirmé")
	if ready and arena.organica != null:
		var saved := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
		var previous: Dictionary = saved.get("run", {}).get(TestArena.ORGANICA_FIELD, {})
		check(not previous.is_empty() and previous == arena.organica.to_dict(),
			"Organica duo : mêmes reçus et population au retour")
		var room: int = arena.organica.entry_room()
		var host_only := _organica_host_only_room()
		await _check_organica_distinct_charts(room, host_only, arena.sector_version, true)
		var target := StringName("organica_%d" % room)
		if await _coop_cross(&"organica_entree", target, "arrival"):
			await _check_organica_distinct_charts(room, host_only, arena.sector_version)
			await _check_organica_heart_witnesses()
			await _claim_organica_hall_offer()
	await _lot7_finish()


func _organica_host_only_room() -> int:
	var plan: Dictionary = arena.organica.to_dict()["plan"]
	# La salle du test d'offre est vue par les deux avant leur redémarrage.
	for room: int in plan["rooms"].size():
		if room != plan["entry"] and room != plan["exit"]:
			return room
	return -1


func _without_organica_guest_observation(snapshot: Dictionary) -> Dictionary:
	var copy := snapshot.duplicate(true)
	var data: Dictionary = copy.get("run", {}).get(TestArena.ORGANICA_FIELD, {})
	var memory: Dictionary = data.get("memory", {})
	var positions: Dictionary = data.get("positions", {})
	memory.erase(OrganicaState.MAP_GUEST_SLOT)
	positions.erase(OrganicaState.MAP_GUEST_SLOT)
	return copy


func _check_organica_distinct_charts(room: int, host_only: int, visit: int, waiting: bool = false) -> void:
	var current: int = -1 if waiting else room
	var view := await report_until(func(v: Dictionary) -> bool:
		var chart: Dictionary = v.get("organica_chart", {})
		return v.get("map", {}).get("sv", -1) == visit and chart.get("current", -2) == current \
			and chart.get("rooms", {}).has(room) and not chart["rooms"].has(host_only) \
			and not v.get("organica_model_leaked", true))
	var host_map := arena.organica_chart_view()
	check(host_map.get("rooms", {}).has(host_only) and host_map.get("rooms", {}).has(room)
		and not view.is_empty(),
		"Organica duo : deux cartes distinctes comparées sur la visite courante (%d)" % visit)


func _check_organica_heart_witnesses() -> void:
	var state: OrganicaState = arena.organica
	var plan: Dictionary = state.to_dict()["plan"]
	var heart_room := -1
	for room: int in range(plan["rooms"].size()):
		if state.standing_heart(room) != &"":
			heart_room = room
			break
	check(heart_room >= 0, "Organica duo : cœur disponible pour la recette de carte")
	if heart_room < 0:
		return
	var target := StringName("organica_%d" % heart_room)
	# Installer une vraie salle hôte et sa réplique ; le chemin vers celle-ci n'est pas l'objet du test.
	var travelled := arena._travel_to_sector(target, "arrival")
	var ready := await wait_until(_coop_confirmed, 5.0)
	check(travelled and ready and arena.encounter == target, "Organica duo : salle à cœur chargée par les deux pairs")
	if not travelled or not ready:
		return
	var heart: OrganicaHeart = null
	for node: Node in arena.actors.get_children():
		if node is OrganicaHeart:
			heart = node as OrganicaHeart
			break
	if not is_instance_valid(heart):
		check(false, "Organica duo : cœur réel à détruire")
		return
	var visit: int = arena.sector_version
	heart._die()
	var view := await report_until(func(v: Dictionary) -> bool:
		var rooms: Dictionary = v.get("organica_chart", {}).get("rooms", {})
		return v.get("map", {}).get("sv", -1) == visit and rooms.get(heart_room, {}).get("destroyed", false))
	var host_rooms: Dictionary = arena.organica_chart_view().get("rooms", {})
	check(not view.is_empty() and host_rooms.get(heart_room, {}).get("destroyed", false)
		and arena.sector_version == visit,
		"Organica duo : cœur brisé visible chez les deux témoins avant tout changement de salle")
	await _check_organica_split_staging(heart_room)
	await _check_organica_gate_transaction(heart_room)


func _check_organica_split_staging(heart_room: int) -> void:
	var gate: SectorGate
	for candidate: SectorGate in arena.gates:
		if candidate.is_open and candidate.visible and not candidate.contains(guest_hero()) \
				and TestArena._organica_room_id(candidate.data["to"]) >= 0:
			gate = candidate
			break
	check(is_instance_valid(gate), "Organica préparation : vrai seuil intérieur pour l’hôte seul")
	if not is_instance_valid(gate):
		return
	var before_filter: Callable = arena.smoke_gate_filter
	arena.smoke_gate_filter = func(_gate: StringName) -> bool: return false
	var source: ArenaRoomContext = arena._room_context
	var source_cells := source.level.get_children()
	var source_actors := source.actors.get_children()
	var source_gates := source.gates.duplicate()
	var visit: int = source.visit
	var before: Dictionary = await report()
	host_hero().global_position = RunGraph.gate_foot(gate.data)
	host_hero().velocity = Vector2.ZERO
	var safe := arena.organica.safe_position(OrganicaState.MAP_GUEST_SLOT)
	var checkpoint := SaveStore.recovery_path(arena.save_dir)
	var bytes := FileAccess.get_file_as_string(checkpoint)
	var disabled := arena.preview_organica_split(gate, NetSync.HOST_SLOT) == null
	arena.organica_split_staging = true
	var stage := arena.preview_organica_split(gate, NetSync.HOST_SLOT)
	arena.organica_split_staging = false
	check(disabled and stage != null and stage.retained == source and stage.destination != source
		and stage.destination.sector == gate.data["to"] and stage.destination.definition.has("terrain")
		and stage.destination.level == null and stage.destination.actors == null
		and stage.mover_anchor.get("room") == TestArena._organica_room_id(gate.data["to"]),
		"Organica préparation : essai coupé par défaut ; contexte cible distinct, encore non installé")
	var after := await report()
	var old_map: Dictionary = before.get("map", {})
	var new_map: Dictionary = after.get("map", {})
	check(stage != null and stage.contraction_deferred and stage.stationary_anchor == safe
		and stage.retains_current_source(source, arena.organica) and arena._room_context == source
		and arena.organica.pending_contraction() == heart_room and source.visit == visit
		and source.level.get_children() == source_cells and source.actors.get_children() == source_actors
		and source.gates == source_gates and not bytes.is_empty() and FileAccess.get_file_as_string(checkpoint) == bytes,
		"Organica préparation : contraction différée ; terrain, acteurs, seuils et appui d’origine conservés")
	check(not old_map.is_empty() and not new_map.is_empty() and old_map.get("sv") == visit and new_map.get("sv") == visit
		and old_map.get("coop_geometry") == new_map.get("coop_geometry")
		and old_map.get("gate_states") == new_map.get("gate_states") and before.get("enc") == after.get("enc")
		and int(after.get("snaps", 0)) > int(before.get("snaps", 0)),
		"Organica préparation : l’invité continue à recevoir la visite et la géométrie d’origine")
	arena.smoke_gate_filter = before_filter


func _first_organica_interior_gate() -> SectorGate:
	for gate: SectorGate in arena.gates:
		if gate.is_open and TestArena._organica_room_id(gate.data["to"]) >= 0:
			return gate
	return null


func _start_organica_gate_test(gate: SectorGate) -> int:
	if not is_instance_valid(gate):
		return -1
	_coop_travel_place(RunGraph.gate_foot(gate.data))
	await wait_s(0.2)
	if not is_instance_valid(gate):
		return -1
	var previous_filter := arena.smoke_gate_filter
	var gate_id := gate.id()
	arena.smoke_gate_filter = func(id: StringName) -> bool: return id == gate_id
	host_hero().intent.interact_held = true
	arena._process_gates(SectorGate.HOLD_TIME)
	host_hero().intent.interact_held = false
	arena.smoke_gate_filter = previous_filter
	return int(arena._coop_travel_pending.get("id", -1))


func _check_organica_gate_transaction(heart_room: int) -> void:
	# La recette pilote les trois transactions avec de vrais messages ENet,
	# mais ne laisse pas le maintien naturel lancer une quatrième demande.
	var previous_filter := arena.smoke_gate_filter
	arena.smoke_gate_filter = func(_gate: StringName) -> bool: return false
	await _check_organica_gate_manual_steps(heart_room)
	arena.smoke_gate_filter = previous_filter


func _check_organica_gate_manual_steps(heart_room: int) -> void:
	var gate := _first_organica_interior_gate()
	check(gate != null, "Organica duo : vraie porte intérieure pour l'essai de contraction")
	if gate == null:
		return
	var destination: StringName = gate.data["to"]
	var entry: String = gate.data["entry"]
	var origin: StringName = arena.encounter
	var visit: int = arena.sector_version
	var original_model := _organica_passage_state()
	var original_room := BiomeRoomState.read(arena.run, origin).duplicate(true)
	var checkpoint := SaveStore.recovery_path(arena.save_dir)
	var bytes := FileAccess.get_file_as_string(checkpoint)
	var replies: Dictionary = {}
	var at_ack: Dictionary = {}
	var record := func(serial: int, from_visit: int, ready: bool) -> void:
		replies[serial] = {"visit": from_visit, "ready": ready}
		if ready and arena.test_refuse_organica_commit_load:
			at_ack[serial] = {"model": _organica_passage_state(),
				"room": BiomeRoomState.read(arena.run, origin).duplicate(true),
				"file": FileAccess.get_file_as_string(checkpoint)}
	arena.coop_travel_checked.connect(record)
	arena._add_reward(NetSync.HOST_SLOT, {"kind": &"bonus", "id": &"eclat_de_silex"}, OrganicaTerrain.ENTRY_FEET)
	c_coop_travel_plan_fault.rpc_id(net._guest_peer, true)
	await wait_s(0.35)
	var serial := await _start_organica_gate_test(gate)
	check(serial > 0 and arena.sector_version == visit and _organica_passage_state() == original_model
		and FileAccess.get_file_as_string(checkpoint) == bytes,
		"Organica duo : préparation réelle sans changement de visite, de contraction ni de sauvegarde")
	var refused := await wait_until(func() -> bool:
		return replies.get(serial, {}) == {"visit": visit, "ready": false} and arena._coop_travel_pending.is_empty(), 4.0)
	check(refused and arena.sector_version == visit and arena.encounter == origin
		and _organica_passage_state() == original_model and BiomeRoomState.read(arena.run, origin) == original_room
		and FileAccess.get_file_as_string(checkpoint) == bytes,
		"Organica duo : ready=false du bon numéro ; aucun changement de terrain, offres, visite ou reprise")

	c_coop_travel_plan_fault.rpc_id(net._guest_peer, false)
	await wait_s(0.35)
	if not refused or not is_instance_valid(gate) or arena.sector_version != visit:
		arena.coop_travel_checked.disconnect(record)
		return
	arena.test_refuse_organica_commit_load = true
	var agreed := await _start_organica_gate_test(gate)
	var rejected_after_ack := await wait_until(func() -> bool:
		return replies.get(agreed, {}) == {"visit": visit, "ready": true} \
			and arena._coop_travel_pending.is_empty() and not arena.test_refuse_organica_commit_load, 4.0)
	var frozen: Dictionary = at_ack.get(agreed, {})
	var exact: bool = rejected_after_ack and agreed == serial + 1 and arena._coop_travel_serial == agreed \
		and arena.sector_version == visit and arena.encounter == origin and is_instance_valid(gate) \
		and _organica_passage_state() == frozen.get("model", {}) \
		and BiomeRoomState.read(arena.run, origin) == frozen.get("room", {}) \
		and FileAccess.get_file_as_string(checkpoint) == frozen.get("file", "")
	check(exact, "Organica duo : ready=true suivi d'un refus du chargeur ; retour arrière exact après l'accord")
	arena.test_refuse_organica_commit_load = false
	arena.coop_travel_checked.disconnect(record)
	if not exact:
		return

	if not await _organica_wait_without_gate_contact(gate, agreed, visit, origin, checkpoint, frozen.get("file", "")):
		return
	var accepted := await _start_organica_gate_test(gate)
	var crossed := await _coop_wait_crossing(destination, entry, visit)
	var persisted := SaveStore.read(checkpoint, "reprise")
	var model: Dictionary = persisted.get("run", {}).get(TestArena.ORGANICA_FIELD, {})
	var applied: Array = model.get("applied", [])
	var offers: Array = BiomeRoomState.read(arena.run, origin).get("offers", [])
	var positions: Dictionary = model.get("positions", {})
	var arrived_room := TestArena._organica_room_id(destination)
	check(accepted == agreed + 1 and crossed and applied.size() == 1 and applied[0]["room"] == heart_room
		and positions.get(OrganicaState.MAP_HOST_SLOT, {}).get("room", -1) == arrived_room
		and positions.get(OrganicaState.MAP_GUEST_SLOT, {}).get("room", -1) == arrived_room,
		"Organica duo : accord sur la vraie porte, un reçu et les deux appuis au seuil validé")
	var relics := offers.filter(func(offer: Dictionary) -> bool: return offer.get("id") == &"eclat_de_silex")
	check(crossed and relics.size() == 1, "Organica duo : une seule offre ramassable mémorisée après le passage")


func _organica_wait_without_gate_contact(gate: SectorGate, serial: int, visit: int, origin: StringName,
		checkpoint: String, expected_file: String) -> bool:
	var destination := Vector2.INF
	var spots := OrganicaRoomSpawner.standing_spots(arena.sector_def(), 32)
	for foot: Vector2 in spots:
		if arena.gates.all(func(g: SectorGate) -> bool: return not g.rect().grow(12.0).has_point(foot)):
			destination = foot
			break
	check(destination.is_finite(), "Organica duo : appui hors de tous les seuils pour vérifier une relance tardive")
	if not destination.is_finite():
		return false
	_coop_travel_place(destination)
	var manual_filter: Callable = arena.smoke_gate_filter
	arena.smoke_gate_filter = Callable()
	await wait_s(SectorGate.HOLD_TIME + 0.2)
	arena.smoke_gate_filter = manual_filter
	var stable: bool = is_instance_valid(gate) and arena._coop_travel_serial == serial \
		and arena.sector_version == visit and arena.encounter == origin and arena._coop_travel_pending.is_empty() \
		and not expected_file.is_empty() and FileAccess.get_file_as_string(checkpoint) == expected_file
	check(stable, "Organica duo : traitement naturel rétabli, hors seuil aucune relance tardive ni écriture")
	return stable


func _organica_passage_state() -> Dictionary:
	var data := arena.organica.to_dict()
	# Le combat continue pendant l'attente du réseau ; on compare le reçu, le plan,
	# les appuis et la carte à l'instant de l'accord, pas les blessures du combat.
	data.erase("monsters")
	data.erase("heart_wounds")
	return data


const HALL_REWARD: StringName = &"boucle_de_garde"


func _organica_exit_sector() -> StringName:
	var plan: Dictionary = arena.organica.to_dict()["plan"]
	return StringName("organica_%d" % plan["exit"])


func _return_to_organica_hall() -> bool:
	var gate := arena.gate_by_id(&"sortie")
	var visit: int = arena.sector_version
	var serial := await _start_organica_gate_test(gate)
	return serial > 0 and await _coop_wait_crossing(BiomeLayout.ORGANICA_WAITING, "arrival", visit)


func _stash_organica_hall_offer() -> void:
	var sector := _organica_exit_sector()
	if arena.encounter != sector and (not arena._travel_to_sector(sector, "arrival")
			or not await wait_until(_coop_confirmed, 5.0)):
		check(false, "Organica duo : arrivée à la salle de sortie avant fermeture de l'hôte")
		return
	arena._add_reward(NetSync.HOST_SLOT, {"kind": &"bonus", "id": HALL_REWARD}, arena.sector_def()["entries"]["arrival"])
	var returned := await _return_to_organica_hall()
	var saved := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	var offers: Array = BiomeRoomState.read(saved.get("run", {}), sector).get("offers", [])
	check(returned and saved.get("sector") == BiomeLayout.ORGANICA_WAITING
		and offers.filter(func(offer: Dictionary) -> bool: return offer.get("id") == HALL_REWARD).size() == 1
		and arena._room_recovery_problem(saved).is_empty(),
		"Organica duo : vraie porte vers le hall, fichier de reprise valide avec une offre intacte")
	if not saved.is_empty():
		var copied := saved.duplicate(true)
		var other: Dictionary = saved["run"].duplicate(true)
		other["expedition"] += 1
		var foreign_seed: int = hash([saved["world"]["world_seed"], other["expedition"], "organica"])
		TestArena._stamp_organica_room_stock(other, OrganicaState.begin(foreign_seed))
		copied["run"][BiomeRoomState.FIELD] = other[BiomeRoomState.FIELD]
		check(arena._room_recovery_problem(saved).is_empty() and not arena._room_recovery_problem(copied).is_empty(),
			"Organica duo : plan et seuil inchangés, mais registre étranger refusé par l’hôte")


func _live_organica_hall_offers() -> Array[RewardPedestal]:
	var offers: Array[RewardPedestal] = []
	for node: Node in arena.actors.get_children():
		var p := node as RewardPedestal
		if p != null and p.offer_id == HALL_REWARD and p.owner_slot == NetSync.HOST_SLOT and not p.is_taken:
			offers.append(p)
	return offers


func _claim_organica_hall_offer() -> void:
	var sector := _organica_exit_sector()
	if not arena._travel_to_sector(sector, "arrival") or not await wait_until(_coop_confirmed, 5.0):
		check(false, "Organica duo : retour dans la salle d'offre après vrai redémarrage")
		return
	var offers := _live_organica_hall_offers()
	check(offers.size() == 1, "Organica duo : exactement une offre ramassable après redémarrage au hall")
	if offers.size() != 1:
		return
	var h := host_hero()
	h.use_device_input = false
	h.global_position = offers[0].global_position
	h.velocity = Vector2.ZERO
	var taken: Array[StringName] = []
	offers[0].taken.connect(func(_slot: int, _kind: StringName, id: StringName, _replaced: StringName) -> void:
		taken.append(id), CONNECT_ONE_SHOT)
	h.intent.interact_held = true
	var picked := await wait_until(func() -> bool: return taken.size() == 1, 2.0)
	h.intent.interact_held = false
	check(picked and taken == [HALL_REWARD] and h.stat_relics.count(HALL_REWARD) == 1,
		"Organica duo : maintien Interagir sur le piédestal, une seule relique accordée")
	# On quitte le processus sur le point EXACT écrit par la vraie porte,
	# sans revisite ni écriture de recette avant le prochain démarrage.
	var expected_visit: int = arena.sector_version + 1
	var returned := await _return_to_organica_hall()
	var saved := _organica_primary_hall_checkpoint(expected_visit)
	check(returned and _organica_checkpoint_has_consumed_offer(saved, sector),
		"Organica duo : point principal lisible au hall, bonne visite, relique portée et offre consommée")


func _organica_primary_hall_checkpoint(expected_visit: int) -> Dictionary:
	var saved := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	if not SaveStore.last_error.is_empty() or saved.is_empty():
		return {}  # ne pas accepter le secours ni un tableau vide par défaut
	if saved.get("sector") != BiomeLayout.ORGANICA_WAITING or saved.get("sector_version", -1) != expected_visit \
			or arena.encounter != BiomeLayout.ORGANICA_WAITING or arena.sector_version != expected_visit \
			or not arena.recovery_problem(saved).is_empty():
		return {}
	return saved


func _organica_checkpoint_has_consumed_offer(saved: Dictionary, sector: StringName) -> bool:
	if saved.is_empty():
		return false
	var room := BiomeRoomState.read(saved["run"], sector)
	var offers: Variant = room.get("offers")
	var bonuses: Variant = saved["heroes"].get(NetSync.HOST_SLOT, {}).get("bonus")
	return offers is Array and bonuses is Array and bonuses.count(HALL_REWARD) == 1 \
		and offers.all(func(offer: Dictionary) -> bool: return offer.get("id") != HALL_REWARD)


func _host_organica_consumed_resume() -> void:
	var ready := await wait_until(_coop_confirmed, 20.0)
	var restored: bool = ready and arena.organica != null \
		and arena.recovered_from.get("sector") == BiomeLayout.ORGANICA_WAITING
	var sector := _organica_exit_sector() if restored else &""
	var saved := _organica_primary_hall_checkpoint(arena.sector_version) if restored else {}
	var same: bool = restored and _organica_checkpoint_has_consumed_offer(saved, sector) \
		and host_hero().stat_relics.count(HALL_REWARD) == 1
	check(same, "Organica duo : nouveau processus hôte et invité, reprise du bon point avec relique")
	if same:
		var revisited := arena._travel_to_sector(sector, "arrival") and await wait_until(_coop_confirmed, 5.0)
		check(revisited and _live_organica_hall_offers().is_empty()
			and host_hero().stat_relics.count(HALL_REWARD) == 1,
			"Organica duo : après le redémarrage, la relique est portée une fois et le piédestal ne revient pas")
	await _lot7_finish()

## Coupe LE processus de jeu quand la vraie défaite est déjà affichée mais
## avant la moindre étape de retour au Refuge. La relance lit les mêmes fichiers.
func _organica_terminal_cut() -> void:
	var solo := _has_arg("--terminal-solo")
	var ready := false
	if solo:
		# Réutiliser uniquement la progression déjà vérifiée par la recette
		# #66 ; le solo crée lui-même son monde, son expédition et sa reprise.
		var sample := SaveStore.read(SaveStore.recovery_path(_arg("--terminal-fixture", "")), "reprise")
		var progress: Dictionary = sample.get("run", {})
		if progress.is_empty():
			check(false, "Organica défaite/coupure : fixture de progression du solo absente")
			_finish(1)
			return
		arena._take_gate(arena.gate_by_id(&"exit_a"))
		# Même remise à zéro du stock de salle que lors d’un changement de biome.
		for key: String in [BiomeRoomState.FIELD, BiomeRoomState.SHORTCUT_FIELD,
				"rooms_visited", "room_rewards", "puits_descent", "puits_layout_version"]:
			arena.run.erase(key)
		for key: String in ["biome", "boss_id", "biome_boss_defeated", "completed_biomes", "final_flow"]:
			if progress.has(key):
				arena.run[key] = progress[key]
		ready = arena._travel_to_sector(BiomeLayout.ORGANICA_WAITING, "arrival")
	else:
		ready = await wait_until(_coop_confirmed, 20.0)
	check(ready and arena.encounter == BiomeLayout.ORGANICA_WAITING and arena.organica != null
		and not arena.organica_split_trial and not arena.organica_mirror_trial,
		"Organica défaite/coupure : hall jouable, séparation désactivée")
	if not ready or arena.organica == null:
		await _lot7_finish()
		return
	var fault := _arg("--terminal-fault", "")
	var path := SaveStore.recovery_path(arena.save_dir)
	if fault == "foreign":
		await _check_foreign_terminal_recovery(path)
		await _lot7_finish()
		return
	var prior := SaveStore.read(path, "reprise")
	var model := arena.organica
	var interior := &""
	for room: int in model.to_dict()["plan"]["rooms"].size():
		if room != model.final_room() and model.monsters_in(room).any(func(id: int) -> bool:
			return model.bestiary.fate(id) == OrganicaBestiary.ALIVE):
			interior = StringName("organica_%d" % room)
			break
	var entered := interior != &"" and arena._travel_to_sector(interior, "arrival")
	if entered and not solo:
		entered = await wait_until(_coop_confirmed, 7.0)
	check(entered and not arena.organica_split_checkpoint_protected()
		and is_instance_valid(_mirror_first_beast(arena.actors)),
		"Organica défaite/coupure : véritable salle intérieure peuplée, chargée par le joueur")
	if not entered:
		await _lot7_finish()
		return
	var before := SaveStore.read(path, "reprise")
	var healthy := arena.recovery_problem(before)
	check(healthy.is_empty(), "Organica défaite/coupure : reprise saine avant la défaite (%s)" % healthy)
	if not healthy.is_empty():
		await _lot7_finish()
		return
	check(before.get("sector") == BiomeLayout.ORGANICA_WAITING and before.get("entry") == "arrival"
		and before.get("sector_version") == arena.sector_version and not before.get("failed", false),
		"Organica défaite/coupure : la reprise intérieure utilise l’entrée du hall à la visite en cours")
	var stale := before.duplicate(true)
	stale["sector_version"] = arena.sector_version - 1
	var wrong_biome := before.duplicate(true)
	wrong_biome["run"]["biome"] = String(BiomeLayout.PUITS)
	var wrong_model := before.duplicate(true)
	wrong_model["run"][TestArena.ORGANICA_FIELD]["seed"] = model.run_seed() + 1
	var wrong_expedition := before.duplicate(true)
	wrong_expedition["run"]["expedition"] = int(before["run"]["expedition"]) + 1
	check(arena._terminal_room_recovery_matches(before) and not arena._terminal_room_recovery_matches(stale)
		and not arena._terminal_room_recovery_matches(wrong_biome)
		and not arena._terminal_room_recovery_matches(wrong_model)
		and not arena._terminal_room_recovery_matches(wrong_expedition),
		"Organica défaite/coupure : jamais de défaite sur une ancienne visite, un autre biome ou un autre modèle")
	var injected := true
	if fault == "tmp":
		injected = DirAccess.make_dir_absolute(path + ".tmp") == OK
	elif fault == "backup":
		injected = not prior.is_empty() and prior.get("sector_version", -1) < arena.sector_version \
			and SaveStore.write(path + ".bak", "reprise", prior) \
			and DirAccess.make_dir_absolute(path + ".bak.tmp") == OK
	if fault == "backup" and injected:
		# La première tentative nettoie un .bak.tmp vide ; le conserver
		# non vide bloque aussi la deuxième, réservée à l’issue terminale.
		var block := FileAccess.open(path + ".bak.tmp/fixture", FileAccess.WRITE)
		injected = block != null
		if block != null:
			block.store_string("obstacle de test")
			block.close()
	if not fault.is_empty():
		check(injected, "Organica défaite/coupure : panne réelle de fichier injectée (%s)" % fault)
		if not injected:
			await _lot7_finish()
			return
	var host := host_hero()
	var guest := guest_hero()
	var beast := _mirror_first_beast(arena.actors)
	host.health.invulnerable_time = 0.0
	host.receive_hit(DamageInfo.make(host.health.max_hp + 1, &"recette_defaite_organica"), beast)
	if not solo:
		check(host.is_dead() and not guest.is_dead() and arena._respawn_timer < 0.0
			and SaveStore.read(path, "reprise") == before,
			"Organica défaite/coupure : l’hôte à terre seul ne modifie pas la reprise")
		guest.health.invulnerable_time = 0.0
		guest.receive_hit(DamageInfo.make(guest.health.max_hp + 1, &"recette_defaite_organica"), beast)
	if fault == "backup":
		# Le secours antérieur n'a pas pu être rafraîchi ; le principal
		# devient illisible avant la vraie fermeture du processus.
		var damaged := FileAccess.open(path, FileAccess.WRITE)
		if damaged == null:
			check(false, "Organica défaite/coupure : corruption de fixture impossible")
			await _lot7_finish()
			return
		damaged.store_string("principal illisible (recette)")
		damaged.close()
	var raw := SaveStore.read(path, "reprise")
	var expected := prior if fault == "backup" else before
	if not fault.is_empty():
		check(raw == expected and not raw.get("failed", false)
			and (fault != "backup" or SaveStore.last_error.contains("secours")),
			"Organica défaite/coupure : le fichier relu est bien encore antérieur à la défaite")
	var after := SaveStore.apply_recovery_defeat(path, raw)
	var preserved := after.duplicate(true)
	preserved.erase("failed")
	preserved.erase("fallen_this_run")
	var fallen: Array = after.get("fallen_this_run", [])
	var slots: Array = fallen.map(func(e: Dictionary) -> int: return int(e.get("slot", 0)))
	check(arena.encounter == interior and arena._respawn_timer > 0.0 and after.get("failed", false)
		and preserved == expected and slots.has(NetSync.HOST_SLOT) and (solo or slots.has(NetSync.GUEST_SLOT))
		and fallen.all(func(e: Dictionary) -> bool: return (e.get("sector") == String(interior)
			and e.get("cause") == "recette_defaite_organica")),
		"Organica défaite/coupure : défaite et héros tombés déjà écrits ; le reste du seuil est inchangé")
	var marker := _arg("--marker", "")
	_write_marker(JSON.stringify({"expedition": arena.run.get("expedition", 0),
		"cut_in_room": arena.encounter == interior and arena._respawn_timer > 0.0,
		"failed_on_disk": after.get("failed", false), "checks_failed": _failed}))
	if not FileAccess.file_exists(marker):
		check(false, "Organica défaite/coupure : preuve de coupure absente")
		await _lot7_finish()
		return
	print("NET COUPURE ORGANICA : processus arrêté dans la salle ", arena.encounter)
	OS.kill(OS.get_process_id())


func _check_foreign_terminal_recovery(path: String) -> void:
	var original := SaveStore.read(path, "reprise")
	var foreign := original.duplicate(true)
	var foreign_run: Dictionary = foreign.get("run", {})
	var new_exp := int(foreign_run.get("expedition", 0)) + 1
	foreign_run["expedition"] = new_exp
	var foreign_world: Dictionary = foreign.get("world", {})
	foreign_world["expeditions_started"] = new_exp
	var wrong_seed := original.duplicate(true)
	wrong_seed["world"]["world_seed"] = arena.world.world_seed + 1
	var setup: bool = original.get("sector") == arena.encounter and original.get("sector_version") == arena.sector_version \
		and arena._terminal_room_recovery_matches(original) and SaveStore.write(path, "reprise", foreign, true)
	check(setup, "Reprise étrangère : fichier substitué avec le même secteur et la même visite")
	if not setup:
		return
	var main_hash := FileAccess.get_sha256(path)
	var backup_hash := FileAccess.get_sha256(path + ".bak")
	host_hero().health.invulnerable_time = 0.0
	host_hero().receive_hit(DamageInfo.make(host_hero().health.max_hp + 1, &"recette_reprise_etrangere"), null)
	var raw := SaveStore.read(path, "reprise")
	var other_seed := SaveStore.apply_recovery_defeat(path, wrong_seed)
	check(host_hero().is_dead() and arena._respawn_timer > 0.0 and raw == foreign
		and FileAccess.get_sha256(path) == main_hash and FileAccess.get_sha256(path + ".bak") == backup_hash
		and not arena._terminal_room_recovery_matches(foreign) and not arena._terminal_room_recovery_matches(wrong_seed)
		and not SaveStore.apply_recovery_defeat(path, raw).get("failed", false) and not other_seed.get("failed", false)
		and SaveStore.apply_recovery_defeat(path, original).get("failed", false),
		"Reprise étrangère : ni fichier, ni secours, ni superposition modifiés pour une autre expédition ou graine")


func _organica_terminal_resume() -> void:
	var evidence: Variant = JSON.parse_string(FileAccess.get_file_as_string(_arg("--marker", "")))
	var witnessed: bool = evidence is Dictionary and evidence.get("cut_in_room", false)
	check(witnessed and evidence.get("failed_on_disk", false) and evidence.get("checks_failed", -1.0) == 0.0,
		"Organica défaite/relance : coupure réelle observée avant retour au Refuge")
	var exp_id := int(evidence.get("expedition", -1)) if evidence is Dictionary else -1
	var outcomes := arena.world.expedition_log.filter(func(e: Dictionary) -> bool: return e.get("expedition") == exp_id)
	check(arena.encounter == SectorDefs.START and exp_id > 0 and arena.run.get("expedition") == exp_id + 1
		and outcomes.size() == 1 and outcomes[0].get("outcome") == "echec"
		and not SaveStore.recovery_exists(arena.save_dir),
		"Organica défaite/relance : retour au Refuge, une seule défaite comptée, aucune reprise de la salle perdue")
	await _lot7_finish()


func _host_organica_ordinary_exit() -> void:
	await _exercise_organica_ordinary_exit()
	await _lot7_finish()


func _exercise_organica_ordinary_exit() -> void:
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready and arena.organica != null and not arena.organica_split_trial and not arena.organica_mirror_trial,
		"Organica ordinaire : deux instances connectées, séparation et miroir désactivés")
	if not ready or arena.organica == null:
		return
	if not await _coop_cross(&"organica_entree", StringName("organica_%d" % arena.organica.entry_room()), "arrival"):
		return
	var recovery := SaveStore.recovery_path(arena.save_dir)
	check(FileAccess.file_exists(recovery) and arena.quit_is_abandon() and arena.quit_effect() == &"abandon",
		"Organica ordinaire : une reprise existe mais la sortie volontaire annonce l’abandon")
	if _has_arg("--ordinary-death"):
		var host := host_hero()
		var guest := guest_hero()
		host.health.invulnerable_time = 0.0
		guest.health.invulnerable_time = 0.0
		host.receive_hit(DamageInfo.make(host.health.max_hp + 1, &"recette_chute"), null)
		await wait_s(0.2)
		check(host.is_dead() and not guest.is_dead() and not arena.pause_menu.visible
			and not SaveStore.read(recovery, "reprise").get("failed", false),
			"Organica ordinaire : hôte à terre, invité vivant ; ni menu spécial ni défaite")
		guest.receive_hit(DamageInfo.make(guest.health.max_hp + 1, &"recette_chute"), null)
		check(host.is_dead() and guest.is_dead() and arena._respawn_timer >= 0.0
			and arena.hud.banner == "Équipe à terre" and not arena.pause_menu.visible,
			"Organica ordinaire : défaite des deux héros, bilan habituel sans menu spécial")
		check(SaveStore.read(recovery, "reprise").get("failed", false),
			"Organica ordinaire : le seuil du hall enregistre la défaite avant le retour")
		var refuge := await wait_until(func() -> bool: return arena.encounter == SectorDefs.START and _coop_confirmed(), 6.0)
		check(refuge and not SaveStore.recovery_exists(arena.save_dir),
			"Organica ordinaire : retour commun au refuge et reprise effacée après la défaite")
	else:
		arena.quit_after_abandon = false  # vérifier les effets réels sans tuer le pilote
		arena.request_quit()
		check(arena.pause_menu._confirmed_quit_effect == &"abandon" and arena.pause_menu._btn_b.text.contains("abandonner"),
			"Organica ordinaire : fermer la fenêtre demande la confirmation d’abandon habituelle")
		arena.pause_menu._btn_b.pressed.emit()
		var refuge := await wait_until(func() -> bool: return arena.encounter == SectorDefs.START and _coop_confirmed(), 6.0)
		check(refuge and not SaveStore.recovery_exists(arena.save_dir),
			"Organica ordinaire : abandon confirmé, retour au refuge et reprise effacée")


func _host_organica_mirror_one() -> void:
	await _exercise_organica_mirror_one()
	SaveStore.test_track_write_ticks = false
	SaveStore.test_write_ticks.clear()
	SaveStore.test_count_write_path = ""
	SaveStore.test_count_all_writes = false
	await _lot7_finish()


func _exercise_organica_mirror_one() -> void:
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready and net.guest_supports_organica_split() and arena.encounter == BiomeLayout.ORGANICA_WAITING
		and arena.organica != null, "Organica miroir : reprise commune réelle, avec capacité de séparation")
	if not ready or arena.organica == null:
		return
	var model := arena.organica
	if not await _coop_cross(&"organica_entree", StringName("organica_%d" % model.entry_room()), "arrival"):
		return
	var source_beast: OrganicaBeast
	var gate: SectorGate
	# Choisir une vraie liaison réciproque avec des populations dans les
	# deux salles, sans fabriquer de portes ni de terrain pour la preuve.
	for room: int in model.to_dict()["plan"]["rooms"].size():
		if room == model.final_room() or model.monsters_in(room).is_empty():
			continue
		var candidate_sector := StringName("organica_%d" % room)
		if arena.encounter != candidate_sector:
			if not arena._travel_to_sector(candidate_sector, "arrival") or not await wait_until(_coop_confirmed, 7.0):
				continue
		source_beast = _mirror_first_beast(arena.actors)
		if not is_instance_valid(source_beast):
			continue
		for candidate: SectorGate in arena.gates:
			if candidate.is_open and candidate.visible and not candidate.contains(host_hero()) \
					and arena._organica_split_solo_gate(candidate) and arena._organica_split_round_trip(candidate):
				var to_room := TestArena._organica_room_id(candidate.data["to"])
				if model.monsters_in(to_room).any(func(id: int) -> bool:
					return model.bestiary.fate(id) == OrganicaBestiary.ALIVE):
					gate = candidate
					break
		if is_instance_valid(gate):
			break
	check(is_instance_valid(gate), "Organica miroir : une vraie porte entre deux salles avec monstres")
	if not is_instance_valid(gate):
		return
	var target: StringName = gate.data["to"]
	var source: ArenaRoomContext = arena._room_context
	var host := host_hero()
	var guest := guest_hero()
	var source_world := host.get_world_2d()
	var source_floor := source.level.get_children()
	var source_doors: Dictionary = arena.coop_gates_state()
	var source_chart := arena.organica_chart_view()
	var host_title := arena.hud.encounter_name
	var host_hud_layer := arena.hud.layer
	var host_foot := host.global_position
	var host_anchor := model.safe_position(OrganicaState.MAP_HOST_SLOT)
	var before := await report()
	host.health.invulnerable_time = 30.0
	guest.health.invulnerable_time = 30.0
	var legacy := _has_arg("--mirror-legacy")
	check(net.guest_supports_organica_mirror() != legacy, "Organica miroir : capacité explicite du client négociée")
	if legacy:
		guest.velocity = Vector2.ZERO
		guest.global_position = RunGraph.gate_foot(gate.data)
		await wait_s(SectorGate.HOLD_TIME + 1.0)
		var client := await report()
		check(not arena.organica_split_active() and arena._room_context == source and host.get_world_2d() == source_world
			and guest.get_world_2d() == source_world and client.get("enc") == source.sector
			and client.get("map", {}).get("ident") == before.get("map", {}).get("ident")
			and not client.get("split_rewards_frozen", true), "Organica miroir : client ordinaire, pas de séparation ni gel")
		return
	var collapse := _has_arg("--mirror-death")
	var recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
	var retry_case := not _arg("--mirror-retry", "").is_empty()
	var profiles := await _stage_split_rewards(recipient, retry_case) if not collapse else {}
	var remote_before := await report()
	guest.velocity = Vector2.ZERO
	guest.global_position = RunGraph.gate_foot(gate.data)
	var disk_before := _split_disk_fingerprints()
	SaveStore.test_all_write_calls = 0
	SaveStore.test_count_all_writes = true
	client_intent({"interact_held": true})
	var crossed := await wait_until(arena.organica_mirror_active, 5.0)
	client_intent({"interact_held": false})
	check(crossed and guest.get_world_2d() != source_world and host.get_world_2d() == source_world
		and arena._room_context == source and arena.sector_version == source.visit and arena.encounter == source.sector
		and arena.guest_view_sector() == target and arena.guest_view_visit() == source.visit + 1,
		"Organica miroir : la porte déplace uniquement l’invité ; les deux mondes simulent chez l’hôte")
	if not crossed:
		return
	var mount := arena._organica_split_destination
	source_beast.set_meta(&"net_id", SPLIT_FOREIGN_ACTOR)
	var loaded := await report_until(func(v: Dictionary) -> bool:
		return v.get("enc") == target and not v.get("map", {}).get("loading", true) and _coop_confirmed(), 7.0)
	var displayed: Dictionary = loaded.get("map", {})
	var host_view: Dictionary = loaded.get("heroes", {}).get(NetSync.HOST_SLOT, {})
	check(not loaded.is_empty() and displayed.get("ident") == arena.guest_view_identity()
		and displayed.get("coop_geometry") == arena.guest_view_identity().get("geometry")
		and displayed.get("sv") == mount.context.visit
		and displayed.get("gate_states") == arena.coop_gates_state()
		and host_view.get("ab", false) and host_view.get("p") == Vector2.ZERO
		and not loaded.get("organica_model_leaked", true) and not loaded.get("split_foreign_actor", true),
		"Organica miroir : vrai client sur la carte d’arrivée, portes et identité exactes, aucun acteur de l’hôte")
	if _has_arg("--diverge"):
		check(int(displayed.get("recv", 0)) > int(before.get("map", {}).get("recv", 0)),
			"Organica miroir : la grille autoritaire reçue est celle de la nouvelle salle de l’invité")
	var target_id := TestArena._organica_room_id(target)
	var chart_loaded := await report_until(func(v: Dictionary) -> bool:
		var chart: Dictionary = v.get("organica_chart", {})
		return chart.get("current", -1) == target_id and chart == model.chart(OrganicaState.MAP_GUEST_SLOT, target_id))
	check(not chart_loaded.is_empty() and arena.organica_chart_view() == source_chart
		and model.safe_position(OrganicaState.MAP_HOST_SLOT) == host_anchor
		and model.safe_position(OrganicaState.MAP_GUEST_SLOT).get("room", -1) == target_id,
		"Organica miroir : vraie carte personnelle reçue par l’invité ; carte et appui hôte inchangés")
	var still := host.global_position.distance_to(host_foot) < 12.0
	if not still:
		print("NET miroir diag pieds : ", host_foot, " -> ", host.global_position)
	check(still and arena.hud.encounter_name == host_title and arena.hud.layer == host_hud_layer
		and mount.view.get_parent() == mount and mount._camera == null and arena.hud.partner == null,
		"Organica miroir : déplacement invité sans téléportation de l’hôte ni seconde caméra chez lui")
	if loaded.is_empty():
		return
	var guest_start := guest.global_position
	var move_guest := _mirror_open_direction(guest, 46.0)
	var move_host := _mirror_open_direction(host, 46.0)
	host.intent.move = move_host
	client_intent({"move": move_guest})
	var moved := await wait_until(func() -> bool:
		return absf(guest.global_position.x - guest_start.x) > 8.0 and absf(host.global_position.x - host_foot.x) > 8.0, 3.0)
	host.intent.move = 0.0
	client_intent({"move": 0.0})
	var moved_view := await report_until(func(v: Dictionary) -> bool:
		var foot: Vector2 = v.get("local_pos", guest_start)
		return absf(foot.x - guest_start.x) > 8.0 and foot.distance_to(guest.global_position) < 32.0)
	check(moved and not moved_view.is_empty() and moved_view.get("pred_on", false)
		and guest.get_world_2d() == mount.view.world_2d,
		"Organica miroir : vrai mouvement réseau et prédiction invitée ; l’hôte se déplace toujours de son côté")
	var arrival_beast := _mirror_first_beast(mount.context.actors)
	if is_instance_valid(arrival_beast) and is_instance_valid(source_beast):
		await _mirror_shot(guest, arrival_beast, source_beast, mount.context.actors)
	else:
		check(false, "Organica miroir : un monstre réel dans chaque salle avant le tir")
	var gates_unchanged := true
	for g: SectorGate in source.gates:
		var was: Array = source_doors.get(String(g.id()), [])
		gates_unchanged = gates_unchanged and was == [g.is_open, snappedf(g.hold, 0.01), g.visible]
	arena.write_recovery(arena._room_entry)
	check(gates_unchanged and source.level.get_children() == source_floor and arena.camera.is_current()
		and arena.hud.encounter_name == host_title and net.organica_reward_fence_ready()
		and loaded.get("split_rewards_frozen", false) and SaveStore.test_all_write_calls == 0
		and _split_disk_fingerprints() == disk_before,
		"Organica miroir : scène, portes et caméra de départ intactes ; gains gelés et seuil commun inchangé")

	if collapse:
		await _check_organica_mirror_death(mount, disk_before, remote_before)
	else:
		net._coop_reward_retry_ms = 0  # aucun délai de fixture ne masque le gel
		if _arg("--mirror-retry", "") not in ["host", "guest"]:
			c_split_reward_ack.rpc_id(net._guest_peer, false)
		await _check_organica_mirror_return(mount, disk_before, profiles, recipient, before.get("map", {}))


func _check_organica_mirror_death(mount: OrganicaSplitDestination,
		disk_before: Array[String], remote_before: Dictionary) -> void:
	var guest := guest_hero()
	var host := host_hero()
	var beast := _mirror_first_beast(mount.context.actors)
	check(is_instance_valid(beast) and is_instance_valid(mount.return_gate), "Organica chute : ennemi et porte de la salle distante")
	if not is_instance_valid(beast) or not is_instance_valid(mount.return_gate):
		return
	# Vraie chute par le chemin PV → signal d’arène, dans le monde autoritaire de l’invité.
	guest.health.invulnerable_time = 0.0
	guest.receive_hit(DamageInfo.make(guest.health.max_hp + 1, &"recette_chute_miroir"), beast)
	guest.global_position = RunGraph.gate_foot(mount.return_gate.data)
	var view := await report_until(func(v: Dictionary) -> bool:
		return v.get("heroes", {}).get(NetSync.GUEST_SLOT, {}).get("s") == Hero.State.DEAD \
			and String(v.get("banner", "")).contains("dernier seuil commun"))
	await wait_s(SectorGate.HOLD_TIME + 0.15)
	check(guest.is_dead() and not host.is_dead() and arena.organica_mirror_active()
		and _coop_confirmed() and arena._respawn_timer < 0.0 and mount.return_gate.hold == 0.0
		and not view.is_empty() and view.get("split_rewards_frozen", false)
		and view.get("split_profile") == remote_before.get("split_profile"),
		"Organica chute : invité seul à terre, ni passage ni défaite d’équipe ni dégel des gains")
	check(arena.hud.banner == TestArena.ORGANICA_MIRROR_GUEST_DOWN_HINT
		and not arena.pause_menu.visible and not arena.quit_is_abandon()
		and arena.quit_warning() == TestArena.ORGANICA_SPLIT_RECOVERY_WARNING
		and SaveStore.test_all_write_calls == 0 and _split_disk_fingerprints() == disk_before,
		"Organica chute : l’hôte voit comment reprendre, sans sortie forcée ; sauvegarde inchangée")
	arena.toggle_pause()
	arena.pause_menu._btn_menu.pressed.emit()
	check(arena.pause_menu._confirmed_quit_effect == &"checkpoint"
		and not arena.pause_menu._btn_b.text.contains("Abandonner"),
		"Organica chute : le chemin indiqué propose une sortie protégée, pas un abandon")
	arena.pause_menu.close()


func _check_organica_mirror_return(mount: OrganicaSplitDestination, disk_before: Array[String],
		profiles: Dictionary, recipient: String, origin_map: Dictionary) -> void:
	var guest := guest_hero()
	var host := host_hero()
	var source := arena._room_context
	var source_world := host.get_world_2d()
	var doors := source.gates.duplicate()
	var terrain := source.level.get_children()
	var host_anchor := arena.organica.safe_position(OrganicaState.MAP_HOST_SLOT)
	var checkpoint := SaveStore.recovery_path(arena.save_dir)
	var guest_visit := mount.context.visit
	var joined_visit := guest_visit + 1
	var gate := mount.return_gate
	check(is_instance_valid(gate) and gate.data["to"] == source.sector
		and mount.context.gates.filter(func(g: SectorGate) -> bool: return g.is_open) == [gate],
		"Organica miroir retour : seule la vraie porte vers l’hôte est ouverte")
	if not is_instance_valid(gate):
		return
	var expected := arena._organica_split_return_foot(mount, host, OrganicaState.MAP_HOST_SLOT)
	check(expected.is_finite(), "Organica miroir retour : appui d’arrivée valide dans la salle conservée")
	if not expected.is_finite():
		return
	var old_mount: WeakRef = weakref(mount)
	var old_level: WeakRef = weakref(mount.context.level)
	var safe_guest := guest.global_position
	guest.global_position = RunGraph.gate_foot(gate.data)
	guest.velocity = Vector2.ZERO
	client_intent({"interact_held": true})
	var started := await wait_until(func() -> bool: return gate.hold >= 0.25, 2.0)
	guest.global_position = safe_guest
	guest.velocity = Vector2.ZERO
	await wait_s(0.25)
	check(started and arena.organica_mirror_active() and gate.hold == 0.0
		and SaveStore.test_all_write_calls == 0,
		"Organica miroir retour : sortir du seuil annule le maintien")
	if not arena.organica_mirror_active():
		return
	guest.global_position = RunGraph.gate_foot(gate.data)
	guest.velocity = Vector2.ZERO
	host.health.invulnerable_time = 10.0
	guest.health.invulnerable_time = 10.0
	var near_return := await wait_until(func() -> bool: return is_instance_valid(gate) and gate.hold >= 0.58, 2.0)
	check(near_return, "Organica miroir retour : maintien accepté après une nouvelle entrée")
	if not near_return:
		return
	var old_snapshot := net.build_snapshot()
	var host_track: Array[Vector2] = [host.global_position]
	var largest_step: Array[float] = [0.0]
	var track_host := func() -> void:
		largest_step[0] = maxf(largest_step[0], host.global_position.distance_to(host_track[0]))
		host_track[0] = host.global_position
	get_tree().physics_frame.connect(track_host)
	SaveStore.test_count_write_path = checkpoint
	SaveStore.test_count_write_calls = 0
	net.test_hold_snapshots(1850)
	var returned := await wait_until(func() -> bool: return not arena.organica_mirror_active(), 2.0)
	client_intent({"interact_held": false})
	track_host.call()
	get_tree().physics_frame.disconnect(track_host)
	check(returned and arena.sector_version == joined_visit and source.visit == joined_visit
		and arena._room_context == source and host.get_world_2d() == source_world
		and guest.get_world_2d() == source_world and guest.get_parent() == arena
		and guest.global_position.distance_to(expected) < 8.0 and largest_step[0] < 16.0
		and old_mount.get_ref() == null and old_level.get_ref() == null
		and source.level.get_children() == terrain and source.gates == doors and arena.camera.is_current(),
		"Organica miroir retour : seul l’invité change de monde ; la scène et la caméra hôte restent en place")
	var early := await report()
	check(returned and arena._organica_mirror_reunion_pending and arena.organica_split_checkpoint_protected()
		and net._guest_gated() and early.get("map", {}).get("sv", -1) == guest_visit
		and early.get("split_rewards_frozen", false) and early.get("split_profile") == profiles.get("guest")
		and SaveStore.test_all_write_calls == 0 and _split_disk_fingerprints() == disk_before,
		"Organica miroir retour : le vrai invité voit encore sa salle, aucune écriture ni gain avant sa confirmation")
	var retry_case := _arg("--mirror-retry", "")
	var attempts := 1
	if not returned:
		net.test_hold_snapshots(0)
		return
	host.use_device_input = false
	if not retry_case.is_empty():
		attempts = 3  # deux échecs réels et une seule réussite
		SaveStore.test_write_ticks.clear()
		SaveStore.test_track_write_ticks = true
		var tmp := checkpoint + ".tmp"
		var blocked := DirAccess.make_dir_absolute(tmp) == OK
		net.test_hold_snapshots(0)
		check(blocked, "Organica nouvel essai : obstruction réelle du fichier temporaire")
		if not blocked:
			return
		var failed := await wait_until(func() -> bool: return SaveStore.test_write_ticks.size() >= 1, 5.0)
		if retry_case == "menu":
			arena.pause_menu.open_menu_confirmation()
			check(arena.pause_menu.visible and arena.pause_menu._confirmed_quit_effect == &"checkpoint"
				and arena.pause_menu._btn_a.has_focus(),
				"Organica nouvel essai : vraie confirmation ouverte pendant l’échec ; annulation par défaut")
		var denied := await report()
		var old_travel := arena._coop_travel_serial
		var next_gate: SectorGate
		for candidate: SectorGate in arena.gates:
			if candidate.is_open and candidate.visible and candidate.data.get("to") == old_snapshot["e"]:
				next_gate = candidate
				break
		var blocked_hold := false
		if is_instance_valid(next_gate):
			var host_before := host.global_position
			var guest_before := guest.global_position
			_coop_travel_place(RunGraph.gate_foot(next_gate.data))
			host.intent.interact_held = true
			await get_tree().physics_frame
			await get_tree().physics_frame
			host.intent.interact_held = false
			blocked_hold = is_instance_valid(next_gate) and next_gate.hold == 0.0
			host.global_position = host_before
			guest.global_position = guest_before
			host.velocity = Vector2.ZERO
			guest.velocity = Vector2.ZERO
		var failed_twice := await wait_until(func() -> bool: return SaveStore.test_write_ticks.size() >= 2, 4.0)
		var gap := SaveStore.test_write_ticks[1] - SaveStore.test_write_ticks[0] if failed_twice else -1
		check(failed_twice and gap >= 1000,
			"Organica nouvel essai : deux tentatives réelles séparées d’au moins 1 000 ms (%d ms)" % gap)
		check(failed and _coop_confirmed() and SaveStore.test_count_write_calls == 2
			and arena.organica_split_checkpoint_protected() and arena._organica_mirror_reunion_pending
			and blocked_hold and is_instance_valid(next_gate) and next_gate.hold == 0.0
			and arena._coop_travel_serial == old_travel and arena._coop_travel_pending.is_empty()
			and _split_disk_fingerprints() == disk_before and denied.get("split_rewards_frozen", false)
			and denied.get("split_profile") == profiles.get("guest")
			and denied.get("split_gain_acks", -1) == 0
			and _split_profile() == profiles.get("host"),
			"Organica nouvel essai : deux échecs après carte confirmée ; aucune écriture durable, porte et gains gelés")
		check(DirAccess.remove_absolute(tmp) == OK,
			"Organica nouvel essai : l’écriture redevient possible sans quitter ni changer de visite")
	else:
		net.test_hold_snapshots(0)
	var arrived := await report_until(func(v: Dictionary) -> bool:
		return (v.get("enc") == source.sector and v.get("map", {}).get("sv", -1) == joined_visit
			and not v.get("map", {}).get("loading", true) and _coop_confirmed()
			and not arena.organica_split_checkpoint_protected()), 6.0)
	var new_map: Dictionary = arrived.get("map", {})
	var host_view: Dictionary = arrived.get("heroes", {}).get(NetSync.HOST_SLOT, {})
	check(not arrived.is_empty() and new_map.get("ident") == origin_map.get("ident")
		and new_map.get("coop_geometry") == origin_map.get("coop_geometry")
		and new_map.get("gate_states") == origin_map.get("gate_states") and not host_view.get("ab", true)
		and not arena.organica_split_checkpoint_protected(),
		"Organica miroir retour : même terrain commun et hôte visible à la nouvelle visite monotone")
	net._rpc_snapshot.rpc_id(net._guest_peer, old_snapshot)
	await wait_s(0.35)
	var after_late := await report()
	check(after_late.get("enc") == source.sector and after_late.get("map", {}).get("sv", -1) == joined_visit,
		"Organica miroir retour : un paquet de l’ancienne salle n’annule pas la visite confirmée")
	var saved := SaveStore.read(checkpoint, "reprise")
	var stored := OrganicaState.from_dict(saved.get("run", {}).get(TestArena.ORGANICA_FIELD, {}))
	check(SaveStore.test_count_write_calls == attempts and saved.get("sector") == BiomeLayout.ORGANICA_WAITING
		and saved.get("sector_version") == joined_visit and stored != null
		and stored.safe_position(OrganicaState.MAP_HOST_SLOT) == host_anchor
		and stored.safe_position(OrganicaState.MAP_GUEST_SLOT) == {
			"room": TestArena._organica_room_id(source.sector), "feet": expected},
		"Organica miroir retour : une seule reprise commune avec les deux appuis corrects")
	if not retry_case.is_empty():
		var batches: Dictionary = saved.get("coop_threshold_rewards", {})
		check(batches.get("host", {}).has(SPLIT_HOST) and batches.get(recipient, {}).has(SPLIT_GUEST),
			"Organica nouvel essai : le seuil validé contient les deux reçus jusque-là seulement en mémoire")
	if retry_case == "menu":
		var tree := get_tree()
		var paths := _split_disk_paths()
		var before_menu := _split_file_hashes(paths)
		var write_count := SaveStore.test_all_write_calls
		SaveStore.test_track_write_ticks = false  # le pilote est libéré au changement de scène
		SaveStore.test_write_ticks.clear()
		SaveStore.test_count_write_path = ""
		check(arena.pause_menu.visible and arena.pause_menu.confirming
			and arena.pause_menu._confirmed_quit_effect == &"checkpoint" and arena.quit_effect() == &"checkpoint"
			and arena.pause_menu._btn_b.text.contains("Conserver le seuil"),
			"Organica nouvel essai : le dialogue ouvert garantit encore la conservation du nouveau seuil durable")
		GameSettings.intro_seen = true  # fixture : tester le vrai menu, pas le premier accueil
		var passed := _passed
		var failed := _failed
		tree.scene_changed.connect(func() -> void:
			var menu := tree.current_scene as MainMenu
			var resume := menu.find_child("ResumeExpedition", true, false) as Button if menu != null else null
			var unchanged := true
			for i: int in paths.size():
				var hash := FileAccess.get_sha256(paths[i]) if FileAccess.file_exists(paths[i]) else ""
				unchanged = unchanged and hash == before_menu[i]
			var ok: bool = resume != null and resume.is_visible_in_tree() and not resume.disabled \
				and unchanged and SaveStore.test_all_write_calls == write_count \
				and SaveStore.read(checkpoint, "reprise").get("sector_version") == joined_visit
			SaveStore.test_count_all_writes = false
			print("NET %s Organica nouvel essai : le vrai bouton revient au menu, nouveau seuil inchangé et Reprendre disponible" %
				["ok   " if ok else "ECHEC"])
			print("NETRESULT: %d ok, %d echec(s)" % [passed + int(ok), failed + int(not ok)])
			var code := 0 if ok and failed == 0 else 1
			tree.create_timer(0.35).timeout.connect(func() -> void: tree.quit(code)), CONNECT_ONE_SHOT)
		arena.pause_menu._btn_b.pressed.emit()
		await tree.create_timer(5.0).timeout
		check(false, "Organica nouvel essai : le bouton n’a pas ouvert le menu")
		return
	if retry_case == "host":
		var peer := await report()
		check(peer.get("split_hold_ack", false) and peer.get("split_gain_acks", -1) == 0
			and net._coop_pending_batch(recipient).has(SPLIT_GUEST),
			"Organica nouvel essai : coupure de l’hôte après reprise persistée, avant acquittement invité")
		if _failed == 0:
			_write_marker(JSON.stringify({"visit": joined_visit, "profiles": profiles}))
			print("NET COUPURE ORGANICA : hôte arrêté après l’écriture de réunion")
			OS.kill(OS.get_process_id())
		return
	if retry_case == "guest":
		var paid := await report_until(func(v: Dictionary) -> bool:
			return (v.get("split_profile", {}).get("guest", false)
				and v.get("split_hold_ack", false) and v.get("split_gain_acks", -1) == 0), 6.0)
		var previous := net._guest_peer
		check(not paid.is_empty() and net._coop_pending_batch(recipient).has(SPLIT_GUEST),
			"Organica nouvel essai : invité payé, lot encore en attente côté hôte")
		if paid.is_empty():
			return
		c_mirror_retry_guest_crash.rpc_id(previous)
		var disconnected := await wait_until(func() -> bool: return not net.guest_connected(), 12.0)
		check(disconnected, "Organica nouvel essai : coupure de l’invité constatée par le pair ENet")
		if not disconnected:
			return
		_write_marker("invite deconnecte")
		var rejoined := await wait_until(func() -> bool:
			return _coop_confirmed() and net._guest_peer != previous, 20.0)
		check(rejoined and arena.sector_version == joined_visit and SaveStore.test_count_write_calls == attempts,
			"Organica nouvel essai : même invité relancé, aucune réécriture du seuil de réunion")
		if not rejoined:
			return
	await _check_split_rewards(recipient, profiles)
	# Une fois la reprise unique vérifiée, une vraie porte commune doit
	# encore pouvoir annoncer V+3. Aucun numéro ne revient à la visite V.
	var onward: SectorGate
	for candidate: SectorGate in arena.gates:
		if candidate.is_open and candidate.visible and candidate.data.get("to") == old_snapshot["e"]:
			onward = candidate
			break
	check(is_instance_valid(onward), "Organica miroir retour : un passage commun reste possible")
	if is_instance_valid(onward):
		var next_sector: StringName = onward.data["to"]
		var next_entry: String = onward.data["entry"]
		_coop_travel_place(RunGraph.gate_foot(onward.data))
		# Le pilote hôte tient l'action jusqu'au nettoyage de _coop_wait_crossing.
		host.intent.interact_held = true
		await _coop_wait_crossing(next_sector, next_entry, joined_visit)




@rpc("authority", "call_remote", "reliable")
func c_mirror_retry_guest_crash() -> void:
	if not net.is_client() or not _has_arg("--mirror-guest-crash") or not net.test_hold_coop_reward_ack:
		return
	var payload := SaveStore.read(arena.profile_path, PlayerProfile.KIND)
	var durable := PlayerProfile.from_dict(payload)
	if not payload.is_empty() and durable.coop_receipts.has(SPLIT_GUEST) \
			and not net.test_profile_reward_acks.has(SPLIT_GUEST):
		print("NET COUPURE ORGANICA : invité arrêté après profil écrit et avant son accusé")
		OS.kill(OS.get_process_id())


func _host_organica_mirror_restarted() -> void:
	var evidence: Variant = JSON.parse_string(FileAccess.get_file_as_string(_arg("--marker", "")))
	var saved := SaveStore.read(SaveStore.recovery_path(arena.save_dir), "reprise")
	check(evidence is Dictionary and not saved.is_empty() and arena.organica != null
		and saved.get("sector_version", -1) == int(evidence.get("visit", -2)),
		"Organica nouvel essai : le nouveau processus hôte reprend le seuil écrit à la réunion")
	if evidence is Dictionary:
		var ready := await wait_until(_coop_confirmed, 20.0)
		check(ready, "Organica nouvel essai : vraie reconnexion au nouveau processus hôte")
		if ready:
			await _check_split_rewards(net.coop_reward_recipient(NetSync.GUEST_SLOT), evidence["profiles"])
	await _lot7_finish()


func _mirror_first_beast(parent: Node2D) -> OrganicaBeast:
	for child: Node in parent.get_children():
		if child is OrganicaBeast and child.is_alive():
			return child
	return null


func _mirror_open_direction(hero: Hero, distance: float) -> float:
	var p := hero.global_position + Vector2(0, -17)
	for direction: float in [1.0, -1.0] if p.x < 260.0 else [-1.0, 1.0]:
		var ray := PhysicsRayQueryParameters2D.create(p, p + Vector2(distance * direction, 0), Combat.WORLD_MASK)
		if hero.get_world_2d().direct_space_state.intersect_ray(ray).is_empty():
			return direction
	return 0.0


func _mirror_shot(guest: Hero, local: OrganicaBeast, far: OrganicaBeast, parent: Node2D) -> void:
	var foot: Vector2 = arena.organica.safe_position(OrganicaState.MAP_GUEST_SLOT).get("feet")
	guest.global_position = foot
	guest.velocity = Vector2.ZERO
	await wait_s(0.25)
	var direction := _mirror_open_direction(guest, 43.0)
	check(direction != 0.0, "Organica miroir : ligne de tir dégagée dans la salle d’arrivée")
	if direction == 0.0:
		return
	local.set_physics_process(false)
	far.set_physics_process(false)
	local.health.invulnerable_time = 0.0
	local.set_meta(&"net_id", MIRROR_TARGET_ACTOR)
	far.health.invulnerable_time = 0.0
	local.global_position = guest.global_position + Vector2(
		35.0 * direction, MageKit.MUZZLE.y + local.body_size.y * 0.5)
	far.global_position = local.global_position
	var old_local := local.health.hp
	var old_far := far.health.hp
	var launched: Array[Vector2] = []
	var launched_from_guest := func(node: Node) -> void:
		if node is Projectile and node.info != null and node.info.source_slot == NetSync.GUEST_SLOT:
			launched.append(node.velocity)
	parent.child_entered_tree.connect(launched_from_guest)
	guest.facing = int(direction)
	client_intent({"attack_pressed": true, "attack_held": true, "aim": Vector2(direction, 0)})
	var fired := await wait_until(func() -> bool:
		return is_instance_valid(local) and local.health.hp < old_local and local.last_hero_hit_slot == NetSync.GUEST_SLOT, 3.0)
	client_intent({"attack_pressed": false, "attack_held": false, "aim": Vector2.ZERO})
	parent.child_entered_tree.disconnect(launched_from_guest)
	var visible_hit := await report_until(func(v: Dictionary) -> bool:
		return int(v.get("mirror_target_hp", -1)) == local.health.hp, 3.0)
	check(fired and not launched.is_empty() and far.health.hp == old_far
		and not visible_hit.is_empty() and not visible_hit.get("split_foreign_actor", true),
		"Organica miroir : le tir du vrai client touche le monstre de sa salle, jamais celui aux mêmes coordonnées chez l’hôte")
	if is_instance_valid(local):
		local.set_physics_process(true)
	if is_instance_valid(far):
		far.set_physics_process(true)


func _host_organica_split_one() -> void:
	await _exercise_organica_split_one()
	SaveStore.test_count_write_path = ""
	SaveStore.test_count_all_writes = false
	await _lot7_finish()


func _exercise_organica_split_one() -> void:
	var ready := await wait_until(_coop_confirmed, 20.0)
	check(ready and net.guest_supports_organica_split() and arena.encounter == BiomeLayout.ORGANICA_WAITING
		and arena.organica != null, "Organica séparation : hôte et invité sur la reprise commune, capacité négociée")
	if not ready or arena.organica == null:
		return
	var model: OrganicaState = arena.organica
	var first := StringName("organica_%d" % model.entry_room())
	if not await _coop_cross(&"organica_entree", first, "arrival"):
		return
	var room_id: int = -1
	var plan: Dictionary = model.to_dict()["plan"]
	for room: int in plan["rooms"].size():
		if model.standing_heart(room) != &"":
			room_id = room
			break
	check(room_id >= 0, "Organica séparation : une salle intérieure peuplée est disponible")
	if room_id < 0:
		return
	var sector := StringName("organica_%d" % room_id)
	var entered: bool = arena._travel_to_sector(sector, "arrival") and await wait_until(_coop_confirmed, 5.0)
	check(entered, "Organica séparation : salle de départ commune installée et confirmée")
	if not entered:
		return
	var gate: SectorGate
	for candidate: SectorGate in arena.gates:
		if candidate.is_open and candidate.visible and not candidate.contains(guest_hero()) \
				and arena._organica_split_solo_gate(candidate):
			gate = candidate
			break
	var beast: OrganicaBeast
	var heart: OrganicaHeart
	for n: Node in arena.actors.get_children():
		if n is OrganicaBeast:
			beast = n
		elif n is OrganicaHeart:
			heart = n
	check(is_instance_valid(gate) and is_instance_valid(beast) and is_instance_valid(heart),
		"Organica séparation : vraie porte, cœur et monstre d’origine")
	if not is_instance_valid(gate) or not is_instance_valid(beast) or not is_instance_valid(heart):
		return
	heart._die()  # la mutation n'est pas autorisée à déformer la salle occupée par l'invité
	var destination: StringName = gate.data["to"]
	var source: ArenaRoomContext = arena._room_context
	var visit: int = source.visit
	var terrain: Array[Node] = source.level.get_children()
	var doors := source.gates.duplicate()
	var checkpoint := SaveStore.recovery_path(arena.save_dir)
	var bytes := FileAccess.get_file_as_string(checkpoint)
	var anchor := model.safe_position(OrganicaState.MAP_GUEST_SLOT)
	var recipient := net.coop_reward_recipient(NetSync.GUEST_SLOT)
	var profiles := await _stage_split_rewards(recipient)
	var before := await report()
	# Un vrai lot déjà préparé prend du retard dans le transport. Le pilote
	# contourne uniquement le filtre d'émission de l'hôte pour prouver le
	# second verrou (réception réelle du client), pas son écriture ou ACK.
	var late_batch := net._coop_pending_batch(recipient)
	var late_peer := net._guest_peer
	var late_sent_in_split := [false]
	get_tree().create_timer(1.8).timeout.connect(func() -> void:
		if late_peer == net._guest_peer:
			late_sent_in_split[0] = arena.organica_split_active()
			net._rpc_guest_rewards.rpc_id(late_peer, {"coop_receipts_v4": late_batch}))
	SaveStore.test_count_write_path = checkpoint
	SaveStore.test_count_write_calls = 0
	SaveStore.test_count_all_writes = true
	SaveStore.test_all_write_calls = 0
	var disk_before := _split_disk_fingerprints()
	var exit_mode := _arg("--organica-split-exit", "")
	host_hero().health.invulnerable_time = 8.0
	host_hero().global_position = RunGraph.gate_foot(gate.data)
	host_hero().velocity = Vector2.ZERO
	host_hero().intent.interact_held = true
	var crossed := await wait_until(arena.organica_split_active, 4.0)
	host_hero().intent.interact_held = false
	if not crossed:
		print("NET séparation porte : ", gate.id(), " | ", host_hero().global_position, " | ", guest_hero().global_position,
			" | appui ", anchor, " | ", model.pending_contraction())
	check(crossed and arena._organica_split_destination.context.sector == destination
		and arena._organica_split_destination.context.visit == visit + 1
		and host_hero().get_world_2d() != guest_hero().get_world_2d()
		and host_hero().get_parent() == arena._organica_split_destination.context.actors
		and model.safe_position(OrganicaState.MAP_HOST_SLOT).get("room", -1) == TestArena._organica_room_id(destination),
		"Organica séparation : la vraie porte déplace l’hôte seul dans une autre salle active")
	if not crossed:
		return
	var after := await report_until(func(v: Dictionary) -> bool:
		return v.get("heroes", {}).get(NetSync.HOST_SLOT, {}).get("ab", false) \
			and v.get("map", {}).get("sv", -1) == visit)
	var old_map: Dictionary = before.get("map", {})
	var new_map: Dictionary = after.get("map", {})
	check(not new_map.is_empty() and after.get("enc") == sector and old_map.get("coop_geometry") == new_map.get("coop_geometry")
		and old_map.get("ident") == new_map.get("ident") and old_map.get("gate_states") == new_map.get("gate_states")
		and not after.get("organica_model_leaked", true) and arena._room_context == source and arena.sector_version == visit,
		"Organica séparation : l’invité garde sa visite, sa carte et ses portes, sans l’hôte dans sa pièce")
	# Entrée de combat posée pour la recette, mais tir de Mage envoyé par le vrai canal invité.
	var guest := guest_hero()
	var guest_start := guest.global_position
	var motion := -1.0 if guest_start.x > 260.0 else 1.0
	client_intent({"move": motion})
	var moving := await wait_until(func() -> bool: return absf(guest.global_position.x - guest_start.x) > 5.0, 3.0)
	client_intent({"move": 0.0})
	check(moving and guest.get_parent() == arena and guest.get_world_2d() == source.level.get_world_2d(),
		"Organica séparation : les commandes de l’invité font toujours bouger son héros dans la salle d’origine")
	var distant := OrganicaPopulation.create(&"anticorps", OrganicaBestiary.ORIGINEL, model.hostility(), -1)
	arena._organica_split_destination.context.actors.add_child(distant)
	distant.set_physics_process(false)
	distant.set_meta(&"net_id", SPLIT_FOREIGN_ACTOR)
	if exit_mode.is_empty():
		await _guest_strikes_after_split(beast, distant)
	arena.write_recovery("arrival")  # le lot ne remplace jamais le dernier seuil commun
	check(is_instance_valid(beast) and beast.get_parent() == source.actors and source.level.get_children() == terrain
		and source.gates == doors and model.safe_position(OrganicaState.MAP_GUEST_SLOT) == anchor
		and model.pending_contraction() == room_id and not bytes.is_empty()
		and FileAccess.get_file_as_string(checkpoint) == bytes,
		"Organica séparation : monstre, terrain, portes, appui et reprise d’origine conservés ; contraction différée")
	net._coop_reward_retry_ms = 0  # aucun délai de fixture ne masque la suspension
	c_split_reward_ack.rpc_id(net._guest_peer, false)
	var during := await report_until(func(v: Dictionary) -> bool:
		return v.get("split_hold_ack", true) == false and v.get("split_frozen_receives", 0) > 0)
	check(late_sent_in_split[0] and net.organica_reward_fence_ready()
		and during.get("split_rewards_frozen", false) and during.get("split_frozen_receives", 0) == 1
		and during.get("split_profile_writes", -1) == before.get("split_profile_writes", -2)
		and during.get("split_gain_acks", -1) == 0
		and during.get("split_profile") == profiles.get("guest"),
		"Organica gains : le vrai client reçoit le lot retardé sans écriture ni ACK du nouveau reçu")
	await wait_s(0.35)  # laisse l'acquittement réel arriver à l'hôte
	var pending := SaveStore.read(net._coop_reward_path, "gains_coop_v4").get("pending", {}) as Dictionary
	check(not during.is_empty() and _split_profile() == profiles.get("host") \
		and during.get("split_profile") == profiles.get("guest") \
		and FileAccess.get_sha256(net._coop_reward_path) == profiles.get("gains") \
		and pending.get(recipient, {}).has(SPLIT_PRIOR) and pending.get(recipient, {}).has(SPLIT_GUEST) \
		and pending.get("host", {}).has(SPLIT_HOST),
		"Organica séparation : profils et .gains inchangés malgré un lot en attente et un vrai reçu tardif")

	var mounted := arena._organica_split_destination
	var return_gate := mounted.return_gate
	check(is_instance_valid(return_gate) and return_gate.data["to"] == sector \
		and mounted.context.gates.filter(func(g: SectorGate) -> bool: return g.is_open) == [return_gate],
		"Organica retour : seule la vraie porte vers le seuil commun est ouverte")
	if not is_instance_valid(return_gate):
		return
	var host := host_hero()
	if exit_mode == "mort":
		# PV réduits pour le montage, sans invulnérabilité : l’attaque de
		# l’anticorps réel doit traverser vent, physique, dégâts et mise à terre.
		var attacker := distant as OrganicaAntibody
		var hits_before := host.hits_taken
		for enemy_fixture: Node in mounted.context.actors.get_children():
			if enemy_fixture is Enemy and enemy_fixture != attacker:
				enemy_fixture.set_physics_process(false)
		host.health.hp = 1
		host.health.invulnerable_time = 0.0
		host.use_device_input = false
		var safe_foot: Vector2 = model.safe_position(OrganicaState.MAP_HOST_SLOT).get("feet", host.global_position)
		host.global_position = safe_foot
		host.velocity = Vector2.ZERO
		var side := 1.0
		var space := host.get_world_2d().direct_space_state
		var feet := safe_foot + Vector2(0, -6.0)
		if not space.intersect_ray(PhysicsRayQueryParameters2D.create(feet, feet + Vector2(17, 0), Combat.WORLD_MASK)).is_empty():
			side = -1.0
		attacker.global_position = safe_foot + Vector2(side * 17.0, 0)
		attacker.velocity = Vector2.ZERO
		attacker.grace = 0.0
		attacker.target = host
		attacker.set_physics_process(true)
		attacker.start_attack(attacker.strike)
		var prompted := await wait_until(func() -> bool:
			return (host.is_dead() and arena.pause_menu.visible and arena.pause_menu.to_menu
				and arena.pause_menu.confirming), 6.0)
		if not prompted:
			print("NET diag mort : PV=", host.health.hp, ", touches=", host.hits_taken - hits_before,
				", hôte=", host.global_position, ", anticorps=", attacker.global_position, ", phase=", attacker.phase)
		check(prompted and host.hits_taken > hits_before and arena.organica_split_active()
			and not arena.quit_is_abandon() and SaveStore.test_all_write_calls == 0
			and _split_disk_fingerprints() == disk_before,
			"Organica mort : vrai coup fatal sans invulnérabilité, sortie vers le menu proposée sans écriture")
		if not prompted:
			return
		await _split_exit_to_menu("mort", disk_before, profiles)
		return
	var host_expected: Vector2 = source.definition["entries"][return_gate.data["entry"]]
	var original_mount: WeakRef = weakref(mounted)
	var original_level: WeakRef = weakref(mounted.context.level)
	var original_beast: WeakRef = weakref(distant)
	var source_world := source.level.get_world_2d()
	# L'ancien point de l'hôte pouvait déjà être dans la porte (arrivée
	# adjacente, déplacement ou coup pendant le combat), donc ne pas le reprendre.
	var room_def := mounted.context.definition
	var abandoned_position: Vector2 = room_def["entries"].get("arrival", Vector2.INF)
	var valid_abandonment := abandoned_position.is_finite() \
		and OrganicaTerrain.can_exit(room_def, abandoned_position) \
		and not return_gate.rect().grow_individual(2.0, 0.0, 2.0, 2.0).has_point(abandoned_position + Vector2(0, -2))
	check(valid_abandonment, "Organica retour : l'appui de sortie de recette est stable et hors du vrai seuil")
	if not valid_abandonment:
		return
	# Isole la validation du seuil des coups aléatoires de la salle,
	# sans neutraliser l'invité ni raccourcir la durée réelle du maintien.
	arena.toggle_pause()
	arena.pause_menu._btn_menu.pressed.emit()
	check(arena.pause_menu._confirmed_quit_effect == &"checkpoint", "Organica retour : confirmation ouverte pendant la séparation")
	host.health.invulnerable_time = 8.0
	host.use_device_input = false
	host.intent.interact_held = true
	host.global_position = RunGraph.gate_foot(return_gate.data)
	host.velocity = Vector2.ZERO
	var holding_observed := await wait_until(func() -> bool:
		return return_gate.hold >= 0.15 and return_gate.hold < 0.5, 1.0)
	var partial := return_gate.hold
	host.global_position = abandoned_position
	host.velocity = Vector2.ZERO
	var cancelled := await wait_until(func() -> bool:
		return not mounted.contains_return(host) and return_gate.hold == 0.0, 1.0)
	check(holding_observed and partial > 0.0 and partial < 1.0 and cancelled \
		and arena.organica_split_active() and arena._organica_split_destination == mounted \
		and arena.sector_version == visit and FileAccess.get_file_as_string(checkpoint) == bytes,
		"Organica retour : sortir trop tôt annule le maintien sans écrire de reprise")

	# Appui invité invalide pour la salle conservée : le vrai seuil doit refuser
	# sans déplacer ni démonter personne. Rétablir l'appui légitime ensuite.
	var host_pin := model.safe_position(OrganicaState.MAP_HOST_SLOT)
	var bad_anchor := model.set_safe_position(OrganicaState.MAP_GUEST_SLOT, host_pin["room"], host_pin["feet"])
	host.global_position = RunGraph.gate_foot(return_gate.data)
	host.velocity = Vector2.ZERO
	var refused := await wait_until(func() -> bool:
		return arena.hud.banner.begins_with("Retour indisponible"), 2.0)
	check(bad_anchor and refused and arena.organica_split_active() and host.get_world_2d() != source_world \
		and model.safe_position(OrganicaState.MAP_HOST_SLOT) == host_pin \
		and FileAccess.get_file_as_string(checkpoint) == bytes,
		"Organica retour : un appui invité hors salle empêche le retour et l’écriture")
	check(model.set_safe_position(OrganicaState.MAP_GUEST_SLOT, anchor["room"], anchor["feet"]),
		"Organica retour : l’appui valide de l’invité est rétabli pour la traversée")
	var cut_mode := _arg("--organica-split-cut", "")
	var guest_before_cut := net._guest_peer
	var travel_before_cut := arena._coop_travel_serial
	if cut_mode != "":
		guest.health.invulnerable_time = 12.0
		host.health.invulnerable_time = 12.0
		host.global_position = RunGraph.gate_foot(return_gate.data)
		host.velocity = Vector2.ZERO
		var holding := await wait_until(func() -> bool:
			return return_gate.hold >= 0.18 and return_gate.hold < 0.5, 2.0)
		if holding:
			c_split_disconnect.rpc_id(guest_before_cut)
		var cut := holding and await wait_until(func() -> bool: return not net.guest_connected(), 1.5)
		check(cut and arena.organica_split_active() and guest.absent and arena.sector_version == visit
			and SaveStore.test_count_write_calls == 0 and FileAccess.get_file_as_string(checkpoint) == bytes,
			"Organica coupure : le vrai pair se coupe pendant le maintien, sans déplacement ni écriture")
		if not cut or not arena.organica_split_active():
			return
		var feet_after_cut := guest.global_position
		var reset := await wait_until(func() -> bool:
			return arena._organica_split_return_offline and return_gate.hold < 0.10, 0.24)
		check(reset, "Organica coupure : le maintien duo ne compte pas pour le retour de secours")
		var test_offline_return := cut_mode == "secours" or exit_mode == "menu"
		if test_offline_return:
			var fallback := await wait_until(func() -> bool: return not arena.organica_split_active(),
				SectorGate.HOLD_TIME + 0.9)
			check(fallback and guest.absent and guest.global_position == feet_after_cut
				and host.get_world_2d() == source_world and host.global_position.distance_to(host_expected) < 6.0
				and arena._room_context == source and arena.sector_version == visit
				and original_mount.get_ref() == null and original_level.get_ref() == null
				and original_beast.get_ref() == null and model.safe_position(OrganicaState.MAP_GUEST_SLOT) == anchor
				and SaveStore.test_count_write_calls == 0 and FileAccess.get_file_as_string(checkpoint) == bytes,
				"Organica secours : l’hôte retrouve le seuil dans le délai prévu, invité réservé et reprise intacte")
			if not fallback:
				return
			await wait_s(1.2)  # dépasse le cycle normal des renvois de gains
			check(arena.organica_split_checkpoint_protected() and not arena.quit_is_abandon()
				and SaveStore.test_all_write_calls == 0 and _split_disk_fingerprints() == disk_before,
				"Organica secours : aucune écriture de profil, monde, file de gains ou reprise sans retour du pair")
			if exit_mode == "menu":
				arena.toggle_pause()
				arena.pause_menu._btn_menu.pressed.emit()
				await _split_exit_to_menu("secours", disk_before, profiles)
				return
		else:
			# Annule volontairement le secours en quittant la zone : l’hôte
			# choisit de rester séparé jusqu’au retour du partenaire.
			host.global_position = abandoned_position
			host.velocity = Vector2.ZERO
			await wait_s(0.18)
			check(arena.organica_split_active() and return_gate.hold == 0.0,
				"Organica secours : quitter le seuil annule le retour de secours")
		var refusals_before := net.refusals
		_write_marker("place réservée")
		var refused_other := await wait_until(func() -> bool: return net.refusals == refusals_before + 1, 10.0)
		check(refused_other and not net.guest_connected() and guest == guest_hero() and guest.absent
			and arena.organica_split_checkpoint_protected() and _split_disk_fingerprints() == disk_before,
			"Organica réservation : un autre invité n’occupe pas la place et ne touche ni la reprise ni les gains")
		var rejoined := await wait_until(_coop_confirmed, 16.0)
		var after_join := await report_until(func(v: Dictionary) -> bool:
			return v.get("map", {}).get("sv", -1) == visit and not v.get("organica_chart", {}).is_empty(), 5.0) if rejoined else {}
		var after_map: Dictionary = after_join.get("map", {})
		var host_seen: Dictionary = after_join.get("heroes", {}).get(NetSync.HOST_SLOT, {})
		var client_foot: Vector2 = after_join.get("local_pos", Vector2.INF)
		check(rejoined and net._guest_peer != guest_before_cut and guest == guest_hero() and not guest.absent
			and arena.organica_split_active() == (cut_mode != "secours") and arena._room_context == source
			and arena.sector_version == visit and guest.get_world_2d() == source_world
			and client_foot.distance_to(feet_after_cut) < 24.0 and host_seen.has("ab")
			and host_seen["ab"] == (cut_mode != "secours") and after_map.get("ident") == new_map.get("ident")
			and after_map.get("coop_geometry") == new_map.get("coop_geometry")
			and after_map.get("gate_states") == new_map.get("gate_states")
			and after_join.get("organica_chart") == during.get("organica_chart")
			and after_join.get("organica_checked_serial") == 0 and arena._coop_travel_serial == travel_before_cut
			and model.safe_position(OrganicaState.MAP_GUEST_SLOT) == anchor
			and SaveStore.test_count_write_calls == 0 and FileAccess.get_file_as_string(checkpoint) == bytes,
			"Organica reconnexion : même invité, position, carte, portes et visite sans rejouer le passage ni écrire")
		if not rejoined:
			return
		if cut_mode == "secours":
			await _check_split_rewards(recipient, profiles)
			check(not arena.organica_split_checkpoint_protected() and not arena.quit_is_abandon()
				and arena.quit_warning() == TestArena.ORGANICA_SPLIT_RECOVERY_WARNING,
				"Organica secours : reconnecter l’invité dégèle les gains sans changer une confirmation de sortie sûre")
			return

	host.health.invulnerable_time = 8.0
	host.use_device_input = false
	host.intent.interact_held = true
	host.global_position = RunGraph.gate_foot(return_gate.data)
	host.velocity = Vector2.ZERO
	# Un invité qui combat continue à bouger. Vérifier la continuité d'une
	# trame à l'autre, pas l'immobilité sur toute la durée du retour.
	var guest_track: Array[Vector2] = [guest.global_position]
	var largest_step: Array[float] = [0.0]
	var track_guest := func() -> void:
		var now := guest.global_position
		largest_step[0] = maxf(largest_step[0], now.distance_to(guest_track[0]))
		guest_track[0] = now
	get_tree().physics_frame.connect(track_guest)
	var near_return := await wait_until(func() -> bool:
		return arena.organica_split_active() and return_gate.hold >= 0.68, 2.0)
	var delayed_tick: int = -1
	if near_return:
		var latency := net.sim_latency_ms
		var loss := net.sim_loss
		net.sim_latency_ms = 700
		net.sim_loss = 0.0
		net.send_snapshot()  # le vrai envoi ENet, avec sa fermeture et sa file de latence
		delayed_tick = net._tick
		net.sim_latency_ms = latency
		net.sim_loss = loss
		net.test_hold_snapshots(2800)  # laisse le vrai client appliquer ce tick avant le suivant
	var returned := await wait_until(func() -> bool: return not arena.organica_split_active(), 3.0)
	if not returned:
		print("NET diag retour 67 : hôte ", host.global_position, " porte ", return_gate.rect(),
			" progression ", return_gate.hold, " hôte debout ", not host.is_dead(),
			" invité connecté ", net.guest_connected(), " bannière ", arena.hud.banner)
	track_guest.call()  # comprend le dernier pas et le commit en différé
	get_tree().physics_frame.disconnect(track_guest)
	check(returned and host.get_parent() == arena and host.get_world_2d() == source_world \
		and guest.get_world_2d() == source_world and host.global_position.distance_to(host_expected) < 6.0 \
		and model.safe_position(OrganicaState.MAP_HOST_SLOT) == {"room": room_id, "feet": host_expected} \
		and model.safe_position(OrganicaState.MAP_GUEST_SLOT) == anchor,
		"Organica retour : les deux appuis sont valides et l’hôte retrouve la salle d’origine")
	if not returned:
		return
	# Le monde a continué et le retour commun a changé la conséquence.
	# Le premier clic sur l’ancien libellé ne doit ni émettre ni fermer.
	var writes_before_click := SaveStore.test_count_write_calls
	arena.pause_menu._btn_b.pressed.emit()
	check(arena.pause_menu.visible and arena.pause_menu.confirming and arena.quit_is_abandon()
		and arena.pause_menu._confirmed_quit_effect == &"abandon"
		and arena.pause_menu._btn_b.text.contains("Abandonner")
		and SaveStore.test_count_write_calls == writes_before_click and net.guest_connected()
		and arena.encounter == sector,
		"Organica retour : l’ancienne confirmation sûre est refusée et l’abandon demande un nouveau clic")
	arena.pause_menu._btn_a.pressed.emit()
	arena.pause_menu.close()
	var delayed := await report_until(func(v: Dictionary) -> bool:
		return v.get("split_tick", -1) == delayed_tick, 2.2) if delayed_tick >= 0 else {}
	check(not delayed.is_empty() and delayed.get("heroes", {}).get(NetSync.HOST_SLOT, {}).get("ab") == true
		and delayed.get("map", {}).get("sv") == visit,
		"Organica retour : le vrai client applique après le retour le paquet retardé, avec hôte absent dans l’ancienne image")
	net.test_hold_snapshots(0)
	var returned_report := await report_until(func(v: Dictionary) -> bool:
		var record: Dictionary = v.get("heroes", {}).get(NetSync.HOST_SLOT, {})
		return record.has("ab") and not record["ab"] and v.get("map", {}).get("sv", -1) == visit)
	var returned_map: Dictionary = returned_report.get("map", {})
	check(not returned_map.is_empty() and returned_report.get("enc") == sector \
		and returned_map.get("coop_geometry") == old_map.get("coop_geometry") \
		and returned_map.get("ident") == old_map.get("ident") \
		and returned_map.get("gate_states") == old_map.get("gate_states") \
		and arena._room_context == source and arena.sector_version == visit \
		and source.level.get_children() == terrain and source.gates == doors \
		and is_instance_valid(beast) and beast.get_parent() == source.actors \
		and largest_step[0] < 16.0 \
		and model.pending_contraction() == room_id,
		"Organica retour : l’invité revoit l’hôte sans changer de salle, de carte, de terrain ni de portes")
	check(original_mount.get_ref() == null and original_level.get_ref() == null \
		and original_beast.get_ref() == null and not arena.get_viewport().has_meta(&"organica_bench_target_world"),
		"Organica retour : seuls le monde et les acteurs séparés sont démontés")
	await wait_s(SectorGate.HOLD_TIME + 0.2)
	var resumed := SaveStore.read(checkpoint, "reprise")
	var saved_model: OrganicaState = OrganicaState.from_dict(resumed.get("run", {}).get(TestArena.ORGANICA_FIELD, {}))
	check(SaveStore.test_count_write_calls == 1 and not arena.organica_split_active() and arena.sector_version == visit \
		and FileAccess.get_file_as_string(checkpoint) != bytes \
		and resumed.get("sector") == BiomeLayout.ORGANICA_WAITING and resumed.get("entry") == "arrival" \
		and saved_model != null \
		and saved_model.safe_position(OrganicaState.MAP_HOST_SLOT) == model.safe_position(OrganicaState.MAP_HOST_SLOT) \
		and saved_model.safe_position(OrganicaState.MAP_GUEST_SLOT) == anchor,
		"Organica retour : un seul point de reprise commun, vérifié sur disque avec les deux appuis")


	await _check_split_rewards(recipient, profiles)


func _check_split_rewards(recipient: String, profiles: Dictionary) -> void:
	var after_rewards := await report_until(func(v: Dictionary) -> bool:
		return (v.get("split_profile", {}).get("guest", false)
			and int(v.get("split_gain_acks", 0)) >= 1
			and net._coop_pending_batch(recipient).is_empty()
			and net._coop_pending_batch("host").is_empty()), 6.0)
	var flushed := SaveStore.read(net._coop_reward_path, "gains_coop_v4").get("pending", {}) as Dictionary
	check(not after_rewards.is_empty() and _split_profile().get("host", false) \
		and int(_split_profile().get("xp", 0)) == int(profiles.get("host", {}).get("xp", 0)) + 7 \
		and int(after_rewards.get("split_profile", {}).get("xp", 0)) == int(profiles.get("guest", {}).get("xp", 0)) + 9 \
		and not after_rewards.get("split_rewards_frozen", true)
		and not flushed.has(recipient) and not flushed.has("host"),
		"Organica retour : le lot est renvoyé après dégel, les deux profils le reçoivent une fois")


func _split_file_hashes(paths: Array[String]) -> Array[String]:
	var hashes: Array[String] = []
	for path: String in paths:
		hashes.append(FileAccess.get_sha256(path) if FileAccess.file_exists(path) else "")
	return hashes


func _split_disk_paths() -> Array[String]:
	var recovery := SaveStore.recovery_path(arena.save_dir)
	return [recovery, recovery + ".bak", SaveStore.world_path(arena.save_dir),
		arena.profile_path, net._coop_reward_path]


func _split_disk_fingerprints() -> Array[String]:
	return _split_file_hashes(_split_disk_paths())


func _split_exit_to_menu(reason: String, before_disk: Array[String], profiles: Dictionary) -> void:
	check(arena.pause_menu.visible and arena.pause_menu.confirming and arena.pause_menu.to_menu
		and not arena.quit_is_abandon() and arena.quit_warning() == TestArena.ORGANICA_SPLIT_RECOVERY_WARNING,
		"Organica sortie : la vraie confirmation annonce la reprise protégée, pas un abandon")
	var tree := get_tree()
	var paths := _split_disk_paths()
	var before_passed := _passed
	var before_failed := _failed
	var xp_host: int = int(profiles.get("host", {}).get("xp", 0))
	var xp_guest: int = int(profiles.get("guest", {}).get("xp", 0))
	var marker := _arg("--marker", "")
	# Le jeu reste dans la même instance : le vrai bouton du vrai menu
	# ouvre l'expédition. Aucun --resume de secours, ni menu simulé.
	GameSettings.intro_seen = true  # fixture : tester la page principale, pas le premier accueil
	tree.scene_changed.connect(func() -> void:
		var unchanged := true
		for i: int in paths.size():
			var found := FileAccess.get_sha256(paths[i]) if FileAccess.file_exists(paths[i]) else ""
			unchanged = unchanged and found == before_disk[i]
		var menu := tree.current_scene as MainMenu
		var resume := menu.find_child("ResumeExpedition", true, false) as Button if menu != null else null
		var ok := resume != null and resume.is_visible_in_tree() and not resume.disabled \
			and unchanged and SaveStore.test_all_write_calls == 0
		if ok:
			var f := FileAccess.open(marker, FileAccess.WRITE)
			if f != null:
				f.store_string(JSON.stringify({"hash": before_disk[0], "host_xp": xp_host, "guest_xp": xp_guest,
					"passed": before_passed + 1, "failed": before_failed}))
				f.close()
			else:
				ok = false
		SaveStore.test_count_all_writes = false
		print("NET %s Organica %s : vrai retour au menu, sauvegardes identiques et bouton Reprendre visible" %
			["ok   " if ok else "ECHEC", reason])
		if not ok:
			tree.quit(1)
			return
		resume.pressed.emit.call_deferred(), CONNECT_ONE_SHOT)
	arena.pause_menu._btn_b.pressed.emit()
	await tree.create_timer(5.0).timeout
	check(false, "Organica sortie : le retour au menu n'a pas terminé son changement de scène")


func _host_organica_split_exit_resume() -> void:
	var marker := _arg("--marker", "")
	var evidence: Variant = JSON.parse_string(FileAccess.get_file_as_string(marker))
	if evidence is Dictionary:
		_passed = int(evidence.get("passed", 0))
		_failed = int(evidence.get("failed", 0))
	var checkpoint := SaveStore.recovery_path(arena.save_dir)
	var resumed := SaveStore.read(checkpoint, "reprise")
	var sheltered := evidence is Dictionary and not net.guest_connected() and not arena.organica_split_active()
	check(sheltered and arena.encounter == BiomeLayout.ORGANICA_WAITING and arena.organica != null
		and resumed.get("guest_token", "") == net._guest_token and not net._guest_token.is_empty()
		and FileAccess.get_sha256(checkpoint) == evidence.get("hash"),
		"Organica relance : clic Reprendre au seuil commun avant toute reconnexion, octets et place conservés")
	if not sheltered or _failed != 0:
		await _lot7_finish()
		return
	var ready := FileAccess.open(marker + ".relance", FileAccess.WRITE)
	if ready == null:
		check(false, "Organica relance : preuve du démarrage absente")
		await _lot7_finish()
		return
	ready.store_string("reprise lue avant l’invité")
	ready.close()
	var joined := await wait_until(_coop_confirmed, 25.0)
	check(joined, "Organica relance : l’invité réservé retrouve le vrai hôte")
	if joined:
		await _check_split_rewards(net.coop_reward_recipient(NetSync.GUEST_SLOT),
			{"host": {"xp": evidence.get("host_xp", -1)}, "guest": {"xp": evidence.get("guest_xp", -1)}})
	await _lot7_finish()


func _split_profile() -> Dictionary:
	var path := arena.profile_path
	if not FileAccess.file_exists(path):
		return {}
	var persisted := PlayerProfile.from_dict(SaveStore.read(path, PlayerProfile.KIND))
	var id := &"mage" if net.is_client() else &"sabreur"
	return {"disk": FileAccess.get_sha256(path), "xp": ProgressBook.hero(persisted.progress, id).get("xp", 0),
		"host": persisted.coop_receipts.has(SPLIT_HOST), "guest": persisted.coop_receipts.has(SPLIT_GUEST),
		"prior": persisted.coop_receipts.has(SPLIT_PRIOR)}


func _stage_split_rewards(recipient: String, threshold_only: bool = false) -> Dictionary:
	c_split_reward_ack.rpc_id(net._guest_peer, true)
	var hold := await report_until(func(v: Dictionary) -> bool: return v.get("split_hold_ack", false))
	var first := net.queue_coop_profile_rewards({recipient: {SPLIT_PRIOR: {"hero":"mage", "xp":3}}})
	var guest := await report_until(func(v: Dictionary) -> bool:
		return v.get("split_profile", {}).get("prior", false))
	var awards := {"host": {SPLIT_HOST: {"hero":"sabreur", "xp":7}},
		recipient: {SPLIT_GUEST: {"hero":"mage", "xp":9}}}
	var staged: bool
	if threshold_only:
		arena._merge_coop_threshold_rewards(awards)
		staged = not net._coop_pending_batch(recipient).has(SPLIT_GUEST) \
			and not _split_profile().get("host", false) \
			and not guest.get("split_profile", {}).get("guest", false)
	else:
		staged = net.queue_coop_profile_rewards(awards)
	net._coop_reward_retry_ms = Time.get_ticks_msec() + 5000
	check(not hold.is_empty() and first and staged and not guest.is_empty()
		and net._coop_pending_batch(recipient).has(SPLIT_PRIOR),
		"Organica gains : un ancien reçu retenu et deux gains en attente avant la séparation")
	return {"host": _split_profile(), "guest": guest.get("split_profile", {}),
		"gains": FileAccess.get_sha256(net._coop_reward_path)}


func _guest_strikes_after_split(beast: OrganicaBeast, distant: OrganicaBeast) -> void:
	if not is_instance_valid(beast):
		check(false, "Organica séparation : monstre d’origine encore disponible pour un vrai tir")
		return
	var guest := guest_hero()
	var anchor := arena.organica.safe_position(OrganicaState.MAP_GUEST_SLOT)
	var foot: Vector2 = anchor.get("feet", guest.global_position)
	# Attendre sur l'hôte le relâchement du vrai invité avant de placer le
	# tireur et la cible. Un délai fixe ne garantit pas la réception du neutre.
	client_intent({"move": 0.0, "shoot": 0, "attack_pressed": false, "attack_held": false})
	var neutral := await wait_until(func() -> bool:
		return net._remote_intent.move == 0.0 and guest.intent.move == 0.0 and absf(guest.velocity.x) < 1.0, 2.0)
	check(neutral, "Organica séparation : le neutre de déplacement du vrai invité est reçu")
	if not neutral:
		return
	# Isoler le couloir de tir des autres rencontres, pas du vrai décor ou
	# des trois cibles de la recette. Un autre ennemi actif peut pousser le
	# Mage ou arrêter le projectile avant le monstre qui porte l'entaille.
	var parked: Dictionary = {}
	for child: Node in arena.actors.get_children():
		if child is Enemy and child != beast and child.is_alive():
			parked[child] = [child.is_physics_processing(), child.collision_layer, child.collision_mask]
			child.set_physics_process(false)
			child.collision_layer = 0
			child.collision_mask = 0
	var restore_lane := func() -> void:
		for enemy: Enemy in parked:
			if is_instance_valid(enemy) and enemy.is_alive():
				var state: Array = parked[enemy]
				enemy.collision_layer = state[1]
				enemy.collision_mask = state[2]
				enemy.set_physics_process(state[0])
	var beast_processing := beast.is_physics_processing()
	beast.set_physics_process(false)
	guest.global_position = foot
	guest.velocity = Vector2.ZERO
	await get_tree().physics_frame
	var space := guest.get_world_2d().direct_space_state
	var direction: float = 0.0
	for dir: float in [-1.0, 1.0]: # exercer en priorité le tir à gauche signalé par la CI
		var aim_height := guest.global_position.y - 17.0
		var point := Vector2(guest.global_position.x + 42.0 * dir, aim_height)
		var query := PhysicsRayQueryParameters2D.create(
			Vector2(guest.global_position.x + 10.0 * dir, aim_height), point, Combat.WORLD_MASK)
		if space.intersect_ray(query).is_empty():
			direction = dir
			break
	check(direction != 0.0, "Organica séparation : ligne de tir dégagée dans la salle d’origine")
	if direction == 0.0:
		beast.set_physics_process(beast_processing)
		restore_lane.call()
		return
	var muzzle_height: float = guest.global_position.y + MageKit.MUZZLE.y
	beast.global_position = Vector2(guest.global_position.x + 35.0 * direction, muzzle_height + beast.body_size.y * 0.5)
	beast.health.invulnerable_time = 0.0
	# Un vrai trait invité consomme l'entaille du partenaire. Deux candidats
	# aux coordonnées proches, mais seul celui de la même salle est autorisé.
	beast.apply_status(&"entaille", Synergies.CUT_TIME, NetSync.HOST_SLOT)
	var local := OrganicaPopulation.create(&"anticorps", OrganicaBestiary.ORIGINEL, arena.organica.hostility(), -1)
	arena.actors.add_child(local)
	local.set_physics_process(false)
	local.global_position = beast.global_position + Vector2(26.0 * direction, 0)
	distant.global_position = beast.global_position + Vector2(16.0 * direction, -8)
	var local_point := local.global_position + Vector2(0, -local.body_size.y * 0.5)
	var distant_point := distant.global_position + Vector2(0, -distant.body_size.y * 0.5)
	var local_hp := local.health.hp
	var distant_hp := distant.health.hp
	var hits: Array[int] = []
	var launched: Array[Vector2] = []
	var receive := func(info: DamageInfo) -> void:
		if info.source_slot == NetSync.GUEST_SLOT:
			hits.append(info.amount)
	var spawned := func(node: Node) -> void:
		if node is Projectile and node.info != null and node.info.source_slot == NetSync.GUEST_SLOT:
			launched.append(node.velocity)
	beast.damaged.connect(receive)
	arena.child_entered_tree.connect(spawned)
	await get_tree().physics_frame
	# Le second stick passe par shoot ; aim.x seul n'impose pas de tir horizontal.
	var shoot := HeroIntent.encode_aim(Vector2(direction, 0))
	client_intent({"attack_pressed": true, "attack_held": true, "aim": Vector2.ZERO, "shoot": shoot})
	var fired := await wait_until(func() -> bool: return not hits.is_empty(), 2.5)
	client_intent({"attack_pressed": false, "attack_held": false, "aim": Vector2.ZERO, "shoot": 0})
	arena.child_entered_tree.disconnect(spawned)
	if is_instance_valid(beast):
		beast.damaged.disconnect(receive)
	if not fired:
		print("NET diag combat 67 : tireur ", guest.data.hero_id, " à ", guest.global_position,
			" santé=", guest.health.hp, " état=", guest.state, " proj=", launched,
			" cible=", beast.global_position, " collision=", beast.collision_layer, " pv=", beast.health.hp)
	var directed := launched.any(func(v: Vector2) -> bool:
		return v.normalized().dot(Vector2(direction, 0)) > 0.98)
	check(fired and hits[0] > 0 and directed,
		"Organica séparation : un tir provenant du vrai client blesse le monstre d’origine")

	var flash := await report_until(func(v: Dictionary) -> bool:
		return (v.get("split_shards", []) as Array).any(func(pts: Array) -> bool: return pts.has(local_point)))
	check(fired and local.health.hp < local_hp and distant.health.hp == distant_hp
		and not flash.is_empty() and not flash.get("split_foreign_actor", true) \
		and (flash.get("split_shards", []) as Array).all(
			func(pts: Array) -> bool: return not pts.has(distant_point)),
		"Organica séparation : éclat réel local reçu par l’invité, aucun dégât ni point visuel de l’autre salle")
	local.queue_free()
	if is_instance_valid(beast) and beast.is_alive():
		beast.set_physics_process(beast_processing)
	restore_lane.call()

## G04 : placement de préparation seulement dans les salles natives, jamais sur le tronçon.
func _p04_g04_stage(gate_id: StringName, destination: StringName, entry: String) -> bool:
	var gate := arena.gate_by_id(gate_id)
	if arena.encounter == BiomeLayout.DESCENTE or not is_instance_valid(gate):
		check(false, "G04 : porte de préparation valide")
		return false
	var visit := arena.sector_version
	if not gate.is_open:
		arena.smoke_gate_filter = func(_gate: StringName) -> bool: return false
		if not await _lot7_fight(gate_id, func() -> bool: return gate.is_open, 35.0):
			return false
	arena.smoke_gate_filter = func(candidate: StringName) -> bool: return candidate == gate_id
	_coop_travel_place(RunGraph.gate_foot(gate.data))
	return await _coop_wait_crossing(destination, entry, visit)


func _p04_g04_same(label: String) -> bool:
	var visit := arena.sector_version
	var here := map_view()
	var view := await report_until(func(v: Dictionary) -> bool:
		var other: Dictionary = v.get("map", {})
		return _lot6_map_matches(other, visit) and other.get("blocks") == here["blocks"] \
			and other.get("gates") == here["gates"] and other.get("coop_entry") == here["coop_entry"])
	check(not view.is_empty(), "G04 : empreintes, seuil, portes et collisions identiques " + label)
	return not view.is_empty()


## Script de traversée local à l'invité : un seul écrivain, aucune rétroaction de mouvement
## de l'hôte vers le client. Les commandes J2 partent sur la voie ordinaire ENet.
@rpc("authority", "call_remote", "reliable")
func c_cb05_walk(visit: int, side: int) -> void:
	if not net.is_client() or arena._client_sector_version != visit or arena._client_loading:
		return
	_stop_coop_door_bot()
	Input.action_release("interact")
	net.use_device_input = false
	_g04_local_walk = {"visit": visit, "side": side, "pulse": 0}
	print("CB05 client marche sens=%d visite=%d seq=%d" % [side, visit, net._seq])


func _g04_step_client_walk() -> void:
	if not net.is_client() or arena._client_sector_version != _g04_local_walk["visit"] \
			or arena._client_loading or arena.encounter != BiomeLayout.DESCENTE:
		_g04_local_walk = {}
		net.local_intent.copy_from(HeroIntent.new())
		return
	var h := arena.local_hero()
	if not is_instance_valid(h):
		return
	var side: int = _g04_local_walk["side"]
	var gate := arena.gate_by_id(&"puits_passage" if side > 0 else &"puits_retour")
	if not is_instance_valid(gate):
		return
	_g04_local_walk["pulse"] = _g04_stride(h, gate, net.local_intent, side, _g04_local_walk["pulse"])


func _g04_stride(h: Hero, gate: SectorGate, it: HeroIntent, side: int, next_pulse: int) -> int:
	var x := h.position.x
	var now := Time.get_ticks_msec()
	var need_jump := (x > 168.0 and x < 280.0) if side > 0 else (x < 484.0 and x > 390.0)
	it.jump_pressed = false
	if need_jump and h.is_on_floor() and now >= next_pulse:
		it.jump_pressed = true
		next_pulse = now + 830
	it.jump_held = next_pulse > now + 630
	var dx := gate.rect().get_center().x - x
	it.move = 0.0 if gate.contains(h) else clampf(dx / 35.0, -1.0, 1.0)
	return next_pulse


func _p04_g04_walk(side: int) -> bool:
	var id := &"puits_passage" if side > 0 else &"puits_retour"
	var gate := arena.gate_by_id(id)
	if not is_instance_valid(gate) or arena.encounter != BiomeLayout.DESCENTE:
		check(false, "G04 : étage et porte physiques disponibles")
		return false
	var visit := arena.sector_version
	arena.smoke_gate_filter = func(candidate: StringName) -> bool: return candidate == id
	host_hero().use_device_input = false
	_relay = null
	c_cb05_walk.rpc_id(net._guest_peer, visit, side)
	var next_pulse := 0
	var best_y := [1000.0, 1000.0]
	var crossed_middle := [false, false]
	var west_plateau := [false, false]
	var stop := Time.get_ticks_msec() + 18000
	while arena.sector_version == visit and Time.get_ticks_msec() < stop:
		next_pulse = _g04_stride(host_hero(), gate, host_hero().intent, side, next_pulse)
		for i: int in 2:
			var h := host_hero() if i == 0 else guest_hero()
			var x: float = h.global_position.x
			best_y[i] = minf(best_y[i], h.global_position.y)
			crossed_middle[i] = crossed_middle[i] or (x > 310.0 and x < 340.0)
			west_plateau[i] = west_plateau[i] or (x < 200.0)
		await get_tree().physics_frame
	reset_host_intent()
	var target := BiomeLayout.BOSS if side > 0 else BiomeLayout.CACHOT
	var passed: bool = arena.sector_version == visit + 1 and arena.encounter == target \
		and crossed_middle[0] and crossed_middle[1] and best_y[0] <= 296.0 and best_y[1] <= 296.0
	check(passed, "G04 : les deux traversent à pied et sautent, sans repositionnement (sens %d, x %s/%s, haut %s)" %
		[side, host_hero().position.x, guest_hero().position.x, best_y])
	if side < 0:
		check(west_plateau[0] and west_plateau[1], "G04 : les deux franchissent x=244 puis x=200 au retour")
	if not passed:
		var h := guest_hero()
		print("CB05 trajectoire échec : invité %s v%s intent=%s état=%s sol=%s mur=%s séq=%d/%d garde=%s file=%d" %
			[h.position, h.velocity, h.intent.move, h.state, h.is_on_floor(), h.is_on_wall(),
				net._last_applied_seq, net._last_seq, net._guest_gated(), net._input_queue.size()])
		return false
	return await _p04_g04_same("après franchissement")


func _host_p04_g04() -> void:
	arena.world.world_seed = 12345
	var refuge_visit := arena.sector_version
	if scenario == "p04_g04_refusal_h":
		var rejected := await wait_until(func() -> bool: return net.refusals > 0,
			float(_arg("--g04-test-join-seconds", "10")))
		check(rejected and not net.guest_connected() and net._guest_token.is_empty()
			and arena.encounter == SectorDefs.START and arena.sector_version == refuge_visit
			and not SaveStore.recovery_exists(arena.save_dir), "G04 : client sans capacité G04 refusé sans place ni seuil consommé")
		await wait_s(1.0)
		_finish(0 if _failed == 0 else 1)
		return
	var ready := await wait_until(_coop_confirmed, 15.0)
	check(ready, "G04 : duo ENet prêt")
	if ready and await _p04_g04_stage(&"exit_a", BiomeLayout.ENTRY, "arrival") 			and await _p04_g04_stage(&"puits_passage", BiomeLayout.CACHOT, "arrival") 			and await _p04_g04_stage(&"puits_passage", BiomeLayout.DESCENTE, "arrival"):
		if scenario == "p04_g04_off":
			var plan := BiomeLayout.coop_plan(arena._coop_plan_params())
			var native := BiomeLayout.coop_room_def(BiomeLayout.DESCENTE, plan)
			var current := arena.sector_def()
			check(not arena.run.has(P04Troncon.RUN_FIELD) and not plan.has(P04Troncon.DUO_WIRE)
				and current["room_terrain"] == native["room_terrain"] and current["gates"] == native["gates"]
				and MapPool.fingerprint(BiomeLayout.coop_geometry(current)) == MapPool.fingerprint(BiomeLayout.coop_geometry(native)),
				"G04 OFF : aucune marque, définition et géométrie coop natives")
			await _p04_g04_same("en mode natif")
		else:
			await _p04_g04_duo_checks()
	await _lot7_finish()


func _p04_g04_duo_checks() -> void:
	var checkpoint_path := SaveStore.recovery_path(arena.save_dir)
	var pin := SaveStore.read(checkpoint_path, "reprise")
	check(arena._g04_pinned() and arena.sector_def()["room_terrain"]["p"] == P04Troncon.PILOT_ID
		and pin.get("biome_layout") == arena.current_gen and arena.recovery_problem(pin) == ""
		and arena.save_dir == P04Troncon.duo_dir("host"), "G04 : seuil et géométrie d’essai épinglés dans le dossier séparé")
	if not await _p04_g04_same("à l’arrivée"):
		return
	var visit := arena.sector_version
	var h := host_hero()
	var partner := guest_hero()
	h.use_device_input = false
	reset_host_intent()
	client_intent({"move": 0.0})
	var gap: float = h.position.x - partner.position.x
	if absf(gap) > 14.0:
		client_intent({"move": 0.33 * signf(gap)})
		var near := await wait_until(func() -> bool:
			return absf(h.position.x - partner.position.x) < 14.0, 3.0)
		client_intent({"move": 0.0})
		await wait_s(0.5)
		check(near and partner.global_position.distance_to(h.global_position) < Hero.REVIVE_RANGE,
			"G04 : J2 s’approche physiquement de J1 à portée du secours")
	h.health.invulnerable_time = 0
	h.receive_hit(DamageInfo.make(500, &"test_p04_g04"), null)
	var down := await report_until(func(v: Dictionary) -> bool:
		return v.get("heroes", {}).get(NetSync.HOST_SLOT, {}).get("s", -1) == Hero.State.DEAD, 3.0)
	check(h.is_dead() and not down.is_empty() and arena.outcomes.is_empty(), "G04 : J1 à terre, même état côté invité")
	c_cb05_hold.rpc_id(net._guest_peer, true, 0, visit)
	var revived := await wait_until(func() -> bool: return not h.is_dead(), 5.0)
	c_cb05_hold.rpc_id(net._guest_peer, false, 0, visit)
	check(revived and arena.sector_version == visit, "G04 : J2 relève J1 par les commandes ENet, sans changer de visite")
	if not revived or not await _p04_g04_walk(1):
		return
	if not await _p04_g04_stage(&"puits_retour", BiomeLayout.DESCENTE, "from_antre"):
		return
	visit = arena.sector_version
	partner = guest_hero()
	var tag: String = net._guest_token
	_relay_counts = NetSync.zero_counts()
	var identity := arena.current_gen.duplicate(true)
	var save_before := FileAccess.get_sha256(checkpoint_path)
	c_lot6_cut.rpc_id(net._guest_peer)
	var cut := await wait_until(func() -> bool: return not net.guest_connected(), 13.0)
	check(cut and partner.absent and net._guest_token == tag and arena.sector_version == visit,
		"G04 : coupure réelle ; même visite et place réservée")
	if not cut:
		return
	check(save_before != "" and FileAccess.get_sha256(checkpoint_path) == save_before, "G04 : coupure sans réécriture du seuil")
	var marker := FileAccess.open(_arg("--marker", ""), FileAccess.WRITE)
	if marker == null:
		check(false, "G04 : marqueur de reconnexion")
		return
	marker.store_string("prêt")
	marker.close()
	var joined := await wait_until(_coop_confirmed, 20.0)
	check(joined and guest_hero() == partner and not partner.absent and net._guest_token == tag
		and arena.sector_version == visit and arena._room_entry == "from_antre" and arena.current_gen == identity,
		"G04 : reconnexion au même seuil après relance du client")
	if not joined or not await _p04_g04_same("après reconnexion") or not await _p04_g04_walk(-1):
		return
	if not await _p04_g04_stage(&"puits_passage", BiomeLayout.DESCENTE, "arrival"):
		return
	for fighter: Hero in [host_hero(), guest_hero()]:
		fighter.health.invulnerable_time = 0
		fighter.receive_hit(DamageInfo.make(500, &"test_p04_g04"), null)
	var failed := SaveStore.read(checkpoint_path, "reprise")
	var defeats: Array = arena.outcomes.filter(func(o: Dictionary) -> bool: return o.get("result") == "defeat")
	check(defeats.size() == 1 and failed.get("failed", false), "G04 : les deux à terre, défaite unique et seuil marqué perdu")

## Un seul producteur de commandes : la voie normale Input → HeroIntent → ENet.
## Le contrôle de recette reste fiable, les commandes du joueur ne le deviennent pas.
@rpc("authority", "call_remote", "reliable")
func c_cb05_hold(down: bool, attempt: int, visit: int) -> void:
	if not net.is_client() or arena._client_sector_version != visit or arena._client_loading:
		print("CB05 client commande hors visite %d (locale %d, chargement %s)" %
			[visit, arena._client_sector_version, arena._client_loading])
		return
	_stop_coop_door_bot()
	net.use_device_input = true
	_cb05_trace_input = true
	if down:
		Input.action_press("interact")
	else:
		Input.action_release("interact")
	print("CB05 client hold=%s essai=%d visite=%d seq=%d local=%s" %
		[down, attempt, visit, net._seq, Input.is_action_pressed("interact")])


func _cb05_room() -> bool:
	arena.world.world_seed = 12345
	arena.smoke_gate_filter = func(_gate: StringName) -> bool: return false
	var targets: Array[StringName] = [BiomeLayout.ENTRY, BiomeLayout.CACHOT, BiomeLayout.DESCENTE]
	for to: StringName in targets:
		if not arena._travel_to_sector(to, "arrival", to == BiomeLayout.ENTRY):
			return false
		if not await wait_until(_coop_confirmed, 10.0):
			return false
	# Fixture limitée aux morts imposées ; la géométrie native et les commandes restent réelles.
	for node: Node in arena.actors.get_children():
		node.queue_free()
	return true


func _host_cb05_revive() -> void:
	var ready := await wait_until(_coop_confirmed, 24.0)
	check(ready, "CB05 : duo confirmé au Refuge")
	if not ready or not await _cb05_room():
		check(false, "CB05 : préparation de la Descente")
		await _lot7_finish()
		return
	var initial := arena.sector_version
	var here: Dictionary = arena.sector_def()
	var foot: Vector2 = here["entries"]["arrival"]
	var h := host_hero()
	var guest := guest_hero()
	h.use_device_input = false
	reset_host_intent()
	for i: int in int(_arg("--cb05-count", "20")):
		c_cb05_hold.rpc_id(net._guest_peer, false, i, initial)
		if h.is_dead():
			h.revive_in_place() # remise à zéro après un échec, ne compte jamais dans le résultat
		h.global_position = foot + Vector2(8, 0)
		guest.global_position = foot
		h.velocity = Vector2.ZERO
		guest.velocity = Vector2.ZERO
		await wait_s(0.55)
		h.health.invulnerable_time = 0.0
		h.receive_hit(DamageInfo.make(500, &"cb05_fixture"), null)
		var fixture: bool = h.is_dead() and guest.is_on_floor() and guest.position.distance_to(h.position) <= Hero.REVIVE_RANGE
		var incoming := net.inputs_received
		var sent := Time.get_ticks_msec()
		var max_phase := 0.0
		var held_steps := 0
		var live_guard := 0
		var largest_gap := 0
		var first_hold := -1
		var last_host_hold := false
		c_cb05_hold.rpc_id(net._guest_peer, true, i, initial)
		while fixture and h.is_dead() and Time.get_ticks_msec() - sent < 5000:
			await get_tree().physics_frame
			var host_hold: bool = net._remote_intent.interact_held
			if host_hold:
				held_steps += 1
				if first_hold < 0:
					first_hold = Time.get_ticks_msec()
			if host_hold != last_host_hold:
				print("CB05 host hold=%s essai=%d visite=%d env=%d applique=%d file=%d gated=%s" %
					[host_hold, i, arena.sector_version, net._last_seq, net._last_applied_seq, net._input_queue.size(), net._guest_gated()])
			last_host_hold = host_hold
			live_guard += 1 if net._guest_gated() else 0
			largest_gap = maxi(largest_gap, Time.get_ticks_msec() - net._last_input_ms)
			max_phase = maxf(h.revive_progress, max_phase)
		c_cb05_hold.rpc_id(net._guest_peer, false, i, initial)
		var revived: bool = fixture and not h.is_dead() and arena.sector_version == initial \
			and h.health.hp == ceili(h.health.max_hp * Hero.REVIVE_HP_RATIO)
		check(revived, "CB05 essai %02d : vrai secours duo" % (i + 1))
		print("CB05RESULT ", JSON.stringify({"n": i + 1, "ok": revived, "fixture": fixture,
			"room": String(arena.encounter), "terrain": here.get("room_terrain", {}).get("p", "natif"),
			"ms": Time.get_ticks_msec() - sent, "first_hold_ms": first_hold - sent if first_hold >= 0 else -1,
			"host_hold_frames": held_steps, "max_progress": max_phase, "input_age_max": largest_gap,
			"gated_frames": live_guard, "received": net.inputs_received - incoming, "host_x": h.position.x,
			"guest_x": guest.position.x, "guest_floor": guest.is_on_floor(), "hp": h.health.hp,
			"last_seq": net._last_seq, "last_applied": net._last_applied_seq, "queue": net._input_queue.size(),
			"drop": net.sim_dropped, "visit": arena.sector_version}))
	await _lot7_finish()

## G10 : fenêtres natives Godot. Le programme externe capture la fenêtre
## par son identifiant X11, après vérification de la taille et de la scène.
func _host_g10() -> void:
	var role := "hote" if scenario == "g10_host" else "solo"
	var paired: bool = scenario == "g10_host"
	if paired and not await wait_until(_coop_confirmed, 25.0):
		check(false, "G10 : pas d’invité confirmé")
		_finish(1)
		return
	if _arg("--hero", "") == "faucheuse":
		_lot5_unlock_reaper()
		if host_hero().data.hero_id != &"faucheuse":
			host_hero().swap_data(TestArena.FAUCHEUSE)
		arena._assign_member(host_hero())
	var wanted := StringName(_arg("--hero", "sabreur"))
	check(host_hero().data.hero_id == wanted, "G10 : héros local attendu")
	arena.load_encounter(&"boss")
	if is_instance_valid(arena.boss):
		arena.boss._gap = 1000000.0
	for h: Hero in arena.present_heroes():
		h.use_device_input = false
		h.intent = HeroIntent.new()
		h.global_position = Vector2(280 + 30 * (h.player_slot - 1), 320)
		h.velocity = Vector2.ZERO
		h.health.hp = 80 if h.player_slot == NetSync.HOST_SLOT else 65
		h.ultimate_charge = 100.0 if h.player_slot == NetSync.HOST_SLOT else 47.0
		if GameSettings.large_text:
			var relics: Array[StringName] = []
			for item: Variant in RelicDefs.ALL:
				var rid := StringName(item)
				if h.loadout.add(rid):
					relics.append(rid)
				if h.loadout.is_full():
					break
			for item: Variant in RelicDefs.ALL:
				var rid := StringName(item)
				if not relics.has(rid) and RelicDefs.usable_by(rid, h.data.hero_id):
					arena._add_reward(h.player_slot, {"kind": &"relique", "id": rid}, h.position)
					var reward := arena.actors.get_child(-1) as RewardPedestal
					reward.selection = 0  # état de recette : le joueur vient de choisir la première relique
					break
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	if paired:
		var v := await report_until(func(x: Dictionary) -> bool:
			return x.get("enc") == &"boss" and x.get("heroes", {}).get(1, {}).get("hp", 0) == 80 \
				and x.get("heroes", {}).get(2, {}).get("hp", 0) == 65, 12.0)
		check(not v.is_empty(), "G10 : invité dans la même scène, deux PV confirmés")
		if v.is_empty():
			await _lot7_finish()
			return
	var sizes: Array = [1] if _has_arg("--g10-one") else [1, 2, 3]
	for scale: int in sizes:
		if paired:
			c_g10_shot.rpc_id(net._guest_peer, scale)
		if not await _g10_shot(role, scale):
			check(false, "G10 : capture locale absente")
			break
		if paired:
			var guest_ok := await wait_until(func() -> bool:
				return FileAccess.file_exists(_shots_dir.path_join("invite_%d.done" % scale)), 12.0)
			check(guest_ok, "G10 : capture invitée confirmée")
	check(_failed == 0, "G10 : matrice terminée")
	if paired:
		await _lot7_finish()
	else:
		print("G10RESULT ", _passed, " ok, ", _failed, " echec(s)")
		_finish(0 if _failed == 0 else 1)


@rpc("authority", "call_remote", "reliable")
func c_g10_shot(scale: int) -> void:
	if arena.hud.is_help_visible():
		arena.hud.toggle_help()
	if not await _g10_shot("invite", scale):
		_finish(1)


func _g10_layout() -> Dictionary:
	var hud := arena.hud
	var data := {}
	var controls: Array[Control] = [hud._status, hud._coop, hud._revive, hud._encounter, hud._boss_label,
		hud._loadout, hud._reward, hud._hint, hud._banner, hud._hero_hp, hud._partner_hp]
	var names := ["status", "coop", "revive", "encounter", "boss", "loadout", "reward", "hint", "banner", "hp", "partner_hp"]
	for i: int in controls.size():
		var c := controls[i]
		var item := {"visible": c.visible, "top": c.position.y, "bottom": c.get_rect().end.y}
		if c is Label or c is RichTextLabel:
			item["text"] = c.text
		if c is ProgressBar:
			item["value"] = c.value
		data[names[i]] = item
	return data


func _g10_shot(role: String, scale: int) -> bool:
	var w := get_window()
	w.title = "G10 " + role
	w.position = Vector2i.ZERO
	w.size = Vector2i(640, 360) * scale
	await wait_s(0.35)
	await RenderingServer.frame_post_draw
	var h := arena.local_hero()
	if not is_instance_valid(h) or w.size != Vector2i(640, 360) * scale:
		return false
	var other := arena.hud.partner
	var id := int(DisplayServer.window_get_native_handle(DisplayServer.WINDOW_HANDLE))
	var file := "%s_%d" % [role, scale]
	var data := {"id": id, "role": role, "hero": String(h.data.hero_id), "slot": h.player_slot,
		"partner": String(other.data.hero_id) if is_instance_valid(other) else "",
		"size": [w.size.x, w.size.y], "sector": String(arena.encounter),
		"large": GameSettings.large_text, "layout": _g10_layout()}
	var f := FileAccess.open(_shots_dir.path_join(file + ".ready"), FileAccess.WRITE)
	if f == null:
		return false
	f.store_string(JSON.stringify(data))
	f.close()
	return await wait_until(func() -> bool: return FileAccess.file_exists(_shots_dir.path_join(file + ".done")), 14.0)

func _cb07_profile_path(pilot: bool) -> String:
	return P04Troncon.duo_dir("client").path_join("profil_coop_v4.sav") if pilot \
		else PlayerProfile.path_for("user://cb07-natif")


func _cb07_seed_client_files() -> void:
	var pilot := _has_arg("--cb07-expect-pilot")
	for trial: bool in [true, false]:
		var path := _cb07_profile_path(trial)
		var token_path := P04Troncon.duo_dir("client").path_join("jeton.txt") if trial else MainMenu.TOKEN_PATH
		DirAccess.make_dir_recursive_absolute(path.get_base_dir())
		var profile := PlayerProfile.new()
		profile.ensure_members()
		profile.save(path)
		var f := FileAccess.open(token_path, FileAccess.WRITE)
		if f != null:
			f.store_string("cb07-pilot-jeton" if trial else "cb07-natif-jeton")
			f.close()
	set_meta("cb07_other_sha", FileAccess.get_sha256(_cb07_profile_path(not pilot)))


func _cb07_mode_host() -> void:
	var pilot := P04Troncon.duo_requested(arena.net_config)
	var tag := "cb07-pilot-jeton" if pilot else "cb07-natif-jeton"
	net.reserve_for(tag)
	var ready := await wait_until(_coop_confirmed, 38.0)
	check(ready and net._guest_token == tag and net.refusals == 0,
		"CB07 : retour à la place du bon jeton, sans refus")
	if ready:
		var view := await report()
		check(view.get("cb07_identity_ok", false) == true,
			"CB07 : mode, profil et jeton concordent ; autre profil non réécrit")
	await _lot7_finish()


func _cb07_gate_host() -> void:
	var ready := await wait_until(_coop_confirmed, 38.0)
	if ready:
		ready = arena._travel_to_sector(BiomeLayout.ENTRY, "arrival", true) and await wait_until(_coop_confirmed, 8.0)
	if ready:
		ready = arena._travel_to_sector(BiomeLayout.CACHOT, "arrival") and await wait_until(_coop_confirmed, 8.0)
	check(ready, "CB07 : duo au seuil amont du pilote")
	if not ready:
		await _lot7_finish()
		return
	for node: Node in arena.actors.get_children():
		node.queue_free()
	var gate := arena.gate_by_id(&"puits_passage")
	gate.is_open = true  # fixture : combat amont déjà terminé
	arena.smoke_gate_filter = func(id: StringName) -> bool: return id == &"puits_passage"
	var visit: int = arena.sector_version
	var original := arena.current_gen.duplicate(true)
	var path := SaveStore.recovery_path(arena.save_dir)
	var sha := FileAccess.get_sha256(path)
	var cancelled := [false]
	arena.coop_travel_cancelled.connect(func(_serial: int, v: int, disconnected: bool) -> void:
		if v == visit and not disconnected:
			cancelled[0] = true)
	_coop_travel_place(RunGraph.gate_foot(gate.data))
	var waiting := await wait_until(func() -> bool:
		return arena._coop_travel_pending.has("g04_gate") or arena.sector_version != visit, 4.0)
	check(waiting and arena._coop_travel_pending.has("g04_gate") and arena.sector_version == visit,
		"CB07 : la porte prépare la Descente, mais n’avance pas sans accord")
	var unchanged := true
	var until := Time.get_ticks_msec() + TestArena.COOP_TRAVEL_TIMEOUT_MS + 1200
	while waiting and not cancelled[0] and Time.get_ticks_msec() < until:
		unchanged = unchanged and arena.sector_version == visit and arena.encounter == BiomeLayout.CACHOT \
			and arena.current_gen == original and FileAccess.get_sha256(path) == sha
		await get_tree().physics_frame
	arena.smoke_gate_filter = func(_id: StringName) -> bool: return false
	check(unchanged and cancelled[0] and sha != "" and FileAccess.get_sha256(path) == sha
		and arena.sector_version == visit and arena.current_gen == original,
		"CB07 : l’accord retenu expire sans changement de visite ni de reprise")
	var view := await report()
	check(view.get("enc") == BiomeLayout.CACHOT and view.get("map", {}).get("sv", -1) == visit,
		"CB07 : l’invité est toujours dans le Cachot à l’annulation")
	await _lot7_finish()


## Recette des neuf combos (mandat du 18/12) : chaque héros joue CCCC, CTT et CCCT sur le mannequin, d'abord
## le héros de l'hôte puis celui de l'invité (vraies commandes de l'invité, envoyées par ENet). L'hôte seul
## décide des contacts ; l'invité doit afficher les mêmes PV, sans rejouer plus de retours de frappe que l'hôte
## n'en a émis ni poser plus d'éclats qu'il n'y a de contacts. Une ligne NET mesure par combo et par rôle.
const NINE_SEQS: Array[String] = ["CCCC", "CTT", "CCCT"]
## Cadence d'un joueur (images entre appuis), relevée sur l'hôte avec la règle « appui dès que libre ».
const NINE_CADENCE: Dictionary = {
	"sabreur": {"CCCC": [0, 12, 24, 41], "CTT": [0, 12, 29], "CCCT": [0, 12, 24, 41]},
	"mage": {"CCCC": [0, 14, 28, 42], "CTT": [0, 14, 31], "CCCT": [0, 14, 28, 42]},
	"faucheuse": {"CCCC": [0, 12, 24, 37], "CTT": [0, 12, 41], "CCCT": [0, 12, 24, 37]},
}

func _host_nine_combos() -> void:
	_timeout = 300.0
	host_hero().use_device_input = false
	var connected := await wait_until(net.guest_connected, 20.0)
	check(connected, "Neuf combos : invité connecté")
	if not connected:
		_finish(1)
		return
	if _arg("--hero", "") == "faucheuse":
		_lot5_unlock_reaper()
		if host_hero().data.hero_id != &"faucheuse":
			host_hero().swap_data(TestArena.FAUCHEUSE)
		arena._assign_member(host_hero())
	await wait_s(0.6)
	var dummy: TrainingDummy = null
	for n: Node in arena.actors.get_children():
		if n is TrainingDummy and n.global_position.y == 320.0:
			dummy = n
	check(dummy != null, "Neuf combos : mannequin trouvé")
	if dummy == null:
		_finish(1)
		return
	var log_hits: Array = []
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		log_hits.append({"slot": info.source_slot, "ab": String(info.ability_id), "amt": info.amount,
			"derived": info.derived, "f": Engine.get_physics_frames()}))
	var by_hero: Dictionary = {}
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var actor: Hero = arena.hero_for_slot(slot)
		var other: Hero = arena.hero_for_slot(3 - slot)
		var role: String = "hote" if slot == NetSync.HOST_SLOT else "invite"
		for seq: String in NINE_SEQS:
			var label: String = "%s %s (%s)" % [String(actor.data.hero_id), seq, role]
			place(other, dummy.global_position.x - 240.0, 1)
			place(actor, dummy.global_position.x - 34.0, 1)
			actor.reset_combo()
			await wait_s(0.9)
			var v0 := await report()
			var juice0: int = actor.juice_count
			var hp0: int = dummy.total_damage
			log_hits.clear()
			var presses: Array = []
			if slot == NetSync.GUEST_SLOT:
				# L'invité joue lui-même la suite image par image chez lui (c_play), à la cadence mesurée côté hôte
				# pour le même héros ; ses commandes partent ensuite par ENet comme celles d'un vrai joueur.
				var cadence: Array = NINE_CADENCE[String(actor.data.hero_id)][seq]
				var steps: Array = []
				for i: int in seq.length():
					steps.append([int(cadence[i]), {"heavy_pressed": true, "heavy_held": true} if seq[i] == "T" \
						else {"attack_pressed": true, "attack_held": true}])
				c_play.rpc_id(net._guest_peer, steps)
				presses = cadence.map(func(f: int) -> int: return f + Engine.get_physics_frames())
				await wait_s(float(int(cadence.back()) + 4) / 60.0)
			for i: int in (seq.length() if slot == NetSync.HOST_SLOT else 0):
				var free := await wait_until(func() -> bool:
					return actor.state == Hero.State.NORMAL and actor.act == Hero.Act.NONE \
						and (actor.data.hero_id != &"mage" or actor.primary_cd.is_ready()), 2.0)
				if not free and i > 0:
					break
				presses.append(Engine.get_physics_frames())
				if seq[i] == "T":
					actor.intent.heavy_pressed = true
					actor.intent.heavy_held = true
				else:
					actor.intent.attack_pressed = true
					actor.intent.attack_held = true
				await get_tree().physics_frame
				actor.intent.heavy_held = false
				actor.intent.attack_held = false
				await get_tree().physics_frame
				await get_tree().physics_frame
			await wait_s(1.8)
			var dealt: int = dummy.total_damage - hp0
			var v1 := await report_until(func(v: Dictionary) -> bool: return int(v.get("dummy_total", -1)) == dummy.total_damage, 5.0)
			var mine: Array = log_hits.filter(func(h: Dictionary) -> bool: return int(h["slot"]) == slot)
			var amounts: Array = mine.map(func(h: Dictionary) -> int: return int(h["amt"]))
			var abilities: Array = mine.map(func(h: Dictionary) -> String: return String(h["ab"]))
			var juiced: int = actor.juice_count - juice0
			var replays: int = int(v1.get("jr", 0)) - int(v0.get("jr", 0))
			var sparks: int = int(v1.get("spk", 0)) - int(v0.get("spk", 0))
			print("NET mesure NEUF_COMBOS ", JSON.stringify({"hero": String(actor.data.hero_id), "seq": seq, "role": role,
				"presses": presses.map(func(f: int) -> int: return f - int(presses[0])), "contacts": amounts.size(),
				"amounts": amounts, "abilities": abilities, "dealt": dealt, "juice_host": juiced,
				"guest_replays": replays, "guest_sparks": sparks, "guest_total": int(v1.get("dummy_total", -1))}))
			check(presses.size() == seq.length(), "Neuf combos %s : %d appuis acceptés" % [label, presses.size()])
			check(amounts.size() > 0 and log_hits.size() == mine.size(),
				"Neuf combos %s : %d contacts de ce héros seul, décidés par l'hôte (%s)" % [label, amounts.size(), amounts])
			check(int(v1.get("dummy_total", -1)) == dummy.total_damage, "Neuf combos %s : dégâts identiques chez l'invité (%d)" % [label, dealt])
			check(replays <= juiced, "Neuf combos %s : retours de frappe chez l'invité sans doublon (%d rejoués pour %d émis)" % [label, replays, juiced])
			check(sparks <= amounts.size(), "Neuf combos %s : éclats chez l'invité sans doublon (%d pour %d contacts)" % [label, sparks, amounts.size()])
			var key: String = "%s_%s" % [String(actor.data.hero_id), seq]
			if by_hero.has(key):
				check(by_hero[key] == amounts, "Neuf combos %s : mêmes contacts que joué par l'autre pair (%s)" % [label, by_hero[key]])
			by_hero[key] = amounts
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)


# --- Première expédition à deux (décision du joueur, 20/12) ---------------------------------
## Parcours réel imposé (--cloche-duo) : Refuge de nuit, chute dans le puits, corde jusqu'à la lisière,
## cabane ouverte par l'invité, Charognard, cloche sonnée par l'invité, aube et retour de jour ensemble.
func _cloche_trace(step: String, view: Dictionary) -> void:
	var cab: ExpeditionCloche = arena._cabane if is_instance_valid(arena._cabane) else null
	var info := "enc=%s" % arena.encounter
	if cab != null:
		info += " int=%s ph=%d rang=%d hote_local=%.1f invite_local=%.1f" % [cab.interior, int(cab.phase), cab.rang,
			cab.to_local(host_hero().global_position).x, cab.to_local(guest_hero().global_position).x]
	print("NET mesure cloche %s : %s | invite=%s types=%s" % [step, info, view.get("cloche", {}), view.get("types", {})])


func _host_cloche_duo() -> void:
	_timeout = 240.0
	host_hero().use_device_input = false
	var connected := await wait_until(net.guest_connected, 20.0)
	check(connected, "Cloche à deux : invité connecté")
	if not connected:
		_finish(1)
		return
	await wait_s(1.2 + net.sim_latency_ms / 500.0)
	check(arena.refuge_bourg_active and arena._cloche_essai_actif() and not arena._cloche_jour,
		"Cloche à deux : Refuge bourg de nuit chez l'hôte, expédition active")
	var v := await report_until(func(view: Dictionary) -> bool:
		return view.get("cloche", {}).get("actif", false), 6.0)
	check(not v.is_empty() and not v["cloche"]["jour"], "Cloche à deux : l'invité reçoit l'expédition et la nuit")
	# Puits : chute de l'équipe.
	check(arena._enter_puits_by_fall(), "Cloche à deux : l'équipe tombe dans le puits")
	var inside_puits := await wait_until(func() -> bool: return arena.encounter == PuitsCloisons.ID, 6.0)
	v = await report_until(func(view: Dictionary) -> bool:
		return view.get("enc") == PuitsCloisons.ID and view.get("cloche", {}).get("rock", false), 8.0)
	check(inside_puits and not v.is_empty(), "Cloche à deux : les deux instances dans Cloisons, cheminée ouverte chez l'invité")
	# Corde : les deux héros en haut, Haut maintenu (l'invité par son vrai canal d'entrée).
	await wait_s(0.6)
	for h: Hero in [host_hero(), guest_hero()]:
		h.global_position = Vector2(PuitsCloisons.ROPE_X, TestArena.EXPEDITION_ROPE_SPLICE_Y + 12.0)
		h.velocity = Vector2.ZERO
		h.rope = PuitsCloisons.ROPE
		h.on_rope = true
	host_hero().intent.aim = Vector2(0, -1)
	client_intent({"aim": Vector2(0, -1)})
	var crossed := await wait_until(func() -> bool: return arena.encounter == BiomeLayout.FORET_ENTRY, 6.0)
	host_hero().intent.aim = Vector2.ZERO
	client_intent({"aim": Vector2.ZERO})
	check(crossed, "Cloche à deux : Haut maintenu par les deux grimpeurs mène à la lisière sans lâcher la corde")
	if not crossed:
		print("NET mesure cloche corde hote=%s invite=%s" % [host_hero().global_position, guest_hero().global_position])
		arena._enter_foret_by_rope()
		await wait_until(func() -> bool: return arena.encounter == BiomeLayout.FORET_ENTRY, 4.0)
	v = await report_until(func(view: Dictionary) -> bool:
		return view.get("enc") == BiomeLayout.FORET_ENTRY and view.get("cloche", {}).get("cabane", false), 8.0)
	check(not v.is_empty() and v["cloche"]["preds"] == 1 and not v["cloche"]["pred_visible"],
		"Cloche à deux : cabane montée chez l'invité, Charognard reçu et caché dehors")
	_cloche_trace("lisiere", v if not v.is_empty() else await report())
	check(is_instance_valid(arena._cabane) and arena.gates.is_empty(),
		"Cloche à deux : la lisière ne lance aucun chef régional")
	if not is_instance_valid(arena._cabane):
		_finish(1)
		return
	# L'invité ouvre la cabane : l'équipe entre ensemble.
	await wait_s(1.0)
	var cab: ExpeditionCloche = arena._cabane
	place(host_hero(), ExpeditionCloche.FISSURE_X, 1)
	var door := cab.to_global(Vector2(ExpeditionCloche.DOOR_WEST_X, ExpeditionCloche.FLOOR_Y))
	place(guest_hero(), door.x, 1)
	await wait_s(0.5 + net.sim_latency_ms / 500.0)
	client_intent({"interact_held": true})
	var entered := await wait_until(func() -> bool: return cab.interior, 3.0)
	client_intent({"interact_held": false})
	var host_local := cab.to_local(host_hero().global_position).x
	check(entered and host_local >= ExpeditionCloche.LEFT_OUT_X and host_local <= ExpeditionCloche.DOOR_OUT_X,
		"Cloche à deux : l'invité ouvre la porte, l'hôte entre avec lui (une seule pièce)")
	v = await report_until(func(view: Dictionary) -> bool:
		return view.get("cloche", {}).get("interior", false) and view["cloche"].get("pred_visible", false), 4.0)
	check(not v.is_empty(), "Cloche à deux : intérieur et Charognard affichés chez l'invité")
	_cloche_trace("interieur", v if not v.is_empty() else await report())
	check(not v.is_empty() and not _coop_bell_objective_visible() and not v["cloche"]["bell_objective"],
		"Objectif coop : absent pendant le combat des deux côtés")
	var bell := cab.to_global(Vector2(ExpeditionCloche.BELL_X, ExpeditionCloche.FLOOR_Y))
	place(host_hero(), bell.x + 56.0, 1)
	place(guest_hero(), bell.x + 72.0, 1)
	await wait_s(0.35 + net.sim_latency_ms / 500.0)
	# Le Charognard tombe (dégâts de recette côté hôte) ; l'invité voit la mort.
	var foe: Enemy = cab.foe
	if is_instance_valid(foe):
		foe.receive_hit(DamageInfo.make(foe.health.max_hp * 4, &"cloche_duo_fixture"), null)
	var won := await wait_until(func() -> bool: return cab.phase == ExpeditionCloche.Phase.CLOCHE, 3.0)
	check(won, "Cloche à deux : Charognard vaincu, la cloche attend")
	v = await report_until(func(view: Dictionary) -> bool:
		return view.get("cloche", {}).get("bell_objective", false), 2.0)
	check(_coop_bell_objective_visible() and not v.is_empty(),
		"Objectif coop : Sonner la cloche affiché à distance chez les deux après victoire")
	if _has_arg("--qa-large-bell-text"):
		check(arena.hud._hint.get_theme_font_size("font_size") == 24
			and int(v.get("cloche", {}).get("bell_font", 0)) == 24,
			"Objectif coop : invite stock réellement affichée en 24 px chez les deux")
	# Seul l'invité s'approche : son invite remplace l'objectif, l'hôte le garde.
	place(guest_hero(), bell.x, 1)
	v = await report_until(func(view: Dictionary) -> bool:
		var cl: Dictionary = view.get("cloche", {})
		return String(cl.get("hint", "")).contains("Sonner la cloche") and not cl.get("bell_objective", true), 1.8)
	check(_coop_bell_objective_visible() and not v.is_empty(),
		"Objectif coop : invite à portée chez l'invité, objectif toujours visible à distance chez l'hôte")
	client_intent({"interact_held": true})
	var rang := await wait_until(func() -> bool: return cab.rang == 1, 3.0)
	client_intent({"interact_held": false})
	check(rang and arena._cloche_ever_rang, "Cloche à deux : l'invité sonne la cloche, l'hôte enregistre la sonnerie")
	_cloche_trace("cloche", await report())
	v = await report_until(func(view: Dictionary) -> bool: return view.get("cloche", {}).get("rang", 0) == 1, 4.0)
	check(not v.is_empty(), "Cloche à deux : la sonnerie est vue chez l'invité")
	var after := await report_until(func(view: Dictionary) -> bool:
		var cl: Dictionary = view.get("cloche", {})
		return cl.get("rang", 0) == 1 and not cl.get("bell_objective", true), 2.0)
	check(not _coop_bell_objective_visible() and not after.is_empty(),
		"Objectif coop : disparu des deux HUD après la sonnerie")
	var day := await wait_until(func() -> bool: return cab.phase == ExpeditionCloche.Phase.JOUR, ExpeditionCloche.SUNRISE_SECONDS + 3.0)
	v = await report_until(func(view: Dictionary) -> bool:
		return view.get("cloche", {}).get("jour", false) and view["cloche"].get("roots_off", false), 5.0)
	check(day and arena._cloche_jour and not v.is_empty(), "Cloche à deux : aube puis jour, racines retirées chez les deux")
	# Retour : un seul héros aux racines attend l'autre, puis l'équipe rentre de jour.
	var back := Vector2(ExpeditionCloche.RETURN_X - 12.0, ExpeditionCloche.FLOOR_Y)
	place(host_hero(), back.x, -1)
	place(guest_hero(), cab.to_global(Vector2(ExpeditionCloche.BELL_X, ExpeditionCloche.FLOOR_Y)).x, 1)
	await wait_s(0.6)
	check(arena.encounter == BiomeLayout.FORET_ENTRY and arena.gate_hint == TestArena.ROPE_RETURN_HINT,
		"Cloche à deux : le retour attend toute l'équipe")
	place(guest_hero(), back.x, -1)
	var home := await wait_until(func() -> bool: return arena.encounter == SectorDefs.START, 8.0)
	v = await report_until(func(view: Dictionary) -> bool:
		return view.get("enc") == SectorDefs.START and view.get("cloche", {}).get("jour", false), 8.0)
	check(home and arena._cloche_jour and not v.is_empty(), "Cloche à deux : retour ensemble au Refuge, de jour chez les deux")
	check(not v.is_empty() and not _coop_bell_objective_visible() and not v["cloche"]["bell_objective"],
		"Objectif coop : aucun rappel au retour au Refuge")
	c_quit.rpc_id(net._guest_peer, 0)
	await wait_s(0.5)
	_finish(0 if _failed == 0 else 1)
