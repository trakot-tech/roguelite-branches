extends SceneTree
## Arena + scene inputs, temporary files only. Run after Godot project import.
const SEED := 51803
const FAUCHEUSE := preload("res://data/heroes/faucheuse.tres")
const HOST := OrganicaState.MAP_HOST_SLOT

var stage := 0
var deadline := 0
var room := -1
var path := ""
var eater: OrganicaDevourer
var to_raise: OrganicaBeast
var to_eat: OrganicaBeast
var raised_id := -1
var eaten_id := -1
var stamp := 0
var last_request_ms := -1
var stage_tick := 0
var requests: Array[Array] = []
var prior_digest := ""
var within_window_checked := false
var auto_verified := false
var manual_verified := false
var manual_ms := -1
var last_auto := -1


func _initialize() -> void:
	var home := OS.get_environment("XDG_DATA_HOME")
	if not home.begins_with("/tmp/rb-cb40-rate-") or OS.has_feature("web") or not OS.get_cmdline_user_args().has("--organica-bloc"):
		_finish(false, "disposable trial flags required")
		return
	var dir := MainMenu.organica_block_save_dir()
	var fresh := WorldState.new()
	fresh.world_seed = SEED
	if FileAccess.file_exists(SaveStore.world_path(dir)) or DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(dir)) != OK \
			or not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": fresh.to_dict()}):
		_finish(false, "isolated world not seeded")
		return
	deadline = Time.get_ticks_msec() + 40000
	change_scene_to_file.call_deferred("res://scenes/ui/main_menu.tscn")


