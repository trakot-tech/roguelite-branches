extends Node
## Robot de captures pour la relecture des finitions de la version fusionnée. Rendu réel (jamais headless) :
##   godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
##     res://tests/fusion_shots.tscn -- --out=<dossier>
## (workflow .github/workflows/captures.yml, scène res://tests/fusion_shots.tscn). Réglages écrits dans un fichier
## à part. Chaque capture = NN_sujet.png (agrandie x2, fond 640x360 -> 1280x720) ; out/rapport.txt liste les
## « ÉCHEC sujet : raison ». Une étape qui échoue écrit quand même un PNG ; garde-fou de temps par étape et global.
##
## Captures (dans cet ordre ; NN croît à chaque PNG) :
##  1. Titre : titre_phase_title, titre_phase_zoom (mi-zoom), titre_menu (écran principal).
##  2. Refuge bourg (arène solo net_test, biome_mode, Cloisons forcées, Sabreur) : refuge_home,
##     refuge_pied_escalier, refuge_voie_haute_mannequin, refuge_vernelle_halo, refuge_forgeronne_halo,
##     refuge_bord_puits, refuge_grille_cretes, refuge_grille_foret, refuge_maisons_sabreur.
##  5. Combos de Bobby contre le mannequin du Refuge (un PNG au coup qui porte : milieu du CCCC ; coup le plus
##     lourd du CTT et du CCCT) : combo_<sabreur|mage|faucheuse>_<cccc|ctt|ccct>.
##  3. Puits : puits_saut_refuge, cloisons_chute, cloisons_reception_eau.
##  4. Cloisons : cloisons_milieu_carte, cloisons_corde, cloisons_haut_seuil_foret, foret_arrivee.
##  2b. Mage puis Faucheuse (une arène chacun) : refuge_maisons_<mage|faucheuse> puis leurs 3 combos.

const ARENA: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const MENU: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const UPSCALE: int = 2
const STEP_MS: int = 100000
const TOTAL_MS: int = 1380000
const HOUSES_X: float = 1050.0
const HIT_LIMIT: int = 400
const HIT_TAIL: int = 40
const HIT_HOLD_PAUSE: int = 60

var _out_dir: String = "user://captures_fusion"
var _report: PackedStringArray = []
var _failures: int = 0
var _count: int = 0
var _shots_in_step: int = 0
var _t0: int = 0
var _deadline: int = 0
var _aborted: bool = false
var _arena: TestArena
var _hit_images: Array = []
var _want_snap: bool = false
var _snap_amount: int = 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			_out_dir = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(_out_dir)
	_t0 = Time.get_ticks_msec()
	GameSettings.path_override = "user://fusion_shots_reglages.cfg"
	GameSettings.ensure_loaded()
	GameSettings.intro_seen = true
	_write_report()
	await _run()
	_finish()


func _process(_delta: float) -> void:
	if Time.get_ticks_msec() - _t0 > TOTAL_MS + 60000:
		_report.append("ÉCHEC global : garde-fou de temps dépassé, arrêt forcé")
		_write_report()
		get_tree().quit(1)


func _run() -> void:
	await _step("titre_phase_title", _step_title)
	# Refuge, Sabreur : visite complète puis combos, puis le saut dans le puits (sens unique).
	await _step("refuge_arene_sabreur", _open_arena.bind(&"sabreur"))
	await _step("refuge_home", _shot_home)
	await _step("refuge_pied_escalier", _shot_stair)
	await _step("refuge_voie_haute_mannequin", _shot_upper)
	await _step("refuge_vernelle_halo", _shot_vernelle)
	await _step("refuge_forgeronne_halo", _shot_forgeronne)
	await _step("refuge_bord_puits", _shot_well_edge)
	await _step("refuge_grille_cretes", _shot_gate_cretes)
	await _step("refuge_grille_foret", _shot_gate_foret)
	await _step("refuge_maisons_sabreur", _shot_houses.bind("sabreur"))
	await _combos(&"sabreur")
	await _step("puits_saut_refuge", _shot_jump)
	await _step("cloisons_chute", _shot_fall)
	await _step("cloisons_reception_eau", _shot_landing)
	await _step("cloisons_milieu_carte", _shot_mid_map)
	await _step("cloisons_corde", _shot_rope)
	await _step("cloisons_haut_seuil_foret", _shot_threshold)
	await _step("foret_arrivee", _shot_forest)
	await _close_arena()
	for id: StringName in [&"mage", &"faucheuse"]:
		await _step("refuge_arene_%s" % id, _open_arena.bind(id))
		await _step("refuge_maisons_%s" % id, _shot_houses.bind(String(id)))
		await _combos(id)
		await _close_arena()


