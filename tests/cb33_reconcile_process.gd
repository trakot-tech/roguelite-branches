extends SceneTree
## Recette native à deux processus, pas de téléportation ni de mutation de l'hôte.
## Seuls les paquets d'intention sortants de J2 sont perdus pendant le trou mesuré.

const GAP_MS := 850
const RESUME_WALK_MS := 650
const SETTLE_MS := 450
const MAX_SHOWN_STEP: float = 16.0

var role := ""
var markers := ""
var deadline := 0
var phase := 0
var identity := 0
var peer_identity := 0
var origin := Vector2.ZERO
var previous_shown := Vector2.ZERO
var resumed_left_px := 0.0
var max_step_window_ms := 0
var sector: StringName = &""
var maximum_step := 0.0
var samples := 0
var oversized_steps := 0
var snapshot_before := 0
var gap_snapshots := 0
var snap_before := 0
var gap_before_drop := 0
var gap_dropped := 0
var gap_started := 0
var gap_length := 0
var released := 0
var initial_ack := -1
var frozen_ack := -1
var frozen_pos := Vector2.ZERO
var frozen_first_ms := 0
var resumed_ack := -1
var lost := false


func _initialize() -> void:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--cb33-role="):
			role = arg.get_slice("=", 1)
		elif arg.begins_with("--cb33-markers="):
			markers = arg.get_slice("=", 1)
	if role not in ["host", "guest"] or markers.is_empty() or OS.has_feature("web"):
		quit(2)
		return
	deadline = Time.get_ticks_msec() + 25000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	var now := Time.get_ticks_msec()
	if now >= deadline:
		return _finish(false, {"reason": "timeout", "phase": phase})
	var arena := current_scene as TestArena
	if arena == null:
		if phase > 0:
			return _finish(false, {"reason": "scene_ended", "phase": phase})
		return false
	var net := arena.net
	return _host_probe(arena, net, now) if role == "host" else _guest_probe(arena, net, now)


func _host_probe(arena: TestArena, net: NetSync, now: int) -> bool:
	if not _has("host-ready") and net.is_host():
		_mark("host-ready", {})
	var guest := arena.hero_for_slot(NetSync.GUEST_SLOT)
	if phase == 0:
		if not net.guest_connected() or guest == null or net._last_applied_seq < 12:
			return false
		identity = guest.get_instance_id()
		sector = arena.encounter
		peer_identity = net._guest_peer
		initial_ack = net._last_applied_seq
		_mark("walk", {"ack": initial_ack})
		phase = 1
	elif not net.guest_connected() or guest == null or guest.get_instance_id() != identity or net._guest_peer != peer_identity or arena.encounter != sector:
		return _finish(false, {"reason": "peer_or_hero_changed", "phase": phase})
	if phase == 1 and _has("gap-start") and net._input_silenced:
		frozen_ack = net._last_applied_seq
		frozen_pos = guest.global_position
		frozen_first_ms = now
		_mark("freeze", {"ack": frozen_ack})
		phase = 2
	if phase == 2:
		if net._last_applied_seq == frozen_ack and not guest.global_position.is_equal_approx(frozen_pos):
			return _finish(false, {"reason": "movement_under_same_ack", "ack": frozen_ack})
		if net._last_applied_seq > frozen_ack:
			if not _has("release") or now - frozen_first_ms < 200:
				return _finish(false, {"reason": "no_sustained_freeze", "held_ms": now - frozen_first_ms})
			resumed_ack = net._last_applied_seq
			_mark("resumed", {"ack": resumed_ack, "held_ms": now - frozen_first_ms})
			phase = 3
	if phase == 3 and _has("guest-result"):
		var view: Variant = JSON.parse_string(FileAccess.get_file_as_string(markers.path_join("guest-result")))
		if not view is Dictionary:
			return _finish(false, {"reason": "guest_report_missing"})
		if net._last_applied_seq < int(view.get("seq", -1)):
			return false  # le marqueur disque peut précéder l'intention ENet correspondante
		var final := Vector2(float(view.get("x", INF)), float(view.get("y", INF)))
		var final_gap := final.distance_to(guest.global_position)
		var acknowledged := initial_ack < frozen_ack and frozen_ack < resumed_ack 			and net._last_applied_seq >= int(view.get("seq", -1))
		return _finish(acknowledged and final_gap <= 3.0, {"initial_ack": initial_ack,
			"frozen_ack": frozen_ack, "resumed_ack": resumed_ack, "final_ack": net._last_applied_seq,
			"final_gap_px": snappedf(final_gap, 0.001), "same_peer_and_hero": true})
	return false


