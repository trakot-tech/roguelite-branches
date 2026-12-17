class_name OrganicaState
extends RefCounted
## Reprise autonome. L'hôte fournit les appuis et les observations de chaque place.
## Les indices de salle et de lien restent stables pour toute l'expédition.

const VERSION: int = 2
const LEGACY_VERSION: int = 1
const FILE: String = "organica.sav"
const MAP_HOST_SLOT: int = 0
const MAP_GUEST_SLOT: int = 1
const SLOTS: int = 2

var _seed: int
var _terrain := OrganicaTerrain.new()
# Un reçu par cœur, dans l'ordre des contractions. La salle identifie le reçu
# dans cette expédition et la variante fixe le terrain à reconstruire.
var _applied: Array[Dictionary] = []
var _positions: Dictionary = {}
var _memory: Dictionary = {}
# Jeton local monotone : invalide un ancien reçu après rollback/rejeu.
var _contraction_serial: int = 0
## Monstres de l'expédition (lot 8). Absent des anciennes sauvegardes : liste vide.
var bestiary := OrganicaBestiary.new()
## Monstres actuellement présents en jeu : numéro -> WeakRef du nœud. Jamais sauvegardé.
## Empêche d'avoir deux fois le même monstre si une salle est chargée deux fois (BUG-08).
var live: Dictionary = {}
## Blessures des cœurs encore debout : salle -> part de vie perdue, en millièmes (1 à 999).
## [D] 10/12 (Conseil) : un cœur quitté garde ses blessures ; s'il a été frappé pendant la visite, il en guérit la moitié.
var _heart_wounds: Dictionary = {}


static func begin(run_seed: int) -> OrganicaState:
	var result := OrganicaState.new()
	result._seed = run_seed
	if not result._terrain.build(run_seed):
		return null
	var entry: int = result._terrain.state["plan"]["entry"]
	if not result.set_safe_position(0, entry, OrganicaTerrain.ENTRY_FEET):
		return null
	result.bestiary = populate(run_seed)
	if result.bestiary == null:
		return null
	return result


## Les monstres de chaque salle, tirés une fois pour toute l'expédition. Le tirage part
## du plan d'origine de la graine (avant toute destruction de cœur) : il donne toujours
## le même résultat, ce qui permet aussi de repeupler une ancienne sauvegarde.
static func populate(run_seed: int) -> OrganicaBestiary:
	var layout: Dictionary = OrganicaLayout.generate(run_seed)
	var population: Array = OrganicaPopulation.plan(run_seed, layout["rooms"], layout["entry"])
	var book := OrganicaBestiary.new()
	for room_id: int in range(population.size()):
		for kind: StringName in population[room_id]:
			if book.spawn(kind, room_id) < 0:
				return null
	return book


## Graine de l'expédition (pour vérifier qu'une reprise appartient bien à cette partie).
func run_seed() -> int:
	return _seed


## Cœur encore debout dans cette salle (son type), ou vide s'il n'y en a pas ou s'il est détruit.
func standing_heart(room_id: int) -> StringName:
	var rooms: Array = _terrain.state["plan"]["rooms"]
	if not _valid_index(room_id, rooms.size()) or _terrain.state["destroyed"].has(room_id):
		return &""
	return rooms[room_id].get("heart", &"")


## Salle dont le cœur est détruit mais dont la contraction n'est pas encore faite (-1 sinon).
func pending_contraction() -> int:
	return _terrain.pending_room


## Fait la contraction annoncée, sans écrire de fichier : la partie la garde dans son point
## de reprise (H-18). Mêmes contrôles que commit_contraction ; rien ne change si elle échoue.
func apply_pending(positions: Dictionary) -> bool:
	var checked := _checked_positions(positions)
	if checked.is_empty() or _terrain.pending_room == -1:
		return false
	var waiting := _terrain.pending_room
	if not _terrain.apply_contraction(checked.values()):
		return false
	_positions = checked
	_applied.append({"room": waiting, "variant": int(room_definition(waiting)["room_terrain"]["passage"])})
	_contraction_serial += 1
	return true


