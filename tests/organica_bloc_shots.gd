extends Node
## Scène privée de captures : vraie arène et vrai HUD. Pas d'illustration de substitution.
## Captures en jeu ajoute --out=... ; --dry-run-bloc-shots valide seulement les étapes.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const SEED := 51803
const SIZE := Vector2i(1280, 720)
const NATIVE_SIZE := Vector2i(640, 360)
const BUDGET_MS := 75000
const REQUIRED := [
	"01_bloc_salle_depart.png", "02_bloc_passage_bord.png", "03_portail_maintien.png",
	"04_valve_fermee.png", "05_valve_ouverte.png", "06_coeur_blesse.png", "07_minimap_explore.png"
]
const FX_SHOTS := [
	"01_acide_avant.png", "02_acide_active.png", "03_nerveux_annonce.png",
	"04_nerveux_actif.png", "05_depouille.png", "06_serviteur.png"
]
const DUO := "08_duo_meme_zone.png"

var arena: TestArena
var output := "user://captures_organica_bloc"
var dry_run := false
var _effects_shots := false
var _labels: Dictionary = {}
var _deadline := 0
var _done := false
var _part := "lancement"
var _duo_attempted := false


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_deadline = Time.get_ticks_msec() + BUDGET_MS
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			output = arg.substr(6)
		elif arg == "--dry-run-bloc-shots":
			dry_run = true
		elif arg == "--organica-effects-shots":
			_effects_shots = true
	_run.call_deferred()


func _process(_delta: float) -> void:
	if not _done and Time.get_ticks_msec() >= _deadline:
		_finish(false, "délai de capture dépassé (%s)" % _part)


func _run() -> void:
	if OS.has_feature("web") or (DisplayServer.get_name() == "headless" and not dry_run):
		_finish(false, "un rendu Godot avec écran est requis pour écrire de vrais PNG")
		return
	if output.is_empty() or (not dry_run and DirAccess.make_dir_recursive_absolute(
			ProjectSettings.globalize_path(output)) != OK):
		_finish(false, "dossier de sortie inaccessible")
		return
	if not dry_run:
		get_window().size = SIZE
	_part = "arène d’essai, graine fixe"
	if not await _start_trial():
		_finish(false, "le vrai grand bloc n’a pas pu être monté")
		return
	if _effects_shots:
		_part = "effets et dépouille"
		var session := preload("res://tests/organica_bloc_shot_effects.gd").new()
		if not await session.run(self) or _labels.size() != FX_SHOTS.size():
			_finish(false, "un des télésignaux ou états de capture n’a pas été atteint")
			return
		if not dry_run and not _write_legends():
			_finish(false, "captures effets illisibles")
			return
		_finish(true, "effets : simulation sans image" if dry_run else "effets : six PNG vérifiés")
		return
	var stages := [
		["bord", "res://tests/organica_bloc_shot_walk.gd"],
		["portails", "res://tests/organica_bloc_shot_portals.gd"],
		["cœur / mini-carte", "res://tests/organica_bloc_shot_heart.gd"]
	]
	for item: Array in stages:
		_part = item[0]
		if _part == "cœur / mini-carte":
			# Nouveau monde de même graine pour le témoin du cœur. L’IA et les
			# corps du chapitre portails ne déterminent pas le cadrage suivant.
			remove_child(arena)
			arena.queue_free()
			arena = null
			await frames(2)
			if not await _start_trial():
				_finish(false, "second montage réel requis pour le témoin du cœur")
				return
		var script := load(item[1]) as GDScript
		if script == null or not script.can_instantiate():
			_finish(false, "étape non chargeable : %s" % _part)
			return
		var witness: RefCounted = script.new()
		if not await witness.run(self):
			_finish(false, "témoin de jeu non atteint : %s" % _part)
			return
	_part = "duo local (facultatif)"
	if not await _duo():
		if _duo_attempted:
			_finish(false, "le plan duo a été préparé, mais son PNG n’a pas été écrit")
			return
		print("CB42 : duo local non capturé (pas de deux appuis simultanés).")
	_part = "vérification des fichiers et légendes"
	for file: String in REQUIRED:
		if not _labels.has(file):
			_finish(false, "plan obligatoire manquant : " + file)
			return
	if not dry_run and not _write_legends():
		_finish(false, "échec de vérification des PNG ou d’écriture des légendes")
		return
	_finish(true, "simulation sans image" if dry_run else "PNG vérifiés à 1280×720")


func _start_trial() -> bool:
	# La sauvegarde du joueur n'est jamais lue. Utiliser exactement la
	# configuration prévue par MainMenu, dans un nouveau dossier jetable.
	MainMenu.test_organica_block_dir = "user://test_organica_block_cb42_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	var cfg := MainMenu._organica_block_config()
	var storage: String = cfg["save_dir"]
	var world := WorldState.new()
	world.world_seed = SEED
	if not SaveStore.write(SaveStore.world_path(storage), "monde", {"world": world.to_dict()}):
		return false
	arena = ARENA.instantiate() as TestArena
	arena.net_config = cfg
	arena.start_encounter = SectorDefs.START
	arena.organica_rooms = MainMenu.is_organica_web_launch(cfg)
	arena.biome_mode = cfg["biomes"]
	arena.biome_rooms_enabled = cfg["biome_rooms"]
	add_child(arena)
	await frames(5)
	if arena.encounter != BiomeLayout.ORGANICA_WAITING or arena.world.world_seed != SEED \
			or not arena._is_organica_block_trial():
		return false
	var gate := arena.gate_by_id(&"organica_entree")
	if gate == null:
		return false
	# Installation du premier plan uniquement. Tous les gestes capturés sont
	# ensuite produits par les entrées de la vraie arène.
	arena._take_gate(gate)
	await frames(9)
	return is_instance_valid(arena.organica_block_mount) and arena.in_organica_rooms() \
		and arena.hud.organica_minimap.visible


