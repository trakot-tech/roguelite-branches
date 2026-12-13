extends SceneTree
## ENet natif. Prépare deux positions et le dernier coup ; le vrai mécanisme
## de dégâts, le maintien, la transaction, la réplication et les collisions ne sont pas simulés.

const HOST := NetSync.HOST_SLOT
const GUEST := NetSync.GUEST_SLOT
var role := ""
var out := ""
var step := 0
var frame_at := 0
var deadline := 0
var source := -1
var target := -1
var heart_room := -1
var old_variant := -1
var visit := -1
var pre_hosts := {}
var pre_guests := {}
var pre_zones := {}
var last := {}
var observed := {}


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cb40-role="):
			role = a.trim_prefix("--cb40-role=")
		if a.begins_with("--cb40-out="):
			out = a.trim_prefix("--cb40-out=")
	if role not in ["host", "guest"] or out.is_empty() or OS.has_feature("web") \
			or OS.get_environment("XDG_DATA_HOME") != out.path_join(role + "-data"):
		quit(2)
		return
	deadline = Time.get_ticks_msec() + 85000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_dt: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		return _finish(false, "timeout", last)
	var a := current_scene as TestArena
	if a == null or a.net == null:
		return false
	if role == "guest":
		return _guest(a)
	if not FileAccess.file_exists(out.path_join("ready")):
		_write("ready", {"sector": str(a.encounter)})
	if not a.net.guest_connected() or a.net._guest_gated() or a.hero_for_slot(GUEST) == null:
		return false
	return _host(a)


