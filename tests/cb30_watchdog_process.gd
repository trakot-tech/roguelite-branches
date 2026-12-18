extends SceneTree
## Deux vraies copies avec ENet : commandes interrompues, instantanés maintenus.
## Les marqueurs de test ne sortent jamais des dossiers jetables du lanceur.

const DEMAND_MS := 3000

var role := ""
var markers := ""
var phase := 0
var deadline := 0
var gate_start := 0
var gate_ack := 0
var gap_start := 0
var gap_ack := 0
var sample_at := 0
var sample_pos := Vector2.ZERO
var snapshot_before := 0
var reserved_token := ""
var lost := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb30-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb30-markers="):
			markers = arg.get_slice("=", 1)
	if role not in ["host", "gap", "return"] or markers.is_empty() or OS.has_feature("web"):
		quit(2)
		return
	deadline = Time.get_ticks_msec() + 35000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_msec()
	if now >= deadline:
		return _finish(false, "attente %s phase %d" % [role, phase])
	if role == "return" and phase == 1 and _has("host-done"):
		return _finish(true, "nouveau processus invité encore admis")
	var arena := current_scene as TestArena
	if arena == null:
		return false
	var net := arena.net
	if role == "host":
		return _host_probe(arena, net, now)
	return _client_probe(net)


func _host_probe(arena: TestArena, net: NetSync, now: int) -> bool:
	if not _has("host-ready") and net.is_host():
		_mark("host-ready")
	var guest := arena.hero_for_slot(NetSync.GUEST_SLOT)
	if guest == null:
		return false
	match phase:
		0:
			if not net.guest_connected() or net._last_applied_seq < 12:
				return false
			if not arena.coop_biomes_active:
				return _finish(false, "la partie duo à carte confirmée a été remplacée")
			reserved_token = net._guest_token
			gate_ack = net._last_applied_seq
			gate_start = now
			net._input_queue.clear()  # le changement de carte tamponne les ordres du voisinage précédent
			net._guest_ready_visit = -1  # témoin déterministe d'une carte encore non confirmée
			phase = 1
		1:
			if not net.guest_connected():
				return _finish(false, "déconnexion pendant le chargement")
			if now - gate_start > DEMAND_MS + 300:
				if not net._guest_gated() or net._last_applied_seq != gate_ack:
					return _finish(false, "témoin de chargement : bloquée %s, accusé %d au lieu de %d" % [net._guest_gated(), net._last_applied_seq, gate_ack])
				print("CB30 OK aucun abandon sur carte bloquée au-delà du délai")
				net._guest_ready_visit = arena.guest_view_visit()
				phase = 2
		2:
			if net._last_applied_seq > gate_ack:
				_mark("jump")
				phase = 3
		3:
			if guest.velocity.y < -40.0:
				gap_ack = net._last_applied_seq
				gap_start = now
				_mark("gap")
				phase = 4
		4:
			if not net.guest_connected():
				return _finish(false, "coupure avant le témoin de gel")
			if _has("gap-sent") and _has("snapshots-flow") and now - gap_start >= 550:
				var skip := FileAccess.get_file_as_string(markers.path_join("gap-sent")).to_int()
				if skip <= NetSync.MAX_SEQ_JUMP or net._last_applied_seq >= gap_ack + skip - 15:
					return _finish(false, "l'écart attesté n'a pas suspendu les pas")
				gap_ack = net._last_applied_seq
				sample_pos = guest.global_position
				sample_at = now
				phase = 5
		5:
			if now - sample_at >= 350 and net.guest_connected():
				if net._last_applied_seq != gap_ack or not guest.global_position.is_equal_approx(sample_pos) 						or guest.intent.attack_held or absf(guest.intent.move) > 0.001:
					return _finish(false, "mouvement ou commande conservée sous le même accusé")
				print("CB30 OK écart supérieur à 600 commandé, instantanés reçus, même accusé et aucune chute ni avance")
				phase = 6
		6:
			if net.guest_connected() and now - gap_start > DEMAND_MS + 800:
				return _finish(false, "le transport reste ouvert sans accusé neuf au-delà du délai")
			if not net.guest_connected():
				var elapsed := now - gap_start
				if elapsed < DEMAND_MS - 300 or elapsed > DEMAND_MS + 800 						or not guest.absent or net._guest_token != reserved_token:
					return _finish(false, "délai %d ms ou réservation invalide" % elapsed)
				print("CB30 OK perte de commandes bornée à %d ms, place et jeton conservés" % elapsed)
				phase = 7
		7:
			if net.guest_connected() and net._last_applied_seq >= 5:
				if guest.absent or net._guest_token != reserved_token or arena.heroes.size() != 2 or net._last_applied_seq >= gap_ack:
					return _finish(false, "reprise incorrecte")
				_mark("host-done")
				return _finish(true, "même invité réadmis, un seul héros, nouvel accusé accepté")
	return false


func _client_probe(net: NetSync) -> bool:
	if lost:
		return _finish(phase == 3, "transport fermé par l'hôte après les instantanés")
	if not net.is_client() or net.local_slot != NetSync.GUEST_SLOT:
		return false
	if role == "return":
		if net.snapshots_received >= 3:
			phase = 1
		return false
	if phase == 0:
		net.use_device_input = false
		net.server_lost.connect(func() -> void: lost = true, CONNECT_ONE_SHOT)
		phase = 1
	if phase == 1 and _has("jump"):
		net.local_intent.jump_pressed = true
		net.local_intent.jump_held = true
		phase = 2
	if phase == 2 and _has("gap"):
		var skip := NetSync.MAX_SEQ_JUMP + 64
		net._seq += skip
		net.local_intent.attack_held = true
		snapshot_before = net.snapshots_received
		_mark("gap-sent", str(skip))
		phase = 3
	if phase == 3 and net.snapshots_received >= snapshot_before + 3 and not _has("snapshots-flow"):
		_mark("snapshots-flow")
	return false


func _has(file: String) -> bool:
	return FileAccess.file_exists(markers.path_join(file))


func _mark(file: String, data: String = "") -> void:
	var path := markers.path_join(file)
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f != null:
		f.store_string(data)
		f.close()
		DirAccess.rename_absolute(path + ".tmp", path)


func _finish(ok: bool, message: String) -> bool:
	print("CB30 %s %s" % ["OK" if ok else "ECHEC", message])
	quit(0 if ok else 1)
	return true
