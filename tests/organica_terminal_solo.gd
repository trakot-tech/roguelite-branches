extends SceneTree
## Lance la vraie arène solo pour la recette inter-processus du scénario 74.
## Le raccourci de test du menu ne sélectionne pas les salles solo.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const DRIVER := preload("res://tests/net_test_driver.gd")


func _initialize() -> void:
	_start.call_deferred()


func _start() -> void:
	var dir := ""
	var scenario := ""
	var fixture := ""
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--save-dir="):
			dir = arg.trim_prefix("--save-dir=")
		if arg.begins_with("--terminal-fixture="):
			fixture = arg.trim_prefix("--terminal-fixture=")
		if arg.begins_with("--net-test="):
			scenario = arg.trim_prefix("--net-test=")
	if dir.is_empty() or scenario not in ["organica_terminal_cut", "organica_terminal_resume"]:
		quit(2)
		return
	if scenario == "organica_terminal_cut":
		var sample := SaveStore.read(SaveStore.recovery_path(fixture), "reprise")
		var sample_world: Dictionary = sample.get("world", {})
		var seed_value: Variant = sample_world.get("world_seed")
		if not seed_value is int or not SaveStore.write(SaveStore.world_path(dir), "monde",
				{"world": {"world_seed": seed_value}}):
			quit(2)
			return
	var arena := ARENA.instantiate() as TestArena
	arena.net_config = {"mode": "solo", "net_test": scenario, "hero": &"sabreur",
		"dev": true, "organica_trial": true, "save_dir": dir, "recovery": "resume"}
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.organica_rooms = true
	var driver := DRIVER.new()
	driver.name = "NetTestDriver"
	driver.scenario = scenario
	arena.add_child(driver)
	root.add_child(arena)
	current_scene = arena