func _finish() -> void:
	_report.append("Fin : %d captures, %d échec(s), %d s" % [_count, _failures, roundi(float(Time.get_ticks_msec() - _t0) / 1000.0)])
	_write_report()
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://fusion_shots_reglages.cfg"))
	get_tree().quit(1 if _count == 0 else 0)


# --- Mécanique d'étape -------------------------------------------------------------------------

## Joue une étape sous garde-fou : si elle ne produit aucun PNG, une capture de repli est écrite.
func _step(sujet: String, action: Callable) -> void:
	_aborted = false
	_shots_in_step = 0
	_deadline = Time.get_ticks_msec() + STEP_MS
	if Time.get_ticks_msec() - _t0 > TOTAL_MS:
		_fail(sujet, "budget de temps global épuisé, étape sautée")
	else:
		await action.call()
	if _aborted:
		_fail(sujet, "garde-fou de temps de l'étape dépassé")
	if _shots_in_step == 0:
		_aborted = false
		await _shot(sujet)


func _fail(sujet: String, raison: String) -> void:
	_failures += 1
	_report.append("ÉCHEC %s : %s" % [sujet, raison])
	_write_report()
	push_warning("ÉCHEC %s : %s" % [sujet, raison])


func _write_report() -> void:
	var f := FileAccess.open(_out_dir.path_join("rapport.txt"), FileAccess.WRITE)
	if f == null:
		return
	f.store_string("# fusion_shots : échecs et bilan\n" + "\n".join(_report) + "\n")
	f.close()


func _frames(count: int) -> void:
	for i: int in count:
		if _aborted:
			return
		if Time.get_ticks_msec() > _deadline:
			_aborted = true
			return
		await get_tree().physics_frame


func _save(image: Image, sujet: String) -> void:
	_count += 1
	_shots_in_step += 1
	var size: Vector2i = image.get_size()
	image.resize(size.x * UPSCALE, size.y * UPSCALE, Image.INTERPOLATE_NEAREST)
	var path: String = _out_dir.path_join("%02d_%s.png" % [_count, sujet])
	var err: int = image.save_png(path)
	if err != OK:
		_fail(sujet, "écriture du PNG impossible (%s)" % error_string(err))
	print("capture : ", path)


func _shot(sujet: String) -> void:
	await RenderingServer.frame_post_draw
	_save(get_viewport().get_texture().get_image(), sujet)


## Séquence (animation de contrôle) : une image sur `step` dans _out_dir/sequences/<nom>_NNN.png, à l'échelle 1.
func _seq(name: String, index: int) -> void:
	await RenderingServer.frame_post_draw
	var dir: String = _out_dir.path_join("sequences")
	DirAccess.make_dir_recursive_absolute(dir)
	get_viewport().get_texture().get_image().save_png(dir.path_join("%s_%03d.png" % [name, index]))


func _on_post_draw() -> void:
	if not _want_snap:
		return
	_want_snap = false
	_hit_images.append([get_viewport().get_texture().get_image(), _snap_amount])
	_snap_amount = 0


# --- Titre -------------------------------------------------------------------------------------

func _new_menu() -> MainMenu:
	var menu: MainMenu = MENU.instantiate()
	add_child(menu)
	return menu


