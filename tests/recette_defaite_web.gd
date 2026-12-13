extends Node
## Scène de recette optionnelle, exclue de l'export normal.
## N'est la scène de démarrage que dans une copie temporaire d'export.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const DIR := "user://recette_defaite_web"
var _arena: TestArena
var _awaiting_death := false
var _death_callback: JavaScriptObject
var _fallback_phase := false
var _held_in_room := false
var _observing_fallback := false


func _ready() -> void:
	set_process(false)
	if OS.has_feature("web"):
		_start.call_deferred()


func _start() -> void:
	GameSettings.ensure_loaded()
	var phase: Variant = JavaScriptBridge.eval("new URLSearchParams(location.search).get('phase')", true)
	var path := SaveStore.recovery_path(DIR)
	var raw := SaveStore.read(path, "reprise")
	_arena = ARENA.instantiate() as TestArena
	_arena.start_encounter = SectorDefs.START
	_arena.biome_mode = true
	_arena.biome_rooms_enabled = true
	_arena.net_config = {"mode": "solo", "net_test": "recette_defaite_web", "recovery": "resume",
		"save_dir": DIR, "hero": &"sabreur"}
	add_child(_arena)
	if phase in ["prepare", "prepare_fallback"]:
		_fallback_phase = phase == "prepare_fallback"
		_arena._take_gate(_arena.gate_by_id(&"exit_a"))
		_awaiting_death = _arena.encounter == BiomeLayout.ENTRY and SaveStore.recovery_exists(DIR)
		_report({"step": "ready" if _awaiting_death else "invalid",
			"db_path": ProjectSettings.globalize_path(path)})
		_death_callback = JavaScriptBridge.create_callback(_die_from_browser)
		var browser := JavaScriptBridge.get_interface("window")
		browser.__recetteDefaiteNow = _death_callback
	else:
		var exp_id: int = int(raw.get("run", {}).get("expedition", 0))
		var log := _arena.world.expedition_log.filter(func(e: Dictionary) -> bool: return e.get("expedition") == exp_id)
		_report({"step": "reopened", "old_primary_healthy": exp_id > 0 and not raw.get("failed", false),
			"at_refuge": _arena.encounter == SectorDefs.START,
			"one_defeat": log.size() == 1 and log[0].get("outcome") == "echec",
			"checkpoint_closed": not SaveStore.recovery_exists(DIR)})


func _die_from_browser(_args: Array) -> void:
	if not _awaiting_death:
		return
	_awaiting_death = false
	var path := SaveStore.recovery_path(DIR)
	if _fallback_phase and DirAccess.make_dir_absolute(path + ".tmp") != OK:
		_report({"step": "invalid", "problem": "obstruction du principal impossible"})
		return
	var hero := _arena.local_hero()
	hero.health.invulnerable_time = 0.0
	hero.receive_hit(DamageInfo.make(hero.health.max_hp + 1, &"recette_defaite_web"), null)
	# Figer uniquement le délai de retour, après le passage par le vrai
	# signal de défaite, pour que le navigateur ferme réellement cet état.
	if _fallback_phase:
		_arena._respawn_timer = 0.05  # seulement la recette : observer le blocage à 0 en temps réel
		_observing_fallback = true
		set_process(true)
	else:
		_arena.set_physics_process(false)
	var stored := SaveStore.read(path, "reprise")
	_report({"step": "fallen", "before_refuge": _arena.encounter == BiomeLayout.ENTRY and _arena._respawn_timer > 0.0,
		"failed_in_memory": stored.get("failed", false),
		"idb_status": SaveStore.web_recovery_status(path),
		"receipt_status": SaveStore.web_recovery_status(path + ".defaite"),
		"waiting": _arena._web_defeat_waiting,
		"waiting_hint": _arena.hud.banner == TestArena.WEB_DEFEAT_WAIT_HINT,
		"local_receipts": JavaScriptBridge.eval("Object.keys(localStorage).filter(k => k.startsWith('rb:defaite:')).length", true)})


func _process(_delta: float) -> void:
	if not _observing_fallback:
		return
	var path := SaveStore.recovery_path(DIR)
	if not _held_in_room and _arena._web_defeat_waiting and _arena._respawn_timer == 0.0:
		_held_in_room = _arena.encounter == BiomeLayout.ENTRY
		_arena.set_physics_process(false)
		JavaScriptBridge.eval("window.__recetteDefaite.held_in_room = " + JSON.stringify(_held_in_room), true)
	elif _held_in_room and not _arena._web_defeat_waiting:
		_report({"step": "receipt_settled", "value": SaveStore.web_recovery_status(path + ".defaite"),
			"still_in_room": _arena.encounter == BiomeLayout.ENTRY,
			"may_close": _arena.hud.banner != TestArena.WEB_DEFEAT_WAIT_HINT,
			"main_healthy": not SaveStore.read(path, "reprise").get("failed", false)})
		set_process(false)


func _report(fields: Dictionary) -> void:
	JavaScriptBridge.eval("window.__recetteDefaite = " + JSON.stringify(fields), true)
