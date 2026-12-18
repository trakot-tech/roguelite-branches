extends SceneTree
## Test-only driver; uses actual ENet transport, no direct portal/ack calls.
const H := NetSync.HOST_SLOT
const G := NetSync.GUEST_SLOT
var role := ""
var variant := ""
var out := ""
var stage := 0
var frame_at := 0
var limit := 0
var source := -1
var target := -1
var snapshot: Dictionary = {}
var facts: Dictionary = {}
var vetoes: Array = []
var last: Dictionary = {}

func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb40-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb40-variant="):
			variant = arg.get_slice("=", 1)
		elif arg.begins_with("--cb40-out="):
			out = arg.get_slice("=", 1)
	var data_role := "host" if role == "host" else "guest"
	if role not in ["host", "guest", "resume"] or variant not in ["hold", "pending"] or not out.begins_with("/tmp/rb-cb40-") \
			or OS.get_environment("XDG_DATA_HOME") != out.path_join(data_role + "-data") or OS.has_feature("web"):
		quit(2)
		return
	limit = Time.get_ticks_msec() + 78000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")

func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > limit:
		return _finish(false, "deadline")
	var a := current_scene as TestArena
	if a == null or a.net == null:
		return false
	if role != "host":
		return _guest(a)
	if not FileAccess.file_exists(out.path_join("ready.json")):
		_write("ready", {"sector":str(a.encounter)})
	return _host(a)

