extends RefCounted
## H-9, étape 1 : les salles d'Organica dans le vrai jeu (essai solo, désactivé par défaut).
## On rejoint la salle d'attente comme un joueur (Veilleur vaincu, porte tenue), puis on entre
## dans Organica, on passe dans une salle peuplée, on en ressort et on y revient.

const MESURE: GDScript = preload("res://tests/mesure_veilleur.gd")


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var corpses := Servant.corpses.duplicate()
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	var dir := "user://test_organica_h9_%d" % Time.get_ticks_usec()
	await _walk(t, dir)
	for filename: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(filename))
	DirAccess.remove_absolute(dir)
	Sfx.played = sounds
	Servant.corpses.assign(corpses)
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before


func _open(t: Node, dir: String, trial: bool) -> TestArena:
	var arena: TestArena = MESURE.make_arena(&"sabreur", 1)
	arena.net_config.merge({"save_dir": dir, "recovery": "resume", "organica_trial": trial})
	t.add_child(arena)
	arena.set_physics_process(false)
	return arena


## Même chemin que le lot 1 : Retenue, Veilleur vaincu, bilan, porte tenue jusqu'à l'attente.
func _reach_waiting(t: Node, dir: String) -> TestArena:
	var arena := _open(t, dir, true)
	MESURE.open_retenue(arena)
	await t._cleanup(arena)
	arena = _open(t, dir, false)
	var boss := arena.tier_boss as BossVeilleur
	if is_instance_valid(boss):
		boss.set_physics_process(false)
		boss._die()
		arena._step_final_victory(0.02)
	await t._cleanup(arena)
	arena = _open(t, dir, true)
	arena._step_final_victory(0.02)
	var report: ExpeditionReport = arena.hud.report_panel
	if is_instance_valid(report):
		report.close()
		await t._frames(2)
	var gate := arena.gate_by_id(BiomeLayout.FINAL_EXIT)
	if is_instance_valid(gate):
		var rect := gate.rect()
		arena.hero.position = Vector2(rect.get_center().x, rect.end.y)
		arena._step_final_victory(SectorGate.HOLD_TIME)
	return arena


func _beasts(arena: TestArena) -> Array[OrganicaBeast]:
	var found: Array[OrganicaBeast] = []
	for node: Node in arena.actors.get_children():
		if node is OrganicaBeast and not node.is_queued_for_deletion():
			found.append(node)
	return found


func _walk(t: Node, dir: String) -> void:
	var arena: TestArena = await _reach_waiting(t, dir)
	t.check(arena.encounter == BiomeLayout.ORGANICA_WAITING, "H-9 · on rejoint la salle d'attente d'Organica")
	if arena.encounter != BiomeLayout.ORGANICA_WAITING:
		await t._cleanup(arena)
		return
	# Désactivé par défaut : aucune porte, le jeu public ne change pas.
	t.check(not arena.organica_rooms_on() and not is_instance_valid(arena.gate_by_id(&"organica_entree")),
		"H-9 · sans l'essai activé, la salle d'attente n'a pas de porte vers Organica")
	arena.organica_rooms = true
	arena.load_sector(BiomeLayout.ORGANICA_WAITING, "arrival")
	var door := arena.gate_by_id(&"organica_entree")
	t.check(arena.organica_rooms_on() and is_instance_valid(door), "H-9 · essai activé : une porte mène à Organica")
	if not is_instance_valid(door):
		await t._cleanup(arena)
		return
	arena._take_gate(door)
	await t._frames(2)
	var state: OrganicaState = arena.organica
	var entry_id := StringName("organica_%d" % state.entry_room()) if state != null else &""
	t.check(state != null and arena.encounter == entry_id and _beasts(arena).is_empty(),
		"H-9 · la porte mène à la salle d'entrée d'Organica, sans monstre (%s)" % arena.encounter)
	# Une salle voisine peuplée.
	var target: SectorGate = null
	for gate: SectorGate in arena.gates:
		var room_id: int = arena._organica_room_id(gate.data.get("to", &""))
		if room_id >= 0 and not state.monsters_in(room_id).is_empty():
			target = gate
			break
	t.check(target != null, "H-9 · une salle voisine de l'entrée a des monstres")
	if target == null:
		await t._cleanup(arena)
		return
	# La porte disparaît avec la salle : on garde sa destination avant de la franchir.
	var target_id: StringName = target.data["to"]
	var room_id: int = arena._organica_room_id(target_id)
	arena.hero.health.hp = arena.hero.health.max_hp - 10
	var hp_before: int = arena.hero.health.hp
	arena._take_gate(target)
	await t._frames(2)
	var first: Array[OrganicaBeast] = _beasts(arena)
	var expected: int = state.monsters_in(room_id).size()
	var waiting: bool = true
	for beast: OrganicaBeast in first:
		waiting = waiting and beast.grace > 0.0
	t.check(arena.encounter == target_id and first.size() == expected and waiting
		and arena.hero.health.hp == hp_before,
		"H-9 · salle %d : ses %d monstres apparaissent avec le répit, le héros garde ses PV (%d sur %d)"
		% [room_id, expected, first.size(), expected])
	# Un monstre tué reste mort ; en revenant, pas de double.
	var victim_id: int = first[0].monster_id if not first.is_empty() else -1
	if not first.is_empty():
		first[0]._die()
	var back := arena.gate_by_id(entry_id)
	if is_instance_valid(back):
		arena._take_gate(back)
		await t._frames(2)
	var left_alone: bool = arena.encounter == entry_id and _beasts(arena).is_empty()
	var again := arena.gate_by_id(target_id)
	if is_instance_valid(again):
		arena._take_gate(again)
		await t._frames(2)
	var second: Array[OrganicaBeast] = _beasts(arena)
	var no_victim: bool = true
	for beast: OrganicaBeast in second:
		no_victim = no_victim and beast.monster_id != victim_id
	t.check(left_alone and second.size() == expected - 1 and no_victim,
		"H-9 · on ressort puis on revient : le mort reste mort, aucun monstre en double (%d sur %d)"
		% [second.size(), expected - 1])
	await t._cleanup(arena)
