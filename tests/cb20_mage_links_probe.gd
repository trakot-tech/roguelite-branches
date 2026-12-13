extends SceneTree
## P5 : vrais instantanés Hero.net_state()["mv"], en Godot natif. Aucun
## paquet réseau forgé. Le lecteur historique est exécuté dans son propre arbre.
const HERO_SCENE := preload("res://scenes/heroes/hero.tscn")
const MAGE := preload("res://data/heroes/mage.tres")
const SABREUR := preload("res://data/heroes/sabreur.tres")
var failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	MageKit.pilot_p04 = true
	MageKit.pilot_b04 = true
	SabreurKit.pilot_p04 = true
	SabreurKit.pilot_b04 = true
	SabreurKit.pilot_m02 = true
	var mode := _arg("--probe=")
	var legacy := OS.get_cmdline_user_args().has("--legacy")
	var file := _arg("--fixture=")
	if mode == "write":
		await _write_h3(file, legacy)
	elif mode == "read":
		await _read_h3(file, legacy)
	elif mode == "queue":
		await _queue_replay()
	else:
		_check(false, "mode de recette manquant")
	quit(1 if failures else 0)


func _arg(prefix: String) -> String:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with(prefix):
			return arg.substr(prefix.length())
	return ""


func _hero(data: HeroData) -> Hero:
	var world := Node2D.new()
	root.add_child(world)
	var floor_body := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(640.0, 40.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	floor_body.add_child(collision)
	floor_body.position = Vector2(320.0, 340.0)
	world.add_child(floor_body)
	var h := HERO_SCENE.instantiate() as Hero
	h.player_slot = NetSync.GUEST_SLOT
	h.data = data
	h.use_device_input = false
	h.position = Vector2(300.0, 320.0)
	world.add_child(h)
	return h


func _frames(count: int) -> void:
	for i: int in count:
		await physics_frame


func _free(h: Hero) -> bool:
	for i: int in 120:
		if h.state == Hero.State.NORMAL and h.act == Hero.Act.NONE:
			return true
		await _frames(1)
	return false


func _write_h3(path: String, legacy: bool) -> void:
	var h := _hero(MAGE)
	await _frames(6)
	# C → T lié, puis la lourde H3 mise en charge sur le retour ouvert par T.
	h.intent.attack_pressed = true
	await _frames(1)
	if not await _free(h):
		_check(false, "attente après C")
		return
	h.intent.heavy_pressed = true
	h.intent.heavy_held = true
	await _frames(1)
	h.intent.heavy_held = false
	if not await _free(h):
		_check(false, "attente après T lié")
		return
	h.intent.heavy_pressed = true
	h.intent.heavy_held = true
	await _frames(4)
	var movement: Array = h.net_state().get("mv", [])
	if movement.size() <= 33:
		_check(false, "instantané de l'invité présent")
		return
	var links: Dictionary = movement[33]
	var pc: Array = links.get("pc", [])
	var native_h3: bool = h.kit.get("_pilot_f4") == true if legacy else h.kit.get("_pilot_h3") == true
	_check(NetSync.PROTOCOL == 12 and h.act == Hero.Act.CHARGE and native_h3 and not links.get("linked", false),
		"H3 réellement commencé par CTT, sans lien F4, protocole de jeu 12 inchangé")
	_check(pc.size() == 4 and pc[3] == true and (links.get("ch3", false) != legacy),
		"instantané H3 : ancien indicateur vrai, ch3 sur l'écrivain moderne seulement")
	print("CB20H3 snapshot legacy=", legacy, " pc=", pc, " ch3=", links.get("ch3", false))
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		_check(false, "écriture du témoin temporaire")
		return
	file.store_var(movement)
	file.close()


func _read_h3(path: String, legacy: bool) -> void:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		_check(false, "instantané témoin lisible")
		return
	var movement: Array = file.get_var()
	file.close()
	var h := _hero(MAGE)
	await _frames(6)
	h.input_driven = true
	h.set_movement_state(movement)
	var restored: bool = h.kit.get("_pilot_f4") == true if legacy else h.kit.get("_pilot_h3") == true
	_check(h.act == Hero.Act.CHARGE and restored and (legacy or h.kit.get("_pilot_f4") == false),
		"lecture H3 sans confusion avec F4")
	h.replaying = true
	for i: int in 20:
		h.predict_step(1.0 / 60.0)
		if h.act == Hero.Act.NONE:
			var release_tick := i + 1
			print("CB20H3 replay legacy=", legacy, " depart_relatif=", release_tick, " pose=", h.kit.locked_pose)
			_check(restored and release_tick >= 8 and release_tick <= 10 and h.kit.locked_pose == &"",
				"rejeu réel : la préparation H3 va jusqu'au tir normal, sans pose F4")
			return
	_check(false, "aucun départ après rejeu")


func _queue_replay() -> void:
	# La charge en cours limite la file à un seul appui. Deux entrées sont
	# possiblement en attente pendant un léger du Sabreur, pas pendant H3 Mage.
	var source := _hero(SABREUR)
	var replica := _hero(SABREUR)
	await _frames(6)
	source.intent.attack_pressed = true
	await _frames(1)
	source.intent.attack_pressed = true
	await _frames(1)
	source.intent.heavy_pressed = true
	await _frames(1)
	var movement: Array = source.net_state().get("mv", [])
	if movement.size() <= 33:
		_check(false, "instantané de deux véritables fronts disponible")
		return
	var queued: Array = movement[33].get("b3_input", [])
	_check(queued.size() >= 1 and queued[0].size() == 2, "deux vrais appuis en file après un léger")
	source.input_driven = true
	replica.input_driven = true
	replica.set_movement_state(movement)
	var restored: Array = replica.movement_state()[33].get("b3_input", [])
	_check(restored == queued, "le rejeu restaure les deux entrées et leur contexte sans en ajouter")
	var equal := true
	source.replaying = true
	replica.replaying = true
	for i: int in 45:
		source.predict_step(1.0 / 60.0)
		replica.predict_step(1.0 / 60.0)
		var left: Array = source.movement_state()
		var right: Array = replica.movement_state()
		var left_links: Dictionary = left[33] if left.size() > 33 else {}
		var right_links: Dictionary = right[33] if right.size() > 33 else {}
		equal = equal and left[3] == right[3] and left[22] == right[22] \
			and left_links.get("b3_input") == right_links.get("b3_input")
	_check(equal, "45 pas rejoués : file et chronologie de mouvement identiques")


func _check(ok: bool, label: String) -> void:
	print("CB20P5 ", "OK " if ok else "ECHEC ", label)
	if not ok:
		failures += 1