## Ancre d'arrivée validée par l'hôte. Ce n'est pas la position physique du héros en mouvement.
func safe_position(slot: int) -> Dictionary:
	return (_positions.get(slot, {}) as Dictionary).duplicate()


func forget_guest_position() -> void:
	_positions.erase(MAP_GUEST_SLOT)


## Ne jamais modifier, derrière un héros resté dans une autre salle, son terrain ni ses portes.
## Les places absentes restent dans _positions : une coupure ne les libère pas.
## Le retour non vide est un reçu PROVISOIRE : à annuler si la scène cible refuse le chargement.
func stage_duo_contraction(moves: Dictionary) -> Dictionary:
	if moves.is_empty() or pending_contraction() < 0:
		return {}
	var affected: Array[int] = [pending_contraction()]
	var plan: Dictionary = _terrain.state["plan"]
	for link: Dictionary in plan["links"]:
		if link["kind"] == &"valve":
			affected.append(int(link["from"]))
			affected.append(int(link["to"]))
			break
	var projected := _positions.duplicate(true)
	for slot: int in _positions:
		if not moves.has(slot) and int(_positions[slot]["room"]) in affected:
			return {}
	projected.merge(moves, true)
	var receipt := _contraction_receipt()
	if not apply_pending(projected):
		return {}
	receipt["serial"] = _contraction_serial
	return receipt


## Un passage refusé ne valide ni le reçu ni la mutation. Le cœur reste détruit et en attente.
func rollback_duo_contraction(receipt: Dictionary) -> void:
	if receipt.is_empty() or int(receipt.get("serial", -1)) != _contraction_serial:
		return
	if _applied.size() != int(receipt["count"]) + 1:
		return
	if int((_applied.back() as Dictionary)["room"]) != int(receipt["pending"]):
		return
	_applied.pop_back()
	_positions = receipt["positions"]
	_terrain.rollback_contraction(receipt["terrain"], int(receipt["pending"]))
	_contraction_serial += 1
	# Une visite dans la géométrie provisoire ne doit pas dévoiler une salle.
	# Conserver toutefois les morts réellement constatées dans les salles déjà connues.
	var observed := _memory
	_memory = receipt["memory"]
	for slot: int in _memory:
		var old_rooms: Dictionary = _memory[slot]["rooms"]
		var new_rooms: Dictionary = (observed.get(slot, {}) as Dictionary).get("rooms", {})
		for room: int in old_rooms:
			var spot: Dictionary = new_rooms.get(room, {})
			if spot.get("destroyed", false) and _terrain.state["destroyed"].has(room):
				old_rooms[room]["destroyed"] = true
				old_rooms[room]["death_revision"] = maxi(int(old_rooms[room]["death_revision"]),
					int(spot.get("death_revision", 0)))


func _contraction_receipt() -> Dictionary:
	return {"terrain": _terrain.state, "pending": pending_contraction(),
		"positions": _positions.duplicate(true), "count": _applied.size(),
		"memory": _memory.duplicate(true)}


## Salle d'entrée de l'expédition.
func entry_room() -> int:
	return int(_terrain.state["plan"]["entry"])


## Identifiants des monstres d'une salle, dans l'ordre d'apparition.
func monsters_in(room_id: int) -> Array[int]:
	var found: Array[int] = []
	for id: int in bestiary.ids():
		if bestiary.room(id) == room_id:
			found.append(id)
	found.sort()
	return found


## Identité de géométrie par visite ; aucune donnée de combat ou de profil.
func room_pin(room_id: int) -> Dictionary:
	var pin := {"seed": _seed, "reverse": _applied.size() % 2 == 1}
	if room_id >= 0:
		pin["variant"] = room_definition(room_id)["room_terrain"]["passage"]
	return pin


func room_definition(room_id: int) -> Dictionary:
	var rooms: Array = _terrain.state.get("rooms", [])
	if not _valid_index(room_id, rooms.size()):
		return {}
	return rooms[room_id]


func set_safe_position(slot: int, room_id: int, feet: Vector2) -> bool:
	if not _valid_index(slot, SLOTS) or not feet.is_finite():
		return false
	if not _safe_feet(room_id, feet):
		return false
	_positions[slot] = {"room": room_id, "feet": feet}
	return true


