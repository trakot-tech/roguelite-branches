class_name BiomeRoomState
extends RefCounted
## État des visites de l'expédition, enregistré avec le prochain point d'entrée.
## Les occupants sont identifiés par leur poste initial, jamais par leur position au combat.

const FIELD: String = "puits_room_state"
const HEAL_SOLD: String = "heal_sold"
const RELIC_OFFER: String = "relic_offer"
const RELIC_SOLD: String = "relic_sold"
const ALTAR_TAKEN: String = "altar_taken"
const COOP_ALTAR_TAKEN: String = "coop_altar_taken"
const SHORTCUT_FIELD: String = "puits_shortcut_open"


const COOP_WALLET: String = "coop_biome_wallet"
const COOP_SHOPS: String = "coop_biome_shops"


static func coop_gold(run: Dictionary, slot: int) -> int:
	var wallet: Dictionary = run.get(COOP_WALLET, {})
	var balances: Dictionary = wallet.get("balances", {})
	return balances.get(slot, 0)


static func add_coop_gold(run: Dictionary, slot: int, amount: int) -> void:
	var wallet: Dictionary = run.get_or_add(COOP_WALLET, {})
	var balances: Dictionary = wallet.get_or_add("balances", {})
	balances[slot] = coop_gold(run, slot) + amount


static func coop_receipt(run: Dictionary, sector: String) -> Vector2i:
	var wallet: Dictionary = run.get(COOP_WALLET, {})
	var receipts: Dictionary = wallet.get("receipts", {})
	return receipts.get(_receipt_key(run, sector), Vector2i.ZERO)


static func credit_coop_clear(run: Dictionary, sector: String, total: int, host_only: bool = false) -> void:
	if coop_receipt(run, sector) != Vector2i.ZERO:
		return
	var wallet: Dictionary = run.get_or_add(COOP_WALLET, {})
	var receipts: Dictionary = wallet.get_or_add("receipts", {})
	var host_extra: bool = wallet.get("host_extra", true)
	var base: int = total >> 1
	var parts := Vector2i(base + int(host_extra), 0 if host_only else base + int(not host_extra))
	add_coop_gold(run, NetSync.HOST_SLOT, parts.x)
	if not host_only:
		add_coop_gold(run, NetSync.GUEST_SLOT, parts.y)
	receipts[_receipt_key(run, sector)] = parts
	wallet["host_extra"] = not host_extra


static func _receipt_key(run: Dictionary, sector: String) -> String:
	return "%d/%s" % [int(run.get("expedition", 0)), sector]


static func shop(run: Dictionary, slot: int, individual: bool, write: bool = false) -> Dictionary:
	if not individual:
		return edit(run, BiomeLayout.MERCHANT) if write else read(run, BiomeLayout.MERCHANT)
	if write:
		var shops: Dictionary = run.get_or_add(COOP_SHOPS, {})
		return shops.get_or_add(slot, {})
	var shops: Dictionary = run.get(COOP_SHOPS, {})
	return shops.get(slot, {})


static func valid_coop_economy(run: Dictionary) -> bool:
	var wallet: Variant = run.get(COOP_WALLET, {})
	var shops: Variant = run.get(COOP_SHOPS, {})
	if not wallet is Dictionary or not shops is Dictionary:
		return false
	var balances: Variant = wallet.get("balances", {})
	var receipts: Variant = wallet.get("receipts", {})
	if not balances is Dictionary or not receipts is Dictionary or not wallet.get("host_extra", true) is bool:
		return false
	for slot: Variant in balances:
		if slot not in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT] or not balances[slot] is int or balances[slot] < 0:
			return false
	for key: Variant in receipts:
		if not key is String or receipts[key] not in [Vector2i(3, 2), Vector2i(2, 3), Vector2i(3, 0), Vector2i(2, 0)]:
			return false
	for slot: Variant in shops:
		var stock: Variant = shops[slot]
		if slot not in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT] or not stock is Dictionary \
				or not stock.get(HEAL_SOLD, false) is bool or not _valid_shop_state(stock, BiomeLayout.MERCHANT):
			return false
	return true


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


static func altar_taken(state: Dictionary, slot: int) -> bool:
	var taken: Dictionary = state.get(COOP_ALTAR_TAKEN, {})
	return taken.get(slot, slot == NetSync.HOST_SLOT and state.get(ALTAR_TAKEN, false))


static func record_altar_take(state: Dictionary, slot: int) -> void:
	var taken: Dictionary = state.get_or_add(COOP_ALTAR_TAKEN, {})
	taken[slot] = true
	state.erase(ALTAR_TAKEN)


static func _invalid_altar_state(state: Dictionary, room: StringName) -> bool:
	if state.has(COOP_ALTAR_TAKEN):
		var per_slot: Variant = state.get(COOP_ALTAR_TAKEN, {})
		if room != BiomeLayout.ALTAR or not per_slot is Dictionary:
			return true
		for slot: Variant in per_slot:
			if slot not in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT] or not per_slot[slot] is bool:
				return true
	if not state.has(ALTAR_TAKEN):
		return false
	var taken: Variant = state[ALTAR_TAKEN]
	return room != BiomeLayout.ALTAR or not taken is bool \
		or (taken and not state.get("offers", []).is_empty())


static func _valid_offer(offer: Variant) -> bool:
	if not offer is Dictionary or not offer.get("pos", null) is Vector2 or not offer["pos"].is_finite():
		return false
	var slot: Variant = offer.get("slot", NetSync.HOST_SLOT)
	if not slot is int or slot not in [NetSync.HOST_SLOT, NetSync.GUEST_SLOT]:
		return false
	var id: Variant = offer.get("id", &"")
	if not (id is String or id is StringName):
		return false
	var kind: Variant = offer.get("kind", &"")
	if not (kind is String or kind is StringName):
		return false
	match StringName(kind):
		&"arme": return WeaponUpgrades.ALL.has(id)
		&"upgrade": return ProgressDefs.UPGRADES.has(id)
		&"bonus": return not RelicStats.definition(StringName(id)).is_empty()
		&"technique": return TechniqueDefs.ALL.has(id)
	return false
