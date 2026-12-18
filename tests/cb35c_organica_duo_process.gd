extends SceneTree
## Recette native : raccord physique après mise en place déclarée, deux vrais pairs ENet.

const LAG_MS := 80
const LOSS := 0.02
const SEED := 51803
const POS_EPS := 3.0
const SETTLE_MS := 400

var role := ""
var mode := ""
var marks := ""
var deadline := 0
var state := 0
var entered_at := 0
var fixture: Dictionary = {}
var baseline: Dictionary = {}
var lost := false
var movement_origin: Vector2
var movement_seen := false
var host_peer := 0
var last_view: Dictionary = {}


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb35c-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb35c-case="):
			mode = arg.get_slice("=", 1)
		elif arg.begins_with("--cb35c-marks="):
			marks = arg.get_slice("=", 1)
	if role not in ["host", "guest"] or mode not in ["on", "off"] or marks.is_empty() or OS.has_feature("web"):
		quit(2)
		return
	deadline = Time.get_ticks_msec() + 32000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_msec()
	if now >= deadline:
		return _finish(false, "timeout", {"state": state, "fixture": fixture, "last": last_view})
	var arena := current_scene as TestArena
	if arena == null:
		return _finish(false, "arène quittée en cours de mesure") if state >= 2 else false
	var net := arena.net
	if net == null:
		return false
	if role == "host":
		return _host(arena, net, now)
	return _guest(arena, net, now)


func _host(arena: TestArena, net: NetSync, now: int) -> bool:
	if not _exists("host-ready") and net.is_host():
		_write("host-ready", {})
	if state == 0:
		if not net.guest_connected() or net._guest_gated() or _players(arena).size() != 2:
			return false
		if mode == "on" and not arena.has_method("cb35c_recipe_stage"):
			return _finish(false, "intégration absente : TestArena.cb35c_recipe_stage")
		if mode == "on" and not arena.has_method("cb35c_recipe_wire"):
			return _finish(false, "intégration absente : TestArena.cb35c_recipe_wire")
		host_peer = net._guest_peer
		var raw: Variant = arena.call("cb35c_recipe_stage", SEED, mode == "on") if arena.has_method("cb35c_recipe_stage") else {}
		if not raw is Dictionary:
			return _finish(false, "la mise en place n'a pas rendu son dictionnaire")
		fixture = raw
		if mode == "on" and not _valid_seam(fixture):
			return _finish(false, "raccord latéral de mise en place absent ou invalide", fixture)
		_write("fixture", {"seam": fixture, "off_stage": not fixture.is_empty()})
		state = 1
		return false
	if not net.guest_connected() or net._guest_peer != host_peer:
		return _finish(false, "invité déconnecté ou remplacé", {"state": state})
	var view := _view(arena, net)
	last_view = view
	if state == 1:
		if not _start_ready(view) or not _exists("guest-base"):
			return false
		var other := _read("guest-base")
		if not _same_world(view, other) or not _positions_match(view, other, POS_EPS):
			return false
		baseline = view
		_write("host-base", baseline)
		var host := arena.hero_for_slot(NetSync.HOST_SLOT)
		host.use_device_input = false
		if mode == "on":
			host.intent.move = float(fixture["direction"])
		state = 2
		return false
	if state >= 2 and not _same_epoch_and_bodies(view, baseline):
		return _finish(false, "visite, secteur, corps ou zone non conservés", {"base": baseline, "now": view})
	if state == 2 and mode == "on" and view.get("focus", -1) == fixture["to"]:
		arena.hero_for_slot(NetSync.HOST_SLOT).intent.move = 0.0
		# La réplique doit avoir confirmé les collisions de la nouvelle zone.
		if not view["wire"]["ready"]:
			return false
		if not _valid_cross(view, baseline, false):
			return _finish(false, "le focus hôte bouge sans passage physique valide", {"base": baseline, "now": view})
		_write("host-cross", view)
		state = 3
	if (state == 2 and mode == "off") or state == 3:
		if not _exists("guest-final"):
			return false
		var other := _read("guest-final")
		if not _same_world(view, other) or not _positions_match(view, other, POS_EPS):
			return false  # attendre la dernière réconciliation plutôt que comparer deux images en transit
		var ok := _valid_cross(view, baseline, true) if mode == "on" else _off_moved(view, baseline)
		return _finish(ok, "raccord et positions concordants" if ok else "mouvement hôte/invité non attesté",
			{"base": baseline, "final": view, "replica": other})
	return false


