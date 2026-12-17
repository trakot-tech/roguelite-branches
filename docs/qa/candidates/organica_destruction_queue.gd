extends RefCounted
## QA-ORG-01: isolated candidate, not wired to OrganicaState or Terrain.
## All inputs are authoritative host data. This module has no scene, save or RPC side effects.
## A transaction is a proposal, NOT permission to change the terrain.

static func empty_state() -> Dictionary:
	return {"order": [], "applied": [], "queue": []}


static func _valid_context(hearts: Dictionary, base_variants: Dictionary) -> bool:
	if hearts.is_empty() or hearts.size() != base_variants.size():
		return false
	for room: Variant in hearts:
		if not room is int or room < 0:
			return false
		var kind: Variant = hearts[room]
		if not (kind is StringName or kind is String) or String(kind).is_empty():
			return false
		var base: Variant = base_variants.get(room, null)
		if not base is int or (base != 0 and base != 1):
			return false
	return true


static func valid(state: Dictionary, hearts: Dictionary, base_variants: Dictionary) -> bool:
	if not _valid_context(hearts, base_variants) or state.size() != 3:
		return false
	var order: Variant = state.get("order")
	var applied: Variant = state.get("applied")
	var queue: Variant = state.get("queue")
	if not order is Array or not applied is Array or not queue is Array:
		return false
	if order.size() > hearts.size() or order.size() != applied.size() + queue.size():
		return false
	var seen: Dictionary = {}
	for room: Variant in order:
		if not room is int or not hearts.has(room) or seen.has(room):
			return false
		seen[room] = true
	for i: int in range(applied.size()):
		var receipt: Variant = applied[i]
		if not receipt is Dictionary or receipt.size() != 2:
			return false
		var room: Variant = receipt.get("room")
		var variant: Variant = receipt.get("variant")
		if not room is int or room != order[i] or not variant is int:
			return false
		var alternate: int = 1 - int(base_variants[room])
		if variant != alternate and variant != 2 + alternate:
			return false
	for i: int in range(queue.size()):
		if not queue[i] is int or queue[i] != order[applied.size() + i]:
			return false
	return true


## Return a fresh snapshot; empty dictionary means rejected, including a duplicate death.
static func announced(state: Dictionary, room: int, hearts: Dictionary, base_variants: Dictionary) -> Dictionary:
	if not valid(state, hearts, base_variants) or not hearts.has(room) or state["order"].has(room):
		return {}
	var next: Dictionary = state.duplicate(true)
	next["order"].append(room)
	next["queue"].append(room)
	return next


static func pending_room(state: Dictionary) -> int:
	var queue: Array = state["queue"]
	return -1 if queue.is_empty() else int(queue.front())


## Construct a candidate for the actual variant chosen by Terrain. Do not mutate current state.
## Caller must validate BOTH occupants, geometry, gate identity and positions separately.
static func stage(state: Dictionary, variant: int, hearts: Dictionary, base_variants: Dictionary) -> Dictionary:
	if not valid(state, hearts, base_variants) or state["queue"].is_empty():
		return {}
	var next: Dictionary = state.duplicate(true)
	var room: int = next["queue"].pop_front()
	next["applied"].append({"room": room, "variant": variant})
	if not valid(next, hearts, base_variants):
		return {}
	return {"before": state.duplicate(true), "after": next}


## Return accepted snapshot only if the caller confirmed the scene and checkpoint.
## An old receipt cannot overwrite an accepted destruction or a committed contraction.
## The caller must additionally guard its own geometry/position revision and save transaction.
static func accept(state: Dictionary, proposal: Dictionary, scene_ok: bool, checkpoint_ok: bool,
		hearts: Dictionary, base_variants: Dictionary) -> Dictionary:
	if not scene_ok or not checkpoint_ok or proposal.size() != 2:
		return {}
	var before: Variant = proposal.get("before")
	var after: Variant = proposal.get("after")
	if not before is Dictionary or not after is Dictionary or before != state:
		return {}
	if not valid(state, hearts, base_variants) or not valid(after, hearts, base_variants):
		return {}
	var receipts: Array = after["applied"]
	if receipts.size() != state["applied"].size() + 1:
		return {}
	var last: Dictionary = receipts.back()
	var expected := stage(state, int(last["variant"]), hearts, base_variants)
	if expected.is_empty() or expected["after"] != after:
		return {}
	return after.duplicate(true)


## Reconstruct the destroyed map from the original plan; never trust a saved heart type.
static func destroyed_map(state: Dictionary, hearts: Dictionary) -> Dictionary:
	var destroyed: Dictionary = {}
	for room: int in state["order"]:
		destroyed[room] = hearts[room]
	return destroyed


## Last destroyed room is known independently of contraction order.
## This does NOT determine when the boss can be spawned.
static func last_destroyed(state: Dictionary, hearts: Dictionary) -> int:
	var order: Array = state["order"]
	if hearts.is_empty() or order.size() != hearts.size():
		return -1
	return int(order.back())


## Convert the queue subset of an ALREADY fully validated v1 save.
## Do not substitute this for OrganicaState.from_dict / SaveStore validation.
static func from_legacy(applied: Array, waiting: int, saved_destroyed: Dictionary,
		hearts: Dictionary, base_variants: Dictionary) -> Dictionary:
	var state := empty_state()
	state["applied"] = applied.duplicate(true)
	for receipt: Variant in applied:
		if not receipt is Dictionary or not receipt.get("room") is int:
			return {}
		state["order"].append(receipt["room"])
	if waiting != -1:
		state["order"].append(waiting)
		state["queue"].append(waiting)
	if not valid(state, hearts, base_variants) or destroyed_map(state, hearts) != saved_destroyed:
		return {}
	return state