func announce_contraction(room_id: int) -> String:
	var text: String = _terrain.announce_contraction(room_id)
	if not text.is_empty():
		# L'hostilité vient peut-être de monter : les monstres atteignent le stade mérité.
		bestiary.refresh(hostility())
	return text


## Garde la blessure d'un cœur encore debout quand on quitte sa salle. [D] 10/12 (Conseil) : il en
## guérit la moitié seulement s'il a été frappé pendant cette visite (hp plus bas qu'à l'entrée) ;
## une visite sans coup ne change rien.
func set_heart_wound(room_id: int, hp: int, max_hp: int) -> void:
	if standing_heart(room_id) == &"" or max_hp <= 0 or hp >= heart_hp(room_id, max_hp):
		return
	var lost: int = clampi(roundi(float(max_hp - hp) * OrganicaBestiary.WOUND_SCALE / max_hp), 0,
		OrganicaBestiary.WOUND_SCALE - 1) / 2
	if lost == 0:
		_heart_wounds.erase(room_id)
	else:
		_heart_wounds[room_id] = lost


## PV d'un cœur qui revient en jeu, d'après sa blessure gardée (au moins 1).
func heart_hp(room_id: int, max_hp: int) -> int:
	var lost: int = int(_heart_wounds.get(room_id, 0)) if standing_heart(room_id) != &"" else 0
	return maxi(1, max_hp - roundi(float(max_hp) * lost / OrganicaBestiary.WOUND_SCALE))


## Nombre de cœurs du plan (3 à 5), détruits ou non.
func heart_total() -> int:
	var total: int = 0
	for room: Dictionary in _terrain.state["plan"]["rooms"]:
		if room.get("heart", &"") != &"":
			total += 1
	return total


## Un cœur compte comme détruit dès l'annonce, avant même la contraction.
func destroyed_count() -> int:
	var destroyed: Dictionary = _terrain.state["destroyed"]
	return destroyed.size()


## Conséquences durables des cœurs déjà détruits, sans doublon, dans l'ordre
## des destructions. Un cœur mutant apporte celles de ses 2 propriétés.
func active_consequences() -> Array[StringName]:
	var rooms: Array[int] = []
	for receipt: Dictionary in _applied:
		rooms.append(int(receipt.get("room", -1)))
	rooms.append_array(_terrain.pending_rooms())
	var destroyed: Dictionary = _terrain.state["destroyed"]
	var result: Array[StringName] = []
	for room_id: int in rooms:
		var heart: StringName = destroyed.get(room_id, &"")
		var kinds: Array[StringName] = []
		if heart == &"mutant":
			kinds = OrganicaHeart.mutant_traits(_seed)
		elif OrganicaHeart.FACTS.has(heart):
			kinds.append(heart)
		for kind: StringName in kinds:
			var effect: StringName = OrganicaHeart.FACTS[kind]["consequence"]
			if not result.has(effect):
				result.append(effect)
	return result


func hostility() -> StringName:
	return OrganicaHostility.level(heart_total(), destroyed_count())


## Salle du dernier cœur détruit quand il n'en reste plus : le combat final s'y ouvre.
## -1 tant qu'un cœur reste debout.
func final_room() -> int:
	if heart_total() == 0 or destroyed_count() < heart_total():
		return -1
	var waiting := _terrain.pending_rooms()
	if not waiting.is_empty():
		return int(waiting.back())
	if _applied.is_empty():
		return -1
	var last: Dictionary = _applied.back()
	return int(last.get("room", -1))


## Pouvoirs du Cœur primordial (récit H-11) : le dernier cœur détruit domine, les autres
## sont hérités dans l'ordre de destruction, sans doublon. Vide tant qu'un cœur reste debout.
## Un cœur mutant apporte ses 2 propriétés empruntées.
func primordial_powers() -> Dictionary:
	var room: int = final_room()
	if room == -1:
		return {}
	var order: Array[int] = []
	for receipt: Dictionary in _applied:
		order.append(int(receipt.get("room", -1)))
	order.append_array(_terrain.pending_rooms())
	var dominant: Array[StringName] = _heart_powers(room)
	var inherited: Array[StringName] = []
	for room_id: int in order:
		if room_id == room:
			continue
		for power: StringName in _heart_powers(room_id):
			if not dominant.has(power) and not inherited.has(power):
				inherited.append(power)
	return {"room": room, "dominant": dominant, "inherited": inherited}


