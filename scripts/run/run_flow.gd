class_name RunFlow
extends RefCounted
## Cycle d'une expédition. L'appelant valide les destinations avec WorldGraph.

enum State {
	REFUGE,
	PREPARATION,
	EXPLORATION,
	BOSS,
	RECOMPENSE,
	CHOIX_DESTINATION,
	FIN_CONTENU,
	VICTOIRE_FINALE,
	MORT,
	HAUTCREUX_FRANCHI,
}

const VERSION: int = 1

var state: State:
	get:
		return _state

var _state: State = State.REFUGE
var _boss_id: StringName = &""
var _encounter_id: StringName = &""
var _credited: Array[StringName] = []


func prepare() -> bool:
	return _advance(State.REFUGE, State.PREPARATION)


func explore() -> bool:
	if _state == State.PREPARATION:
		return _advance(State.PREPARATION, State.EXPLORATION)
	return _advance(State.CHOIX_DESTINATION, State.EXPLORATION)


func enter_boss(boss_id: StringName, encounter_id: StringName) -> bool:
	if _state != State.EXPLORATION or boss_id == &"" or encounter_id == &"" or encounter_id in _credited:
		return false
	_boss_id = boss_id
	_encounter_id = encounter_id
	_state = State.BOSS
	return true


func defeat_boss(encounter_id: StringName, extended: bool = false) -> bool:
	if _state != State.BOSS or encounter_id != _encounter_id:
		return false
	_state = State.RECOMPENSE
	if _boss_id == WorldGraph.FINAL_ID:
		_state = State.HAUTCREUX_FRANCHI if extended else State.VICTOIRE_FINALE
	return true


## Rend true une seule fois pour la rencontre gagnée. L'appelant applique le butin.
func credit_reward(encounter_id: StringName) -> bool:
	if _state not in [State.RECOMPENSE, State.VICTOIRE_FINALE, State.HAUTCREUX_FRANCHI]:
		return false
	if encounter_id != _encounter_id or encounter_id in _credited:
		return false
	_credited.append(encounter_id)
	return true


func choose_destination() -> bool:
	return _leave_reward(State.CHOIX_DESTINATION)


func finish_content() -> bool:
	return _leave_reward(State.FIN_CONTENU)


func die() -> bool:
	if _state != State.EXPLORATION and _state != State.BOSS:
		return false
	_clear_encounter()
	_state = State.MORT
	return true


func return_to_refuge() -> bool:
	if _state not in [State.MORT, State.FIN_CONTENU, State.VICTOIRE_FINALE]:
		return false
	_clear_encounter()
	_credited.clear()
	_state = State.REFUGE
	return true


func to_dict() -> Dictionary:
	var credited: Array[String] = []
	for id: StringName in _credited:
		credited.append(String(id))
	return {
		"version": VERSION,
		"state": String(State.keys()[_state]),
		"boss_id": String(_boss_id),
		"encounter_id": String(_encounter_id),
		"credited_encounters": credited,
	}


## Une donnée absente, incompatible ou incohérente ramène à un refuge neuf.
static func from_dict(data: Variant) -> RunFlow:
	var flow: RunFlow = RunFlow.new()
	if not data is Dictionary:
		return flow
	var version: Variant = data.get("version", 0)
	if (not version is int and not version is float) or version != VERSION:
		return flow
	var label: Variant = data.get("state", "")
	if not label is String or not State.has(label):
		return flow
	var restored_state: State = int(State[label]) as State
	var boss: Variant = data.get("boss_id", "")
	var encounter: Variant = data.get("encounter_id", "")
	var raw_credited: Variant = data.get("credited_encounters", [])
	if not boss is String or not encounter is String or not raw_credited is Array:
		return flow
	var credited: Array[StringName] = []
	for raw_id: Variant in raw_credited:
		if not raw_id is String or raw_id.is_empty() or StringName(raw_id) in credited:
			return flow
		credited.append(StringName(raw_id))
	var has_encounter: bool = restored_state in [State.BOSS, State.RECOMPENSE, State.VICTOIRE_FINALE, State.HAUTCREUX_FRANCHI]
	if has_encounter:
		if boss.is_empty() or encounter.is_empty():
			return flow
		if restored_state == State.BOSS and StringName(encounter) in credited:
			return flow
		if restored_state == State.RECOMPENSE and boss == String(WorldGraph.FINAL_ID):
			return flow
		if restored_state in [State.VICTOIRE_FINALE, State.HAUTCREUX_FRANCHI] and boss != String(WorldGraph.FINAL_ID):
			return flow
	elif not boss.is_empty() or not encounter.is_empty():
		return flow
	if restored_state in [State.REFUGE, State.PREPARATION] and not credited.is_empty():
		return flow
	if restored_state in [State.CHOIX_DESTINATION, State.FIN_CONTENU] and credited.is_empty():
		return flow
	flow._state = restored_state
	flow._boss_id = StringName(boss)
	flow._encounter_id = StringName(encounter)
	flow._credited = credited
	return flow


func _advance(from: State, to: State) -> bool:
	if _state != from:
		return false
	_state = to
	return true


func _leave_reward(to: State) -> bool:
	if _state != State.RECOMPENSE or _encounter_id not in _credited:
		return false
	_clear_encounter()
	_state = to
	return true


func _clear_encounter() -> void:
	_boss_id = &""
	_encounter_id = &""
