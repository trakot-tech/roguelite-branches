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
	await _three_rooms(t, dir.path_join("trois"))
	await _hearts(t, dir.path_join("coeurs"))
	await _hall_offer_recovery(t, dir.path_join("hall"))
	_test_wounds(t)
	_replica_geometry(t)
	_personal_chart_recovery(t)
	_duo_contraction_occupancy(t)
	for sub: String in [dir.path_join("trois"), dir.path_join("coeurs"), dir.path_join("hall"), dir]:
		for filename: String in DirAccess.get_files_at(sub):
			DirAccess.remove_absolute(sub.path_join(filename))
		DirAccess.remove_absolute(sub)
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
	if state != null and arena.encounter == entry_id:
		arena.pause_menu.open(false)
		arena.pause_menu._show_biome_map()
		var panel: BiomeMap = arena.pause_menu._biome_map
		t.check(arena.can_view_biome_map() and is_instance_valid(panel) and panel.visible
			and panel._organica_chart and panel.chart.get("current", -1) == state.entry_room()
			and panel.chart.get("rooms", {}).size() == 1,
			"Carte Organica : le chemin Carte de la pause affiche seulement la salle vue")
		arena.pause_menu.close()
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
	var target_entry: String = target.data["entry"]
	_check_split_staging_locally(t, arena, state, int(state.entry_room()), room_id, target_entry)
	var context := arena._room_context
	var previous_visit := context.visit
	var previous_terrain: TerrainGrid = context.definition["terrain"]
	var old_gate: WeakRef = weakref(target)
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
	t.check(is_same(context, arena._room_context) and context.sector == target_id
		and context.visit == previous_visit + 1 and context.visit == arena.sector_version
		and context.entry == target_entry and context.entry == arena._room_entry
		and context.definition.has("terrain") and not is_same(context.definition["terrain"], previous_terrain)
		and is_instance_valid(context.terrain_skin) and context.terrain_skin.get_parent() == context.level
		and context.level == arena.level and context.actors == arena.actors
		and not first.is_empty() and first.all(func(beast: OrganicaBeast) -> bool: return beast.get_parent() == context.actors)
		and is_same(context.gates, arena.gates) and not context.gates.is_empty() and old_gate.get_ref() == null,
		"Organica : un contexte actif suit le terrain, les acteurs, les seuils et la visite après un vrai passage")
	var marks: Array[int] = await _come_back(t, arena, state, first, entry_id, target_id, expected)
	var hero_hp: int = arena.hero.health.hp
	await t._cleanup(arena)
	await _resume(t, dir, marks[0], marks[1], hero_hp)


func _check_split_staging_locally(t: Node, arena: TestArena, state: OrganicaState, source_room: int,
		destination_room: int, entry: String) -> void:
	var fork := OrganicaState.from_dict(state.to_dict())
	var foot: Vector2 = arena.sector_def()["entries"]["arrival"]
	if fork == null or not fork.set_safe_position(OrganicaState.MAP_GUEST_SLOT, source_room, foot):
		t.check(false, "Organica préparation : appui du joueur immobile disponible")
		return
	var before := fork.to_dict()
	var source := arena._room_context
	var staged := OrganicaSplitStaging.build(source, fork, source_room, destination_room, entry, OrganicaState.MAP_HOST_SLOT)
	t.check(staged != null and fork.to_dict() == before and staged.retains_current_source(source, fork)
		and staged.stationary_anchor == fork.safe_position(OrganicaState.MAP_GUEST_SLOT)
		and staged.mover_anchor.get("room") == destination_room and staged.destination.level == null,
		"Organica préparation : la projection déplace uniquement l’appui du voyageur, pas le contexte vivant")
	var invalid := OrganicaSplitStaging.build(source, fork, source_room, destination_room, "seuil_inconnu", OrganicaState.MAP_HOST_SLOT)
	var common := OrganicaSplitStaging.build(source, fork, source_room, -1, "arrival", OrganicaState.MAP_HOST_SLOT)
	t.check(invalid == null and common == null and fork.to_dict() == before,
		"Organica préparation : arrivée inconnue et seuil commun restent refusés sans effet")


