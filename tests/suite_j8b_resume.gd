extends RefCounted
## J8-b unité 4 : mode de carte ÉPINGLÉ par expédition, et reprise RÉELLE (fichiers écrits par le jeu via SaveStore,
## relus par une NOUVELLE instance de l'arène). Aucun point de reprise fabriqué à la main, sauf pour imiter explicitement
## un ancien format (champs retirés d'un vrai fichier).

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const ROOT: String = "user://suite_j8b_resume"

var t: Node


func run(runner: Node) -> void:
	t = runner
	await test_pinned_mode()
	await test_real_resume_j8()
	await test_old_formats()
	await test_stale_identity()
	await test_intro_on_path_and_view_trigger()


func frames(n: int) -> void:
	await t._frames(n)


func dir_for(name: String) -> String:
	var d: String = ROOT.path_join(name)
	if DirAccess.dir_exists_absolute(d):
		for f: String in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))
	return d


func new_arena(save_dir: String, generated: bool, resume: bool = false) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = save_dir
	arena.generated_routes = generated
	if resume:
		arena.net_config = {"recovery": "resume"}
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	return arena


func go(arena: TestArena, gate_id: StringName) -> void:
	arena._take_gate(arena.gate_by_id(gate_id))
	await frames(2)


## Ce qui fait la carte jouée : empreinte complète, portes, entrées, placements.
func shape(arena: TestArena) -> Dictionary:
	var d: Dictionary = arena.sector_def()
	var gates: Array = d["gates"].map(func(g: Dictionary) -> Rect2: return g["rect"])
	return {"fp": MapPool.def_fingerprint(d) if d.has("terrain") else "", "gates": gates, "entries": d["entries"], "grunts": d["grunts"],
		"lanceurs": d["lanceurs"], "trouvailles": d["trouvailles"], "width": d["width"], "ident": arena.map_identity()}


func is_j8(arena: TestArena) -> bool:
	return arena.sector_def().has("terrain")


func test_pinned_mode() -> void:
	# Expédition commencée en J8 : reste J8 même si le réglage change.
	var a := await new_arena(dir_for("pin_j8"), true)
	t.check(String(a.run["map_mode"]) == "j8", "mode épinglé : expédition commencée avec le réglage J8 -> run.map_mode = j8")
	a.generated_routes = false
	await go(a, &"exit_a")
	t.check(a.encounter == &"a1" and is_j8(a) and not a.map_identity().is_empty(), "mode épinglé : réglage coupé en cours d'expédition J8 -> la route reste J8 (carte du réservoir)")
	a.load_sector(&"b1")
	await frames(2)
	t.check(is_j8(a), "mode épinglé : un secteur chargé plus tard dans la même expédition reste J8")
	# Nouvelle expédition (retour au refuge) : le réglage courant s'applique.
	a.load_sector(SectorDefs.START)
	await frames(2)
	t.check(String(a.run["map_mode"]) == "j7", "mode épinglé : l'expédition suivante prend le réglage courant (J7)")
	await go(a, &"exit_a")
	t.check(a.encounter == &"a1" and not is_j8(a), "mode épinglé : expédition suivante en J7")
	a.queue_free()
	# Inverse : expédition commencée en J7, réglage activé ensuite.
	var b := await new_arena(dir_for("pin_j7"), false)
	t.check(String(b.run["map_mode"]) == "j7", "mode épinglé : expédition commencée en J7 -> run.map_mode = j7")
	b.generated_routes = true
	await go(b, &"exit_b")
	t.check(b.encounter == &"b1" and not is_j8(b) and b.map_identity().is_empty(), "mode épinglé : réglage activé en cours d'expédition J7 -> la route reste J7")
	b.load_sector(SectorDefs.START)
	await frames(2)
	t.check(String(b.run["map_mode"]) == "j8", "mode épinglé : l'expédition suivante prend le réglage courant (J8)")
	await go(b, &"exit_b")
	t.check(b.encounter == &"b1" and is_j8(b), "mode épinglé : expédition suivante en J8")
	b.queue_free()
	await frames(2)


