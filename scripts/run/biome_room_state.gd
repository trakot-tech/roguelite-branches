class_name BiomeRoomState
extends RefCounted
## État des visites de l'expédition, enregistré avec le prochain point d'entrée.
## Les occupants sont identifiés par leur poste initial, jamais par leur position au combat.

const FIELD: String = "puits_room_state"
const HEAL_SOLD: String = "heal_sold"
const RELIC_OFFER: String = "relic_offer"
const RELIC_SOLD: String = "relic_sold"
const ALTAR_TAKEN: String = "altar_taken"
const SHORTCUT_FIELD: String = "puits_shortcut_open"


## La première arrivée par les portes suffit à découvrir chaque borne.
static func discovered_stations(run: Dictionary) -> Array[StringName]:
	var stations: Array[StringName] = []
	var candidates: Array[StringName] = []
	match StringName(run.get("biome", "")):
		BiomeLayout.PUITS: candidates.assign([BiomeLayout.ENTRY, BiomeLayout.RESERVE])
		BiomeLayout.FORET: candidates.assign([BiomeLayout.FORET_ENTRY, BiomeLayout.FORET_GLADE])
	var visited: Dictionary = run.get("rooms_visited", {})
	for room: StringName in candidates:
		if visited.get(String(room), false) == true:
			stations.append(room)
	return stations


static func read(run: Dictionary, room: StringName) -> Dictionary:
	var rooms: Dictionary = run.get(FIELD, {})
	return rooms.get(String(room), {})


static func edit(run: Dictionary, room: StringName) -> Dictionary:
	var rooms: Dictionary = run.get_or_add(FIELD, {})
	return rooms.get_or_add(String(room), {})


static func secret_open(run: Dictionary) -> bool:
	return BiomeLayout.SECRET_WALL in read(run, BiomeLayout.CACHOT).get("broken", [])


static func defeated(state: Dictionary, post: Vector2) -> bool:
	return (state.get("defeated", {}) as Dictionary).has(post)


static func record_defeat(state: Dictionary, post: Vector2) -> void:
	var posts: Dictionary = state.get_or_add("defeated", {})
	posts[post] = true


static func valid(run: Dictionary, rooms: Dictionary) -> bool:
	if not run.get(SHORTCUT_FIELD, false) is bool or not run.get(FIELD, {}) is Dictionary:
		return false
	var states: Dictionary = run.get(FIELD, {})
	for room: Variant in states:
		if not room is String or not rooms.has(StringName(room)) or not states[room] is Dictionary:
			return false
		var state: Dictionary = states[room]
		if not state.get("cleared", false) is bool or not state.get("chest_taken", false) is bool \
				or not state.get("defeated", {}) is Dictionary or not state.get("offers", []) is Array \
				or not state.get("broken", []) is Array \
				or not state.get("altar", Vector2.INF) is Vector2:
			return false
		for post: Variant in state.get("defeated", {}):
			if not post is Vector2 or not post.is_finite():
				return false
		if state.has("altar") and not state["altar"].is_finite():
			return false
		for rect: Variant in state.get("broken", []):
			if not rect is Rect2 or not rect.is_finite():
				return false
		if state.has(HEAL_SOLD) and (StringName(room) != BiomeLayout.MERCHANT or not state[HEAL_SOLD] is bool):
			return false
		if not _valid_shop_state(state, StringName(room)):
			return false
		if _invalid_altar_state(state, StringName(room)):
			return false
		for offer: Variant in state.get("offers", []):
			if not _valid_offer(offer):
				return false
	if states.has(String(BiomeLayout.SECRET)) and not secret_open(run):
		return false
	return true


## Les anciennes reprises V6 peuvent ne contenir que le stock de soins.
static func _valid_shop_state(state: Dictionary, room: StringName) -> bool:
	if not state.has(RELIC_OFFER):
		return not state.has(RELIC_SOLD)
	var offer: Variant = state[RELIC_OFFER]
	return room == BiomeLayout.MERCHANT and offer is String \
		and is_shop_relic(RelicStats.definition(StringName(offer))) \
		and state.get(RELIC_SOLD, false) is bool


static func is_shop_relic(def: Dictionary) -> bool:
	return not def.is_empty() and not def.has("boss_id") and def["hero"] == &""


static func _invalid_altar_state(state: Dictionary, room: StringName) -> bool:
	if not state.has(ALTAR_TAKEN):
		return false
	var taken: Variant = state[ALTAR_TAKEN]
	return room != BiomeLayout.ALTAR or not taken is bool \
		or (taken and not state.get("offers", []).is_empty())


static func _valid_offer(offer: Variant) -> bool:
	if not offer is Dictionary or not offer.get("pos") is Vector2 or not offer["pos"].is_finite():
		return false
	var id: Variant = offer.get("id")
	if not (id is String or id is StringName):
		return false
	var kind: Variant = offer.get("kind")
	if not (kind is String or kind is StringName):
		return false
	match StringName(kind):
		&"arme": return WeaponUpgrades.ALL.has(id)
		&"upgrade": return ProgressDefs.UPGRADES.has(id)
		&"bonus": return not RelicStats.definition(StringName(id)).is_empty()
		&"technique": return TechniqueDefs.ALL.has(id)
	return false