func _guest(arena: TestArena, net: NetSync, now: int) -> bool:
	if lost:
		return _finish(false, "transport invité perdu pendant mesure")
	if state == 4:
		if not _exists("host-result"):
			var settled := _view(arena, net)
			if not _same_epoch_and_bodies(settled, baseline):
				return _finish(false, "le corps ou la visite a changé pendant la convergence", settled)
			_write("guest-final", settled)
			return false
		return _finish(_read("host-result").get("ok", false), "rapport remis à l'hôte")
	if not net.is_client() or net.local_slot != NetSync.GUEST_SLOT:
		return false
	if state == 0:
		net.use_device_input = false
		net.server_lost.connect(func() -> void: lost = true, CONNECT_ONE_SHOT)
		state = 1
	if _exists("host-result") and not _read("host-result").get("ok", false):
		return _finish(false, "échec de préparation ou de validation côté hôte", _read("host-result"))
	if not _exists("fixture"):
		return false
	if mode == "on" and not arena.has_method("cb35c_recipe_wire"):
		return _finish(false, "intégration absente côté invité : TestArena.cb35c_recipe_wire")
	fixture = _read("fixture").get("seam", {})
	var view := _view(arena, net)
	last_view = view
	if state == 1 and _start_ready(view):
		baseline = view
		_write("guest-base", baseline)
		state = 2
		return false
	if state >= 2 and not _same_epoch_and_bodies(view, baseline):
		return _finish(false, "visite, secteur, corps ou zone locale non conservés", {"base": baseline, "now": view})
	if state == 2 and _exists("host-base"):
		if mode == "on":
			if not _exists("host-cross") or not _same_world(view, _read("host-cross")):
				return false
		var h := arena.local_hero()
		if h == null or not h.predicted:
			return _finish(false, "invité non piloté par la vraie prédiction")
		movement_origin = h.global_position
		net.local_intent.move = float(fixture["direction"]) if mode == "on" else 1.0
		entered_at = now
		state = 3
		return false
	if state == 3:
		var avatar := arena.local_hero()
		var moved := absf(avatar.global_position.x - movement_origin.x) > 10.0
		movement_seen = movement_seen or moved
		var ready_stop: bool = _body_room(view, NetSync.GUEST_SLOT) == int(fixture.get("to", -1)) if mode == "on" else now - entered_at >= 450
		if ready_stop and net.local_intent.move != 0.0:
			net.local_intent.move = 0.0
			entered_at = now
			return false
		if net.local_intent.move == 0.0 and now - entered_at >= SETTLE_MS:
			if not movement_seen or (mode == "on" and not _valid_cross(view, baseline, true)):
				return _finish(false, "commandes du vrai invité ou franchissement non observés", view)
			_write("guest-final", view)
			state = 4
	return false


func _valid_seam(data: Dictionary) -> bool:
	var a: Variant = data.get("from", null)
	var b: Variant = data.get("to", null)
	var direction: Variant = data.get("direction", null)
	return a is int and b is int and a >= 0 and b >= 0 and a != b and (direction is float or direction is int) and absf(float(direction)) == 1.0