func _host(a: TestArena) -> bool:
	var f := Engine.get_physics_frames()
	var h := a.hero_for_slot(HOST)
	var j := a.hero_for_slot(GUEST)
	h.health.grant_invulnerability(10.0)
	j.health.grant_invulnerability(10.0)
	last = {"phase": step, "visit": a.sector_version, "sector": str(a.encounter), "source": source, "target": target,
		"heart": heart_room, "hint": a.gate_hint, "banner": a.hud.banner, "host": str(h.global_position),
		"guest": str(j.global_position), "wire": a.cb35c_recipe_wire(), "log": a.save_log.slice(-5)}
	match step:
		0:
			if not _stage_world(a):
				return _finish(false, "fixture monde et valve introuvable", last)
			frame_at = f
			step = 1
		1:
			if f - frame_at < 15 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			_write("parameters", {"source": source, "target": target, "heart": heart_room})
			if _valve_gate(a, target, source) != null or not _closed_label(a) or not _place_closed(a, h, target, source):
				return _finish(false, "sens initial interdit : absence de porte ou marqueur non démontrée", last)
			visit = a.sector_version
			frame_at = f
			step = 2
		2:
			if f - frame_at < 12:
				return false
			var other := _read("guest-live")
			if other.get("sector") != str(_sector(target)) or not other.get("floor", false):
				return false
			if not h.is_on_floor() or other.get("open", false):
				return _finish(false, "côté interdit initial sans appui ou faux portail invité", other)
			observed["guest_initial_closed"] = _direction_evidence(other)
			Input.action_press("interact")
			frame_at = f
			step = 3
		3:
			if a.sector_version != visit or a.encounter != _sector(target):
				return _finish(false, "côté interdit avant contraction : passage effectué", last)
			if f - frame_at < 60:
				return false
			if not h.intent.interact_held or _valve_gate(a, target, source) != null:
				return _finish(false, "maintien interdit non exercé réellement", last)
			Input.action_release("interact")
			observed["forbidden_before"] = true
			a.load_sector(_sector(heart_room), "arrival") # préparation du vrai combat
			frame_at = f
			step = 4
		4:
			if f - frame_at < 16 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			var heart := _heart(a)
			if heart == null or not heart.is_alive():
				return _finish(false, "cœur authentique absent de sa zone montée", last)
			old_variant = _variant(a)
			var old_hp := heart.health.hp
			# Dernier coup forcé pour borner le test, mais réel : dégâts, mort,
			# signal, logique d’annonce et mémoire non remplacés par des stubs.
			var hit := DamageInfo.make(heart.health.max_hp * 20, &"cb40_fixture")
			hit.source_slot = HOST
			if not heart.receive_hit(hit, h) or heart.is_alive() or a.organica.pending_contraction() != heart_room:
				return _finish(false, "le vrai coup n’a pas annoncé la contraction", last)
			observed["heart_defeated"] = {"room": heart_room, "hp_before": old_hp, "variant_before": old_variant}
			if a.encounter != _sector(source):
				a.load_sector(_sector(source), "arrival") # démarre la recette au seuil de la valve
			frame_at = f
			step = 5
		5:
			if f - frame_at < 20 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			var opening := _valve_gate(a, source, target)
			if opening == null or not _place_allowed(h, j, opening):
				return _finish(false, "valve autorisée initiale introuvable", last)
			visit = a.sector_version
			frame_at = f
			step = 6
		6:
			if f - frame_at < 20:
				return false
			var gate := _valve_gate(a, source, target)
			var other := _read("guest-live")
			if gate == null or not gate.contains(h) or gate.contains(j) or not h.is_on_floor() or not j.is_on_floor() \
					or other.get("sector") != str(_sector(source)):
				return _finish(false, "valve initiale/aplomb hôte et invité distincts non concordants", {"host": last, "client": other})
			observed["guest_initial_open"] = _direction_evidence(other)
			pre_hosts = _beasts(a)
			pre_guests = other.get("beasts", {})
			pre_zones = _zones(a)
			if pre_hosts.get("duplicate", true) or pre_guests.get("duplicate", true) or pre_hosts.get("ids", {}).is_empty():
				return _finish(false, "identités initiales non probantes", {"host": pre_hosts, "guest": pre_guests})
			Input.action_press("interact")
			frame_at = f
			step = 7
		7:
			if a.sector_version == visit:
				if f - frame_at < 210:
					return false
				return _finish(false, "valve ouverte : transaction ENet de contraction non effectuée", last)
			Input.action_release("interact")
			if a.sector_version != visit + 1 or a.encounter != _sector(target):
				return _finish(false, "visit/destination après contrat incorrects", last)
			observed["open_travel_ticks"] = f - frame_at
			frame_at = f
			step = 8
		8:
			if f - frame_at < 27 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			var other := _read("guest-live")
			if other.get("sector") != str(_sector(target)) or not other.get("floor", false):
				return false
			var now := _variant(a)
			var foot := _arrival(a, target, source)
			if now == old_variant or a.organica.pending_contraction() != -1 or a.organica.standing_heart(heart_room) != &"" \
					or _valve_gate(a, target, source) == null \
					or int(other.get("variant", -1)) != now or not _settled_exact(a, foot, other):
				return _finish(false, "valve/variante/appui n’ont pas convergé après contraction", {"host": last,
					"client": other, "expected": str(foot), "variant_before": old_variant, "variant_now": now,
					"pending": a.organica.pending_contraction()})
			var current := _beasts(a)
			var check := _identity_check(current, other.get("beasts", {}), _zones(a))
			if not check.get("ok", false):
				return _finish(false, "identités de bêtes dupliquées ou changées en zone retenue", check)
			observed["identities"] = check
			observed["contraction"] = {"before": old_variant, "after": now, "exact_feet": str(foot),
				"host_reversed_open": true, "guest": _direction_evidence(other)}
			var return_gate := _valve_gate(a, target, source)
			if not _place_allowed(h, j, return_gate):
				return _finish(false, "valve récemment inversée sans seuil praticable", last)
			visit = a.sector_version
			frame_at = f
			step = 9
		9:
			if f - frame_at < 18:
				return false
			var gate := _valve_gate(a, target, source)
			if gate == null or not gate.contains(h) or gate.contains(j) or not h.is_on_floor():
				return _finish(false, "retour inversé : seuil non exercé", last)
			Input.action_press("interact")
			frame_at = f
			step = 10
		10:
			if a.sector_version == visit:
				if f - frame_at < 210:
					return false
				return _finish(false, "la valve inversée ne s’est pas laissée traverser", last)
			Input.action_release("interact")
			if a.sector_version != visit + 1 or a.encounter != _sector(source):
				return _finish(false, "la valve inversée n’est pas revenue à son autre extrémité", last)
			observed["reverse_travel_ticks"] = f - frame_at
			frame_at = f
			step = 11
		11:
			if f - frame_at < 27 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			var other := _read("guest-live")
			if other.get("sector") != str(_sector(source)) or not other.get("floor", false):
				return false
			var foot := _arrival(a, source, target)
			if not _settled_exact(a, foot, other) or a.organica.pending_contraction() != -1 					or _variant(a) != int(observed["contraction"]["after"]):
				return _finish(false, "le retour inversé ne conserve pas pose et contraction", {"host": last, "client": other, "expected": str(foot)})
			observed["reverse_landing"] = str(foot)
			if _valve_gate(a, source, target) != null or not _closed_label(a) or other.get("open", true) 					or not _place_closed(a, h, source, target):
				return _finish(false, "après contraction, l’ancien côté ne se ferme pas pour les deux vues", {"host": last, "client": other})
			observed["guest_reversed_closed"] = _direction_evidence(other)
			visit = a.sector_version
			frame_at = f
			step = 12
		12:
			if f - frame_at < 13:
				return false
			Input.action_press("interact")
			frame_at = f
			step = 13
		13:
			if a.sector_version != visit or a.encounter != _sector(source):
				return _finish(false, "ancien côté interdit : passage effectué après contraction", last)
			if f - frame_at < 62:
				return false
			if not h.intent.interact_held or not h.is_on_floor() or _valve_gate(a, source, target) != null:
				return _finish(false, "second contrôle négatif non effectif", last)
			observed["forbidden_after"] = true
			_write("done", {"ok": true})
			var closed: Dictionary = observed["guest_initial_closed"]
			var opened: Dictionary = observed["guest_initial_open"]
			var reversed_open: Dictionary = observed["contraction"]["guest"]
			var reversed_closed: Dictionary = observed["guest_reversed_closed"]
			var identities: Dictionary = observed["identities"]
			var ui: bool = closed["label"] and not closed["open"] and opened["open"] and not opened["label"] 				and reversed_open["open"] and not reversed_open["label"] and reversed_closed["label"] and not reversed_closed["open"]
			var same_replicas: bool = identities["client_stable_instance"] == identities["client_stable_net_id"]
			var reason := "présentation du sens non concordante" if not ui else "instances client recréées"
			return _finish(ui and same_replicas, "valve unidirectionnelle, contraction et réplication ENet" if ui and same_replicas else reason, last)
	return false