## On tue un monstre, on en blesse un autre, on sort puis on revient dans la salle.
func _come_back(t: Node, arena: TestArena, state: OrganicaState, first: Array[OrganicaBeast],
		entry_id: StringName, target_id: StringName, expected: int) -> Array[int]:
	# Un monstre tué reste mort ; en revenant, pas de double.
	var victim_id: int = first[0].monster_id if not first.is_empty() else -1
	if not first.is_empty():
		first[0]._die()
	# Un autre est blessé de moitié : il doit revenir avec sa blessure (BUG-07).
	var hurt_id: int = -1
	var hurt_hp: int = 0
	if first.size() >= 2:
		hurt_id = first[1].monster_id
		hurt_hp = maxi(1, floori(first[1].health.max_hp / 2.0))
		first[1].health.hp = hurt_hp
	var back := arena.gate_by_id(entry_id)
	if is_instance_valid(back):
		arena._take_gate(back)
		await t._frames(2)
	var left_alone: bool = arena.encounter == entry_id and _beasts(arena).is_empty()
	# Mémoire : une fois sortis, les monstres de la salle sont vraiment libérés (aucun nœud gardé).
	var freed: bool = true
	for id: int in state.live:
		freed = freed and (state.live[id] as WeakRef).get_ref() == null
	t.check(freed and left_alone, "H-9 · en quittant la salle, ses monstres sont libérés de la mémoire (%d suivis)"
		% state.live.size())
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
	if hurt_id >= 0:
		var back_hp: int = -1
		for beast: OrganicaBeast in second:
			if beast.monster_id == hurt_id:
				back_hp = beast.health.hp
		t.check(back_hp == hurt_hp and state.bestiary.to_dict()["wounds"].has(hurt_id),
			"H-9 · BUG-07 : le monstre blessé revient avec ses blessures (%d PV, attendu %d)" % [back_hp, hurt_hp])
	return [victim_id, hurt_id]


## Étape 3 : la partie a sauvegardé dans une salle d'Organica. On la reprend :
## retour à la salle d'attente, mais l'expédition d'Organica est gardée telle quelle.
func _resume(t: Node, dir: String, victim_id: int, hurt_id: int, hero_hp: int) -> void:
	var arena := _open(t, dir, true)
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(snap.get("sector", &"") == BiomeLayout.ORGANICA_WAITING and arena.recovery_problem(snap).is_empty()
		and arena.encounter == BiomeLayout.ORGANICA_WAITING and arena.expedition_live()
		and arena.hero.health.hp == hero_hp,
		"H-9 · reprise d'une sauvegarde faite dans Organica : retour à la salle d'attente, partie en cours, même vie (%d PV)"
		% arena.hero.health.hp)
	arena.organica_rooms = true
	var state: OrganicaState = arena.organica_state()
	t.check(arena.run.has(TestArena.ORGANICA_FIELD) and state != null
		and (victim_id < 0 or state.bestiary.fate(victim_id) != OrganicaBestiary.ALIVE)
		and (hurt_id < 0 or state.bestiary.to_dict()["wounds"].has(hurt_id)),
		"H-9 · reprise : l'expédition d'Organica est gardée (le mort reste mort, le blessé garde ses blessures)")
	await t._cleanup(arena)


