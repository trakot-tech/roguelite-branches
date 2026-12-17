extends SceneTree
## Standalone candidate tests: not executed yet. No actual terrain, network or SaveStore.
const Queue := preload("res://docs/qa/candidates/organica_destruction_queue.gd")
const HEARTS := {1: &"a", 3: &"b", 5: &"c"}
const BASE := {1: 0, 3: 1, 5: 0}
var passed: int = 0
var failed: int = 0


func _initialize() -> void:
	_run.call_deferred()


func _check(condition: bool, label: String) -> void:
	if condition:
		passed += 1
	else:
		failed += 1
		push_error("FAIL: " + label)


func _death(state: Dictionary, room: int) -> Dictionary:
	return Queue.announced(state, room, HEARTS, BASE)


func _stage(state: Dictionary, variant: int) -> Dictionary:
	return Queue.stage(state, variant, HEARTS, BASE)


func _accept(state: Dictionary, receipt: Dictionary, scene: bool = true, save: bool = true) -> Dictionary:
	return Queue.accept(state, receipt, scene, save, HEARTS, BASE)


func _run() -> void:
	var start := Queue.empty_state()
	_check(Queue.valid(start, HEARTS, BASE), "empty valid")
	var a := _death(start, 1)
	var both := _death(a, 3)
	_check(not a.is_empty() and not both.is_empty(), "two deaths accepted")
	if a.is_empty() or both.is_empty():
		quit(1)
		return
	_check(start == Queue.empty_state(), "original unmodified")
	_check(both["queue"] == [1, 3], "FIFO")
	_check(Queue.pending_room(both) == 1, "first pending")
	_check(_death(both, 1).is_empty(), "duplicate rejected")
	_check(_death(both, 2).is_empty(), "non-heart rejected")
	_check(_stage(both, 0).is_empty(), "invalid variant rejected")
	_check(_stage(start, 1).is_empty(), "empty queue rejected")
	var proposal := _stage(both, 1)
	_check(not proposal.is_empty(), "proposal generated")
	if proposal.is_empty():
		quit(1)
		return
	_check(both["applied"].is_empty() and both["queue"] == [1, 3], "stage immutable")
	_check(_accept(both, proposal, false, true).is_empty(), "scene refusal")
	_check(_accept(both, proposal, true, false).is_empty(), "checkpoint refusal")
	_check(_accept(both, _stage(a, 1)).is_empty(), "stale proposal rejected")
	var first := _accept(both, proposal)
	_check(not first.is_empty(), "first commit")
	if first.is_empty():
		quit(1)
		return
	_check(first["queue"] == [3] and Queue.pending_room(first) == 3, "second remains")
	_check(_accept(first, proposal).is_empty(), "replay rejected")
	var forged := proposal.duplicate(true)
	forged["after"]["order"].append(5)
	forged["after"]["queue"].append(5)
	_check(_accept(both, forged).is_empty(), "valid but forged after-state rejected")
	# Variant serialization preserves int keys and StringNames, unlike a JSON-only roundtrip.
	var roundtrip: Variant = bytes_to_var(var_to_bytes(first))
	_check(roundtrip is Dictionary and roundtrip == first and Queue.valid(roundtrip, HEARTS, BASE), "Variant roundtrip")
	var second := _accept(first, _stage(first, 0))
	_check(not second.is_empty(), "second commit")
	if second.is_empty():
		quit(1)
		return
	_check(second["queue"].is_empty() and second["applied"].size() == 2, "queue drained")
	_check(Queue.destroyed_map(second, HEARTS) == {1: &"a", 3: &"b"}, "destroyed map")
	_check(Queue.last_destroyed(second, HEARTS) == -1, "not all hearts dead")
	var third := _death(second, 5)
	_check(not third.is_empty() and Queue.last_destroyed(third, HEARTS) == 5, "last death independent of contraction")
	var migrated := Queue.from_legacy([{"room": 1, "variant": 1}], 3,
		{1: &"a", 3: &"b"}, HEARTS, BASE)
	_check(migrated == first, "v1 pending migration")
	_check(Queue.from_legacy([], -1, {}, HEARTS, BASE) == start, "v1 empty migration")
	_check(Queue.from_legacy([], 1, {1: &"wrong"}, HEARTS, BASE).is_empty(), "v1 forged heart type")
	_check(Queue.from_legacy([{"room": 1, "variant": 1}], 1,
		{1: &"a"}, HEARTS, BASE).is_empty(), "v1 duplicate pending")
	var duplicate := both.duplicate(true)
	duplicate["order"].append(1)
	duplicate["queue"].append(1)
	_check(not Queue.valid(duplicate, HEARTS, BASE), "duplicate corruption")
	var wrong_order := both.duplicate(true)
	wrong_order["queue"].reverse()
	_check(not Queue.valid(wrong_order, HEARTS, BASE), "queue order corruption")
	var omitted := both.duplicate(true)
	omitted["queue"].pop_back()
	_check(not Queue.valid(omitted, HEARTS, BASE), "queue omission")
	var wrong_variant := first.duplicate(true)
	wrong_variant["applied"][0]["variant"] = 0
	_check(not Queue.valid(wrong_variant, HEARTS, BASE), "variant corruption")
	_check(not Queue.valid({"order": [1], "applied": [], "queue": ["1"]}, HEARTS, BASE), "non-int queue key")
	# Enumerate all death permutations, with a roundtrip between every successful contraction.
	var permutation_count: int = 0
	for count: int in range(3, 6):
		var hearts: Dictionary = {}
		var base: Dictionary = {}
		for room: int in range(count):
			hearts[room] = &"test"
			base[room] = room % 2
		for order: Array in _permutations(hearts.keys()):
			permutation_count += 1
			var state := Queue.empty_state()
			for room: int in order:
				state = Queue.announced(state, room, hearts, base)
				if state.is_empty():
					break
			var ok: bool = not state.is_empty()
			if ok:
				for room: int in order:
					var proposed := Queue.stage(state, 1 - int(base[room]), hearts, base)
					state = Queue.accept(state, proposed, true, true, hearts, base)
					if state.is_empty():
						ok = false
						break
					state = bytes_to_var(var_to_bytes(state))
					if not Queue.valid(state, hearts, base):
						ok = false
						break
			_check(ok and state.get("queue", [0]).is_empty() and state.get("order", []) == order
				and Queue.last_destroyed(state, hearts) == int(order.back()), "permutation " + str(order))
	_check(permutation_count == 150, "all 3-5 heart permutations")
	print("QA-ORG-01 core: passed=%d failed=%d permutations=%d" % [passed, failed, permutation_count])
	quit(0 if failed == 0 else 1)


func _permutations(values: Array) -> Array:
	if values.is_empty():
		return [[]]
	var result: Array = []
	for i: int in range(values.size()):
		var tail := values.duplicate()
		var head: Variant = tail.pop_at(i)
		for p: Array in _permutations(tail):
			result.append([head] + p)
	return result
