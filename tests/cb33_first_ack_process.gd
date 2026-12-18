extends SceneTree
## Recette ENet du silence précédant le tout premier accusé. Faux profils jetables uniquement.

const DEADLINE_MS := 3000
var role := ""
var marks := ""
var deadline := 0
var phase := 0
var start_ms := 0
var confirmed_ms := 0
var air_position := Vector2.ZERO
var stayed_still := true
var token := ""
var saw_loss := false
var lost_signal := false
var snapshots_before := 0


func _initialize() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--cb33-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb33-marks="):
			marks = arg.get_slice("=", 1)
	if role not in ["host", "quiet", "return"] or marks.is_empty() or OS.has_feature("web"):
		quit(2)
		return
	deadline = Time.get_ticks_msec() + 32000
	node_added.connect(_before_ready)
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _before_ready(node: Node) -> void:
	if role != "quiet" or not node is TestArena:
		return
	var net := node.get_node("NetSync") as NetSync
	# Dans cette copie seulement : perdre 100 % des envois non fiables.
	# La négociation, le jeton et la confirmation de carte restent fiables.
	net.sim_loss = 1.0
	net.server_lost.connect(func() -> void: lost_signal = true, CONNECT_ONE_SHOT)
	saw_loss = true


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_msec()
	if now >= deadline:
		return _finish(false, "attente %s phase %d" % [role, phase])
	if role == "return" and phase == 1 and _has("done"):
		return _finish(true, "nouvel invité admis et joue")
	if role == "quiet" and lost_signal:
		return _finish(phase == 2 and _has("snapshots"), "invité initial : fermeture réelle du transport")
	var arena := current_scene as TestArena
	if arena == null:
		return false
	if role == "host":
		return _host_probe(arena, now)
	return _client_probe(arena)


func _host_probe(arena: TestArena, now: int) -> bool:
	var net := arena.net
	if net.is_host() and not _has("host-ready"):
		_mark("host-ready")
	var guest := arena.hero_for_slot(NetSync.GUEST_SLOT)
	if guest == null:
		return false
	match phase:
		0:
			if not net.guest_connected() or net._guest_gated():
				return false
			if not arena.coop_biomes_active or net._last_applied_seq != -1 or net.inputs_received != 0:
				return _finish(false, "il faut le duo à carte et zéro commande initiale")
			token = net._guest_token
			# Retenir une seconde vraie confirmation fiable pour simuler un chargement lent.
			net._guest_ready_visit = -1
			start_ms = now
			_mark("gated")
			phase = 1
		1:
			if not net.guest_connected():
				return _finish(false, "expulsé alors que la carte est encore retenue")
			if now - start_ms > DEADLINE_MS + 300:
				if not net._guest_gated() or net._last_applied_seq != -1:
					return _finish(false, "chargement témoin ou accusé invalide")
				print("CB33 OK confirmation retenue >3 s : pas d'expulsion avant la carte")
				_mark("confirm")
				phase = 2
		2:
			if not net.guest_connected():
				return _finish(false, "délai consommé avant confirmation")
			if not net._guest_gated():
				if net._last_applied_seq != -1 or net.inputs_received != 0:
					return _finish(false, "une commande a été accusée avant l'épreuve")
				confirmed_ms = now
				# État initial de la chute, sans envoyer de saut ou d'ordre à l'hôte.
				guest.global_position += Vector2(0.0, -72.0)
				guest.velocity = Vector2(0.0, -60.0)
				air_position = guest.global_position
				phase = 3
		3:
			var elapsed := now - confirmed_ms
			if net._last_applied_seq != -1 or net.inputs_received != 0:
				return _finish(false, "une commande a traversé le silence fixture")
			stayed_still = stayed_still and guest.global_position.is_equal_approx(air_position)
			if not net.guest_connected():
				if elapsed < DEADLINE_MS - 200 or elapsed > DEADLINE_MS + 750 or not guest.absent \
						or net._guest_token != token or not stayed_still or not _has("snapshots"):
					return _finish(false, "coupure=%d ms, chute intacte=%s, absent=%s" % [elapsed, stayed_still, guest.absent])
				print("CB33 OK avant tout accusé : instantanés reçus, corps aérien fixe et transport fermé à %d ms" % elapsed)
				phase = 4
			elif elapsed > DEADLINE_MS + 800:
				return _finish(false, "transport encore ouvert sans premier accusé ; mouvement observé=%s" % (not stayed_still))
		4:
			if net.guest_connected() and net._last_applied_seq >= 4:
				if guest.absent or net._guest_token != token or arena.heroes.size() != 2:
					return _finish(false, "l'invité n'a pas récupéré sa place")
				_mark("done")
				return _finish(true, "même invité réadmis, un héros et vrais accusés")
	return false


func _client_probe(arena: TestArena) -> bool:
	var net := arena.net
	if not net.is_client() or net.local_slot != NetSync.GUEST_SLOT:
		return false
	if role == "return":
		if net.snapshots_received >= 3:
			phase = 1
		return false
	if not saw_loss:
		return _finish(false, "témoin de perte avant _ready manquant")
	if phase == 0 and _has("gated"):
		snapshots_before = net.snapshots_received
		phase = 1
	if phase == 1 and _has("confirm"):
		net.client_map_ready(arena._client_sector_version)
		phase = 2
	if phase == 2 and net.snapshots_received >= snapshots_before + 4 and not _has("snapshots"):
		_mark("snapshots")
	return false


func _has(file: String) -> bool:
	return FileAccess.file_exists(marks.path_join(file))


func _mark(file: String) -> void:
	var path := marks.path_join(file)
	var file_access := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if file_access != null:
		file_access.close()
		DirAccess.rename_absolute(path + ".tmp", path)


func _finish(ok: bool, message: String) -> bool:
	print("CB33 %s %s" % ["OK" if ok else "ECHEC", message])
	quit(0 if ok else 1)
	return true
