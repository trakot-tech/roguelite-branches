extends SceneTree
## Candidate integration tests: real OrganicaState/Terrain, not live ENet/arena.
## Not executed until Godot is available.
var passed := 0
var failed := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)


func _hearts(model: OrganicaState) -> Array[int]:
	var result: Array[int] = []
	var rooms: Array = model.to_dict()["plan"]["rooms"]
	for room: int in range(rooms.size()):
		if model.standing_heart(room) != &"":
			result.append(room)
	return result


func _finish() -> void:
	print("QA-ORG-01 integration: passed=%d failed=%d" % [passed, failed])
	quit(0 if failed == 0 else 1)


func _run() -> void:
	var model := OrganicaState.begin(73)
	_check(model != null, "real seed generates model")
	if model == null:
		_finish()
		return
	var hearts := _hearts(model)
	_check(hearts.size() >= 3, "at least three hearts")
	if hearts.size() < 3:
		_finish()
		return
	var a: int = hearts[0]
	var b: int = hearts[1]
	var c: int = hearts[2]
	var positions := {0: model.safe_position(0)}
	_check(model.observe(0, a) and model.observe(0, b) and model.observe(1, b), "independent maps initialized")
	_check(not model.announce_contraction(a).is_empty(), "first death")
	model.observe_heart_destruction(0, a)
	var legacy: Dictionary = model.to_dict()
	legacy["version"] = 1
	legacy.erase("pending_queue")
	for seen: Dictionary in legacy["memory"].values():
		for spot: Dictionary in seen["rooms"].values():
			spot.erase("death_revision")
	var old_chart := model.chart(0)
	var migrated := OrganicaState.from_dict(legacy)
	_check(migrated != null, "v1 pending save accepted")
	if migrated != null:
		_check(migrated.to_dict()["version"] == 2 and migrated.to_dict()["pending_queue"] == [a], "v1 converted")
		_check(migrated.chart(0) == old_chart, "v1 view unchanged")
	_check(not model.announce_contraction(b).is_empty(), "second death during pending")
	model.observe_heart_destruction(1, b)
	_check(model.destroyed_count() == 2 and model.standing_heart(b) == &"", "both deaths persistent")
	_check(model.to_dict()["pending_queue"] == [a, b], "queue order")
	_check(model.announce_contraction(b).is_empty(), "duplicate ignored")
	_check(not model.chart(0)["rooms"][b]["destroyed"] and model.chart(1)["rooms"][b]["destroyed"], "host map not updated by guest death")
	var saved := model.to_dict()
	var restored := OrganicaState.from_dict(bytes_to_var(var_to_bytes(saved)))
	_check(restored != null, "v2 roundtrip real state")
	if restored == null:
		_finish()
		return
	_check(restored.to_dict() == saved and restored.chart(0) == model.chart(0) and restored.chart(1) == model.chart(1), "v2 state and maps identical")
	var malformed := saved.duplicate(true)
	malformed["pending_queue"].append(b)
	_check(OrganicaState.from_dict(malformed) == null, "duplicate queue rejected")
	malformed = saved.duplicate(true)
	malformed["pending"] = b
	_check(OrganicaState.from_dict(malformed) == null, "head mismatch rejected")
	malformed = saved.duplicate(true)
	malformed["memory"][0]["rooms"][b]["death_revision"] = 2
	_check(OrganicaState.from_dict(malformed) == null, "false status at future knowledge rejected")
	var staged := restored.stage_duo_contraction(positions)
	_check(not staged.is_empty(), "first real geometry stages")
	if staged.is_empty():
		_finish()
		return
	_check(restored.pending_contraction() == b and restored.to_dict()["applied"].size() == 1, "FIFO promotion")
	_check(not restored.announce_contraction(c).is_empty(), "late death accepted while staged")
	restored.rollback_duo_contraction(staged)
	_check(restored.to_dict()["pending_queue"] == [a, b, c] and restored.destroyed_count() == 3, "rollback preserves late death")
	_check(restored.to_dict()["applied"].is_empty() and restored.to_dict()["variants"] == saved["variants"], "rollback restores geometry")
	_check(OrganicaState.from_dict(restored.to_dict()) != null, "rollback serializes")
	var staged_again := restored.stage_duo_contraction(positions)
	_check(not staged_again.is_empty(), "retry geometry")
	if staged_again.is_empty():
		_finish()
		return
	var before_stale := restored.to_dict()
	restored.rollback_duo_contraction(staged)
	_check(restored.to_dict() == before_stale, "old receipt cannot undo retry")
	restored.rollback_duo_contraction(staged_again)
	_check(restored.to_dict()["pending_queue"] == [a, b, c], "current rollback works")
	var before_io := restored.to_dict()
	_check(not restored.commit_contraction("", positions), "empty save directory refused")
	_check(restored.to_dict() == before_io, "disk refusal preserves complete state")
	for i: int in range(3, hearts.size()):
		_check(not restored.announce_contraction(hearts[i]).is_empty(), "remaining death " + str(i))
	_check(restored.final_room() == hearts.back() and restored.primordial_powers().get("room", -1) == hearts.back(), "final identity follows destruction order before contraction")
	var complete := true
	for room: int in hearts:
		if restored.pending_contraction() != room or not restored.apply_pending(positions):
			complete = false
			break
	_check(complete, "all real contractions applied in order")
	_check(restored.pending_contraction() == -1 and restored.to_dict()["pending_queue"].is_empty() and restored.destroyed_count() == hearts.size(), "queue drained without reviving heart")
	_check(restored.final_room() == hearts.back() and OrganicaState.from_dict(restored.to_dict()) != null, "final identity and resume preserved")
	_finish()