func _guest_probe(arena: TestArena, net: NetSync, now: int) -> bool:
	if lost:
		return _finish(false, {"reason": "transport_lost", "phase": phase})
	if phase == 4:
		if _has("host-result"):
			var report: Variant = JSON.parse_string(FileAccess.get_file_as_string(markers.path_join("guest-result")))
			return _finish(report is Dictionary and report.get("ok", false), {"reason": "reported"})
		return false
	var h := arena.local_hero()
	if phase == 0:
		if not _has("walk") or not net.is_client() or not net.prediction_enabled 				or net.local_slot != NetSync.GUEST_SLOT or h == null or net.snapshots_received < 4 				or not h.is_on_floor():
			return false
		net.use_device_input = false
		net.server_lost.connect(func() -> void: lost = true, CONNECT_ONE_SHOT)
		identity = h.get_instance_id()
		sector = arena.encounter
		origin = h.global_position + h.visual_offset
		net.local_intent.move = 1.0
		phase = 1
	elif not net.is_client() or h == null or h.get_instance_id() != identity or arena.encounter != sector:
		return _finish(false, {"reason": "hero_or_transport_changed", "phase": phase})
	var shown := h.global_position + h.visual_offset
	if phase == 1 and shown.x - origin.x >= 12.0:
		previous_shown = shown
		snap_before = net.prediction_snaps
		snapshot_before = net.snapshots_received
		gap_before_drop = net.sim_dropped
		gap_started = now
		net.sim_loss = 1.0  # seul _rpc_input est droppable côté invité, pas les instantanés hôte
		_mark("gap-start", {})
		phase = 2
		return false
	if phase == 2 or phase == 3:
		var step := shown.distance_to(previous_shown)
		if step > maximum_step:
			maximum_step = step
			max_step_window_ms = now - gap_started
		samples += 1
		if step > MAX_SHOWN_STEP:
			oversized_steps += 1
		elif phase == 3:
			resumed_left_px += maxf(previous_shown.x - shown.x, 0.0)
		previous_shown = shown
	if phase == 2 and now - gap_started >= GAP_MS:
		gap_length = now - gap_started
		gap_snapshots = net.snapshots_received - snapshot_before
		gap_dropped = net.sim_dropped - gap_before_drop
		net.sim_loss = 0.0
		released = now
		net.local_intent.move = -1.0
		_mark("release", {})
		phase = 3
	if phase == 3:
		if now - released >= RESUME_WALK_MS:
			net.local_intent.move = 0.0
		if now - released >= RESUME_WALK_MS + SETTLE_MS and _has("resumed"):
			var snaps := net.prediction_snaps - snap_before
			var ok := GAP_MS <= gap_length and gap_length < 2000 and gap_dropped >= 10 				and gap_snapshots >= 4 and samples >= 30 and resumed_left_px >= 12.0 				and snaps == 0 and oversized_steps == 0
			_mark("guest-result", {"ok": ok, "measured_gap_ms": gap_length, "gap_dropped": gap_dropped,
				"gap_snapshots": gap_snapshots, "window_ms": now - gap_started, "samples": samples,
				"max_step_px": snappedf(maximum_step, 0.001), "max_at_window_ms": max_step_window_ms,
				"steps_over_16": oversized_steps, "snaps": snaps,
				"left_in_steps_at_most_16_px": snappedf(resumed_left_px, 0.001),
				"x": shown.x, "y": shown.y, "seq": net._seq - 1})
			phase = 4
	return false


func _has(file: String) -> bool:
	return FileAccess.file_exists(markers.path_join(file))


func _read(file: String) -> Dictionary:
	var dec: Variant = JSON.parse_string(FileAccess.get_file_as_string(markers.path_join(file)))
	return dec if dec is Dictionary else {}


func _mark(file: String, data: Dictionary) -> void:
	var path := markers.path_join(file)
	var f := FileAccess.open(path + ".tmp", FileAccess.WRITE)
	if f == null:
		return
	f.store_string(JSON.stringify(data))
	f.close()
	DirAccess.rename_absolute(path + ".tmp", path)


func _finish(ok: bool, result: Dictionary) -> bool:
	var name := "host-result" if role == "host" else "guest-exit"
	_mark(name, result.merged({"ok": ok}, true))
	print("CB33 ", role, " ", "OK" if ok else "ECHEC", " ", JSON.stringify(result))
	quit(0 if ok else 1)
	return true
