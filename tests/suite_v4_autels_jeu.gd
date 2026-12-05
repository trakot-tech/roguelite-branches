extends RefCounted
## Refonte V4 : nettoyage, choix à l'autel, effet et reprise au changement de secteur.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")


func run(t: Node) -> void:
	var bestiary_was: bool = Bestiary.enabled
	Bestiary.enabled = true
	await _check_old_route(t)
	await _check_altar(t)
	Bestiary.enabled = bestiary_was


func _new_arena(t: Node, biomes: bool, save_dir: String = "", resume: bool = false) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = save_dir
	arena.biome_mode = biomes
	arena.generated_routes = biomes
	if resume:
		arena.net_config = {"recovery": "resume"}
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	return arena


func _clean_route(arena: TestArena) -> void:
	for node: Node in arena.actors.get_children():
		var enemy := node as Enemy
		if enemy != null and enemy != arena.biome_miniboss and enemy.is_alive():
			enemy._die()


func _offers(arena: TestArena) -> Array[RewardPedestal]:
	var offers: Array[RewardPedestal] = []
	for node: Node in arena.actors.get_children():
		var p := node as RewardPedestal
		if p != null and p.offer_kind == &"arme" and not p.is_queued_for_deletion():
			offers.append(p)
	return offers


func _check_old_route(t: Node) -> void:
	var arena: TestArena = await _new_arena(t, false)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	_clean_route(arena)
	t.check(arena.branch_altar != null and _offers(arena).is_empty(),
		"V4 autels : le nettoyage dans l'ancien jeu ouvre l'autel des voies sans offre d'arme")
	await t._cleanup(arena)


func _check_altar(t: Node) -> void:
	var dir: String = "user://test_v4_autels_jeu"
	if DirAccess.dir_exists_absolute(dir):
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
	var arena: TestArena = await _new_arena(t, true, dir)
	arena._take_gate(arena.gate_by_id(&"exit_a"))
	t.check(_offers(arena).is_empty(), "V4 autels : aucune offre avant le nettoyage")
	_clean_route(arena)
	var offers: Array[RewardPedestal] = _offers(arena)
	t.check(arena.branch_altar != null and not offers.is_empty() and offers.size() <= 3,
		"V4 autels : le nettoyage des Puits fait apparaître jusqu'à trois offres")
	if offers.is_empty():
		await t._cleanup(arena)
		return

	var h: Hero = arena.local_hero()
	var p: RewardPedestal = offers[0]
	var id: StringName = p.offer_id
	var legacy_id: StringName = WeaponUpgrades.legacy_effects([id])[0]
	var effect: String = p.offer_desc()
	var title: String = p.offer_name()
	h.global_position = p.global_position
	var prompt: String = arena.hud._reward_text()
	t.check(not h.loadout.has(legacy_id) and title in prompt and effect in prompt and effect != "",
		"V4 autels : le socle présente le nom et l'effet avant la prise")
	h.intent.interact_held = true
	p._physics_process(RewardPedestal.TAKE_TIME)
	for other: RewardPedestal in offers:
		h.global_position = other.global_position
		other._physics_process(RewardPedestal.TAKE_TIME)
	h.intent.interact_held = false
	t.check(h.loadout.has(legacy_id) and h.loadout.weapon_upgrades == [id]
		and h.loadout.relics.is_empty() and h.stat_relics.is_empty() and _offers(arena).is_empty(),
		"V4 autels : un choix active l'ancien effet, ferme les autres socles et laisse les emplacements libres")
	t.check(not h.loadout.add_weapon_upgrade(id, h.data.hero_id)
		and WeaponUpgrades.offer(h.data.hero_id, arena.run["biome"], h.loadout.weapon_upgrades, 123, 10).count(id) == 0,
		"V4 autels : une amélioration acquise ne peut être ni reprise ni proposée à nouveau")
	var equipped: String = arena.hud._loadout_text()
	t.check(title in equipped and effect in equipped, "V4 autels : le HUD affiche le nom et l'effet acquis")

	arena._take_gate(arena.gate_by_id(&"a1_exit"))
	await t._cleanup(arena)
	await _check_resume(t, dir, id, legacy_id)


func _check_resume(t: Node, dir: String, id: StringName, legacy_id: StringName) -> void:
	var arena: TestArena = await _new_arena(t, true, dir, true)
	var h: Hero = arena.local_hero()
	t.check(arena.encounter == SectorDefs.LAIR and not arena.recovered_from.is_empty()
		and h.loadout.weapon_upgrades == [id] and h.loadout.has(legacy_id),
		"V4 autels : la reprise après panne à l'entrée de l'antre restaure l'amélioration et son effet")
	var current: Dictionary = arena.hero_snapshot(h)
	var older: Dictionary = current.duplicate()
	older.erase("weapon_upgrades")
	arena.apply_hero_snapshot(h, older)
	t.check(h.loadout.weapon_upgrades.is_empty() and not h.loadout.has(legacy_id),
		"V4 autels : une ancienne reprise sans le champ reste lisible")
	arena.apply_hero_snapshot(h, current)
	var back: SectorGate = arena.gate_by_id(&"lair_return")
	if arena.tier_boss != null and back != null:
		arena.tier_boss._die()
		t.check(back.is_open, "V4 autels : le boss vaincu ouvre le retour au refuge")
		arena._take_gate(back)
	t.check(arena.encounter == SectorDefs.START and h.loadout.weapon_upgrades.is_empty() and not h.loadout.has(legacy_id),
		"V4 autels : le retour au refuge retire l'amélioration et son effet")
	await t._cleanup(arena)