func _heart_powers(room_id: int) -> Array[StringName]:
	var heart: StringName = _terrain.state["destroyed"].get(room_id, &"")
	var powers: Array[StringName] = []
	if heart == &"mutant":
		powers = OrganicaHeart.mutant_traits(_seed)
	elif OrganicaHeart.MUTANT_POOL.has(heart):
		powers.append(heart)
	return powers


## Écrit le reçu, le cœur, les liens, le terrain et les appuis dans le même seuil.
## Sur le Web, attendre la confirmation de web_recovery_status avant d’annoncer la reprise.
## Sur échec d'écriture, l'annonce reste en attente et la tentative est rejouable.
func commit_contraction(dir: String, positions: Dictionary) -> bool:
	var checked := _checked_positions(positions)
	if checked.is_empty():
		return false
	for slot: int in _positions:
		if not checked.has(slot):
			return false
	var receipt := _contraction_receipt()
	if not apply_pending(checked):
		return false
	receipt["serial"] = _contraction_serial
	if save(dir):
		return true
	rollback_duo_contraction(receipt)
	return false


## Une visite mémorise la salle. Fournir seulement les indices des seuils
## effectivement vus, y compris le côté fermé d'une valve s'il est visible.
func observe(slot: int, room_id: int, visible_links: Array[int] = []) -> bool:
	var plan: Dictionary = _terrain.state["plan"]
	if not _valid_index(slot, SLOTS) or not _valid_index(room_id, plan["rooms"].size()):
		return false
	var links: Array = plan["links"]
	if visible_links.size() > links.size():
		return false
	for link_id: int in visible_links:
		if not _valid_index(link_id, links.size()) or not _incident(links[link_id], room_id):
			return false
	var memory := _slot_memory(slot)
	var old_room: Dictionary = memory["rooms"].get(room_id, {})
	var destroyed: Dictionary = _terrain.state["destroyed"]
	memory["rooms"][room_id] = {
		"revision": _applied.size(), "death_revision": destroyed.size(),
		"destroyed": destroyed.has(room_id),
		"marked": old_room.get("marked", false),
	}
	for link_id: int in visible_links:
		memory["links"][link_id] = _applied.size()
	_memory[slot] = memory
	return true


## Copie limitée à cette place, utile pour détecter une observation idempotente.
func observed_memory(slot: int) -> Dictionary:
	return _slot_memory(slot).duplicate(true)


## Voir un cœur mourir n'est pas une nouvelle visite de toutes les portes.
func observe_heart_destruction(slot: int, room_id: int) -> void:
	var destroyed: Dictionary = _terrain.state["destroyed"]
	if not destroyed.has(room_id):
		return
	var room: Dictionary = _slot_memory(slot)["rooms"].get(room_id, {})
	if not room.is_empty():
		room["destroyed"] = true
		room["revision"] = _applied.size()
		room["death_revision"] = destroyed.size()


func forget_chart(slot: int) -> void:
	_memory.erase(slot)


func mark_room(slot: int, room_id: int, marked: bool) -> bool:
	var rooms: Dictionary = _slot_memory(slot)["rooms"]
	if not rooms.has(room_id):
		return false
	rooms[room_id]["marked"] = marked
	return true