func _host(a: TestArena) -> bool:
	var frame := Engine.get_physics_frames()
	var host := a.hero_for_slot(H)
	var guest := a.hero_for_slot(G)
	var connected := a.net.guest_connected()
	var gated := a.net._guest_gated()
	var gate := a.gate_by_id(_room_name(target))
	var pending: Dictionary = a._coop_travel_pending
	last = {"phase":stage, "connected":connected, "gated":gated, "sector":str(a.encounter), "visit":a.sector_version,
		"hold":gate.hold if is_instance_valid(gate) else -1.0, "pending":pending.get("id", -1),
		"hint":a.gate_hint, "guest_room":a._block_room_for_slot(G), "host_room":a._block_room_for_slot(H),
		"peer":a.net._guest_peer, "guest_absent":guest.absent if is_instance_valid(guest) else true}
	if is_instance_valid(host):
		host.health.grant_invulnerability(10.0)
	if is_instance_valid(guest):
		guest.health.grant_invulnerability(10.0)
	match stage:
		0:
			if not connected or gated or guest == null:
				return false
			a.coop_travel_cancelled.connect(func(serial: int, visit: int, disconnected: bool) -> void:
				vetoes.append({"serial":serial, "visit":visit, "disconnected":disconnected}))
			if not _stage_world(a):
				return _finish(false, "real seeded Organica setup refused")
			frame_at = frame
			stage = 1
		1:
			if not connected or gated or not a.cb35c_recipe_wire().get("ready", false) or frame - frame_at < 10:
				return false
			if gate == null or not gate.visible or not gate.is_open or guest == null:
				return _finish(false, "missing authored shortcut")
			_stage_gate(a, gate)
			frame_at = frame
			stage = 2
		2:
			if not connected or gated or frame - frame_at < 22 or guest == null or host == null:
				return false
			var report := _read("guest-live")
			var chart := _chart(a.organica.chart(OrganicaState.MAP_GUEST_SLOT, source))
			last["inside"] = [gate.contains(host), gate.contains(guest)]
			last["floor"] = [host.is_on_floor(), guest.is_on_floor()]
			last["feet"] = [_pack(host.global_position), _pack(guest.global_position)]
			if not gate.contains(guest) or not gate.contains(host) or not guest.is_on_floor() or not host.is_on_floor() \
					or a._block_room_for_slot(G) != source:
				return _finish(false, "anchor not physically settled at source")
			last["projected_chart"] = chart
			last["guest_chart"] = report.get("chart", {})
			last["report_visit"] = report.get("visit", -1)
			if not chart["rooms"].has(str(source)) or report.get("chart") != chart \
					or int(report.get("visit", -1)) != a.sector_version:
				if frame - frame_at > 300:
					return _finish(false, "source discovery never arrived after actual map readiness")
				return false
			snapshot = _host_state(a, guest, host)
			if not snapshot.get("token", "").length() == 64 or snapshot["guest_body_count"] != 1:
				return _finish(false, "no initial reservation/body")
			facts["before"] = snapshot
			facts["before_disk"] = _disk(a)
			if not _stable_disk(facts["before_disk"]):
				return _finish(false, "source checkpoint was not canonically present before cut")
			facts["guest_before"] = report
			_write("command", {"hold":true})
			stage = 3
		3:
			if not _same_uncommitted(a, guest, host):
				return _finish(false, "cut trigger already committed a visit")
			var report := _read("guest-live")
			if variant == "hold":
				if not guest.intent.interact_held or gate.hold < 0.17:
					return false
				if gate.hold > 0.30 or not pending.is_empty():
					return _finish(false, "partial-hold observation missed")
				facts["at_cut"] = {"hold":gate.hold, "pending":false, "guest_input":guest.intent.interact_held, "frame":frame}
			else:
				var serial: int = pending.get("id", -1)
				if serial < 1 or report.get("checked", -1) != serial:
					return false
				if String(pending.get("destination", "")) != str(_room_name(target)) or not pending.has("organica_gate"):
					return _finish(false, "preview not for the measured real portal")
				facts["at_cut"] = {"serial":serial, "pending":true, "guest_preview":report["checked"],
					"deadline_ms_left":int(pending["deadline"]) - Time.get_ticks_msec(), "holder":pending["holder_slot"]}
			_write("kill", facts["at_cut"])
			stage = 4
		4:
			if not _same_uncommitted(a, guest, host):
				return _finish(false, "phantom commit or changed chart/body/room after cut")
			if variant == "hold" and not pending.is_empty():
				return _finish(false, "frozen guest input completed partial hold after SIGKILL")
			if connected or guest == null or not guest.absent or not pending.is_empty():
				return false
			if gate != null and gate.hold != 0.0:
				return false
			facts["after_disconnect"] = _host_state(a, guest, host)
			facts["after_disconnect_disk"] = _disk(a)
			if not _stable_disk(facts["after_disconnect_disk"]):
				return _finish(false, "disk registered an unexpected visit after cut")
			facts["after_disconnect"]["reserved"] = a.net._reserve_left >= 0.0
			facts["cancellations"] = vetoes.duplicate(true)
			if not facts["after_disconnect"]["reserved"]:
				return _finish(false, "guest reservation lost after cut")
			if variant == "pending":
				if vetoes.size() != 1 or vetoes[0].get("serial") != facts["at_cut"]["serial"] \
						or vetoes[0].get("visit") != snapshot["visit"] or not vetoes[0].get("disconnected"):
					return _finish(false, "pending transaction did not cancel exactly once on real disconnect")
			elif not vetoes.is_empty():
				return _finish(false, "partial hold unexpectedly created a transaction")
			_write("reconnect", {"visit":a.sector_version})
			stage = 5
		5:
			if not _same_uncommitted(a, guest, host):
				return _finish(false, "reconnect changed visit/chart/seat/body")
			if not connected or gated or guest == null or guest.absent or not a.cb35c_recipe_wire().get("ready", false):
				return false
			var report := _read("resume-live")
			if report.get("visit", -1) != snapshot["visit"] or report.get("chart") != snapshot["guest_chart"] \
					or report.get("focus", -1) != source or report.get("count", -1) != 1 or not report.get("floor", false):
				return false
			var approved := Vector2(float(snapshot["guest_feet"][0]), float(snapshot["guest_feet"][1]))
			var host_before := Vector2(float(snapshot["host_feet"][0]), float(snapshot["host_feet"][1]))
			var actual := _unpack(report.get("feet", []))
			var m := a.organica_block_mount
			var safe: Vector2 = m.recovery_foot(source, approved) if m != null else Vector2.INF
			var durable := m.stream.origin(source) + _unpack(facts["before_disk"]["guest_feet"])
			var pose_ok := guest.global_position.distance_to(approved) <= 5.0 or guest.global_position.distance_to(safe) <= 5.0 \
				or guest.global_position.distance_to(durable) <= 5.0
			if not pose_ok or host.global_position.distance_to(host_before) > 5.0 or actual.distance_to(guest.global_position) > 5.0 \
					or not guest.is_on_floor() or m.stream.room_at(guest.global_position + Vector2.UP * 2.0) != source:
				return false
			facts["final_host"] = _host_state(a, guest, host)
			facts["final_guest"] = report
			facts["final_disk"] = _disk(a)
			if not _stable_disk(facts["final_disk"]):
				return _finish(false, "disk registered unexpected room/discovery after resume")
			facts["pose_delta"] = actual.distance_to(guest.global_position)
			facts["peer_changed"] = a.net._guest_peer != snapshot["peer"]
			if not facts["peer_changed"]:
				return _finish(false, "not a new ENet peer")
			_write("done", {"ok":true})
			return _finish(true, "same-token resume after true SIGKILL")
	return false