func test_real_resume_j8() -> void:
	for route: String in ["a", "b"]:
		for flag_after: bool in [true, false]:
			var label: String = "route %s, réglage à la reprise %s" % [route.to_upper(), "J8" if flag_after else "J7 (inversé)"]
			var dir: String = dir_for("resume_%s_%s" % [route, flag_after])
			var a := await new_arena(dir, true)
			await go(a, StringName("exit_" + route))
			var before: Dictionary = shape(a)
			var seed_before: int = a.world.world_seed
			var wrote: bool = a._save_world()  # monde.sav réellement écrit par le jeu EN PLEIN secteur J8
			t.check(is_j8(a) and not (before["ident"] as Dictionary).is_empty() and wrote \
					and FileAccess.file_exists(SaveStore.world_path(dir)) and FileAccess.file_exists(SaveStore.recovery_path(dir)),
				"reprise J8 [%s] : monde.sav et reprise écrits par le jeu en plein secteur J8, identité %s" % [label, (before["ident"] as Dictionary).get("index", "?")])
			a.queue_free()  # quitter
			await frames(3)
			var b := await new_arena(dir, flag_after, true)
			var after: Dictionary = shape(b)
			t.check(b.recovered_from.get("sector", &"") == b.encounter and b.encounter == StringName(route + "1") and is_j8(b), "reprise J8 [%s] : secteur repris, carte J8" % label)
			t.check(after["ident"] == before["ident"] and after["fp"] == before["fp"] and after["fp"] != "", "reprise J8 [%s] : même identité {secteur, version, index, empreinte} et même empreinte de grille" % label)
			t.check(after["gates"] == before["gates"] and after["entries"] == before["entries"] and after["width"] == before["width"], "reprise J8 [%s] : mêmes portes, entrées et dimensions" % label)
			t.check(after["grunts"] == before["grunts"] and after["lanceurs"] == before["lanceurs"] and after["trouvailles"] == before["trouvailles"], "reprise J8 [%s] : mêmes placements (ennemis, trouvailles)" % label)
			t.check(b.world.world_seed == seed_before and String(b.run["map_mode"]) == "j8", "reprise J8 [%s] : graine du monde relue, mode J8 conservé pour la fin de l'expédition" % label)
			# Le point de reprise suivant garde l'identité (reprise en chaîne).
			var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
			t.check(MapPool.identity(snap.get("gen", {})) == before["ident"], "reprise J8 [%s] : le point de reprise réécrit garde l'identité" % label)
			b.queue_free()
			await frames(3)


func test_old_formats() -> void:
	# Ancien monde.sav + ancienne reprise J7 (aucune identité, aucun mode épinglé) : se charge, secteur repris en J7.
	var dir: String = dir_for("old_j7")
	var a := await new_arena(dir, false)
	await go(a, &"exit_a")
	var world_before: Dictionary = a.world.to_dict()
	a._save_world()
	var snap: Dictionary = SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	var run_old: Dictionary = snap["run"]
	run_old.erase("map_mode")  # un fichier écrit avant cette unité
	snap.erase("gen")
	SaveStore.write(SaveStore.recovery_path(dir), "reprise", snap)
	a.queue_free()
	await frames(3)
	var b := await new_arena(dir, true, true)
	t.check(b.encounter == &"a1" and not is_j8(b) and b.map_identity().is_empty(), "ancienne reprise J7 : se charge, secteur repris en J7 même avec le réglage J8")
	t.check(String(b.run["map_mode"]) == "j7" and b.world.world_seed == int(world_before["world_seed"]) and b.world.expeditions_started == int(world_before["expeditions_started"]),
		"ancienne reprise J7 : monde.sav relu (graine, expéditions), expédition épinglée J7 jusqu'à sa fin")
	await go(b, &"a1_exit")
	t.check(b.encounter == &"carrefour", "ancienne reprise J7 : la suite de l'expédition se joue normalement")
	b.load_sector(SectorDefs.START)
	await frames(2)
	await go(b, &"exit_b")
	t.check(b.encounter == &"b1" and is_j8(b), "ancienne reprise J7 : l'expédition suivante est bien J8 (réglage courant)")
	b.queue_free()
	await frames(3)
	# Reprise J8 écrite avant l'épinglage (identité de réservoir, pas de mode) : reste J8, même carte.
	var dir2: String = dir_for("old_j8_nomode")
	var c := await new_arena(dir2, true)
	await go(c, &"exit_a")
	var before: Dictionary = shape(c)
	var snap2: Dictionary = SaveStore.read(SaveStore.recovery_path(dir2), "reprise")
	(snap2["run"] as Dictionary).erase("map_mode")
	SaveStore.write(SaveStore.recovery_path(dir2), "reprise", snap2)
	c.queue_free()
	await frames(3)
	var d := await new_arena(dir2, false, true)
	t.check(is_j8(d) and shape(d)["fp"] == before["fp"] and shape(d)["ident"] == before["ident"] and String(d.run["map_mode"]) == "j8",
		"reprise J8 sans mode épinglé (version précédente) : même carte, expédition J8")
	d.queue_free()
	await frames(3)