## Projection pour une place. Une observation de seuil n'affiche aucun voisin
## tant que sa salle n'a pas été vue par cette même place.
func chart(slot: int, current: int = -1) -> Dictionary:
	var memory := _slot_memory(slot)
	var rooms: Dictionary = {}
	var initial := OrganicaLayout.generate(_seed)
	for room_id: int in memory["rooms"]:
		var seen: Dictionary = memory["rooms"][room_id]
		var variant_id := OrganicaTerrain.base_variant(_seed, room_id)
		for index: int in range(seen["revision"]):
			if _applied[index]["room"] == room_id:
				variant_id = _applied[index]["variant"]
				break
		rooms[room_id] = {
			"heart": initial["rooms"][room_id]["heart"], "destroyed": seen["destroyed"],
			"variant": variant_id, "marked": seen["marked"],
		}
	var connections: Array[Dictionary] = []
	for link_id: int in memory["links"]:
		var link: Dictionary = initial["links"][link_id]
		if not rooms.has(link["from"]) or not rooms.has(link["to"]):
			continue
		var revision: int = memory["links"][link_id]
		var valve: bool = link["kind"] == &"valve"
		var reversed := valve and revision % 2 == 1
		connections.append({
			"from": link["to"] if reversed else link["from"],
			"to": link["from"] if reversed else link["to"],
			"valve": valve, "uncertain": valve and revision < _applied.size(),
		})
	return {"rooms": rooms, "connections": connections, "current": current if rooms.has(current) else -1}


func to_dict() -> Dictionary:
	var rooms: Array[int] = []
	for room: Dictionary in _terrain.state["rooms"]:
		rooms.append(room["room_terrain"]["passage"])
	return {
		"version": VERSION, "seed": _seed, "plan": _terrain.state["plan"].duplicate(true),
		"variants": rooms, "destroyed": _terrain.state["destroyed"].duplicate(),
		"applied": _applied.duplicate(true), "pending": _terrain.pending_room,
		"pending_queue": _terrain.pending_rooms(),
		"positions": _positions.duplicate(true), "memory": _memory.duplicate(true),
		"monsters": bestiary.to_dict(), "heart_wounds": _standing_wounds(),
	}


func _standing_wounds() -> Dictionary:
	var kept: Dictionary = {}
	for room_id: int in _heart_wounds:
		if standing_heart(room_id) != &"":
			kept[room_id] = _heart_wounds[room_id]
	return kept


