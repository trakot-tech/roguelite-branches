extends RefCounted
## Première expédition = début normal de la partie solo (décision du joueur, 19/12).
## Contrôle : activation par le menu, état rangé dans le dossier de la partie, ancien monde avancé gardé de jour,
## monde neuf gardé de nuit même après un retour sans sonnerie, HUD de l'expédition seulement de nuit.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const EXPEDITION_HUD := preload("res://scripts/ui/expedition_cloche_hud.gd")


func _dir(tag: String) -> String:
	var dir := "user://test_expedition_debut_%s_%d" % [tag, Time.get_ticks_usec()]
	DirAccess.make_dir_recursive_absolute(dir)
	return dir


func _room(t: Node, dir: String) -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.refuge_bourg = true
	arena.biome_rooms_enabled = true
	arena.auto_respawn = false
	arena.cloisons_route = TestArena.ROUTE_CLOISONS
	arena.net_config = {"net_test": true, "save_dir": dir}
	arena.expedition_cloche_jeu = true
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	return arena


func _write_world(dir: String, completed: int) -> void:
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 7, "expeditions_completed": completed}})


func _wipe(dir: String) -> void:
	var d := DirAccess.open(dir)
	if d == null:
		return
	for f in d.get_files():
		d.remove(f)
	DirAccess.remove_absolute(dir)


func run(t: Node) -> void:
	t.check(not ExpeditionCloche.day_at_start(""), "Début : aucun dossier = jamais de jour supposé")

	# Monde neuf : nuit, témoin écrit, HUD de l'expédition, Vernelle donne le but.
	var fresh := _dir("neuf")
	var arena := _room(t, fresh)
	await t._frames(2)
	t.check(arena._cloche_essai_actif() and not arena._cloche_jour,
		"Monde neuf : la première expédition est active et le Refuge est de nuit")
	t.check(FileAccess.file_exists(fresh.path_join(ExpeditionCloche.NIGHT_FILE))
		and arena._cloche_save_path == fresh.path_join(ExpeditionCloche.WORLD_FILE),
		"Monde neuf : témoin de nuit et état rangés dans le dossier de la partie")
	t.check(arena.hud is EXPEDITION_HUD, "Monde neuf : HUD de la première expédition")
	await t._cleanup(arena)

	# Retour sans sonnerie (mort, abandon) : le compteur d'expéditions monte, le jour ne se lève pas pour autant.
	_write_world(fresh, 1)
	t.check(not ExpeditionCloche.day_at_start(fresh), "Monde neuf revenu sans sonner : toujours de nuit")
	arena = _room(t, fresh)
	await t._frames(2)
	t.check(not arena._cloche_jour, "Relance après un retour sans sonnerie : nuit conservée")
	# Sonnerie : le jour est écrit tout de suite dans le dossier de la partie.
	arena._cloche_ever_rang = true
	arena._cloche_checkpoint()
	t.check(not ExpeditionCloche.read_day(fresh.path_join(ExpeditionCloche.WORLD_FILE)).is_empty()
		and ExpeditionCloche.day_at_start(fresh), "Sonnerie : jour enregistré avec la partie")
	await t._cleanup(arena)
	arena = _room(t, fresh)
	await t._frames(2)
	t.check(arena._cloche_jour and not (arena.hud is EXPEDITION_HUD),
		"Relance après sonnerie : jour au Refuge et HUD habituel")
	await t._cleanup(arena)

	# Ancien monde déjà avancé (avant cette version) : il garde le jour.
	var old := _dir("ancien")
	_write_world(old, 3)
	t.check(ExpeditionCloche.day_at_start(old), "Ancien monde avancé : jour reconnu avant le chargement")
	arena = _room(t, old)
	await t._frames(2)
	t.check(arena._cloche_jour and not ExpeditionCloche.read_day(old.path_join(ExpeditionCloche.WORLD_FILE)).is_empty(),
		"Ancien monde avancé : jour conservé et enregistré, pas de retour à la nuit")
	await t._cleanup(arena)

	# Deux parties distinctes ne partagent pas l'état.
	var other := _dir("autre")
	t.check(not FileAccess.file_exists(old.path_join(ExpeditionCloche.NIGHT_FILE))
		and ExpeditionCloche.day_at_start(fresh) and not ExpeditionCloche.day_at_start(other),
		"Chaque dossier de partie a son propre état")
	for d in [fresh, old, other]:
		_wipe(d)