func closeup_room(room: int) -> bool:
	if not is_instance_valid(arena.organica_block_mount) or room < 0:
		return false
	arena.load_sector(StringName("organica_%d" % room), "arrival")
	return is_instance_valid(arena.organica_block_mount) \
		and arena._block_room_for_slot(NetSync.HOST_SLOT) == room


func frames(count: int) -> void:
	for _index: int in count:
		await get_tree().physics_frame


func capture(file: String, legend: String) -> bool:
	if _done or _labels.has(file) or (file not in (FX_SHOTS if _effects_shots else REQUIRED) and (_effects_shots or file != DUO)) or legend.is_empty():
		return false
	if not is_instance_valid(arena.organica_block_mount):
		return false
	# Figer uniquement la vraie arène pendant le readback. Le cadrage, le HUD
	# et l'état de la jauge atteints à l'instant de l'appel ne sont pas fabriqués.
	var before := arena.process_mode
	var protected: Array[Dictionary] = []
	arena.camera.force_update_scroll()
	arena.process_mode = Node.PROCESS_MODE_DISABLED
	if arena.can_process():
		arena.process_mode = before
		return false
	for hero: Hero in arena.present_heroes():
		if not is_instance_valid(hero.health) or hero.is_dead():
			continue
		protected.append({"hero": hero, "time": hero.health.invulnerable_time, "hp": hero.health.hp,
			"feet": hero.global_position, "state": hero.state})
	var settled := true
	for item: Dictionary in protected:
		var hero: Hero = item.hero
		if hero.can_process() or hero.health.can_process():
			settled = false
			break
		hero.health.invulnerable_time = 0.0
		hero.queue_redraw()
	var rendered: Image
	if settled:
		if not dry_run:
			for pass_index: int in 2:
				await get_tree().process_frame
				await RenderingServer.frame_post_draw
			rendered = get_viewport().get_texture().get_image()
		else:
			await get_tree().process_frame
	for item: Dictionary in protected:
		var hero: Hero = item.hero
		settled = settled and hero.health.hp == item.hp and hero.global_position == item.feet and hero.state == item.state \
			and not hero.health.is_invulnerable()
		hero.health.invulnerable_time = item.time
		hero.queue_redraw()
	arena.process_mode = before
	if not settled or _done:
		return false
	if not dry_run:
		if rendered == null or rendered.is_empty() or rendered.get_size() not in [NATIVE_SIZE, SIZE]:
			return false
		if rendered.get_size() == NATIVE_SIZE:
			rendered.resize(SIZE.x, SIZE.y, Image.INTERPOLATE_NEAREST)
		if rendered.save_png(output.path_join(file)) != OK:
			return false
	_labels[file] = legend
	print("CB42 SHOT ", file, " | ", legend)
	return true


func _duo() -> bool:
	var a := arena
	if a == null or a.net.mode != NetSync.Mode.SOLO or not is_instance_valid(a.organica_block_mount):
		return false
	var room := a._block_room_for_slot(NetSync.HOST_SLOT)
	if not closeup_room(room):
		return false
	var mount := a.organica_block_mount
	var h := a.local_hero()
	var at := mount.stream.origin(room)
	var first := mount.recovery_foot(room, at + Vector2(220, 160))
	var second := mount.recovery_foot(room, first + Vector2(54, 0), first)
	if not first.is_finite() or not second.is_finite() or first.distance_to(second) > 160.0:
		return false
	var guest := a.spawn_guest(&"mage")
	if guest == null:
		return false
	for slot: Hero in [h, guest]:
		slot.use_device_input = false
		slot.health.grant_invulnerability(10.0)
	a._block_record_room(NetSync.GUEST_SLOT, room)
	h.enter_biome_room(first)
	guest.enter_biome_room(second)
	await frames(14)
	if not h.is_on_floor() or not guest.is_on_floor():
		return false
	_duo_attempted = true
	return await capture(DUO, "Le Sabreur et la Mage dans une même salle, en mise en place locale sans réseau.")


func _write_legends() -> bool:
	# Une réussite implique des PNG relisibles, pas un ancien artefact vide.
	for file: String in _labels:
		var picture := Image.load_from_file(output.path_join(file))
		if picture == null or picture.is_empty() or picture.get_size() != SIZE:
			return false
	var file := FileAccess.open(output.path_join("legendes.json"), FileAccess.WRITE)
	if file == null:
		return false
	file.store_string(JSON.stringify(_labels, "  ") + "\n")
	file.flush()
	var ok := file.get_error() == OK
	file.close()
	return ok


func _finish(ok: bool, message: String) -> void:
	if _done:
		return
	_done = true
	print("CB42_RESULT ", JSON.stringify({"ok": ok, "mode": "dry-run" if dry_run else "png",
		"message": message, "shots": _labels.keys()}))
	get_tree().quit(0 if ok else 1)