static func from_dict(data: Dictionary) -> OrganicaState:
	var version: Variant = data.get("version", -1)
	var run_seed: Variant = data.get("seed", null)
	if not version is int or version not in [LEGACY_VERSION, VERSION] or not run_seed is int:
		return null
	var plan := OrganicaLayout.generate(run_seed)
	var variants: Array[int] = []
	var hearts: Dictionary = {}
	for room_id: int in range(plan["rooms"].size()):
		variants.append(OrganicaTerrain.base_variant(run_seed, room_id))
		var heart: StringName = plan["rooms"][room_id]["heart"]
		if heart != &"":
			hearts[room_id] = heart
	var applied: Variant = data.get("applied", null)
	if not applied is Array or applied.size() > hearts.size():
		return null
	var destroyed: Dictionary = {}
	var revisions: Dictionary = {}
	for receipt: Variant in applied:
		if not receipt is Dictionary or receipt.size() != 2:
			return null
		var room_id: Variant = receipt.get("room", -1)
		var variant_id: Variant = receipt.get("variant", -1)
		if not room_id is int or not hearts.has(room_id) or destroyed.has(room_id) or not variant_id is int:
			return null
		var alternate: int = 1 - variants[room_id]
		if variant_id != alternate and variant_id != 2 + alternate:
			return null
		variants[room_id] = variant_id
		destroyed[room_id] = hearts[room_id]
		revisions[room_id] = destroyed.size()
		OrganicaTerrain.reverse_valve(plan)
	var waiting: Variant = data.get("pending", -1)
	if not waiting is int:
		return null
	var queue: Array[int] = []
	if version == LEGACY_VERSION:
		if data.has("pending_queue"):
			return null
		if waiting != -1:
			queue.append(waiting)
	else:
		var raw_queue: Variant = data.get("pending_queue", null)
		if not data.has("pending") or not raw_queue is Array or raw_queue.size() > hearts.size() - applied.size():
			return null
		for queued: Variant in raw_queue:
			if not queued is int:
				return null
			queue.append(queued)
		if waiting != (-1 if queue.is_empty() else int(queue.front())):
			return null
	for queued: int in queue:
		if not hearts.has(queued) or destroyed.has(queued):
			return null
		destroyed[queued] = hearts[queued]
		revisions[queued] = destroyed.size()
	if not _matches_plan(data, plan, variants, destroyed):
		return null
	var memory: Variant = data.get("memory", {})
	if not _valid_memory(memory, plan, applied.size(), revisions, int(version)):
		return null
	var result := OrganicaState.new()
	result._seed = run_seed
	if not result._terrain.restore(plan, variants, destroyed, waiting, queue.slice(1)):
		return null
	result._positions = result._checked_positions(data.get("positions", null))
	if result._positions.is_empty():
		return null
	result._applied.assign(applied.duplicate(true))
	result._memory = memory.duplicate(true)
	if version == LEGACY_VERSION:
		for seen: Dictionary in result._memory.values():
			for room_id: int in seen["rooms"]:
				var spot: Dictionary = seen["rooms"][room_id]
				spot["death_revision"] = maxi(int(spot["revision"]), int(revisions.get(room_id, 0))) if spot["destroyed"] else int(spot["revision"])
		if not _valid_memory(result._memory, plan, applied.size(), revisions, VERSION):
			return null
	# Ancienne sauvegarde sans monstres : on refait le même tirage à partir de la graine,
	# sinon toutes les salles resteraient vides jusqu'à la fin de l'expédition.
	# Une sauvegarde récente doit garder les monstres du tirage d'origine (BUG-03) : un registre
	# vidé, une espèce changée ou un monstre déplacé ou ajouté est refusé.
	var origin: OrganicaBestiary = populate(run_seed)
	var monsters: OrganicaBestiary = OrganicaBestiary.from_dict(data["monsters"], plan["rooms"].size()) \
			if data.has("monsters") else origin
	if monsters == null or not monsters.matches_origin(origin):
		return null
	# Un stade ne peut pas dépasser ce que permet l'hostilité actuelle (elle ne fait que monter).
	var cap: int = OrganicaBestiary.stage_cap(result.hostility())
	for id: Variant in monsters.ids():
		if monsters.stage(int(id)) > cap:
			return null
	result.bestiary = monsters
	# Blessures des cœurs : absentes des anciennes sauvegardes. Seulement des cœurs debout, entre 1 et 999.
	var wounds: Variant = data.get("heart_wounds", {})
	if not wounds is Dictionary:
		return null
	for key: Variant in wounds:
		var lost: Variant = wounds[key]
		if not key is int or result.standing_heart(key) == &"" or not lost is int \
				or lost < 1 or lost >= OrganicaBestiary.WOUND_SCALE:
			return null
		result._heart_wounds[key] = lost
	return result


func save(dir: String) -> bool:
	return not dir.is_empty() and SaveStore.write(dir.path_join(FILE), "reprise", to_dict(), false, true, _valid_payload)


static func web_recovery_status(dir: String) -> String:
	return SaveStore.web_recovery_status(dir.path_join(FILE))


static func load_recovery(dir: String) -> OrganicaState:
	if dir.is_empty():
		return null
	var result: Array[OrganicaState] = []
	SaveStore.read(dir.path_join(FILE), "reprise", func(payload: Dictionary) -> bool:
		var recovered := from_dict(payload)
		if recovered == null:
			return false
		result.append(recovered)
		return true
	)
	return null if result.is_empty() else result[0]


static func _valid_payload(data: Dictionary) -> bool:
	return from_dict(data) != null


func _slot_memory(slot: int) -> Dictionary:
	return _memory.get(slot, {"rooms": {}, "links": {}})


func _checked_positions(raw: Variant) -> Dictionary:
	if not raw is Dictionary or raw.is_empty() or raw.size() > SLOTS or not raw.has(0):
		return {}
	var positions: Dictionary = {}
	var room_count: int = _terrain.state["rooms"].size()
	for slot: Variant in raw:
		if not _valid_index(slot, SLOTS):
			return {}
		var position: Variant = raw[slot]
		if not position is Dictionary or position.size() != 2:
			return {}
		var room_id: Variant = position.get("room", -1)
		var feet: Variant = position.get("feet", Vector2.INF)
		if not _valid_index(room_id, room_count) or not feet is Vector2 or not feet.is_finite():
			return {}
		if not _safe_feet(room_id, feet):
			return {}
		positions[slot] = {"room": room_id, "feet": feet}
	return positions