func _guest(a: TestArena) -> bool:
	var p := _read("parameters")
	var h := a.local_hero()
	if not p.is_empty() and h != null and a.net.local_slot == GUEST and Engine.get_process_frames() % 3 == 0:
		var s: int = p["source"]
		var t: int = p["target"]
		var current := TestArena._organica_room_id(a.encounter)
		var pin: Dictionary = a._block_wire_state.get("variants", {})
		_write("guest-live", {"sector": str(a.encounter), "floor": h.is_on_floor(), "feet": [h.global_position.x,h.global_position.y],
			"open": _valve_gate(a, current, t if current == s else s) != null, "label": _closed_label(a),
			"variant": pin.get(int(p["heart"]), -1), "beasts": _beasts(a), "visit": a._client_sector_version,
			"loading": a._client_loading, "reverse": a._client_gen.get("organica_map", {}).get("reverse"),
			"marks": a._current_def.get("organica_closed_valves", []).size(),
			"valves": a.gates.filter(func(g: SectorGate) -> bool: return g.data.get("block_portal") == &"valve").size()})
	if FileAccess.file_exists(out.path_join("done")):
		return _finish(true, "invité : les deux sens ont été répliqués")
	return false


static func _direction_evidence(view: Dictionary) -> Dictionary:
	return {"label": view.get("label", false), "open": view.get("open", false), "marks": view.get("marks", -1),
		"valves": view.get("valves", -1), "reverse": view.get("reverse"), "sector": view.get("sector")}


