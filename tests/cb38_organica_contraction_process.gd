extends SceneTree
## Recette native solo. La position et la défaite du cœur sont préparées ;
## aucun appel direct à _take_gate ou à la fonction de contraction.

const WORLD_SEED := 51803

var deadline := 0
var phase := 0
var time_at := 0
var source := -1
var target := -1
var heart := -1
var exit_room := -1
var valve: Dictionary
var portal: SectorGate
var old_pin: int
var previous: Dictionary
var expected_anchor := Vector2.INF
var observed := {}


func _initialize() -> void:
	if not OS.get_cmdline_user_args().has("--organica-bloc") or OS.has_feature("web") \
			or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/rb-cb38-"):
		quit(2)
		return
	var dir := MainMenu.organica_block_save_dir()
	var path := SaveStore.world_path(dir)
	if FileAccess.file_exists(path) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK:
		_finish(false, "répertoire de sauvegarde non neuf")
		return
	var world := WorldState.new()
	world.world_seed = WORLD_SEED
	if not SaveStore.write(path, "monde", {"world": world.to_dict()}):
		_finish(false, "monde jetable impossible")
		return
	deadline = Time.get_ticks_msec() + 27000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	if Time.get_ticks_msec() > deadline:
		return _finish(false, "timeout phase %d" % phase)
	var a := current_scene as TestArena
	if a == null or a.local_hero() == null:
		return false
	var h := a.local_hero()
	h.health.grant_invulnerability(10.0)
	var f := Engine.get_physics_frames()
	match phase:
		0:
			if not a._is_organica_block_trial() or a.encounter != BiomeLayout.ORGANICA_WAITING or a.world.world_seed != WORLD_SEED:
				return _finish(false, "menu solo bloc non atteint")
			var model := a.organica_state()
			if model == null:
				return _finish(false, "modèle Organica absent")
			var plan := OrganicaLayout.generate(model.run_seed())
			exit_room = plan["exit"]
			for l: Dictionary in plan["links"]:
				if l["kind"] == &"shortcut":
					source = l["from"]
					target = l["to"]
				elif l["kind"] == &"valve":
					valve = l.duplicate()
			if plan["rooms"][source]["heart"] != &"":
				var s := source
				source = target
				target = s
			if plan["rooms"][target]["heart"] != &"":
				heart = target
			if source < 0 or target < 0 or heart != target or valve.is_empty():
				return _finish(false, "la fixture requiert un vrai raccourci vers le cœur détruit")
			a.load_sector(_name_of(source), "arrival") # préparation isolée
			phase = 1
			time_at = f
		1:
			if f - time_at < 8:
				return false
			portal = a.gate_by_id(_name_of(target))
			if not is_instance_valid(portal) or not portal.is_open or not portal.visible:
				return _finish(false, "vrai portail de raccourci introuvable")
			if a.organica.announce_contraction(heart).is_empty():
				return _finish(false, "annonce de la défaite refusée")
			var ar := a.organica.room_definition(target)
			expected_anchor = a.organica_block_mount.stream.origin(target) + ar["entries"][String(_name_of(source))]
			old_pin = _passage(a)
			previous = a.organica.to_dict().duplicate(true)
			_place_at_gate(h, portal)
			portal.is_open = false # contrôle négatif, on ne change pas la géométrie
			Input.action_press("interact")
			phase = 2
			time_at = f
		2:
			if f - time_at < 50:
				return false
			if not is_instance_valid(portal) or a.encounter != _name_of(source) \
					or not portal.contains(h) or not h.is_on_floor() or not h.intent.interact_held \
					or portal.hold != 0.0 or a.organica.to_dict() != previous:
				return _finish(false, "porte fermée : départ, attente et modèle doivent rester inchangés")
			Input.action_release("interact")
			portal.is_open = true
			observed["closed_negative"] = true
			phase = 3
			time_at = f
		3:
			if f - time_at < 3:
				return false
			if not portal.is_open or not portal.contains(h):
				return _finish(false, "test positif mal préparé")
			Input.action_press("interact")
			phase = 4
			time_at = f
		4:
			if a.encounter == _name_of(source):
				if f - time_at >= 8 and f - time_at <= 24 and portal.hold > 0.05 and portal.hold < 0.9:
					observed["hold_progress"] = portal.hold
				if f - time_at <= 80:
					return false
				return _finish(false, "le vrai portail n'a pas répondu au maintien")
			observed["portal_hold_frames"] = f - time_at
			Input.action_release("interact")
			if not observed.has("hold_progress") or f - time_at < 32 or a.encounter != _name_of(target):
				return _finish(false, "traversée sans confirmation ou vers une autre destination")
			phase = 5
			time_at = f
		5:
			if f - time_at < 14:
				return false
			var new_pin := _passage(a)
			var m := a.organica_block_mount
			if not is_instance_valid(m) or m.stream.room_at(h.global_position + Vector2.UP * 2) != target \
					or not h.is_on_floor() or h.global_position.distance_to(expected_anchor) > 1.0 or new_pin == old_pin or a.organica.pending_contraction() != -1:
				return _finish(false, "contraction non appliquée ou arrivée montée sans appui", {"before": old_pin, "after": new_pin, "feet": str(h.global_position), "legacy_anchor": str(expected_anchor)})
			var reversed := a.organica.room_definition(int(valve["to"]))["gates"] as Array
			if not reversed.any(func(g: Dictionary) -> bool: return g["to"] == _name_of(int(valve["from"]))):
				return _finish(false, "sens de la valve inchangé dans le modèle contracté")
			observed["mounted_landing"] = str(h.global_position)
			observed["legacy_anchor"] = str(expected_anchor)
			observed["passage"] = [old_pin, new_pin]
			observed["heart"] = heart
			observed["source"] = source
			observed["target"] = target
			# Placement entre épreuves, pas une traversée revendiquée.
			if a.encounter != _name_of(exit_room):
				a.load_sector(_name_of(exit_room), "arrival")
			phase = 6
			time_at = f
		6:
			if f - time_at < 8:
				return false
			var leave := a.gate_by_id(&"sortie")
			if leave == null or not leave.is_open:
				return _finish(false, "vrai retour d'essai absent du bloc")
			_place_at_gate(h, leave)
			phase = 7
			time_at = f
		7:
			if f - time_at < 7:
				return false
			var leave := a.gate_by_id(&"sortie")
			if leave == null or not leave.contains(h) or not h.is_on_floor():
				return _finish(false, "le seuil retour monté n'est pas praticable")
			Input.action_press("interact")
			phase = 8
			time_at = f
		8:
			if a.encounter != BiomeLayout.ORGANICA_WAITING:
				if f - time_at < 80:
					return false
				return _finish(false, "retour réel au hall non effectué")
			Input.action_release("interact")
			phase = 9
			time_at = f
		9:
			if f - time_at < 14:
				return false
			return _finish(a.organica_block_mount == null and h.is_on_floor() and _passage(a) == int(observed["passage"][1]),
				"retour au hall, pose valide et variante conservée", {"return_feet": str(h.global_position)})
	return false


func _passage(a: TestArena) -> int:
	return int(a.organica.room_definition(heart)["room_terrain"]["passage"])


static func _name_of(id: int) -> StringName:
	return StringName("organica_%d" % id)


static func _place_at_gate(h: Hero, gate: SectorGate) -> void:
	h.global_position = Vector2(gate.rect().get_center().x, gate.rect().end.y - 0.1)
	h.velocity = Vector2.ZERO


func _finish(ok: bool, message: String, extra: Dictionary = {}) -> bool:
	Input.action_release("interact")
	print("CB38_GATE ", JSON.stringify({"ok": ok, "message": message, "observed": observed, "extra": extra}))
	quit(0 if ok else 1)
	return true