func _hall_offer_recovery(t: Node, dir: String) -> void:
	var arena := await _reach_waiting(t, dir)
	arena.organica_rooms = true
	arena.load_sector(BiomeLayout.ORGANICA_WAITING, "arrival")
	var door := arena.gate_by_id(&"organica_entree")
	if not is_instance_valid(door):
		t.check(false, "Organica solo : porte d'entrée absente dans la recette du hall")
		await t._cleanup(arena)
		return
	arena._take_gate(door)
	var exit_id := StringName("organica_%d" % arena.organica.to_dict()["plan"]["exit"])
	var ready: bool = arena._travel_to_sector(exit_id, "arrival")
	var exit_door := arena.gate_by_id(&"sortie")
	if not ready or not is_instance_valid(exit_door):
		t.check(false, "Organica solo : vrai seuil de sortie introuvable")
		await t._cleanup(arena)
		return
	arena._add_reward(NetSync.HOST_SLOT, {"kind": &"bonus", "id": &"boucle_de_garde"}, OrganicaTerrain.ENTRY_FEET)
	arena._take_gate(exit_door)
	var path := SaveStore.recovery_path(dir)
	var snap := SaveStore.read(path, "reprise")
	var main_file := not snap.is_empty() and SaveStore.last_error.is_empty()
	t.check(main_file and _organica_stock_marked(snap, arena.organica.run_seed()),
		"Organica solo : le vrai seuil écrit la version et l’identité de chaque salle intérieure")
	var legacy: Dictionary = {}
	var offers: Array = BiomeRoomState.read(snap.get("run", {}), exit_id).get("offers", [])
	t.check(arena.encounter == BiomeLayout.ORGANICA_WAITING and snap.get("sector") == BiomeLayout.ORGANICA_WAITING
		and offers.size() == 1 and offers[0].get("id") == &"boucle_de_garde" and arena.recovery_problem(snap).is_empty(),
		"Organica solo : sortie réelle au hall, sauvegarde valide avec une offre non prise")
	if not snap.is_empty():
		var corrupt := snap.duplicate(true)
		BiomeRoomState.edit(corrupt["run"], &"organica_999")["offers"] = offers
		var foreign := snap.duplicate(true)
		foreign["run"][TestArena.ORGANICA_FIELD] = OrganicaState.begin(arena.organica.run_seed() + 1).to_dict()
		t.check(not arena.recovery_problem(corrupt).is_empty() and not arena.recovery_problem(foreign).is_empty(),
			"Organica solo : salle hors plan ou expédition d'une autre graine refusée")
		var copied := snap.duplicate(true)
		var foreign_run: Dictionary = snap["run"].duplicate(true)
		foreign_run["expedition"] += 1
		var foreign_seed: int = hash([snap["world"]["world_seed"], foreign_run["expedition"], "organica"])
		TestArena._stamp_organica_room_stock(foreign_run, OrganicaState.begin(foreign_seed))
		copied["run"][BiomeRoomState.FIELD] = foreign_run[BiomeRoomState.FIELD]
		t.check(arena.recovery_problem(snap).is_empty() and not arena.recovery_problem(copied).is_empty(),
			"Organica solo : copie du seul registre d'une autre expédition rejetée, même ID de salle")
		# Limite : la greffe d'offres sous l'identité locale n'est pas détectée.
		var grafted := snap.duplicate(true)
		var offered := (offers[0] as Dictionary).duplicate() if not offers.is_empty() else {}
		offered["id"] = &"eclat_de_silex"
		BiomeRoomState.edit(foreign_run, exit_id)["offers"] = [offered]
		BiomeRoomState.edit(grafted["run"], exit_id)["offers"] = BiomeRoomState.read(foreign_run, exit_id)["offers"]
		t.check(not offered.is_empty() and arena.recovery_problem(grafted).is_empty(),
			"Limite marquage : une offre valide greffée sous l’identité locale reste acceptée")
		var stripped_foreign := copied.duplicate(true)
		_strip_organica_stock_marks(stripped_foreign)
		t.check(arena.recovery_problem(stripped_foreign).is_empty(),
			"Limite marquage : sans version et sans identités, le format historique reste admis")
		legacy = snap.duplicate(true)
		_strip_organica_stock_marks(legacy)
		var modern_missing := legacy.duplicate(true)
		modern_missing["run"][TestArena.ORGANICA_STOCK_VERSION_FIELD] = 1
		t.check(arena.recovery_problem(legacy).is_empty() and not arena.recovery_problem(modern_missing).is_empty(),
			"Organica solo : ancien format lisible, nouveau registre sans identité rejeté")
	await t._cleanup(arena)
	arena = _open(t, dir, true)
	arena.organica_rooms = true  # fixture solo : même essai que lors de l’écriture
	var reloaded: bool = arena.recovered_from.get("sector") == BiomeLayout.ORGANICA_WAITING \
		and arena.encounter == BiomeLayout.ORGANICA_WAITING and arena._travel_to_sector(exit_id, "arrival")
	var physical: Array[Node] = []
	if reloaded:
		physical = arena.actors.get_children().filter(func(node: Node) -> bool:
			return node is RewardPedestal and node.offer_id == &"boucle_de_garde" and not node.is_taken)
	t.check(reloaded and physical.size() == 1, "Organica solo : une seule offre retrouvée après réouverture depuis le disque")
	await t._cleanup(arena)


	# Redémarrer réellement depuis une copie historique puis prendre une porte.
	var wrote := not legacy.is_empty() and SaveStore.write(path, "reprise", legacy)
	if not wrote:
		t.check(false, "Organica solo : écriture de la copie historique pour la recette de migration")
		return
	arena = _open(t, dir, true)
	arena.organica_rooms = true
	var loaded: bool = arena.recovered_from.get("sector") == BiomeLayout.ORGANICA_WAITING
	arena.load_sector(BiomeLayout.ORGANICA_WAITING, "arrival")
	var migration_door := arena.gate_by_id(&"organica_entree")
	var expected_visit: int = arena.sector_version + 1
	if loaded and is_instance_valid(migration_door):
		arena._take_gate(migration_door)
	var migrated := SaveStore.read(path, "reprise")
	var migration_main := not migrated.is_empty() and SaveStore.last_error.is_empty()
	t.check(loaded and is_instance_valid(arena.organica) and arena.sector_version == expected_visit
		and migration_main and migrated.get("sector_version", -1) == expected_visit
		and _organica_stock_marked(migrated, arena.organica.run_seed()) and arena.recovery_problem(migrated).is_empty(),
		"Organica solo : copie historique réellement reprise et marquée par le seuil suivant")
	await t._cleanup(arena)


