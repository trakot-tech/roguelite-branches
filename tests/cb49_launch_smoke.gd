extends Node
## Native test of actual MainMenu._ready -> _launch -> TestArena. No injected ON config.
const MENU := preload("res://scenes/ui/main_menu.tscn")
const SEED := 51803

func _ready() -> void:
	OrganicaBlockMount.living_flesh_all = false  # contrôle de l'ancien interrupteur du pilote seul
	_run.call_deferred()

func _run() -> void:
	if OS.has_feature("web") or not OS.get_environment("XDG_DATA_HOME").begins_with("/tmp/cb49-smoke-"):
		_finish(false, "use a fresh /tmp/cb49-smoke-* XDG_DATA_HOME")
		return
	var expected := OS.get_cmdline_user_args().has("--expect-cb49")
	if not OS.get_cmdline_user_args().has(MainMenu.ORGANICA_SPRITE_FLAG):
		# OFF uses the same world seed but a different, isolated vanilla trial.
		var world := WorldState.new()
		world.world_seed = SEED
		if not SaveStore.write(SaveStore.world_path(MainMenu.organica_block_save_dir()), "monde", {"world": world.to_dict()}):
			_finish(false, "OFF fixture unavailable")
			return
	add_child(MENU.instantiate())
	for i: int in range(50):
		await get_tree().physics_frame
		var arena := get_tree().root.get_node_or_null("TestArena") as TestArena
		if arena == null or (arena.encounter != BiomeLayout.ORGANICA_WAITING and arena.organica_block_mount == null):
			continue
		var correct := arena.world.world_seed == SEED and arena.net.mode == NetSync.Mode.SOLO \
			and MainMenu.is_organica_sprite_pilot(arena.net_config) == expected
		if not correct:
			_finish(false, "menu ignored flag, seed or mode")
			return
		if arena.encounter == BiomeLayout.ORGANICA_WAITING:
			var gate := arena.gate_by_id(&"organica_entree")
			if gate == null:
				continue
			arena._take_gate(gate)
		for j: int in range(12):
			await get_tree().physics_frame
		var mount := arena.organica_block_mount
		if mount == null or (mount._sprite_pilot_room >= 0) != expected:
			_finish(false, "block ignored opt-in")
			return
		var room := mount.choose_sprite_pilot_room()
		if not mount.show_room(room):
			_finish(false, "cannot inspect target")
			return
		var count := 0
		for id: int in mount.zone_ids():
			for skin: TerrainSkin in mount._zones[id]["terrain"]:
				if skin.get_node_or_null("SpriteViscera") != null:
					if not expected or id != room or skin.solid_layer.visible:
						_finish(false, "unscoped art")
						return
					count += 1
		var dir_ok := (arena.save_dir == MainMenu.ORGANICA_SPRITE_SAVE_DIR) == expected
		_finish(dir_ok and (count > 0) == expected, "seed=%s room=%s art_cells=%s isolated=%s" %
			[arena.world.world_seed, room, count, arena.save_dir])
		return
	_finish(false, "menu did not reach Organica")

func _finish(ok: bool, why: String) -> void:
	print("CB49 MENU %s %s" % [ok, why])
	get_tree().quit(0 if ok else 1)
