extends SceneTree
## Recette native : deux processus ENet. Les positions initiales sont préparées
## dans leur vrai décor ; le franchissement et le transport ne sont jamais appelés directement.

const HOST := NetSync.HOST_SLOT
const GUEST := NetSync.GUEST_SLOT
var role := ""
var variant := "same"
var host_side := -1
var out := ""
var step := 0
var frame_at := 0
var deadline := 0
var source := -1
var target := -1
var visits := -1
var holding_seen := false
var movement_seen := false
var saw_wait := ""
var observed := {}
var last := {}
var local_command := ""


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cb39-role="):
			role = a.trim_prefix("--cb39-role=")
		if a.begins_with("--cb39-variant="):
			variant = a.trim_prefix("--cb39-variant=")
		if a.begins_with("--cb39-out="):
			out = a.trim_prefix("--cb39-out=")
	if role not in ["host", "guest"] or variant not in ["same", "distinct"] or out.is_empty() or OS.has_feature("web") \
			or OS.get_environment("XDG_DATA_HOME") != out.path_join(role + "-data"):
		quit(2)
		return
	deadline = Time.get_ticks_msec() + 60000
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
	var host := a.hero_for_slot(HOST)
	var guest := a.hero_for_slot(GUEST)
	host.health.grant_invulnerability(10.0)
	guest.health.grant_invulnerability(10.0)
	var gate := a.gate_by_id(_room_name(target if step <= 5 else source))
	last = {"phase": step, "visit": a.sector_version, "sector": str(a.encounter), "hint": a.gate_hint,
		"banner": a.hud.banner, "host": str(host.global_position), "guest": str(guest.global_position),
		"guest_intent": guest.intent.interact_held, "hold": gate.hold if is_instance_valid(gate) else -1.0,
		"wire": a.cb35c_recipe_wire()}
	match step:
		0:
			if not _stage_world(a):
				return _finish(false, "monde de préparation refusé", last)
			frame_at = f
			step = 1
		1:
			if f - frame_at < 10 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			if not _stage_gate(a, gate, false):
				return _finish(false, "seuil de raccourci absent", last)
			visits = a.sector_version
			_set_command("neutral")
			frame_at = f
			step = 2
		2:
			if f - frame_at < 20 or not _guest_ack("neutral"):
				return false
			if not _both_inside(gate, host, guest):
				return _finish(false, "début négatif : deux joueurs non posés au seuil", last)
			_set_command("motion")
			frame_at = f
			step = 3
		3:
			movement_seen = movement_seen or absf(guest.intent.move) > 0.01
			if a.sector_version != visits or a.encounter != _room_name(source):
				return _finish(false, "un mouvement sans action a déclenché le portail", last)
			if f - frame_at < 64 or not _guest_ack("motion"):
				return false
			if not movement_seen:
				return _finish(false, "commande de déplacement non reçue par l’hôte", last)
			observed["movement_only_refused"] = true
			_set_command("neutral")
			_stage_gate(a, gate, true)
			frame_at = f
			step = 4
		4:
			if f - frame_at < 20 or not _guest_ack("neutral"):
				return false
			if not gate.contains(guest) or gate.contains(host) or not guest.is_on_floor():
				return _finish(false, "attente négative mal mise en place", last)
			# Fixture de statut, pas d’injection réseau : l’hôte est réellement à terre.
			host._affliction_damage(host.health.hp, &"cb39_recette")
			_set_command("guest-alone")
			holding_seen = false
			frame_at = f
			step = 5
		5:
			if a.sector_version != visits or not is_instance_valid(gate) or a.encounter != _room_name(source):
				return _finish(false, "invité seul au seuil : départ accepté", last)
			holding_seen = holding_seen or guest.intent.interact_held
			for hint: String in [a.gate_hint, a.hud.banner, str(_read("guest-live").get("hint", ""))]:
				if "attend" in hint.to_lower() or "partenaire" in hint.to_lower() or "ensemble" in hint.to_lower() or "relev" in hint.to_lower():
					saw_wait = hint
			if f - frame_at < 67 or not _guest_ack("guest-alone"):
				return false
			if not holding_seen or not gate.contains(guest) or gate.contains(host) or not host.is_dead():
				return _finish(false, "attente : invité n’a pas réellement tenu l’action sur le seuil", last)
			observed["guest_with_down_partner_refused"] = true
			observed["waiting_hint"] = saw_wait
			_set_command("neutral")
			host.revive(host.global_position)
			# Le partenaire rétabli reste en dehors du rectangle. Le geste est
			# porté par le seul invité mais le départ concerne bien le groupe.
			_stage_gate(a, gate, true)
			frame_at = f
			step = 6
		6:
			if f - frame_at < 20 or not _guest_ack("neutral"):
				return false
			gate = a.gate_by_id(_room_name(target))
			if variant == "distinct":
				if host_side < 0:
					if not _stage_distinct(a, host):
						return _finish(false, "voisine résidente inaccessible pour la fixture", last)
					frame_at = f
					return false
				gate = _guest_portal(a, guest)
				if a._block_room_for_slot(HOST) != host_side or a._block_room_for_slot(GUEST) != source:
					return _finish(false, "les joueurs ne sont pas dans des salles distinctes autoritaires", last)
				if not is_instance_valid(gate):
					return _finish(false, "portail invité non disponible dans sa propre salle résidente", last)
				var presentation := _read("guest-live")
				observed["distinct_portal"] = {"host_room": host_side, "guest_room": source, "gate": str(gate.id()),
					"label": gate.data["label"], "guest_prompt": presentation.get("prompt", "")}
			if not is_instance_valid(gate) or not gate.contains(guest) or gate.contains(host) 					or not host.is_on_floor() or not guest.is_on_floor() or host.is_dead():
				return _finish(false, "positif : invité seul au seuil, partenaire valide ailleurs", last)
			_set_command("guest-together")
			holding_seen = false
			frame_at = f
			step = 7
		7:
			if a.sector_version == visits:
				holding_seen = holding_seen or (guest.intent.interact_held and not host.intent.interact_held)
				if f - frame_at < 200:
					return false
				return _finish(false, "aucun passage après action de l’invité au seuil commun", last)
			if a.encounter != _room_name(target) or a.sector_version != visits + 1 or not holding_seen:
				return _finish(false, "visite/destination/autorité du passage incorrecte", last)
			observed["guest_outbound"] = {"ticks": f - frame_at, "to": target}
			_set_command("neutral")
			frame_at = f
			step = 8
		8:
			if f - frame_at < 22 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			var other := _read("guest-live")
			if other.get("sector") != str(_room_name(target)) or not other.get("floor", false):
				return false
			if not host.is_on_floor() or not guest.is_on_floor():
				return _finish(false, "arrivée montée sans appui", last)
			observed["guest_outbound"]["guest_landing"] = other.get("feet")
			observed["guest_outbound"]["host_landing"] = str(host.global_position)
			if not _stage_gate(a, gate, false):
				return _finish(false, "vrai seuil de retour manquant", last)
			frame_at = f
			step = 9
		9:
			if f - frame_at < 18 or not _guest_ack("neutral"):
				return false
			if not _both_inside(gate, host, guest):
				return _finish(false, "retour : pose de seuil manquante", last)
			Input.action_press("interact")
			frame_at = f
			step = 10
		10:
			if a.encounter == _room_name(target):
				if f - frame_at < 200:
					return false
				return _finish(false, "le vrai retour n’a pas répondu à l’action hôte", last)
			Input.action_release("interact")
			if a.encounter != _room_name(source) or a.sector_version != visits + 2:
				return _finish(false, "le vrai retour a changé de destination/visite", last)
			observed["host_return"] = {"ticks": f - frame_at, "to": source}
			frame_at = f
			step = 11
		11:
			if f - frame_at < 22 or not a.cb35c_recipe_wire().get("ready", false):
				return false
			var other := _read("guest-live")
			if other.get("sector") != str(_room_name(source)) or not other.get("floor", false):
				return false
			var settled := a._block_room_for_slot(HOST) == source and a._block_room_for_slot(GUEST) == source \
				and host.is_on_floor() and guest.is_on_floor()
			observed["host_return"]["guest_landing"] = other.get("feet")
			observed["host_return"]["host_landing"] = str(host.global_position)
			_set_command("done")
			return _finish(settled and not saw_wait.is_empty(),
				"aller-retour ENet et attente" if settled and not saw_wait.is_empty() else "aller-retour ou indication d’attente manquante", last)
	return false