func test_stale_identity() -> void:
	var cases: Array = []
	var pool: Dictionary
	cases.append(["version inconnue", func(p: Dictionary) -> void: p["version"] = 999])
	cases.append(["empreinte différente", func(p: Dictionary) -> void: p["fp"] = "0".repeat(64)])
	cases.append(["index hors réservoir", func(p: Dictionary) -> void: p["index"] = 4242])
	cases.append(["secteur inconnu", func(p: Dictionary) -> void: p["sector"] = "zz"])
	cases.append(["secteur d'une autre route", func(p: Dictionary) -> void: p["sector"] = "b1"])
	for c: Array in cases:
		var dir: String = dir_for("stale_" + String(c[0]).md5_text().substr(0, 6))
		var a := await new_arena(dir, true)
		await go(a, &"exit_a")
		var snap: Dictionary = SaveStore.read(SaveStore.recovery_path(dir), "reprise")
		pool = (snap["gen"] as Dictionary)["pool"]
		(c[1] as Callable).call(pool)
		SaveStore.write(SaveStore.recovery_path(dir), "reprise", snap)
		a.queue_free()
		await frames(3)
		var b := await new_arena(dir, true, true)
		var warned: bool = b.hud.banner.contains("J7") and b.hud.banner.contains("inutilisable")
		t.check(b.encounter == &"a1" and not is_j8(b) and warned, "identité %s : secteur repris en J7 avec avertissement visible, sans plantage" % c[0])
		b.queue_free()
		await frames(3)
	# Valeurs de mauvais type / génération ancienne non reconstruisible.
	var junk: Array = [["pool pas un dictionnaire", {"pool": "x"}], ["génération v9 inconnue", {"p": "a1", "s": 5, "a": 0, "c": "zz", "v": 1}], ["gen d'une autre route", {"p": "zzz"}]]
	for j: Array in junk:
		var dir2: String = dir_for("junk_" + String(j[0]).md5_text().substr(0, 6))
		var a2 := await new_arena(dir2, true)
		await go(a2, &"exit_a")
		var snap2: Dictionary = SaveStore.read(SaveStore.recovery_path(dir2), "reprise")
		snap2["gen"] = j[1]
		SaveStore.write(SaveStore.recovery_path(dir2), "reprise", snap2)
		a2.queue_free()
		await frames(3)
		var b2 := await new_arena(dir2, true, true)
		t.check(b2.encounter == &"a1" and not is_j8(b2) and b2.hud.banner.contains("J7"), "gen %s : J7 avec avertissement visible, sans plantage" % j[0])
		b2.queue_free()
		await frames(3)


## Introduction surnaturelle (J8) : la zone de chaque carte est sur le chemin principal (planificateur) ; le déclenchement
## se fait dès que la zone est à l'écran (marge 320 x 180), jamais plus loin.
func test_intro_on_path_and_view_trigger() -> void:
	var arena := await new_arena(dir_for("intro_view"), true)
	arena.world.supernatural_intro_pending = true
	arena.load_sector(SectorDefs.START)  # nouvelle expédition avec l'introduction programmée
	await frames(2)
	await go(arena, &"exit_a")
	var imp: Imprint = arena.imprint
	t.check(imp != null and imp.intro and imp.phase == Imprint.Phase.DORMANT and imp.custom_layout, "introduction J8 : empreinte en attente de l'équipe sur la route A générée")
	var zone: Rect2 = imp.layout["zone"]
	arena.hero.global_position = Vector2(zone.position.x - 520.0, zone.get_center().y)
	arena.hero.velocity = Vector2.ZERO
	# Héros figé : posé n'importe où sur une carte tirée au hasard, il pouvait tomber ou être éjecté de la roche
	# et se rapprocher de la zone (échec intermittent). On ne teste ici que la règle de distance.
	arena.hero.set_physics_process(false)
	# Sur certaines cartes, l'arrivée est déjà à moins d'un écran de la zone : le compte à rebours a pu démarrer
	# avant ce déplacement (comportement voulu). On le remet à zéro pour tester la seule règle de distance.
	imp._intro_wait = -1.0
	var placed: Vector2 = arena.hero.global_position
	await frames(40)
	var held: Vector2 = arena.hero.global_position
	t.check(imp.phase == Imprint.Phase.DORMANT, "introduction J8 : équipe à 520 px de la zone (hors écran) : rien ne se déclenche (héros %s -> %s)" % [placed, held])
	imp.set_physics_process(false)
	var visible_point := Vector2(zone.position.x - 280.0, zone.get_center().y)
	arena.hero.global_position = visible_point
	imp._physics_process(Imprint.INTRO_DELAY + 0.01)
	t.check(imp.phase == Imprint.Phase.RISING, "introduction J8 : zone à l'écran (280 px) : la montée commence")
	arena.hero.global_position = placed
	imp._physics_process(Imprint.RISE_TIME + 0.01)
	t.check(imp.phase == Imprint.Phase.DORMANT and not arena.world.supernatural_intro_seen,
		"introduction J8 : sortie du champ pendant la montée, aucun crédit")
	arena.hero.global_position = visible_point
	imp._physics_process(Imprint.INTRO_DELAY + 0.01)
	imp._physics_process(Imprint.RISE_TIME + 0.01)
	t.check(imp.phase == Imprint.Phase.SURFACED and arena.world.supernatural_intro_seen,
		"introduction J8 : le retour dans la marge permet d'observer l'affleurement")
	arena.queue_free()
	await frames(2)
	# Les 96 cartes du réservoir : le chemin principal traverse la zone d'introduction (voir tests/j8_intro_reach.tscn).
	var m := MapPool.manifest()
	t.check(m.pool_version == 3 and MapPool.size(&"a1") == 48 and MapPool.size(&"b1") == 48, "réservoir v3 : 48 cartes par route")