func _safe_feet(room_id: int, feet: Vector2) -> bool:
	var room := room_definition(room_id)
	if room.is_empty():
		return false
	if feet.x < 0.0 or feet.x >= room["width"] or feet.y < room["top"] or feet.y >= room["bottom"]:
		return false
	return OrganicaTerrain.can_exit(room, feet)


static func _matches_plan(data: Dictionary, expected: Dictionary, variants: Array[int], destroyed: Dictionary) -> bool:
	var plan: Variant = data.get("plan", null)
	var saved_variants: Variant = data.get("variants", null)
	var saved_destroyed: Variant = data.get("destroyed", null)
	if not plan is Dictionary or plan.size() != expected.size() or not saved_variants is Array:
		return false
	if not saved_destroyed is Dictionary or saved_destroyed != destroyed or saved_variants.size() != variants.size():
		return false
	for index: int in range(variants.size()):
		if not saved_variants[index] is int or saved_variants[index] != variants[index]:
			return false
	for field: String in ["entry", "exit"]:
		if not plan.get(field, null) is int or plan[field] != expected[field]:
			return false
	for field: String in ["rooms", "links"]:
		var entries: Variant = plan.get(field, null)
		var expected_entries: Array = expected[field]
		if not entries is Array or entries.size() != expected_entries.size():
			return false
		for index: int in range(entries.size()):
			if not entries[index] is Dictionary or entries[index] != expected_entries[index]:
				return false
			if field == "links" and (not entries[index]["from"] is int or not entries[index]["to"] is int):
				return false
	return true


static func _valid_memory(memory: Variant, plan: Dictionary, revision: int, destroyed_at: Dictionary,
		version: int) -> bool:
	if not memory is Dictionary or memory.size() > SLOTS:
		return false
	var room_count: int = plan["rooms"].size()
	var links: Array = plan["links"]
	for slot: Variant in memory:
		var seen: Variant = memory[slot]
		if not _valid_index(slot, SLOTS) or not seen is Dictionary or seen.size() != 2:
			return false
		var rooms: Variant = seen.get("rooms", null)
		var observed_links: Variant = seen.get("links", null)
		if not rooms is Dictionary or rooms.size() > room_count or not observed_links is Dictionary or observed_links.size() > links.size():
			return false
		for room_id: Variant in rooms:
			var spot: Variant = rooms[room_id]
			if not _valid_index(room_id, room_count) or not spot is Dictionary or spot.size() != (3 if version == LEGACY_VERSION else 4):
				return false
			var seen_revision: Variant = spot.get("revision", -1)
			var destroyed: Variant = spot.get("destroyed", null)
			if not _valid_index(seen_revision, revision + 1) or not destroyed is bool or not spot.get("marked", null) is bool:
				return false
			if version == LEGACY_VERSION:
				# Le lecteur v1 garde exactement ses contraintes historiques.
				var changed: int = destroyed_at.get(room_id, revision + 2)
				if (destroyed and changed > seen_revision + 1) or (not destroyed and changed <= seen_revision):
					return false
			else:
				var death_revision: Variant = spot.get("death_revision", -1)
				if not death_revision is int or death_revision < seen_revision or death_revision > destroyed_at.size():
					return false
				var rank: int = destroyed_at.get(room_id, 0)
				if destroyed != (rank > 0 and rank <= death_revision):
					return false
		for link_id: Variant in observed_links:
			var seen_revision: Variant = observed_links[link_id]
			if not _valid_index(link_id, links.size()) or not _valid_index(seen_revision, revision + 1):
				return false
			var link: Dictionary = links[link_id]
			var source: Dictionary = rooms.get(link["from"], {})
			var target: Dictionary = rooms.get(link["to"], {})
			if maxi(source.get("revision", -1), target.get("revision", -1)) < seen_revision:
				return false
	return true


static func _valid_index(value: Variant, count: int) -> bool:
	return value is int and value >= 0 and value < count


static func _incident(link: Dictionary, room_id: int) -> bool:
	return room_id == link["from"] or room_id == link["to"]