func _guest(a: TestArena) -> bool:
	var cmd: String = _read("command").get("value", "neutral")
	var h := a.local_hero()
	if h != null and a.net.local_slot == GUEST:
		if cmd != local_command:
			Input.action_release("interact")
			if cmd in ["guest-alone", "guest-together"]:
				Input.action_press("interact")
			local_command = cmd
			_write("guest-ack", {"value": cmd})
		# Input réel pour le maintien. Le déplacement négatif est une intention
		# ordinaire et traverse le même encodeur ENet (sans simuler de paquet).
		a.net.use_device_input = cmd != "motion"
		if cmd == "motion":
			a.net.local_intent.copy_from(HeroIntent.new())
			a.net.local_intent.move = 0.12 if Engine.get_physics_frames() % 24 < 12 else -0.12
		if Engine.get_process_frames() % 4 == 0:
			_write("guest-live", {"sector": str(a.encounter), "floor": h.is_on_floor(), "feet": str(h.global_position),
				"hint": a.gate_hint + " " + a.hud.banner, "loading": a._client_loading, "prompt": a._organica_gate_invite(h)})
	if cmd == "done":
		return _finish(true, "invité : retour répliqué")
	return false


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
	var model := a.organica_state()
	if model == null:
		return false
	for l: Dictionary in OrganicaLayout.generate(model.run_seed())["links"]:
		if l["kind"] == &"shortcut":
			source = l["from"]
			target = l["to"]
			break
	if source < 0 or target < 0:
		return false
	a.load_sector(_room_name(source), "arrival")
	return is_instance_valid(a.organica_block_mount)


