extends SceneTree
## Recette CB17 P1/P5 : profil valide généré par le moteur, puis résultat
## d'archivage refusé simulé en mémoire. Aucun fichier illisible ni profil réel.
const ARENA := preload("res://scenes/arena/test_arena.tscn")
var checks := 0
var failures := 0
var sandbox := "user://test_cb17_guards_%d" % Time.get_ticks_usec()


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _actions(false)
	await _actions(true)
	await _guest_notice()
	print("CB17 garde profil : %d ok, %d échec(s)" % [checks - failures, failures])
	quit(1 if failures else 0)


func _valid_fixture(dir: String) -> String:
	DirAccess.make_dir_recursive_absolute(dir)
	var fixture := PlayerProfile.new()
	fixture.ensure_members()
	var path := PlayerProfile.path_for(dir)
	if not fixture.save(path):
		_check(false, "profil sain préparé")
		return ""
	return path


func _actions(blocked: bool) -> void:
	var dir := sandbox.path_join("bloque" if blocked else "normal")
	var path := _valid_fixture(dir)
	if path.is_empty():
		return
	var initial := FileAccess.get_sha256(path)
	var arena := ARENA.instantiate() as TestArena
	arena.net_config = {"mode": "solo", "save_dir": dir, "guide": false, "no_journal": true}
	root.add_child(arena)
	await process_frame
	_check(arena.profile.origin == "relu" and not arena.profile.archive_blocked, "fixture relue par l'arène")
	arena.profile.archive_blocked = blocked # simule l'état produit par le refus I/O, pas sa cause
	SaveStore.test_count_write_path = path
	SaveStore.test_count_write_calls = 0

	arena._record_extended_retenue_note()
	var note_writes := SaveStore.test_count_write_calls
	_check(arena.profile.retenue_note and (not blocked or "Relevé de la Retenue en attente" in arena.hud.banner),
		"Relevé obtenu en mémoire ; en cas de refus, avertissement")
	arena.run["biome"] = String(BiomeLayout.PUITS)
	arena._spawn_biome_miniboss(Vector2(400, 320))
	var miniboss := arena.biome_miniboss
	_check(is_instance_valid(miniboss), "mini-boss normal présent")
	if is_instance_valid(miniboss):
		miniboss.defeated.emit(miniboss)
	var soul_writes := SaveStore.test_count_write_calls - note_writes
	_check(arena.profile.souls_count() == 1 and (not blocked or "le profil n'a pas pu être écrit" in arena.hud.banner),
		"âme obtenue en mémoire ; en cas de refus, avertissement")
	var observed := Carnet.observe(arena.profile.carnet, &"rb2_poi_11")
	arena._save_landmark_profile()
	var carnet_writes := SaveStore.test_count_write_calls - note_writes - soul_writes
	var persisted := PlayerProfile.from_dict(SaveStore.read(path, PlayerProfile.KIND))
	_check(observed, "repère noté en mémoire")
	if blocked:
		_check(note_writes == 0 and soul_writes == 0 and carnet_writes == 0
			and FileAccess.get_sha256(path) == initial and not persisted.retenue_note
			and persisted.souls_count() == 0 and persisted.carnet.is_empty(),
			"verrou : aucun appel d'écriture sur les trois actions, original intact")
	else:
		_check(note_writes == 1 and soul_writes == 1 and carnet_writes == 1
			and persisted.retenue_note and persisted.souls_count() == 1
			and Carnet.state(persisted.carnet, &"rb2_poi_11") == Carnet.OBSERVED,
			"sans verrou : les trois actions normales sont effectivement relues sur disque")
	SaveStore.test_count_write_path = ""
	SaveStore.test_count_write_calls = 0
	arena.queue_free()
	await process_frame


func _guest_notice() -> void:
	var dir := sandbox.path_join("invite")
	var path := _valid_fixture(dir)
	if path.is_empty():
		return
	var initial := FileAccess.get_sha256(path)
	var arena := ARENA.instantiate() as TestArena
	arena.net_config = {"mode": "client", "save_dir": dir, "address": "127.0.0.1", "port": 59417,
		"token": "recette-locale-cb17", "guide": false, "no_journal": true, "stay_on_disconnect": true}
	root.add_child(arena)
	await process_frame
	_check(arena.hud.profile_notice.is_empty() and arena.profile.origin == "relu", "invité sain : pas de faux avertissement")
	arena.profile.archive_blocked = true # résultat I/O simulé, aucun fichier corrompu
	arena._refresh_guest_profile_notice()
	var alert: String = arena.hud.profile_notice
	# Signal normal de l'arène, envoyé ici par le banc sans réseau distant.
	arena.net.joined.emit(NetSync.GUEST_SLOT)
	arena._apply_meta_now({"b": "Annonce de l’hôte"})
	arena.hud._process(0.0)
	_check("copie de sécurité impossible" in alert and "session ne peut pas enregistrer" in alert
		and arena.hud._banner.visible and alert in arena.hud._banner.text
		and "Annonce de l’hôte" in arena.hud._banner.text
		and not String(arena.meta().get("b", "")).contains(alert)
		and FileAccess.get_sha256(path) == initial,
		"diagnostic invité visible après joined et nouvelle bannière, local et sans écriture")
	arena.profile.archive_blocked = false
	arena.profile.origin = "secours"
	arena._refresh_guest_profile_notice()
	_check("copie de secours" in arena.hud.profile_notice, "invité : secours annoncé")
	arena.profile.origin = "illisible"
	arena._refresh_guest_profile_notice()
	_check("fichier archivé" in arena.hud.profile_notice, "invité : remplacement annoncé")
	arena.profile.origin = "relu"
	arena._refresh_guest_profile_notice()
	_check(arena.hud.profile_notice.is_empty(), "le diagnostic appartient uniquement au profil choisi")
	arena.queue_free()
	await process_frame


func _check(ok: bool, label: String) -> void:
	checks += 1
	if not ok:
		failures += 1
	print("CB17 ", "OK " if ok else "ECHEC ", label)
