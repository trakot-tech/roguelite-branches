extends RefCounted
## Refonte V4, lot J1 étape 1 : la fin d'expédition, le bilan et le point de reprise ne dépendent plus de
## l'épisode du conflit. L'ancien déroulé (communautés) reste identique ; le nouveau déroulé (`biome_run`)
## fonctionne sans aucun ConflictState.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _check_old_flow()
	await _check_biome_flow()
	_check_recovery_rules()


func _frames(n: int) -> void:
	await t._frames(n)


func _wipe(d: String) -> void:
	if DirAccess.dir_exists_absolute(d):
		for f: String in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))


func _new_arena(save_dir: String) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = save_dir
	arena.quit_after_abandon = false
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await _frames(2)
	return arena


func _go(arena: TestArena, gate_id: StringName) -> void:
	arena._take_gate(arena.gate_by_id(gate_id))
	await _frames(2)


## Ancien déroulé : rien ne change (épisode de conflit, reprise marquée « communautes »).
func _check_old_flow() -> void:
	var dir := "user://test_v4_socle/ancien"
	_wipe(dir)
	var arena := await _new_arena(dir)
	await _go(arena, &"exit_a")
	var snap: Dictionary = SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(arena.encounter == &"a1" and not arena.biome_run and arena.conflict != null and arena.expedition_live()
		and String(snap.get("flow", "")) == "communautes" and not (snap.get("conflict", {}) as Dictionary).is_empty(),
		"V4 socle : l'ancien déroulé garde son épisode de conflit et sa reprise est marquée « communautes »")
	arena.load_sector(SectorDefs.START)
	await _frames(2)
	t.check(arena.world.expedition_log.size() == 1 and arena.conflict != null and not arena.biome_run,
		"V4 socle : retour au refuge dans l'ancien déroulé, une expédition comptée")
	arena.queue_free()
	await _frames(2)


## Nouveau déroulé simulé : pas d'épisode de conflit, mais l'expédition est bien en cours, la reprise s'écrit,
## se relit dans une arène neuve, et la fin d'expédition compte la partie sans toucher aux communautés.
func _check_biome_flow() -> void:
	var dir := "user://test_v4_socle/biomes"
	_wipe(dir)
	var arena := await _new_arena(dir)
	await _go(arena, &"exit_a")
	arena.conflict = null
	arena.biome_run = true
	t.check(arena.expedition_live() and arena.quit_is_abandon(),
		"V4 socle : sans conflit, une expédition du nouveau déroulé est bien « en cours »")
	arena.write_recovery("from_refuge")
	var snap: Dictionary = SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(String(snap.get("flow", "")) == "biomes" and (snap.get("conflict", {1: 1}) as Dictionary).is_empty()
		and arena.recovery_problem(snap) == "",
		"V4 socle : la reprise du nouveau déroulé s'écrit sans conflit et elle est acceptée")
	arena.queue_free()
	await _frames(2)

	# Panne puis reprise dans une arène neuve : même secteur, toujours sans conflit.
	var back := await _new_arena(dir)
	back.restore_recovery(snap)
	await _frames(2)
	t.check(back.encounter == &"a1" and back.biome_run and back.conflict == null and back.expedition_live(),
		"V4 socle : reprise après panne dans le nouveau déroulé (même secteur, aucun conflit recréé)")
	var water_before: Array[int] = [back.world.water(WorldState.PUITS), back.world.water(WorldState.CRETES)]
	var corruption_before: Dictionary = back.world.corruption.duplicate()
	# Fermeture volontaire = abandon : retour au refuge, partie comptée, bilan affiché.
	back._arrival_reason = "abandon"
	back.load_sector(SectorDefs.START)
	await _frames(2)
	var last: Dictionary = back.world.expedition_log[-1] if not back.world.expedition_log.is_empty() else {}
	t.check(back.world.expedition_log.size() == 1 and String(last.get("outcome", "")) == "abandon"
		and String(last.get("alignment", "x")) == "" and back.hud.banner != "",
		"V4 socle : fin d'expédition sans conflit : partie comptée et bilan affiché")
	t.check(back.world.water(WorldState.PUITS) == water_before[0] and back.world.water(WorldState.CRETES) == water_before[1]
		and back.world.corruption == corruption_before,
		"V4 socle : le nouveau déroulé ne touche ni à l'eau des communautés ni à la corruption")
	t.check(back.recovery_problem(snap) == "perime" and back.biome_mode and back.biome_run and back.conflict == null,
		"V4 socle : l'ancienne reprise est périmée et l'expédition suivante reste dans le nouveau déroulé")
	back.queue_free()
	await _frames(2)

	# Reprise refusée par le joueur : l'expédition compte comme abandonnée, toujours sans conflit.
	var dir2 := "user://test_v4_socle/biomes_abandon"
	_wipe(dir2)
	var other := await _new_arena(dir2)
	other.abandon_recovery(snap)
	await _frames(2)
	var last2: Dictionary = other.world.expedition_log[-1] if not other.world.expedition_log.is_empty() else {}
	t.check(other.encounter == SectorDefs.START and String(last2.get("outcome", "")) == "abandon" and other.biome_run
		and other.conflict == null,
		"V4 socle : reprise refusée dans le nouveau déroulé = abandon compté, sans plantage")
	other.queue_free()
	await _frames(2)


## Règles de lecture d'une reprise : un conflit vide n'est accepté que pour le nouveau déroulé.
func _check_recovery_rules() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()  # jamais ajoutée à l'arbre : simple lecteur
	var base: Dictionary = {"sector": "a1", "entry": "from_refuge", "world": {}, "run": {"expedition": 1}, "heroes": {}}
	var old := base.duplicate(true)
	old["conflict"] = {}
	var neu := base.duplicate(true)
	neu["conflict"] = {}
	neu["flow"] = "biomes"
	t.check(arena.recovery_problem(old) == "épisode du conflit invalide" and arena.recovery_problem(neu) == "",
		"V4 socle : une ancienne reprise sans conflit reste refusée ; celle du nouveau déroulé est acceptée")
	var mixed := neu.duplicate(true)
	mixed["conflict"] = {"plan": {}}
	var odd := neu.duplicate(true)
	odd["flow"] = "autre"
	var cross := neu.duplicate(true)
	cross["sector"] = String(SectorDefs.CONVERGENCE)
	t.check(arena.recovery_problem(mixed) != "" and arena.recovery_problem(odd) == "déroulé inconnu"
		and arena.recovery_problem(cross) != "",
		"V4 socle : reprises mélangées refusées (conflit dans le nouveau déroulé, déroulé inconnu, carrefour)")
	arena.free()