func _process(_delta: float) -> bool:
	var a := current_scene as TestArena
	if Time.get_ticks_msec() > deadline:
		return _finish(false, "deadline", a)
	if a == null or a.local_hero() == null:
		return false
	var h := a.local_hero()
	match stage:
		0:
			var gate := a.gate_by_id(&"organica_entree")
			if gate == null or a.world.world_seed != SEED:
				return _finish(false, "seeded hall/trial missing", a)
			a._take_gate(gate) # staging only
			stage = 1
		1:
			var m := a.organica_block_mount
			if not is_instance_valid(m):
				return false
			for id: int in a.organica.bestiary.ids():
				var candidate := a.organica.bestiary.room(id)
				if a.organica.bestiary.species(id) == &"devoreur" and a.organica.monsters_in(candidate).size() >= 3:
					room = candidate
					break
			if room < 0:
				return _finish(false, "no real room with eater and two other beasts", a)
			a.load_sector(StringName("organica_%d" % room), "arrival")
			h = a.local_hero()
			h.swap_data(FAUCHEUSE)
			h.use_device_input = false
			h.health.grant_invulnerability(10.0)
			var origin := a.organica_block_mount.stream.origin(room)
			h.global_position = origin + OrganicaGridTerrain.safe_feet()
			h.velocity = Vector2.ZERO
			var victims: Array[OrganicaBeast] = []
			for actor: Node in a.organica_block_mount.zone_actors(room).get_children():
				if actor is OrganicaDevourer:
					eater = actor
					eater.set_physics_process(false)
					eater.global_position = origin + Vector2(385, 160)
				elif actor is OrganicaBeast and actor.leaves_corpse():
					actor.set_physics_process(false)
					actor.global_position = origin + Vector2(356 + victims.size() * 12, 160)
					victims.append(actor)
			if not is_instance_valid(eater) or victims.size() < 2:
				return _finish(false, "expected real nodes absent", a)
			to_raise = victims[0]
			to_eat = victims[1]
			raised_id = to_raise.monster_id
			eaten_id = to_eat.monster_id
			a.organica.bestiary.monster_fate_changed.connect(_watch_fate)
			path = SaveStore.recovery_path(a.save_dir)
			SaveStore.test_count_write_path = path
			SaveStore.test_count_write_calls = 0
			stage_tick = Engine.get_physics_frames()
			stage = 2
		2:
			if not h.is_on_floor() or Engine.get_physics_frames() - stage_tick < 5:
				return false
			a._queue_block_checkpoint()
			stage = 3
		3:
			if SaveStore.test_count_write_calls == 0:
				return false
			if SaveStore.test_count_write_calls != 1:
				return _finish(false, "initial checkpoint wrote more than once", a)
			stamp = a._block_checkpoint_last_auto_ms
			prior_digest = FileAccess.get_sha256(path)
			var origin := a.organica_block_mount.stream.origin(room)
			to_raise.global_position = h.global_position + Vector2(12, 0)
			to_eat.global_position = origin + Vector2(394, 160)
			for beast: OrganicaBeast in [to_raise, to_eat]:
				if not beast.receive_hit(DamageInfo.from_player(h.player_slot, 100000, &"coup"), h):
					return _finish(false, "real damage not accepted", a)
			stage_tick = Engine.get_physics_frames()
			stage = 4
		4:
			if Engine.get_physics_frames() - stage_tick < 4:
				return false
			h.intent.zone_pressed = true
			if eater.eat_nearby() < 0:
				return _finish(false, "real eater did not consume corpse", a)
			stage = 5
		5:
			if a.organica.bestiary.fate(raised_id) != OrganicaBestiary.SERVANT:
				return false
			if not a.organica.mark_room(HOST, room, true):
				return _finish(false, "room map mark failed", a)
			last_request_ms = Time.get_ticks_msec()
			requests.append(["map", last_request_ms])
			a._queue_block_checkpoint() # same checkpoint queue used by real chart changes
			stage = 6
		6:
			var now := Time.get_ticks_msec()
			if now - stamp < 1500:
				if SaveStore.test_count_write_calls != 1 or FileAccess.get_sha256(path) != prior_digest or not a._block_checkpoint_due:
					return _finish(false, "rapid events bypassed throttle or cleared pending", a)
				within_window_checked = true
				return false
			if SaveStore.test_count_write_calls < 2:
				return false
			var raw := SaveStore._read_one(path, "reprise")
			var model := OrganicaState.from_dict(raw.get("run", {}).get(TestArena.ORGANICA_FIELD))
			var writes := SaveStore.test_count_write_calls
			var gap := a._block_checkpoint_last_auto_ms - stamp
			var ok: bool = within_window_checked and writes == 2 and gap >= 1500 and requests.size() == 5 \
				and last_request_ms - stamp < 1500 and model != null and not a._block_checkpoint_due \
				and model.bestiary.fate(raised_id) == OrganicaBestiary.SERVANT and model.bestiary.fate(eaten_id) == OrganicaBestiary.EATEN \
				and model.chart(HOST, room)["rooms"][room]["marked"] == true and FileAccess.get_sha256(path) != prior_digest
			if not ok:
				return _finish(false, "five rapid changes did not flush as expected", a)
			auto_verified = true
			last_auto = a._block_checkpoint_last_auto_ms
			if not a.organica.mark_room(HOST, room, false):
				return _finish(false, "manual save mark fixture refused", a)
			a._queue_block_checkpoint()
			manual_ms = Time.get_ticks_msec()
			var pending := a._block_checkpoint_due
			var manual := a.write_recovery(a._room_entry)
			var manual_raw := SaveStore._read_one(path, "reprise")
			var manual_model := OrganicaState.from_dict(manual_raw.get("run", {}).get(TestArena.ORGANICA_FIELD))
			manual_verified = pending and manual and manual_ms - last_auto < 1500 and a._block_checkpoint_last_auto_ms == last_auto \
				and SaveStore.test_count_write_calls == 3 and not a._block_checkpoint_due and manual_model != null \
				and manual_model.chart(HOST, room)["rooms"][room]["marked"] == false
			if not manual_verified:
				return _finish(false, "explicit write did not immediately satisfy pending autosave", a)
			stage = 7
		7:
			if Time.get_ticks_msec() - last_auto < 1700:
				return false
			return _finish(SaveStore.test_count_write_calls == 3 and not a._block_checkpoint_due,
				"five automatic requests coalesced; manual write immediate and not repeated", a)
	return false


func _watch_fate(id: int, from: StringName, to: StringName) -> void:
	if id in [raised_id, eaten_id]:
		requests.append([id, from, to, Time.get_ticks_msec()])


func _finish(ok: bool, label: String, a: TestArena = null) -> bool:
	print("CB40RATE ", JSON.stringify({"ok": ok, "label": label, "stage": stage, "room": room, "changes": requests,
		"initial_ms": stamp, "last_request_delta_ms": last_request_ms - stamp, "writes": SaveStore.test_count_write_calls,
		"second_delta_ms": a._block_checkpoint_last_auto_ms - stamp if a != null else -1, "checked_window": within_window_checked,
		"auto_verified": auto_verified, "manual_verified": manual_verified, "manual_delta_ms": manual_ms - last_auto}))
	quit(0 if ok else 1)
	return true