func _step_title() -> void:
	var menu: MainMenu = _new_menu()
	await _frames(40)
	if menu._phase != MainMenu.Phase.TITLE:
		_fail("titre_phase_title", "le menu n'est pas en phase TITLE (phase %d)" % menu._phase)
	await _shot("titre_phase_title")
	# Mi-zoom : même mise en route que le départ solo, sans lancer l'arène (dry_run : simple signal).
	menu.dry_run = true
	menu._departure = {}
	menu._transition_time = 0.0
	menu._phase = MainMenu.Phase.ZOOM
	menu._veil.hide()
	for screen: Control in menu._screens.values():
		screen.hide()
	# Séquence du zoom (une image sur 3) jusqu'à mi-course, puis la capture fixe, puis la fin du zoom.
	for i: int in 17:
		await _seq("titre_zoom", i)
		await _frames(3)
	if menu._phase != MainMenu.Phase.ZOOM:
		_fail("titre_phase_zoom", "le zoom est déjà terminé (phase %d)" % menu._phase)
	await _shot("titre_phase_zoom")
	for i: int in range(17, 34):
		if menu._phase != MainMenu.Phase.ZOOM:
			break
		await _seq("titre_zoom", i)
		await _frames(3)
	menu.queue_free()
	_aborted = false
	await _frames(3)
	# Écran principal : une touche à l'écran titre.
	menu = _new_menu()
	await _frames(40)
	var press := InputEventKey.new()
	press.pressed = true
	press.keycode = KEY_ENTER
	press.physical_keycode = KEY_ENTER
	menu._input(press)
	await _frames(12)
	if menu._phase != MainMenu.Phase.MENU:
		_fail("titre_menu", "la touche n'a pas ouvert le menu (phase %d)" % menu._phase)
	await _shot("titre_menu")
	menu.queue_free()
	await _frames(3)


# --- Arène du Refuge --------------------------------------------------------------------------

func _h() -> Hero:
	return _arena.hero_for_slot(NetSync.HOST_SLOT)


func _open_arena(hero_id: StringName) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.biome_rooms_enabled = true
	arena.refuge_bourg = true
	arena.cloisons_route = TestArena.ROUTE_CLOISONS
	arena.auto_respawn = false
	arena.quit_after_abandon = false
	arena.net_config = {"net_test": true, "hero": hero_id}
	if hero_id == &"faucheuse":
		# La Faucheuse est verrouillée sans la quête (âmes des trois biomes + boss secret) : profil de test débloqué.
		var souls: Dictionary = {}
		for biome: Variant in ReaperQuest.MINIBOSS_BY_BIOME:
			souls[String(biome)] = true
		arena.net_config["test_profile"] = {"reaper_quest": {"souls": souls, "secret_boss_defeated": true}}
	arena.get_node("Hero").use_device_input = false
	add_child(arena)
	_arena = arena
	await _frames(30)
	if _arena.hud.is_help_visible():
		_arena.hud.toggle_help()
	_arena.npc_talk.read_device = false
	var h: Hero = _h()
	if h == null or _arena.encounter != SectorDefs.START or _arena.sector_def().get("bourg", false) != true:
		_fail("refuge_arene_%s" % hero_id, "le Refuge bourg n'est pas chargé")
	elif String(h.data.hero_id) != String(hero_id):
		_fail("refuge_arene_%s" % hero_id, "héros obtenu : %s" % h.data.hero_id)


func _close_arena() -> void:
	if is_instance_valid(_arena):
		_arena.queue_free()
	_arena = null
	_aborted = false
	await get_tree().physics_frame
	await get_tree().physics_frame
	await get_tree().physics_frame


## Pose les pieds du héros, le laisse retomber et recentre la caméra (sans lissage).
func _look(pos: Vector2, face: int = 1, settle: int = 14) -> void:
	var h: Hero = _h()
	if h == null:
		return
	h.global_position = pos
	h.velocity = Vector2.ZERO
	h.facing = face
	h.intent.move = 0.0
	await _frames(2)
	_arena.camera.reset_smoothing()
	await _frames(settle)


func _shot_home() -> void:
	await _look(RefugeBourg.HOME, 1, 30)
	await _shot("refuge_home")


func _shot_stair() -> void:
	await _look(Vector2(RefugeBourg.STAIR_FOOT.x + 10.0, RefugeBourg.FLOOR_Y), -1)
	await _shot("refuge_pied_escalier")


func _shot_upper() -> void:
	await _look(Vector2(RefugeBourg.MANNEQUIN.x - 48.0, RefugeBourg.STAIR_TOP.y - 1.0), 1)
	await _shot("refuge_voie_haute_mannequin")


func _shot_npc(npc: StringName, sujet: String, dx: float, face: int) -> void:
	var feet: Vector2 = Vector2.ZERO
	for row: Dictionary in RefugeBourg.NPCS:
		if row["id"] == npc:
			feet = row["feet"]
	await _look(Vector2(feet.x + dx, RefugeBourg.FLOOR_Y), face, 40)
	if _arena.npc_talk.halo_npc == null:
		_fail(sujet, "aucun halo allumé près de %s" % npc)
	elif _arena.npc_talk.halo_npc.npc_id != npc:
		_fail(sujet, "halo sur %s au lieu de %s" % [_arena.npc_talk.halo_npc.npc_id, npc])
	await _shot(sujet)