func _guest(a: TestArena) -> bool:
	if role == "guest":
		a.test_hold_organica_travel_reply = variant == "pending"
		if _read("command").get("hold", false):
			Input.action_press("interact")
		a.net.use_device_input = true
	var h := a.local_hero()
	if h != null and a.net.local_slot == G and Engine.get_process_frames() % 3 == 0:
		_write(role + "-live", {"visit":a._client_sector_version, "chart":_chart(a.organica_chart_view()),
			"focus":a._block_room_for_slot(G), "floor":h.is_on_floor(), "feet":_pack(h.global_position),
			"checked":a._coop_checked_travel, "count":_hero_count(a, G),"sector":str(a.encounter)})
	if role == "resume" and FileAccess.file_exists(out.path_join("done.json")):
		return _finish(true, "fresh process rejoined original seat")
	return false

func _host_state(a: TestArena, guest: Hero, host: Hero) -> Dictionary:
	return {"visit":a.sector_version, "sector":str(a.encounter), "room":a._block_room_for_slot(G),
		"host_room":a._block_room_for_slot(H), "host_body":host.get_instance_id(), "guest_body":guest.get_instance_id(),
		"token":a.net._guest_token.sha256_text(), "peer":a.net._guest_peer, "guest_body_count":_hero_count(a, G),
		"guest_feet":_pack(guest.global_position), "host_feet":_pack(host.global_position),
		"guest_chart":_chart(a.organica.chart(OrganicaState.MAP_GUEST_SLOT, source)),
		"host_chart":_chart(a.organica_chart_view())}

func _same_uncommitted(a: TestArena, guest: Hero, host: Hero) -> bool:
	if guest == null or host == null or a.organica == null:
		return false
	var now := _host_state(a, guest, host)
	for key: String in ["visit", "sector", "room", "host_room", "host_body", "guest_body", "token", "guest_body_count", "guest_chart", "host_chart"]:
		if now[key] != snapshot[key]:
			facts["changed_key"] = key
			facts["changed_value"] = now[key]
			return false
	return true