func _stage_distinct(a: TestArena, h: Hero) -> bool:
	var m := a.organica_block_mount
	for room: int in m.stream.zone_for(source):
		if room == source or m.model.room_definition(room).is_empty():
			continue
		var candidate := m.recovery_foot(room, m.stream.origin(room) + Vector2(192, 160))
		if candidate.is_finite():
			host_side = room
			h.global_position = candidate
			h.velocity = Vector2.ZERO
			return true
	return false


func _guest_portal(a: TestArena, guest: Hero) -> SectorGate:
	for gate: SectorGate in a.gates:
		if gate.data.get("to") == _room_name(target) and gate.contains(guest) 				and int(gate.data.get("block_room", -1)) == source:
			return gate
	return null


func _stage_gate(a: TestArena, gate: SectorGate, outside_host: bool) -> bool:
	if not is_instance_valid(gate) or not gate.visible or not gate.is_open:
		return false
	var x := gate.rect().get_center().x
	var y := gate.rect().end.y - 0.15
	for slot: int in [HOST, GUEST]:
		var h := a.hero_for_slot(slot)
		var d := 5.0 if slot == GUEST else (-5.0 if not outside_host else 70.0)
		h.global_position = Vector2(x + d, y)
		h.velocity = Vector2.ZERO
		h.health.grant_invulnerability(10.0)
	return true


static func _both_inside(g: SectorGate, h: Hero, j: Hero) -> bool:
	return is_instance_valid(g) and g.visible and g.is_open and h.is_on_floor() and j.is_on_floor() and g.contains(h) and g.contains(j)


static func _room_name(id: int) -> StringName:
	return StringName("organica_%d" % id)


func _set_command(value: String) -> void:
	_write("command", {"value": value})


func _guest_ack(value: String) -> bool:
	return _read("guest-ack").get("value") == value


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
	print("CB39 ", JSON.stringify(data))
	quit(0 if ok else 1)
	return true