func _players(arena: TestArena) -> Array:
	var result := []
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var h := arena.hero_for_slot(slot)
		if h == null or h.absent or h.is_dead() or not h.global_position.is_finite():
			continue
		var room: int = -1
		if is_instance_valid(arena.organica_block_mount):
			room = arena.organica_block_mount.stream.room_at(h.global_position + Vector2(0, -2))
		result.append({"slot": slot, "hero": str(h.data.hero_id), "instance": str(h.get_instance_id()),
			"x": h.global_position.x, "y": h.global_position.y, "room": room})
	return result


func _view(arena: TestArena, net: NetSync) -> Dictionary:
	var wire: Dictionary = {}
	if arena.has_method("cb35c_recipe_wire"):
		var raw: Variant = arena.call("cb35c_recipe_wire")
		if raw is Dictionary:
			wire = {"e": str(raw.get("e", "")), "sv": int(raw.get("sv", -1)), "rev": int(raw.get("rev", -1)),
				"ready": raw.get("ready", false) == true}
	elif mode == "off":
		wire = {"e": str(arena.guest_view_sector()) if role == "host" else str(arena.encounter),
			"sv": arena.guest_view_visit() if role == "host" else arena._client_sector_version,
			"rev": -1, "ready": not net._guest_gated() if role == "host" else not arena._client_loading}
	var result := {"wire": wire, "bodies": _players(arena), "focus": -1, "zones": [], "collider_count": 0,
		"colliders_hash": "", "zone_instances": {}, "lag": net.sim_latency_ms, "loss": net.sim_loss,
		"protocol": NetSync.PROTOCOL, "split": arena.organica_split_active(), "mirror": arena.organica_mirror_active(),
		"sector_local": str(arena.encounter), "snapshots": net.snapshots_received}
	var mount := arena.organica_block_mount
	if not is_instance_valid(mount):
		return result
	result["focus"] = mount.stream.focus()
	var zones := mount.zone_ids()
	zones.sort()
	result["zones"] = zones
	var rows: Array[String] = []
	for id: int in zones:
		var zone := mount.zone_node(id)
		if zone == null or not zone.is_inside_tree():
			continue
		result["zone_instances"][str(id)] = str(zone.get_instance_id())
		for child: Node in zone.find_children("*", "CollisionShape2D", true, false):
			var shape := child as CollisionShape2D
			var body := shape.get_parent() as StaticBody2D
			var rect := shape.shape as RectangleShape2D
			if body == null or rect == null or shape.disabled:
				continue
			rows.append(JSON.stringify([id, snappedf(shape.global_position.x, 0.001), snappedf(shape.global_position.y, 0.001),
				rect.size.x, rect.size.y, body.collision_layer, body.collision_mask, shape.one_way_collision]))
	rows.sort()
	result["collider_count"] = rows.size()
	result["colliders_hash"] = "\n".join(rows).sha256_text()
	return result


func _start_ready(view: Dictionary) -> bool:
	var wire: Dictionary = view.get("wire", {})
	if not wire.get("ready", false) or wire.get("sv", -1) < 0 or str(wire.get("e", "")).is_empty() or not _network(view):
		return false
	if mode == "off":
		return wire.get("rev", -1) == -1 and view.get("focus", -1) == -1 and view.get("zones", []).is_empty()
	return (wire.get("rev", -1) >= 0 and view.get("focus", -1) == fixture.get("from", -2)
		and int(fixture.get("to", -2)) in view.get("zones", []) and view.get("collider_count", 0) > 0
		and _body_room(view, NetSync.HOST_SLOT) == fixture.get("from", -2)
		and _body_room(view, NetSync.GUEST_SLOT) == fixture.get("from", -2))


func _network(view: Dictionary) -> bool:
	return (view.get("protocol", -1) == 12 and view.get("lag", -1) == LAG_MS and is_equal_approx(float(view.get("loss", -1)), LOSS)
		and view.get("bodies", []).size() == 2 and not view.get("split", true) and not view.get("mirror", true))