func _strip_organica_stock_marks(snap: Dictionary) -> void:
	snap["run"].erase(TestArena.ORGANICA_STOCK_VERSION_FIELD)
	for state: Dictionary in snap["run"][BiomeRoomState.FIELD].values():
		state.erase(TestArena.ORGANICA_STOCK_PIN_FIELD)


func _organica_stock_marked(snap: Dictionary, expected_seed: int) -> bool:
	var run: Dictionary = snap.get("run", {})
	if run.get(TestArena.ORGANICA_STOCK_VERSION_FIELD, 0) != 1:
		return false
	var stock: Dictionary = run.get(BiomeRoomState.FIELD, {})
	var inner: int = 0
	for key: String in stock:
		if TestArena._organica_room_id(StringName(key)) < 0:
			continue
		inner += 1
		if stock[key].get(TestArena.ORGANICA_STOCK_PIN_FIELD, {}) != {
			"expedition": run.get("expedition"), "seed": expected_seed}:
			return false
	return inner > 0


## BUG-07 : la blessure est gardée en part de vie, sauvegardée, et une sauvegarde truquée est refusée.
func _test_wounds(t: Node) -> void:
	var book := OrganicaBestiary.new()
	var a: int = book.spawn(&"anticorps", 0)
	var b: int = book.spawn(&"parasite", 0)
	book.set_wound(a, 30, 120)
	book.set_wound(b, 0, 50)
	var kept: bool = book.wounded_hp(a, 120) == 30 and book.wounded_hp(a, 240) == 60
	var never_dead: bool = book.wounded_hp(b, 50) >= 1
	var saved := book.to_dict()
	var back := OrganicaBestiary.from_dict(saved, 1)
	t.check(kept and never_dead and back != null and back.wounded_hp(a, 120) == 30,
		"H-9 · BUG-07 : blessure gardée en part de vie (même part après une mutation), sauvegardée, jamais mortelle")
	book.set_wound(a, 120, 120)
	book.kill(b)
	t.check(not book.to_dict()["wounds"].has(a) and not book.to_dict()["wounds"].has(b),
		"H-9 · BUG-07 : un monstre soigné ou tué n'a plus de blessure gardée")
	var old := saved.duplicate(true)
	old.erase("wounds")
	var dead := saved.duplicate(true)
	dead["monsters"][b]["fate"] = OrganicaBestiary.DEAD
	var too_much := saved.duplicate(true)
	too_much["wounds"][a] = OrganicaBestiary.WOUND_SCALE
	var stranger := saved.duplicate(true)
	stranger["wounds"][99] = 10
	t.check(OrganicaBestiary.from_dict(old, 1) != null and OrganicaBestiary.from_dict(dead, 1) == null
		and OrganicaBestiary.from_dict(too_much, 1) == null and OrganicaBestiary.from_dict(stranger, 1) == null,
		"H-9 · BUG-07 : ancienne sauvegarde sans blessures acceptée ; blessure d'un mort, mortelle ou inconnue refusée")


