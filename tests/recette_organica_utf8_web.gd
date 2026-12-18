extends Node
## Fabrique deux sauvegardes de synthèse avec les écrivains du jeu, hors navigateur.
## L’arène est la vraie scène ; seuls le dossier, la graine et le reçu sont pilotés.
const ARENA := preload("res://scenes/arena/test_arena.tscn")
const FILES := ["monde.sav", "profil.sav", "reprise.sav", "reprise.sav.defaite"]

func _ready() -> void:
	_generate.call_deferred()

func _generate() -> void:
	var args := OS.get_cmdline_user_args()
	if args.size() != 1 or not args[0].is_absolute_path() or OS.has_feature("web"):
		_fail("un dossier de sortie absolu (PC, hors export) est requis")
		return
	var target := String(args[0])
	if DirAccess.dir_exists_absolute(target) or FileAccess.file_exists(target):
		_fail("le dossier de sortie doit être neuf")
		return
	var dir := "user://test_organica_web_fixtures_%d" % Time.get_ticks_usec()
	var path := SaveStore.recovery_path(dir)
	GameSettings.ensure_loaded()
	MainMenu.force_organica_web = true
	MainMenu.test_organica_web_dir = dir
	if not SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 12345}}):
		_fail("graine non écrite")
		return
	var arena := ARENA.instantiate() as TestArena
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.organica_rooms = true
	arena.net_config = {"mode": "solo", "organica_web_trial": true, "save_dir": dir,
		"hero": &"sabreur", "guide": false, "no_journal": true, "recovery": "resume"}
	add_child(arena)
	var snap := SaveStore.read(path, "reprise")
	var run := snap.get("run", {}) as Dictionary
	var run_id := String(run.get(SaveStore.DEFEAT_RUN_ID, ""))
	if arena.encounter != BiomeLayout.ORGANICA_WAITING or run_id.length() != 32 \
			or arena.recovery_problem(snap) != "":
		_fail("le seuil initial ne désigne pas le hall valide")
		return
	if not SaveStore.record_recovery_defeat(path, 12345, int(run["expedition"]), [], run_id):
		_fail("reçu de défaite non écrit")
		return
	if not SaveStore.apply_recovery_defeat(path, snap).get("failed", false):
		_fail("le reçu valide ne s’applique pas au seuil sain")
		return
	if not _copy(dir, target.path_join("terminal_valid")):
		_fail("copie terminal_valid")
		return
	snap["world"] = "format-incompatible"
	if not SaveStore.write(path, "reprise", snap, false, false) or not _copy(dir, target.path_join("incompatible")):
		_fail("construction incompatible")
		return
	if SaveStore.apply_recovery_defeat(path, snap).get("failed", false):
		_fail("le reçu ne doit pas s’appliquer à un en-tête incompatible")
		return
	print("CB19 FIXTURES : terminal_valid + incompatible")
	get_tree().quit()

func _copy(from: String, to: String) -> bool:
	if DirAccess.make_dir_recursive_absolute(to) != OK:
		return false
	for file: String in FILES:
		var source := ProjectSettings.globalize_path(from.path_join(file))
		if DirAccess.copy_absolute(source, to.path_join(file)) != OK:
			return false
	return true

func _fail(reason: String) -> void:
	push_error("CB19 FIXTURES : " + reason)
	get_tree().quit(1)
