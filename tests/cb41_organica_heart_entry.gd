extends SceneTree
## Recette native : préparation du seuil uniquement. Le vrai coup, le maintien
## répété du vrai raccourci et le soin d'occupation suivent les chemins du jeu.

const HOST := NetSync.HOST_SLOT
const GUEST := NetSync.GUEST_SLOT
var role := ""
var out := ""
var step := 0
var frame_at := 0
var deadline := 0
var source := -1
var target := -1
var old_visit := -1
var max_hp := 0
var hurt_hp := -1
var half_hp := -1
var last := {}
var observed := {}
var peer_view := {}
var cycles := 0
var baseline := false
var expected_anchor := Vector2.INF


func _initialize() -> void:
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--cb41-role="):
			role = a.trim_prefix("--cb41-role=")
		if a.begins_with("--cb41-out="):
			out = a.trim_prefix("--cb41-out=")
	if role not in ["host", "guest", "solo"] or out.is_empty() or OS.has_feature("web") \
			or OS.get_environment("XDG_DATA_HOME") != out.path_join(role + "-data"):
		quit(2)
		return
	baseline = OS.get_cmdline_user_args().has("--cb41-baseline")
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
	if role == "host":
		if not FileAccess.file_exists(out.path_join("ready")):
			_write("ready", {"sector": str(a.encounter)})
		if not a.net.guest_connected() or a.net._guest_gated() or a.hero_for_slot(GUEST) == null:
			return false
	return _drive(a)


func _drive(a: TestArena) -> bool:
	var f := Engine.get_physics_frames()
	var h := a.local_hero()
	if h == null:
		return false
	h.health.grant_invulnerability(10.0)
	var j := a.hero_for_slot(GUEST)
	if j != null:
		j.health.grant_invulnerability(10.0)
	var heart := _host_heart(a)
	var hp := heart.health.hp if heart != null else -1
	last = {"phase": step, "visit": a.sector_version, "sector": str(a.encounter), "source": source, "target": target,
		"hp": hp, "max": max_hp, "half_hp": half_hp, "cycles": cycles, "banner": a.hud.banner,
		"feet": str(h.global_position), "wire": a.cb35c_recipe_wire() if role == "host" else {}}
	match step:
		0:
			if not _stage_world(a):
				return _finish(false, "fixture cœur/raccourci non disponible", last)
			_write("parameters", {"source": source})
			frame_at = f
			step = 1
		1:
			if f - frame_at < 20 or not _ready(a):
				return false
			if heart == null or not heart.is_alive():
				return _finish(false, "vrai cœur du bloc non monté", last)
			max_hp = heart.health.max_hp
			if hp != max_hp or not _sample_ok(heart, max_hp, 0):
				return _finish(false, "cœur sain marqué ou HP initiaux incohérents", _sample(heart))
			if not _guest_agrees(max_hp, 0, a.sector_version):
				return _pending_peer(f, "cœur sain répliqué et sans marques")
			_record("healthy", heart)
			var damage := DamageInfo.make(max_hp - floori(max_hp * 0.21), &"cb41_fixture")
			damage.source_slot = HOST
			if not heart.receive_hit(damage, h) or not heart.is_alive() or a.organica.pending_contraction() != -1:
				return _finish(false, "blessure réelle non appliquée ou cœur détruit", last)
			hurt_hp = heart.health.hp
			if hurt_hp <= 0 or hurt_hp > floori(max_hp * 0.25):
				return _finish(false, "le vrai coup ne franchit pas les trois paliers", _sample(heart))
			# Oracle indépendant : perte en millièmes arrondie, puis division
			# entière par deux, puis reconstruction avec arrondi des PV.
			var lost := roundi(float(max_hp - hurt_hp) * 1000.0 / float(max_hp))
			half_hp = max_hp - roundi(float(max_hp) * floori(lost / 2.0) / 1000.0)
			frame_at = f
			step = 2
		2:
			if f - frame_at < 30:
				return false
			if not _sample_ok(heart, hurt_hp, 3) or a.organica.heart_hp(source, max_hp) != max_hp:
				return _finish(false, "le cœur actif se soigne ou enregistre un départ pendant l’occupation", _sample(heart))
			if not _guest_agrees(hurt_hp, 3, a.sector_version):
				return _pending_peer(f, "palier blessé autoritaire")
			_record("wounded", heart)
			if not _place_portal(a, h, j, source, target):
				return _finish(false, "seuil de sortie physique absent", last)
			frame_at = f
			step = 3
		3:
			if f - frame_at < 14:
				return false
			if not _press(a, h, j, source, target):
				return _finish(false, "maintien de sortie mal préparé", last)
			step = 4
		4:
			if a.sector_version == old_visit:
				if f - frame_at < 210:
					return false
				return _finish(false, "aucune vraie sortie du cœur", last)
			Input.action_release("interact")
			if a.sector_version != old_visit + 1 or a.encounter != _name(target):
				return _finish(false, "sortie vers une autre route", last)
			frame_at = f
			step = 5
		5:
			if f - frame_at < 22 or not _ready(a):
				return false
			if a.organica.heart_hp(source, max_hp) != half_hp:
				return _finish(false, "départ effectif : soin moitié absent ou répété", {"actual": a.organica.heart_hp(source, max_hp), "expected": half_hp})
			if not _place_portal(a, h, j, target, source):
				return _finish(false, "seuil de retour physique absent", last)
			frame_at = f
			step = 6
		6:
			if f - frame_at < 14:
				return false
			if not _press(a, h, j, target, source):
				return _finish(false, "maintien de retour mal préparé", last)
			step = 7
		7:
			if a.sector_version == old_visit:
				if f - frame_at < 210:
					return false
				return _finish(false, "aucun vrai retour au cœur", last)
			Input.action_release("interact")
			if a.sector_version != old_visit + 1 or a.encounter != _name(source):
				return _finish(false, "retour vers une autre route", last)
			frame_at = f
			step = 8
		8:
			if f - frame_at < 28 or not _ready(a):
				return false
			if not _sample_ok(heart, half_hp, 1) or not h.is_on_floor() or h.global_position.distance_to(expected_anchor) > 1.5:
				return _finish(false, "retour : tier 1 exact et arrivée physique attendus", _sample(heart))
			if j != null and (not j.is_on_floor() or j.global_position.distance_to(expected_anchor) > 1.5):
				return _finish(false, "second héros pas sur la collision d’arrivée", last)
			if not _guest_agrees(half_hp, 1, a.sector_version, true):
				return _pending_peer(f, "cœur et appui répliqués au retour")
			cycles += 1
			_record("return_%d" % cycles, heart)
			if cycles >= 2:
				_write("done", {"ok": true})
				return _finish(true, "cœur : 0→3→1 marque(s) et pas de second soin sans nouveau coup", last)
			if not _place_portal(a, h, j, source, target):
				return _finish(false, "seuil de second départ introuvable", last)
			frame_at = f
			step = 3
	return false