## Preuve du plan : un robot solo traverse au moins 3 salles peuplées, de porte en porte.
## Dans chaque salle peuplée, il trouve tous ses monstres vivants, puis il repart.
func _three_rooms(t: Node, dir: String) -> void:
	var arena: TestArena = await _reach_waiting(t, dir)
	arena.organica_rooms = true
	arena.load_sector(BiomeLayout.ORGANICA_WAITING, "arrival")
	var door := arena.gate_by_id(&"organica_entree")
	if not is_instance_valid(door):
		t.check(false, "H-9 · trois salles : pas de porte vers Organica")
		await t._cleanup(arena)
		return
	arena._take_gate(door)
	await t._frames(2)
	var state: OrganicaState = arena.organica
	var seen: Dictionary = {}
	var populated: int = 0
	var all_present: bool = true
	for step: int in range(16):
		var here: int = arena._organica_room_id(arena.encounter)
		if here < 0:
			break
		seen[here] = int(seen.get(here, 0)) + 1
		if seen[here] == 1:
			var alive: int = 0
			for id: int in state.monsters_in(here):
				if state.bestiary.fate(id) == OrganicaBestiary.ALIVE:
					alive += 1
			if alive > 0:
				populated += 1
				all_present = all_present and _beasts(arena).size() == alive
		if populated >= 3:
			break
		var next: SectorGate = _next_gate(arena, seen)
		if next == null:
			break
		arena._take_gate(next)
		await t._frames(2)
	t.check(populated >= 3 and all_present,
		"H-9 · un robot solo traverse %d salles peuplées (3 attendues), tous les monstres à leur place" % populated)
	await t._cleanup(arena)


## La porte vers la salle la moins visitée (une salle jamais vue d'abord) : le robot ne tourne pas en rond.
func _next_gate(arena: TestArena, visits: Dictionary) -> SectorGate:
	var best: SectorGate = null
	var fewest: int = 1 << 30
	for gate: SectorGate in arena.gates:
		var room_id: int = arena._organica_room_id(gate.data.get("to", &""))
		if room_id < 0 or not gate.is_open:
			continue
		var count: int = int(visits.get(room_id, 0))
		if count < fewest:
			fewest = count
			best = gate
	return best


