extends SceneTree
## Real host restart from a disposable two-process CB37 checkpoint; no guest
## transport is started here. Only the host's starting point is staged.
const GUEST := NetSync.GUEST_SLOT
const HOST := NetSync.HOST_SLOT
var until := 0
var stage := 0
var wait_at := 0
var from := -1
var target := -1
var guest_room := -1
var guest_position := Vector2.ZERO
var guest_id := 0
var sign_x := 0.0
var walk_start := Vector2.ZERO
var token := ""
var disk := ""
var guest_chart := {}
var expected_reanchor := false
var previous_hash := ""


func _initialize() -> void:
	if not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/rb-cb40-absent-"):
		quit(2)
		return
	until = Time.get_ticks_msec() + 21000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_dt: float) -> bool:
	var a := current_scene as TestArena
	if Time.get_ticks_msec() >= until:
		return _end(false, "deadline", {"stage": stage, "from": from, "target": target,
			"scene": str(a.encounter) if a != null else "", "log": a.save_log if a != null else []})
	if a == null or a.net == null or not a.net.is_host() or a.organica_block_mount == null:
		return false
	var m := a.organica_block_mount
	var h := a.hero_for_slot(HOST)
	var g := a.hero_for_slot(GUEST)
	if h == null or g == null or not g.absent or a.net.guest_connected():
		return _end(false, "missing reserved absent guest")
	if stage == 0:
		if a.recovered_from.is_empty() or a.net._guest_token.is_empty():
			return _end(false, "did not actually restart reserved duo")
		h.use_device_input = false
		h.health.grant_invulnerability(INF)
		a.net.use_device_input = false
		from = a._block_room_for_slot(HOST)
		guest_room = a._block_room_for_slot(GUEST)
		guest_position = g.global_position
		guest_id = g.get_instance_id()
		token = a.net._guest_token
		guest_chart = a.organica.chart(OrganicaState.MAP_GUEST_SLOT).duplicate(true)
		disk = SaveStore.recovery_path(a.save_dir)
		previous_hash = FileAccess.get_sha256(disk)
		var rec := _seam(m)
		if rec.is_empty():
			return _end(false, "no horizontal physical seam", {"from": from, "guest_room": guest_room})
		target = rec["target"]
		sign_x = rec["sign"]
		expected_reanchor = guest_room not in m.stream.zone_for(target)
		h.global_position = rec["position"]
		h.velocity = Vector2.ZERO
		wait_at = Engine.get_physics_frames()
		stage = 1
		return false
	if stage == 1:
		if Engine.get_physics_frames() - wait_at < 15:
			return false
		if not h.is_on_floor() or a._block_room_for_slot(HOST) != from:
			return _end(false, "start not grounded in saved host room", {"from":from, "feet":str(h.global_position)})
		walk_start = h.global_position
		h.intent.move = sign_x
		stage = 2
		return false
	if stage == 2:
		if a._block_room_for_slot(HOST) != target:
			return false
		h.intent.move = 0.0
		if (h.global_position.x - walk_start.x) * sign_x < 30:
			return _end(false, "no physical movement recorded")
		stage = 3
	var got := SaveStore._read_one(disk, "reprise")
	var marks: Dictionary = got.get(OrganicaBlockRecovery.FIELD, {}).get("slots", {})
	if FileAccess.get_sha256(disk) == previous_hash or marks.get(HOST, {}).get("room", -1) != target:
		return false
	var new_guest_room := a._block_room_for_slot(GUEST)
	var map_same: bool = a.organica.chart(OrganicaState.MAP_GUEST_SLOT) == guest_chart
	var mark_valid: bool = marks.get(GUEST, {}).get("room", -1) == new_guest_room and new_guest_room in m.zone_ids()
	var anchor_preserved: bool = new_guest_room == guest_room and g.global_position.distance_to(guest_position) <= 0.5
	var motion_valid: bool = (new_guest_room != guest_room and g.global_position != guest_position) if expected_reanchor else anchor_preserved
	return _end(g.get_instance_id() == guest_id and g.absent and got["guest_token"] == token and a.net._guest_token == token \
		and map_same and mark_valid and motion_valid,
		"crossing, reserved body and updated durable positions", {"from": from, "to": target, "guest_before": guest_room,
			"guest_after": new_guest_room, "required_reanchor": expected_reanchor, "map_unchanged": map_same,
			"guest_mark_room": marks.get(GUEST, {}).get("room", -1), "safe_mark": mark_valid, "motion_valid": motion_valid})


func _seam(m: OrganicaBlockMount) -> Dictionary:
	var retained := {}
	for seam: Dictionary in m._geometry["seams"]:
		var x: Vector2i = seam["a"]
		var y: Vector2i = seam["b"]
		if x.y != y.y:
			continue
		var ra: int = m._geometry["owners"][x]
		var rb: int = m._geometry["owners"][y]
		if rb == from:
			var temp := x
			x = y
			y = temp
			var tmp := ra
			ra = rb
			rb = tmp
		if ra != from or rb == from or m.model.room_definition(rb).is_empty():
			continue
		var direction := float(y.x - x.x)
		var rec := {"target": rb, "sign": direction,
			"position": OrganicaGridTerrain.cell_origin(x) + Vector2(448.0 if direction > 0 else 64.0, 157.0)}
		if guest_room not in m.stream.zone_for(rb):
			return rec
		retained = rec
	return retained


func _end(ok: bool, why: String, data: Dictionary = {}) -> bool:
	print("CB40_ABSENT ", JSON.stringify({"ok": ok, "why": why, "data": data}))
	quit(0 if ok else 1)
	return true