func _stage_world(a: TestArena) -> bool:
	a.run["expedition"] = a.world.expeditions_started
	a.run["biome"] = String(WorldGraph.ORGANICA_ID)
	a.run["boss_id"] = String(WorldGraph.FINAL_ID)
	a.run[WorldGraph.EXTENDED_FIELD] = WorldGraph.EXTENDED_VERSION
	a.run[WorldGraph.FINAL_ACCESS] = true
	a.run["completed_biomes"] = [String(BiomeLayout.PUITS), String(BiomeLayout.CRETES), String(BiomeLayout.FORET)]
	a.biome_run = true
	var flow := a._new_final_flow()
	var end_id := a._final_encounter_id(a.run)
	if not flow.defeat_boss(end_id, true) or not flow.credit_reward(end_id):
		return false
	a.run["final_flow"] = flow.to_dict()
	# Seed de banc : rechercher un témoin avec une salle commune et un cœur
	# dans la fenêtre d'arrivée (preuve de variante chez l'invité non vide).
	for seed_delta: int in range(75):
		var world_seed := 51803 + seed_delta
		var seed_value: int = hash([world_seed, int(a.run["expedition"]), "organica"])
		var plan := OrganicaLayout.generate(seed_value)
		var grid_plan := OrganicaGridLayout.place(plan, seed_value)
		var stream := OrganicaBlockStream.new()
		if not stream.setup(grid_plan):
			continue
		var arc := {}
		for l: Dictionary in plan["links"]:
			if l["kind"] == &"valve":
				arc = l
				break
		if arc.is_empty():
			continue
		var v_from: int = arc["from"]
		var v_to: int = arc["to"]
		var after := stream.zone_for(v_to)
		var common: Array[int] = []
		for room: int in stream.zone_for(v_from):
			if room in after and room < plan["rooms"].size():
				common.append(room)
		if common.is_empty():
			continue
		var chosen_heart := v_to
		if plan["rooms"][chosen_heart]["heart"] == &"":
			chosen_heart = -1
			for r: int in after:
				if r < plan["rooms"].size() and plan["rooms"][r]["heart"] != &"":
					chosen_heart = r
					break
		if chosen_heart < 0:
			continue
		a.world.world_seed = world_seed
		var model := a.organica_state()
		if model == null:
			continue
		var witness := false
		for r: int in common:
			witness = witness or not model.monsters_in(r).is_empty()
		if not witness:
			continue
		source = v_from
		target = v_to
		heart_room = chosen_heart
		observed["fixture"] = {"world_seed": world_seed, "run_seed": seed_value,
			"source": source, "target": target, "resident_overlap": common}
		a.load_sector(_sector(target), "arrival")
		return is_instance_valid(a.organica_block_mount)
	return false


func _variant(a: TestArena) -> int:
	return int(a.organica.room_definition(heart_room)["room_terrain"]["passage"])


func _heart(a: TestArena) -> OrganicaHeart:
	var mount := a.organica_block_mount
	if not is_instance_valid(mount):
		return null
	var actors := mount.zone_actors(heart_room)
	if not is_instance_valid(actors):
		return null
	for node: Node in actors.get_children():
		if node is OrganicaHeart:
			return node
	return null


func _closed_label(a: TestArena) -> bool:
	if not is_instance_valid(a.organica_block_mount):
		return false
	for node: Node in a.find_children("*", "Label", true, false):
		if "Valve" in node.text and ("interdit" in node.text or "fermée" in node.text):
			if node.is_visible_in_tree() and not node.is_queued_for_deletion():
				return true
	return false


func _valve_gate(a: TestArena, from: int, to: int) -> SectorGate:
	for gate: SectorGate in a.gates:
		if int(gate.data.get("block_room", -1)) == from and gate.data.get("to") == _sector(to) \
				and gate.data.get("block_portal") == &"valve" and gate.visible and gate.is_open:
			return gate
	return null


func _arrival(a: TestArena, room: int, from: int) -> Vector2:
	var local: Vector2 = a.organica.room_definition(room)["entries"][String(_sector(from))]
	return a.organica_block_mount.stream.origin(room) + local


func _place_closed(a: TestArena, h: Hero, room: int, from: int) -> bool:
	var def := a.organica.room_definition(room)
	var blocked: Array = def.get("organica_closed_valves", [])
	if blocked.size() != 1 or not def["entries"].has(String(_sector(from))):
		return false
	var foot: Vector2 = blocked[0]
	_place(h, a.organica_block_mount.stream.origin(room) + foot)
	return true


func _place_allowed(h: Hero, j: Hero, gate: SectorGate) -> bool:
	if not is_instance_valid(gate):
		return false
	var p := Vector2(gate.rect().get_center().x, gate.rect().end.y - 0.1)
	_place(h, p)
	_place(j, p + Vector2(70, 0))
	return gate.contains(h) and not gate.contains(j)