func _same_world(a: Dictionary, b: Dictionary) -> bool:
	if not _network(a) or not _network(b):
		return false
	var wa: Dictionary = a.get("wire", {})
	var wb: Dictionary = b.get("wire", {})
	if not wa.get("ready", false) or not wb.get("ready", false) or wa.get("e") != wb.get("e"):
		return false
	for key: String in ["sv", "rev"]:
		if int(wa.get(key, -1)) != int(wb.get(key, -2)):
			return false
	for key: String in ["focus", "collider_count"]:
		if int(a.get(key, -1)) != int(b.get(key, -2)):
			return false
	var za: Array[int] = []
	var zb: Array[int] = []
	for v: Variant in a.get("zones", []):
		za.append(int(v))
	for v: Variant in b.get("zones", []):
		zb.append(int(v))
	return za == zb and a.get("colliders_hash") == b.get("colliders_hash")


func _same_epoch_and_bodies(view: Dictionary, start: Dictionary) -> bool:
	if not _network(view):
		return false
	var wire: Dictionary = view.get("wire", {})
	var base_wire: Dictionary = start.get("wire", {})
	if wire.get("sv") != base_wire.get("sv") or wire.get("e") != base_wire.get("e"):
		return false
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var a := _body(view, slot)
		var b := _body(start, slot)
		if a.get("instance") != b.get("instance") or a.get("hero") != b.get("hero"):
			return false
		if mode == "on" and a.get("room", -1) not in view.get("zones", []):
			return false
	if mode == "off" and (wire.get("rev", -1) != -1 or not view.get("zones", []).is_empty()):
		return false
	return true


func _body(view: Dictionary, slot: int) -> Dictionary:
	for item: Dictionary in view.get("bodies", []):
		if int(item.get("slot", -1)) == slot:
			return item
	return {}


func _body_room(view: Dictionary, slot: int) -> int:
	return int(_body(view, slot).get("room", -1))


func _point(view: Dictionary, slot: int) -> Vector2:
	var b := _body(view, slot)
	return Vector2(float(b.get("x", INF)), float(b.get("y", INF)))


func _positions_match(a: Dictionary, b: Dictionary, eps: float) -> bool:
	for slot: int in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		var left := _point(a, slot)
		var right := _point(b, slot)
		if _body(a, slot).get("hero") != _body(b, slot).get("hero") or not left.is_finite() 				or not right.is_finite() or left.distance_to(right) > eps:
			return false
	return true


func _valid_cross(view: Dictionary, start: Dictionary, both: bool) -> bool:
	var target: int = int(fixture.get("to", -1))
	var source := str(int(fixture.get("from", -1)))
	return (view.get("focus", -1) == target and view.get("wire", {}).get("rev", -1) > start.get("wire", {}).get("rev", -1)
		and _body_room(view, NetSync.HOST_SLOT) == target and (not both or _body_room(view, NetSync.GUEST_SLOT) == target)
		and view.get("zone_instances", {}).has(source)
		and view["zone_instances"][source] == start.get("zone_instances", {}).get(source))


func _off_moved(view: Dictionary, start: Dictionary) -> bool:
	return absf(_point(view, NetSync.GUEST_SLOT).x - _point(start, NetSync.GUEST_SLOT).x) > 10.0


func _exists(name: String) -> bool:
	return FileAccess.file_exists(marks.path_join(name))


func _read(name: String) -> Dictionary:
	var raw: Variant = JSON.parse_string(FileAccess.get_file_as_string(marks.path_join(name)))
	return raw if raw is Dictionary else {}


func _write(name: String, data: Dictionary) -> void:
	var p := marks.path_join(name)
	var f := FileAccess.open(p + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(p + ".tmp", p)


func _finish(ok: bool, why: String, facts: Dictionary = {}) -> bool:
	var report := {"ok": ok, "reason": why, "facts": facts}
	_write(role + "-result", report)
	print("CB35C ", role, " ", JSON.stringify(report))
	quit(0 if ok else 1)
	return true