func _shot_vernelle() -> void:
	await _shot_npc(&"vernelle", "refuge_vernelle_halo", -26.0, 1)


func _shot_forgeronne() -> void:
	await _shot_npc(&"forgeronne", "refuge_forgeronne_halo", 28.0, -1)


func _shot_well_edge() -> void:
	await _look(Vector2(RefugeBourg.WELL_X - RefugeBourg.WELL_OUTER - 14.0, RefugeBourg.FLOOR_Y), 1)
	await _shot("refuge_bord_puits")


func _shot_gate_cretes() -> void:
	var rect: Rect2 = RefugeBourg.GATE_CRETES
	await _look(Vector2(rect.end.x + 28.0, rect.end.y - 1.0), -1)
	await _shot("refuge_grille_cretes")


func _shot_gate_foret() -> void:
	await _look(Vector2(RefugeBourg.WALL_RIGHT - 60.0, RefugeBourg.FLOOR_Y), 1)
	await _shot("refuge_grille_foret")


func _shot_houses(hero_name: String) -> void:
	await _look(Vector2(HOUSES_X, RefugeBourg.FLOOR_Y), 1, 20)
	await _shot("refuge_maisons_%s" % hero_name)


# --- Combos contre le mannequin du Refuge ------------------------------------------------------

func _combos(id: StringName) -> void:
	for seq: String in ["CCCC", "CTT", "CCCT"]:
		await _step("combo_%s_%s" % [id, seq.to_lower()], _combo.bind(id, seq))


func _dummy() -> TrainingDummy:
	for n: Node in _arena.actors.get_children():
		if n is TrainingDummy:
			return n as TrainingDummy
	return null


## Joue la suite d'appuis image par image (comme tests/p04_combat_driver.gd) et garde une image par coup qui touche.
func _combo(id: StringName, sequence: String) -> void:
	var sujet: String = "combo_%s_%s" % [id, sequence.to_lower()]
	var dummy: TrainingDummy = _dummy()
	if dummy == null:
		_fail(sujet, "mannequin du Refuge introuvable")
		return
	# Face au mannequin (cour haute), à 34 px, après une pause qui réinitialise la chaîne.
	await _look(Vector2(dummy.global_position.x - 34.0, dummy.global_position.y - 1.0), 1, 4)
	await _frames(HIT_HOLD_PAUSE)
	var hero: Hero = _h()
	_hit_images.clear()
	_want_snap = false
	var on_hit := func(info: DamageInfo, _hp: int) -> void:
		_want_snap = true
		_snap_amount = maxi(_snap_amount, info.amount)
	dummy.health.damaged.connect(on_hit)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	var index: int = 0
	var wait_until: int = 0
	var done_at: int = -1
	for frame: int in HIT_LIMIT:
		await _frames(1)
		if _aborted:
			break
		hero.intent.attack_held = false
		hero.intent.heavy_held = false
		var free: bool = hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE
		if index < sequence.length() and frame >= wait_until and (free or frame == 0):
			var letter: String = sequence[index]
			index += 1
			if letter == "C":
				hero.intent.attack_pressed = true
				hero.intent.attack_held = true
			else:
				hero.intent.heavy_pressed = true
				hero.intent.heavy_held = true
			wait_until = frame + 1
		if index >= sequence.length() and done_at < 0:
			done_at = frame
		if done_at >= 0 and frame >= done_at + HIT_TAIL:
			break
	if dummy.health.damaged.is_connected(on_hit):
		dummy.health.damaged.disconnect(on_hit)
	RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	_want_snap = false
	if _hit_images.is_empty():
		_fail(sujet, "aucun coup n'a touché le mannequin ; capture de repli")
		_aborted = false
		await _shot(sujet)
		return
	var pick: int = _hit_images.size() >> 1
	if sequence != "CCCC":
		var best: int = -1
		for i: int in _hit_images.size():
			if int(_hit_images[i][1]) >= best:
				best = int(_hit_images[i][1])
				pick = i
	_save(_hit_images[pick][0], sujet)
	if _aborted:
		return
	_hit_images.clear()