## H-18 : un cœur debout apparaît dans sa salle. Sa chute annonce la contraction ; elle se fait
## au passage de la porte suivante (la salle du cœur change), puis le cœur ne revient plus.
func _hearts(t: Node, dir: String) -> void:
	var arena: TestArena = await _reach_waiting(t, dir)
	arena.organica_rooms = true
	var state: OrganicaState = arena.organica_state()
	var heart_room: int = -1
	for room_id: int in range(64):
		if state.room_definition(room_id).is_empty():
			break
		if state.standing_heart(room_id) != &"":
			heart_room = room_id
			break
	var heart_id := StringName("organica_%d" % heart_room)
	arena.load_sector(heart_id, "arrival")
	await t._frames(2)
	var heart: OrganicaHeart = _heart(arena)
	t.check(heart_room >= 0 and arena.encounter == heart_id and heart != null
		and heart.kind == state.standing_heart(heart_room),
		"H-18 · le cœur de la salle %d apparaît (%s)" % [heart_room, heart.kind if heart != null else &"aucun"])
	if heart == null:
		await t._cleanup(arena)
		return
	var passage_before: int = state.room_definition(heart_room)["room_terrain"]["passage"]
	heart._die()
	t.check(state.pending_contraction() == heart_room and state.destroyed_count() == 1
		and arena.hud.banner.contains("contracte"),
		"H-18 · sa chute annonce la contraction (bandeau : « %s »)" % arena.hud.banner)
	var chart: Dictionary = arena.organica_chart_view()
	t.check(chart.get("rooms", {}).get(heart_room, {}).get("destroyed", false)
		and arena.encounter == heart_id,
		"Carte Organica : le cœur brisé apparaît immédiatement sans quitter la salle")
	var door: SectorGate = _next_gate(arena, {heart_room: 1})
	# La porte disparaît avec la salle : on note ce qu'il faut avant de la franchir.
	var took_door: bool = door != null
	var door_to: StringName = door.data.get("to", &"") if took_door else &"aucune"
	if door != null:
		# Relecture GPT de Bobby (11/12) : une porte qui refuse le passage ne déclenche pas la contraction.
		var was_open: bool = door.is_open
		door.is_open = false
		arena._take_gate(door)
		await t._frames(2)
		t.check(state.pending_contraction() == heart_room and arena.encounter == heart_id
			and state.room_definition(heart_room)["room_terrain"]["passage"] == passage_before,
			"H-18 · porte fermée : pas de passage, donc pas encore de contraction (salle %s, en attente %d)"
			% [arena.encounter, state.pending_contraction()])
		door.is_open = was_open
		arena._take_gate(door)
		await t._frames(2)
	var passage_after: int = state.room_definition(heart_room)["room_terrain"]["passage"]
	t.check(took_door and state.pending_contraction() == -1 and passage_after != passage_before
		and arena._organica_room_id(arena.encounter) >= 0,
		"H-18 · au passage de la porte, Organica se contracte : la salle du cœur change (variante %d -> %d ; porte vers %s, salle actuelle %s, contraction en attente %d)"
		% [passage_before, passage_after, door_to, arena.encounter, state.pending_contraction()])
	arena.load_sector(heart_id, "arrival")
	await t._frames(2)
	t.check(_heart(arena) == null and state.standing_heart(heart_room) == &"",
		"H-18 · en revenant, le cœur détruit n'est plus là")
	var passage: int = passage_after
	await t._cleanup(arena)
	# Reprise : la partie a sauvegardé au passage de la porte, après la contraction.
	arena = _open(t, dir, true)
	arena.organica_rooms = true
	var resumed: OrganicaState = arena.organica_state()
	t.check(resumed != null and resumed.standing_heart(heart_room) == &"" and resumed.destroyed_count() == 1
		and resumed.pending_contraction() == -1
		and resumed.room_definition(heart_room)["room_terrain"]["passage"] == passage,
		"H-18 · reprise : le cœur reste détruit et la salle garde sa nouvelle forme")
	await t._cleanup(arena)


func _heart(arena: TestArena) -> OrganicaHeart:
	for node: Node in arena.actors.get_children():
		if node is OrganicaHeart and not node.is_queued_for_deletion():
			return node
	return null

func _replica_geometry(t: Node) -> void:
	var state := OrganicaState.begin(12345)
	var id := state.entry_room()
	var room := state.room_definition(id)
	var sector := StringName("organica_%d" % id)
	var copy := TestArena._organica_replica_room(sector, state.room_pin(id), {})
	t.check(not copy.is_empty() and copy["room_terrain"] == room["room_terrain"]
		and BiomeLayout.coop_thresholds(copy) == BiomeLayout.coop_thresholds(room),
		"Organica duo : collision et portes identiques sans créer une seconde population")
	var invalid := state.room_pin(id)
	invalid["variant"] = 4
	t.check(TestArena._organica_replica_room(sector, invalid, {}).is_empty(),
		"Organica duo : variante inconnue refusée")