func _disk(a: TestArena) -> Dictionary:
	var path := SaveStore.recovery_path(a.save_dir)
	var payload := SaveStore._read_one(path, "reprise")
	var data: Variant = payload.get("run", {}).get(TestArena.ORGANICA_FIELD)
	var model := OrganicaState.from_dict(data) if data is Dictionary else null
	var count: int = OrganicaLayout.generate(a.organica.run_seed())["rooms"].size()
	var decoded := OrganicaBlockRecovery.inspect(payload, true, count)
	var slots: Dictionary = decoded.get("slots", {})
	var host: Dictionary = slots.get(H, {})
	var guest: Dictionary = slots.get(G, {})
	return {"status":decoded.get("status", ""), "hash":FileAccess.get_sha256(path), "host":host.get("room", -1),
		"guest":guest.get("room", -1), "guest_feet":_pack(guest["feet"]) if guest.get("feet") is Vector2 else [],
		"chart":_chart(model.chart(OrganicaState.MAP_GUEST_SLOT, source)) if model != null else {}}

func _stable_disk(data: Dictionary) -> bool:
	return data["status"] == "ok" and data["host"] == source and data["guest"] == source \
		and data["chart"] == snapshot["guest_chart"] and data["guest_feet"].size() == 2

func _hero_count(node: Node, slot: int) -> int:
	var n := 1 if node is Hero and node.player_slot == slot and not node.is_dead() else 0
	for child: Node in node.get_children():
		n += _hero_count(child, slot)
	return n

static func _chart(c: Dictionary) -> Dictionary:
	var ids: Array = c.get("rooms", {}).keys().map(func(id: Variant) -> String: return str(id))
	ids.sort()
	var links: Array[String] = []
	for link: Dictionary in c.get("connections", []):
		links.append("%d/%d/%s/%s" % [link["from"],link["to"],link["valve"],link["uncertain"]])
	links.sort()
	return {"rooms":ids, "links":links, "current":str(c.get("current", -1))}

static func _pack(v: Vector2) -> Array:
	return [v.x, v.y]

static func _unpack(v: Array) -> Vector2:
	return Vector2(v[0], v[1]) if v.size() == 2 else Vector2.INF

func _stage_gate(a: TestArena, gate: SectorGate) -> void:
	for slot in [H, G]:
		var h := a.hero_for_slot(slot)
		h.global_position = Vector2(gate.rect().get_center().x + (-5.0 if slot == H else 5.0), gate.rect().end.y - 0.15)
		h.velocity = Vector2.ZERO

func _stage_world(a: TestArena) -> bool:
	a.world.world_seed = 51803 # deterministic fixture; private XDG/save directory
	a.run["expedition"] = a.world.expeditions_started
	a.run["biome"] = String(WorldGraph.ORGANICA_ID)
	a.run["boss_id"] = String(WorldGraph.FINAL_ID)
	a.run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	a.run[WorldGraph.FINAL_ACCESS] = true
	a.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	a.biome_run = true
	var flow := a._new_final_flow()
	var end_id := a._final_encounter_id(a.run)
	if not flow.defeat_boss(end_id, true) or not flow.credit_reward(end_id):
		return false
	a.run["final_flow"] = flow.to_dict()
	var model := a.organica_state()
	if model == null:
		return false
	for l: Dictionary in OrganicaLayout.generate(model.run_seed())["links"]:
		if l["kind"] == &"shortcut":
			source = l["from"]
			target = l["to"]
			break
	if source < 0 or target < 0:
		return false
	a.load_sector(_room_name(source), "arrival")
	return is_instance_valid(a.organica_block_mount)


static func _room_name(id: int) -> StringName:
	return StringName("organica_%d" % id)


func _write(name: String, data: Dictionary) -> void:
	var dest := out.path_join(name + ".json")
	var temp := dest + "." + role + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(temp, dest)


func _read(name: String) -> Dictionary:
	var path := out.path_join(name + ".json")
	if not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}


func _finish(ok: bool, message: String) -> bool:
	Input.action_release("interact")
	var data := {"ok":ok, "message":message, "role":role, "variant":variant,"facts":facts,"last":last}
	_write(role + "-result", data)
	print("CB40 ", JSON.stringify(data))
	quit(0 if ok else 1)
	return true