func _guest(a: TestArena) -> bool:
	var h := a.local_hero()
	var p := _read("parameters")
	if h != null and p.has("source") and a.net.local_slot == GUEST and Engine.get_process_frames() % 3 == 0:
		var heart: OrganicaHeart
		var number := int(p["source"])
		var mount := a.organica_block_mount
		if is_instance_valid(mount):
			for node: Node in a.net._client_entities.values():
				if node is OrganicaHeart and not node.is_queued_for_deletion() and node.is_inside_tree() \
						and mount.stream.room_at(node.global_position + Vector2.UP * 2) == number:
					heart = node
					break
		_write("guest-view", {"sector": str(a.encounter), "visit": a._client_sector_version,
			"floor": h.is_on_floor(), "feet": [h.global_position.x,h.global_position.y],
			"heart": _sample(heart), "loading": a._client_loading})
	if FileAccess.file_exists(out.path_join("done")):
		return _finish(true, "invité : dégâts, cicatrisation et paliers répliqués")
	return false


func _stage_world(a: TestArena) -> bool:
	if not a._is_organica_block_trial():
		return false
	if role == "host":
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
	for i: int in range(50):
		var seed_value := 51803 + i
		var seed_instance: int = hash([seed_value, int(a.run.get("expedition", 0)), "organica"])
		var plan := OrganicaLayout.generate(seed_instance)
		var chord := {}
		for link: Dictionary in plan["links"]:
			if link["kind"] == &"shortcut":
				chord = link
				break
		if chord.is_empty():
			continue
		var x: int = chord["from"]
		var y: int = chord["to"]
		for s: int in [x, y]:
			if plan["rooms"][s]["heart"] not in [&"musculaire", &"nerveux", &"corrosif", &"immunitaire"]:
				continue
			source = s
			target = x if s == y else y
			a.world.world_seed = seed_value
			if a.organica_state() == null:
				return false
			observed["fixture"] = {"world_seed": seed_value, "room": source, "shortcut": target,
				"heart": String(plan["rooms"][s]["heart"]), "viewport": [root.get_visible_rect().size.x, root.get_visible_rect().size.y]}
			a.load_sector(_name(source), "arrival")
			return is_instance_valid(a.organica_block_mount)
	return false