func _settled_exact(a: TestArena, p: Vector2, other: Dictionary) -> bool:
	for slot: int in [HOST, GUEST]:
		var h := a.hero_for_slot(slot)
		if not h.is_on_floor() or h.global_position.distance_to(p) > 1.2:
			return false
	var feet: Array = other.get("feet", [])
	return feet.size() == 2 and Vector2(feet[0], feet[1]).distance_to(p) <= 1.2


func _zones(a: TestArena) -> Dictionary:
	var zones := {}
	for room: int in a.organica_block_mount.zone_ids():
		zones[str(room)] = str(a.organica_block_mount.zone_node(room).get_instance_id())
	return zones


func _beasts(a: TestArena) -> Dictionary:
	var mount := a.organica_block_mount
	var ids := {}
	var logical := {}
	var duplicate := false
	if not is_instance_valid(mount):
		return {"ids": ids, "logical": logical, "duplicate": duplicate}
	for node: Node in get_nodes_in_group(NetSync.ENTITY_GROUP):
		if not node is OrganicaBeast or not a.is_ancestor_of(node) or node.is_queued_for_deletion() or not node.is_alive():
			continue
		var key := str(node.get_meta(&"net_id", 0))
		var room: int = mount.stream.room_at(node.global_position + Vector2.UP * 2)
		if role == "host":
			var id := str(node.monster_id)
			duplicate = duplicate or logical.has(id)
			logical[id] = key
		if key == "0":
			continue # sera numéroté par le prochain instantané
		duplicate = duplicate or ids.has(key)
		ids[key] = {"node": str(node.get_instance_id()), "room": room}
	return {"ids": ids, "logical": logical, "duplicate": duplicate}


func _identity_check(h: Dictionary, j: Dictionary, zones: Dictionary) -> Dictionary:
	var witness := 0
	var replica_witness := 0
	var replica_same_node := 0
	var issues: Array[String] = []
	if h.get("duplicate", true) or j.get("duplicate", true):
		issues.append("identifiant dupliqué")
	var retained := []
	for room: String in pre_zones:
		if zones.get(room, "") == pre_zones[room]:
			retained.append(room)
	var before: Dictionary = pre_hosts.get("ids", {})
	var after: Dictionary = h.get("ids", {})
	var jb: Dictionary = pre_guests.get("ids", {})
	var ja: Dictionary = j.get("ids", {})
	for key: String in before:
		if str(int(before[key]["room"])) not in retained:
			continue
		if not after.has(key) or before[key]["node"] != after[key]["node"]:
			issues.append("bête hôte %s récréée dans salle retenue" % key)
			continue
		witness += 1
		if jb.has(key) and ja.has(key):
			replica_witness += 1
			replica_same_node += int(jb[key]["node"] == ja[key]["node"])
		elif jb.has(key):
			issues.append("identité réseau %s perdue pour l'invité" % key)
	return {"ok": issues.is_empty() and witness > 0 and replica_witness > 0, "issues": issues, "retained": retained,
		"host_stable": witness, "client_stable_net_id": replica_witness, "client_stable_instance": replica_same_node,
		"host_after": after.size(), "client_after": ja.size()}


static func _sector(id: int) -> StringName:
	return StringName("organica_%d" % id)


static func _place(h: Hero, p: Vector2) -> void:
	h.global_position = p
	h.velocity = Vector2.ZERO


func _write(name: String, data: Dictionary) -> void:
	var dest := out.path_join(name)
	var temp := dest + "." + role + ".tmp"
	var file := FileAccess.open(temp, FileAccess.WRITE)
	if file == null:
		return
	file.store_string(JSON.stringify(data))
	file.close()
	DirAccess.rename_absolute(temp, dest)


func _read(name: String) -> Dictionary:
	var path := out.path_join(name)
	if not FileAccess.file_exists(path):
		return {}
	var value: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return value if value is Dictionary else {}


func _finish(ok: bool, message: String, details: Dictionary = {}) -> bool:
	Input.action_release("interact")
	var data := {"ok": ok, "message": message, "observed": observed, "details": details}
	_write(role + "-result", data)
	print("CB40 ", JSON.stringify(data))
	quit(0 if ok else 1)
	return true