func _personal_chart_recovery(t: Node) -> void:
	var state := OrganicaState.begin(12345)
	var layout := OrganicaLayout.generate(state.run_seed())
	var start: int = state.entry_room()
	var valve_id := -1
	for link_id: int in range(layout["links"].size()):
		if layout["links"][link_id]["kind"] == &"valve":
			valve_id = link_id
			break
	t.check(valve_id >= 0, "Carte Organica : valve présente dans le plan de test")
	if valve_id < 0:
		return
	var valve: Dictionary = layout["links"][valve_id]
	var closed_room: int = valve["to"]
	var closed_def := state.room_definition(closed_room)
	var visible: Array[int] = []
	visible.assign(closed_def.get("organica_visible_links", []))
	t.check(visible.has(valve_id) and not closed_def.get("organica_closed_valves", []).is_empty(),
		"Carte Organica : le côté fermé est dessiné et observable")
	state.observe(OrganicaState.MAP_HOST_SLOT, closed_room, visible)
	state.observe(OrganicaState.MAP_GUEST_SLOT, start)
	var restored := OrganicaState.from_dict(state.to_dict())
	t.check(restored != null, "Carte Organica : relecture du modèle")
	if restored == null:
		return
	var guest_chart := restored.chart(OrganicaState.MAP_GUEST_SLOT)
	t.check(restored.chart(OrganicaState.MAP_HOST_SLOT)["rooms"].has(closed_room) and start != closed_room
		and guest_chart["rooms"].has(start) and not guest_chart["rooms"].has(closed_room),
		"Carte Organica : deux mémoires séparées après reprise, sans révéler un voisin")
	restored.forget_chart(OrganicaState.MAP_GUEST_SLOT)
	t.check(restored.chart(OrganicaState.MAP_GUEST_SLOT)["rooms"].is_empty()
		and restored.chart(OrganicaState.MAP_HOST_SLOT)["rooms"].has(closed_room),
		"Carte Organica : une place libérée ne lègue pas ses découvertes au nouvel invité")

func _duo_contraction_occupancy(t: Node) -> void:
	var state := OrganicaState.begin(12345)
	var layout := OrganicaLayout.generate(state.run_seed())
	var start: int = state.entry_room()
	var valve_end := -1
	for link: Dictionary in layout["links"]:
		if link["kind"] == &"valve":
			valve_end = link["to"]
			break
	var heart := -1
	for i: int in range(layout["rooms"].size()):
		if i != valve_end and layout["rooms"][i]["heart"] != &"":
			heart = i
			break
	t.check(heart >= 0 and valve_end >= 0, "Organica duo : cœur et valve de la simulation distincts")
	if heart < 0 or valve_end < 0:
		return
	var host: int = OrganicaState.MAP_HOST_SLOT
	var guest: int = OrganicaState.MAP_GUEST_SLOT
	var feet: Vector2 = OrganicaTerrain.ENTRY_FEET
	var host_move := {host: {"room": start, "feet": feet}}
	t.check(state.set_safe_position(guest, heart, feet) and not state.announce_contraction(heart).is_empty(),
		"Organica duo : second appui enregistré et contraction en attente")
	var before := state.to_dict()
	t.check(state.stage_duo_contraction(host_move).is_empty() and state.to_dict() == before,
		"Organica duo : un invité resté dans la salle du cœur bloque la mutation, même sans signal d'activité")
	t.check(state.set_safe_position(guest, valve_end, feet), "Organica duo : invité à une autre salle, côté valve")
	before = state.to_dict()
	t.check(state.stage_duo_contraction(host_move).is_empty() and state.to_dict() == before,
		"Organica duo : pas d'inversion dans la salle occupée par le joueur immobile")
	var restored := OrganicaState.from_dict(before)
	t.check(restored != null and restored.safe_position(guest).get("room", -1) == valve_end,
		"Organica duo : sauvegarde et reprise gardent les deux appuis distincts")
	var joint := {host: {"room": start, "feet": feet}, guest: {"room": start, "feet": feet}}
	var receipt := state.stage_duo_contraction(joint)
	t.check(not receipt.is_empty() and state.pending_contraction() == -1,
		"Organica duo : les deux places quittent la zone, contraction préparée")
	if receipt.is_empty():
		return
	state.rollback_duo_contraction(receipt)
	t.check(state.to_dict() == before, "Organica duo : seuil refusé, restauration exacte du terrain et des appuis")
	receipt = state.stage_duo_contraction(joint)
	t.check(not receipt.is_empty() and state.to_dict()["applied"].size() == 1
		and state.stage_duo_contraction(joint).is_empty(),
		"Organica duo : nouvelle tentative, un seul reçu")
	state.forget_guest_position()
	t.check(state.safe_position(guest).is_empty() and not state.safe_position(host).is_empty(),
		"Organica duo : rotation d'identité efface uniquement l'ancien appui invité")
