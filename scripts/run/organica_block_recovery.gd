class_name OrganicaBlockRecovery
extends RefCounted
## Reprise Organica grand bloc (opt-in), indépendante du profil et de la reprise
## d'OrganicaState (métamorphoses, mémoire de carte, points de contraction).
## L'enveloppe et le seuil d'attente historiques restent lisibles. Seul l'hôte
## choisit des pieds sûrs après reconstruction de la salle ; les pieds stockés
## ne sont jamais une autorisation de téléportation.

const FIELD := "organica_block_position"
const VERSION: int = 1
const MAX_ROOMS: int = 18
const MAX_LOCAL_COMPONENT: float = 16384.0
const HOST_SLOT: int = 1
const GUEST_SLOT: int = 2
const NEEDS_OPTION := "Cette reprise du bloc Organica exige l’option --organica-bloc. La sauvegarde est conservée."
const INCOMPATIBLE := "Position de reprise du bloc Organica incompatible. La sauvegarde est conservée."


## Écrit dans le nouveau snapshot autoritaire seulement après validation complète.
## Chaque pied est relatif à sa propre salle ; ne jamais y mettre un point monde.
static func stamp(snap: Dictionary, enabled: bool, authoritative: bool, room_count: int, slots: Dictionary) -> bool:
	if not enabled or not authoritative or snap.has(FIELD):
		return false
	var seed: Variant = _organica_seed(snap, room_count)
	var checked := _validated_slots(snap, slots, room_count)
	if checked.is_empty() or not seed is int:
		return false
	snap[FIELD] = {"version": VERSION, "seed": seed, "rooms": room_count, "slots": checked}
	return true


## Hors option ou en cas de version inconnue, l'appelant doit laisser la reprise
## intacte. Une reprise sans l'extension garde le comportement historique.
static func inspect(snap: Dictionary, enabled: bool, room_count: int) -> Dictionary:
	if not snap.has(FIELD):
		return {"status": "legacy", "reason": "", "slots": {}}
	if not enabled:
		return {"status": "blocked", "reason": NEEDS_OPTION, "slots": {}}
	var data: Variant = snap[FIELD]
	if not data is Dictionary or data.size() != 4 or not (data.get("version") is int) or data["version"] != VERSION:
		return {"status": "blocked", "reason": INCOMPATIBLE, "slots": {}}
	var seed: Variant = _organica_seed(snap, room_count)
	if not seed is int or not data.get("seed") is int or data["seed"] != seed \
			or not data.get("rooms") is int or data["rooms"] != room_count:
		return {"status": "blocked", "reason": INCOMPATIBLE, "slots": {}}
	var slots := _validated_slots(snap, data.get("slots"), room_count)
	if slots.is_empty():
		return {"status": "blocked", "reason": INCOMPATIBLE, "slots": {}}
	return {"status": "ok", "reason": "", "slots": slots}


## L'appelant fait la vérification de sol / obstacles / ennemis ou trouve une
## autre position dans la même salle. Le callback reçoit les pieds LOCAUX
## et renvoie le placement MONDE sûr, jamais un repli vers le portail historique.
static func choose_safe(checked: Dictionary, slot: int, select: Callable) -> Vector2:
	if checked.get("status", "") != "ok" or not select.is_valid():
		return Vector2.INF
	var slots: Variant = checked.get("slots")
	if not slots is Dictionary:
		return Vector2.INF
	var marker: Variant = slots.get(slot)
	if not marker is Dictionary or not marker.get("room") is int or marker["room"] < 0 \
			or not marker.get("feet") is Vector2 or not (marker["feet"] as Vector2).is_finite():
		return Vector2.INF
	var result: Variant = select.call(marker["room"], marker["feet"])
	return result if result is Vector2 and result.is_finite() else Vector2.INF


static func _organica_seed(snap: Dictionary, room_count: int) -> Variant:
	var run: Variant = snap.get("run")
	if not run is Dictionary:
		return null
	var organica: Variant = run.get("organica")
	if not organica is Dictionary:
		return null
	var plan: Variant = organica.get("plan")
	if not plan is Dictionary:
		return null
	var rooms: Variant = plan.get("rooms")
	return organica.get("seed") if rooms is Array and rooms.size() == room_count else null


static func _validated_slots(snap: Dictionary, slots: Variant, room_count: int) -> Dictionary:
	if room_count < 1 or room_count > MAX_ROOMS or not slots is Dictionary or slots.is_empty() or slots.size() > 2:
		return {}
	var mode: Variant = snap.get("mode", "")
	var hero_states: Variant = snap.get("heroes")
	if mode not in ["solo", "host"] or not hero_states is Dictionary:
		return {}
	if not slots.has(HOST_SLOT) or not hero_states.get(HOST_SLOT) is Dictionary:
		return {}
	if mode == "solo" and (slots.has(GUEST_SLOT) or hero_states.has(GUEST_SLOT)):
		return {}
	# Un hôte sans invité n'écrit que la place 1. Un invité réservé et déjà
	# présent dans le snapshot doit garder sa place et son propre repère.
	if slots.has(GUEST_SLOT) != hero_states.has(GUEST_SLOT):
		return {}
	if hero_states.has(GUEST_SLOT) and not hero_states[GUEST_SLOT] is Dictionary:
		return {}
	var result := {}
	for slot: Variant in slots:
		if not slot is int or slot not in [HOST_SLOT, GUEST_SLOT]:
			return {}
		var marker: Variant = slots[slot]
		if not marker is Dictionary or marker.size() != 2:
			return {}
		var room: Variant = marker.get("room")
		var feet: Variant = marker.get("feet")
		if not room is int or room < 0 or room >= room_count:
			return {}
		if not feet is Vector2 or not feet.is_finite() or absf(feet.x) > MAX_LOCAL_COMPONENT or absf(feet.y) > MAX_LOCAL_COMPONENT:
			return {}
		result[slot] = {"room": room, "feet": feet}
	return result
