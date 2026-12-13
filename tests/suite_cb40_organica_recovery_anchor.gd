extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const CODEC := preload("res://scripts/run/organica_block_recovery.gd")


# Only this fixture changes the legacy default anchor; the same terrain,
# saved feet, loader, recovery parser and runtime placement are exercised.
class FixtureArena extends TestArena:
	var obstruct_default := false
	var obstruction_reads := 0

	func _organica_room(id: StringName) -> Dictionary:
		var def := super(id)
		if obstruct_default and not def.is_empty():
			def = def.duplicate(true)
			# The body is inside the authored ceiling; the saved feet remain on the floor.
			def["entries"]["arrival"] = Vector2(192, 8)
			obstruction_reads += 1
		return def


func run(t: Node) -> void:
	var tree := t.get_tree()
	var runner := tree.current_scene
	var previous_dir := MainMenu.test_organica_block_dir
	var directory := "user://test_organica_block_cb40_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()]
	MainMenu.test_organica_block_dir = directory
	var cfg := MainMenu._organica_block_config()
	var world := WorldState.new()
	world.world_seed = 51803
	var path := SaveStore.recovery_path(directory)
	if DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(directory)) != OK \
		or not SaveStore.write(SaveStore.world_path(directory), "monde", {"world": world.to_dict()}):
		t.check(false, "CB40 : monde jetable non créé")
		MainMenu.test_organica_block_dir = previous_dir
		return
	await tree.process_frame
	var writer := _create(tree, cfg, false)
	await tree.process_frame
	var gate := writer.gate_by_id(&"organica_entree")
	if gate == null:
		t.check(false, "CB40 : vrai hall de l'essai non atteint")
		writer.queue_free()
		tree.current_scene = runner
		MainMenu.test_organica_block_dir = previous_dir
		return
	writer._take_gate(gate) # staging only, this writer does not change any anchor
	var mount := writer.organica_block_mount
	var h := writer.local_hero()
	var authored := mount.stream.focus()
	var origin := mount.stream.origin(authored)
	var safe := mount.recovery_foot(authored, origin + Vector2(180, 160))
	t.check(safe.is_finite() and not OrganicaBlockPortal.valid(writer.organica, authored, Vector2(192, 8)),
		"CB40 : pied sauvegardable réel et seuil simulé réellement obstrué")
	h.use_device_input = false
	h.health.grant_invulnerability(INF)
	h.global_position = safe
	h.velocity = Vector2.ZERO
	t.check(writer.write_recovery("arrival"), "CB40 : vrai point versionné écrit dans le principal")
	var original := SaveStore._read_one(path, "reprise")
	var hash := FileAccess.get_sha256(path)
	var mark: Dictionary = original.get(CODEC.FIELD, {}).get("slots", {}).get(1, {})
	t.check(mark.get("room") == authored and (mark.get("feet", Vector2.INF) as Vector2).is_finite(),
		"CB40 : reprise versionnée avec pied local lisible et salle exacte")
	tree.current_scene = runner
	writer.queue_free()
	await tree.process_frame
	var reader := _create(tree, cfg, true)
	await tree.process_frame
	for i: int in 12:
		await tree.physics_frame
	var mounted := is_instance_valid(reader) and reader.organica_block_mount != null
	var player := reader.local_hero() if is_instance_valid(reader) else null
	var recovered := mounted and player != null and player.is_on_floor() and reader.obstruction_reads > 0 \
		and reader.organica_block_mount.stream.focus() == authored and player.global_position.distance_to(safe) <= 3.0
	t.check(recovered and FileAccess.get_sha256(path) == hash,
		"CB40 : la vraie reprise utilise le pied versionné malgré l'arrivée par défaut solide, principal intact")
	if recovered:
		var epoch := reader.sector_version
		var calls := reader.obstruction_reads
		reader.load_sector(StringName("organica_%d" % authored), "arrival")
		t.check(reader.obstruction_reads > calls and reader.sector_version == epoch
			and reader.hud.banner.begins_with("Seuil du bloc Organica sans appui sûr"),
			"CB40 : le même défaut d'arrivée bloque toujours un chargement de portail ordinaire")
	if is_instance_valid(reader):
		tree.current_scene = runner
		reader.queue_free()
		await tree.process_frame
	else:
		var returned := tree.current_scene
		if is_instance_valid(returned) and returned != runner:
			tree.current_scene = runner
			returned.queue_free()
			await tree.process_frame
	MainMenu.test_organica_block_dir = previous_dir
	SaveStore.clear(path)


func _create(tree: SceneTree, cfg: Dictionary, obstruct: bool) -> FixtureArena:
	var node := ARENA.instantiate()
	node.set_script(FixtureArena)
	var a := node as FixtureArena
	a.obstruct_default = obstruct
	a.net_config = cfg.duplicate(true)
	a.biome_mode = true
	a.biome_rooms_enabled = true
	a.organica_rooms = true
	tree.root.add_child(a)
	if is_instance_valid(a) and not a.is_queued_for_deletion():
		tree.current_scene = a
	return a
