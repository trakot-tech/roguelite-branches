extends SceneTree
## Recette native autonome, mêmes fronts sur la base et la version corrigée :
## godot --headless --path . --fixed-fps 60 --script res://tests/cb22_p1_dodge_queue_check.gd
## Ajouter "-- --cb22-p1-baseline" uniquement à la contre-épreuve historique.
const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const DUMMY_SCENE: PackedScene = preload("res://scenes/enemies/training_dummy.tscn")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FLOOR_Y := 320.0
const FRAMES := 70
var failed := 0
var passed := 0


func _initialize() -> void:
	run.call_deferred()


func check(ok: bool, label: String) -> void:
	if ok:
		passed += 1
		print("CB22-P1 OK ", label)
	else:
		failed += 1
		printerr("CB22-P1 ECHEC ", label)


func run() -> void:
	var baseline := "--cb22-p1-baseline" in OS.get_cmdline_user_args()
	var mixed := await _play(true, {0: "C", 3: "D", 7: "T", 8: "C"})
	var heavy := await _play(true, {0: "C", 3: "D", 7: "T"})
	var light := await _play(true, {0: "C", 3: "D", 8: "C"})
	var legacy := await _play(false, {0: "C", 3: "D", 7: "T", 8: "C"})
	print("CB22TRACE mixte ", JSON.stringify(mixed))
	print("CB22TRACE lourde ", JSON.stringify(heavy))
	print("CB22TRACE legere ", JSON.stringify(light))
	print("CB22TRACE OFF ", JSON.stringify(legacy))
	check(mixed["actual_edges_in_dodge"] == ["T", "C"] and mixed["dodge"] == [3] and mixed["light"][0][0] == 0,
		"vrais fronts chronologiques T puis C en fin d'esquive, après un vrai tir initial")
	check(mixed["exit"] == 9 and mixed["exit_cd_avant"] > 0.0 and mixed["exit_hold"] == false
		and mixed["exit_pending"] == [true, true] and heavy["charge"] == [9],
		"premier pas libre avec recharge réelle active : C réservé et T en file encore éligible")
	if baseline:
		check(mixed["charge"].is_empty() and mixed["light"].size() == 2 and mixed["light"][1][0] > int(mixed["exit"]),
			"base exacte : le C bloquait le T au premier pas, aucun départ T, C part plus tard")
		check(_damage(mixed, "mage_heavy").is_empty(), "base exacte : aucun dégât lourd sur le mannequin")
	else:
		check(mixed["charge"] == heavy["charge"] and mixed["charge"] == [9],
			"T part au même pas que le témoin T seul, sans attendre la recharge de C")
		check(mixed["light"] == heavy["light"] and mixed["light"].size() == 1 and not mixed["reserved_after_charge"],
			"C ne part pas rétroactivement et sa réservation n'est plus dans le snapshot après T")
		check(_damage(mixed, "mage_heavy") == _damage(heavy, "mage_heavy")
			and _damage(mixed, "mage_heavy") == [14],
			"vrai impact de lourde naturelle, mêmes 14 dégâts que le témoin sans C")
	check(light["charge"].is_empty() and light["light"].size() == 2 and light["light"][1][0] >= int(light["exit"])
		and light["light"][1][1] == "shot_dash_exit",
		"sans T éligible, C attend encore son vrai cooldown et déclenche la sortie native")
	check(not legacy["saw_b3"] and legacy["charge"] == [9] and legacy["light"].size() == 1,
		"P04 OFF : ancien tampon et anciens états sans clé B3")
	print("CB22-P1 RESULTAT ", passed, " ok, ", failed, " echec(s)")
	quit(1 if failed > 0 else 0)


func _damage(trace: Dictionary, ability: String) -> Array:
	var result := []
	for hit: Array in trace["hits"]:
		if hit[1] == ability:
			result.append(hit[2])
	return result


func _play(pilot: bool, schedule: Dictionary) -> Dictionary:
	CombatPreview.set_enabled(pilot)
	var world := Node2D.new()
	root.add_child(world)
	var floor_body := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(4000.0, 40.0)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	floor_body.add_child(collision)
	floor_body.position = Vector2(1000.0, FLOOR_Y + 20.0)
	world.add_child(floor_body)
	var h := HERO_SCENE.instantiate() as Hero
	h.use_device_input = false
	h.data = MAGE
	h.position = Vector2(100.0, FLOOR_Y)
	world.add_child(h)
	var target := DUMMY_SCENE.instantiate() as TrainingDummy
	target.position = Vector2(290.0, FLOOR_Y)
	world.add_child(target)
	for i: int in 6:
		await physics_frame
	var frame: Array[int] = [-1]
	var light: Array = []
	var dodges: Array[int] = []
	var charges: Array[int] = []
	var hits: Array = []
	var in_dodge: Array[String] = []
	var saw_b3 := false
	var exit := -1
	var exit_cd := -1.0
	var exit_hold := true
	var exit_pending: Array[bool] = []
	var reserved_after_charge := false
	target.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		hits.append([frame[0], String(info.ability_id), info.amount]))
	h.gesture.connect(func(id: StringName) -> void:
		if id == &"dash":
			dodges.append(frame[0])
		elif id == &"attack":
			light.append([frame[0], String(h.kit.locked_pose)]))
	for tick: int in FRAMES:
		frame[0] = tick
		var edge: String = schedule.get(tick, "")
		h.intent.attack_pressed = edge == "C"
		h.intent.attack_held = edge == "C"
		h.intent.dodge_pressed = edge == "D"
		h.intent.heavy_pressed = edge == "T"
		h.intent.heavy_held = edge == "T"
		h.intent.move = 1.0 if edge == "D" else 0.0
		h.intent.shoot = HeroIntent.encode_aim(Vector2.RIGHT)
		if h.is_dodging() and edge in ["T", "C"]:
			in_dodge.append(edge)
		var prev := h.act
		if tick == exit:
			exit_cd = h.primary_cd.remaining
			exit_hold = h.intent.attack_held
			var state := h.movement_state()
			var links: Dictionary = state[33] if state.size() > 33 else {}
			var queue: Array = links.get("b3_input", [[], 0, false, false])
			exit_pending = [2 in queue[0], links.get("b3_dodge_c", false)]
		var was_dodge := h.is_dodging()
		await physics_frame
		var state := h.movement_state()
		var links: Dictionary = state[33] if state.size() > 33 else {}
		saw_b3 = saw_b3 or links.has("b3_input") or links.has("b3_dodge_c")
		if was_dodge and not h.is_dodging():
			exit = tick + 1
		if prev != Hero.Act.CHARGE and h.act == Hero.Act.CHARGE:
			charges.append(tick)
			reserved_after_charge = links.get("b3_dodge_c", false)
	world.queue_free()
	await process_frame
	return {"light": light, "charge": charges, "dodge": dodges, "hits": hits,
		"exit": exit, "exit_cd_avant": exit_cd, "exit_hold": exit_hold, "exit_pending": exit_pending,
		"actual_edges_in_dodge": in_dodge, "saw_b3": saw_b3, "reserved_after_charge": reserved_after_charge}