# --- Puits et Cloisons -------------------------------------------------------------------------

func _shot_jump() -> void:
	await _look(Vector2(RefugeBourg.WELL_X, 150.0), 1, 8)
	await _shot("puits_saut_refuge")


func _shot_fall() -> void:
	var n: int = 0
	for i: int in 240:
		if _arena.encounter == PuitsCloisons.ID:
			break
		if i % 2 == 0:
			await _seq("chute_puits", n)
			n += 1
		await _frames(1)
	# Suite de la séquence dans le gouffre : la réception doit se lire comme la même chute.
	for k: int in 30:
		if _arena.encounter != PuitsCloisons.ID:
			break
		await _seq("chute_puits", n)
		n += 1
		await _frames(2)
	if _arena.encounter != PuitsCloisons.ID:
		_fail("cloisons_chute", "la chute n'a pas mené aux Puits Cloisons (salle : %s)" % _arena.encounter)
		await _shot("cloisons_chute")
		return
	await _frames(10)
	await _shot("cloisons_chute")


func _shot_landing() -> void:
	var h: Hero = _h()
	for i: int in 400:
		h = _h()
		if h != null and h.is_on_floor() and h.global_position.y > 480.0:
			break
		await _frames(1)
	h = _h()
	if h == null or not h.is_on_floor():
		_fail("cloisons_reception_eau", "le héros n'a pas atterri")
	elif not PuitsCloisons.WATER.grow(30.0).has_point(h.global_position):
		_fail("cloisons_reception_eau", "réception hors de l'eau : %s" % h.global_position)
	await _frames(4)
	await _shot("cloisons_reception_eau")


## Pieds sur la face de sol (presque plate) la plus proche de x.
func _floor_near(x: float, y_hint: float) -> Vector2:
	var best: Vector2 = Vector2(x, y_hint)
	var best_d: float = INF
	var data: Dictionary = PuitsCloisons.load_data()
	if data.is_empty():
		return best
	for row: Array in data["segments"]:
		var a: Vector2 = row[0]
		var b: Vector2 = row[1]
		if not PuitsCloisons.is_floor_facing(row[2]) or PuitsCloisons.slope_deg(a, b) > 8.0 or absf(b.x - a.x) < 40.0:
			continue
		var c: Vector2 = (a + b) * 0.5
		var d: float = absf(c.x - x) + absf(c.y - y_hint) * 0.5
		if d < best_d:
			best_d = d
			best = c + Vector2(0.0, -1.0)
	return best


func _shot_mid_map() -> void:
	await _look(_floor_near(PuitsCloisons.MAP_SIZE.x * 0.5, PuitsCloisons.MAP_SIZE.y * 0.5), 1, 20)
	await _shot("cloisons_milieu_carte")


func _shot_rope() -> void:
	await _look(Vector2(PuitsCloisons.ROPE_X, PuitsCloisons.ROPE.end.y - 20.0), 1, 4)
	var h: Hero = _h()
	h.intent.aim = Vector2(0.0, -1.0)
	await _frames(70)
	if not h.on_rope:
		_fail("cloisons_corde", "le héros n'a pas attrapé la corde (pos %s)" % h.global_position)
	h.intent.aim = Vector2.ZERO
	await _frames(10)
	_arena.camera.reset_smoothing()
	await _frames(6)
	await _shot("cloisons_corde")
	h.intent.aim = Vector2.ZERO


func _shot_threshold() -> void:
	var h: Hero = _h()
	h.intent.aim = Vector2.ZERO
	# Margelle est : sol y 188, à gauche du seuil (x 2356).
	await _look(Vector2(PuitsCloisons.THRESHOLD_FORET.position.x - 36.0, 188.0), 1, 24)
	await _shot("cloisons_haut_seuil_foret")


func _shot_forest() -> void:
	var h: Hero = _h()
	h.intent.move = 1.0
	var start_room: StringName = _arena.encounter
	for i: int in 240:
		if _arena.encounter != start_room:
			break
		await _frames(1)
	if _arena.encounter == start_room:
		_fail("foret_arrivee", "le seuil n'a pas mené à la Forêt (salle : %s)" % _arena.encounter)
		await _shot("foret_arrivee")
		return
	h = _h()
	if h != null:
		h.intent.move = 0.0
	await _frames(40)
	await _shot("foret_arrivee")