func _host_heart(a: TestArena) -> OrganicaHeart:
	var mount := a.organica_block_mount
	if not is_instance_valid(mount):
		return null
	var actors := mount.zone_actors(source)
	if not is_instance_valid(actors):
		return null
	for node: Node in actors.get_children():
		if node is OrganicaHeart and node.is_inside_tree() and not node.is_queued_for_deletion():
			return node
	return null


func _sample(heart: OrganicaHeart) -> Dictionary:
	if not is_instance_valid(heart):
		return {}
	var hp := heart.health.hp
	var capacity := heart.health.max_hp
	var visual := false
	for prop: Dictionary in heart.get_property_list():
		if prop["name"] == &"block_visible_scars":
			visual = heart.get("block_visible_scars") == true
			break
	var tier := OrganicaHeart.scar_tier(hp, capacity)
	var script := heart.get_script() as GDScript
	var shapes: Array = script.get_script_constant_map().get("BLOCK_SCAR_SHAPES", [])
	var visible_shapes := {}
	if visual and heart.is_alive():
		for i: int in range(mini(tier, shapes.size())):
			if shapes[i] is Array and shapes[i].size() >= 2:
				visible_shapes[str(shapes[i])] = true
	return {"hp": hp, "max": capacity, "tier": tier, "visible": visual, "shapes": visible_shapes.size(),
		"id": str(heart.get_meta(&"net_id", 0)), "node": str(heart.get_instance_id())}


func _sample_ok(heart: OrganicaHeart, expected: int, tier: int) -> bool:
	var sample := _sample(heart)
	return int(sample.get("hp", -1)) == expected and int(sample.get("max", -1)) == max_hp \
		and int(sample.get("tier", -1)) == tier and (baseline or (sample.get("visible", false) == true and int(sample.get("shapes", -1)) == tier))


func _guest_agrees(hp: int, tier: int, visit: int, exact_foot: bool = false) -> bool:
	if role != "host":
		return true
	peer_view = _read("guest-view")
	var heart: Dictionary = peer_view.get("heart", {})
	var correct: bool = int(peer_view.get("visit", -1)) == visit and peer_view.get("sector") == str(_name(source)) \
		and not peer_view.get("loading", true) and int(heart.get("hp", -1)) == hp and int(heart.get("max", -1)) == max_hp \
		and int(heart.get("tier", -1)) == tier and (baseline or (heart.get("visible", false) == true and int(heart.get("shapes", -1)) == tier))
	if not correct or not exact_foot:
		return correct
	var feet: Array = peer_view.get("feet", [])
	return peer_view.get("floor", false) and feet.size() == 2 and Vector2(feet[0], feet[1]).distance_to(expected_anchor) <= 1.5


func _pending_peer(f: int, what: String) -> bool:
	if f - frame_at < 170:
		return false
	return _finish(false, what, {"host": last, "client": peer_view})


func _record(key: String, heart: OrganicaHeart) -> void:
	observed[key] = {"host": _sample(heart)}
	if role == "host":
		observed[key]["guest"] = peer_view.get("heart", {})
	if key.begins_with("return_"):
		observed[key]["feet"] = str(expected_anchor)


func _ready(a: TestArena) -> bool:
	return role == "solo" or a.cb35c_recipe_wire().get("ready", false)


func _press(a: TestArena, h: Hero, j: Hero, from: int, to: int) -> bool:
	var gate := _portal(a, from, to)
	if gate == null or not gate.contains(h) or not h.is_on_floor():
		return false
	if j != null and (gate.contains(j) or not j.is_on_floor()):
		return false
	# Point que le chargeur doit réellement utiliser, et non le pied de départ.
	var arrival: Vector2 = a.organica.room_definition(to)["entries"][String(_name(from))]
	expected_anchor = a.organica_block_mount.stream.origin(to) + arrival
	old_visit = a.sector_version
	frame_at = Engine.get_physics_frames()
	Input.action_press("interact")
	return true


func _place_portal(a: TestArena, h: Hero, j: Hero, from: int, to: int) -> bool:
	var gate := _portal(a, from, to)
	if gate == null:
		return false
	var p := Vector2(gate.rect().get_center().x, gate.rect().end.y - 0.1)
	_place(h, p)
	if j != null:
		_place(j, p + Vector2(70, 0))
	return true


func _portal(a: TestArena, from: int, to: int) -> SectorGate:
	for gate: SectorGate in a.gates:
		if int(gate.data.get("block_room", -1)) == from and gate.data.get("to") == _name(to) \
				and gate.data.get("block_portal") == &"shortcut" and gate.visible and gate.is_open:
			return gate
	return null


static func _name(id: int) -> StringName:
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
	print("CB41 ", JSON.stringify(data))
	quit(0 if ok else 1)
	return true
