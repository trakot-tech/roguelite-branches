extends RefCounted

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var dir := "user://test_invite_profil_%d" % Time.get_ticks_usec()
	var path := PlayerProfile.path_for(dir)
	var arena: TestArena = ARENA_SCENE.instantiate()
	t.add_child(arena)
	arena.profile_path = path
	t.check(SaveStore.write(path, PlayerProfile.KIND, {"version": 1}), "Profil invité : ancien fichier")
	arena.profile = PlayerProfile.load_or_migrate(path, {})
	t.check(arena.profile.techniques.is_empty() and arena.profile.expeditions_played == 0
		and arena.profile.counted.is_empty(), "Profil invité : champs absents lus comme vides")
	arena.save_guest_techniques([&"inconnue", 42])
	# Liste plus longue que le catalogue complet : refusée en bloc (la taille suit TechniqueDefs.ALL).
	var trop_longue: Array = [&"prison_givre", &"taillade_montante"]
	while trop_longue.size() <= TechniqueDefs.ALL.size():
		trop_longue.append(&"inconnue")
	arena.save_guest_techniques(trop_longue)
	t.check(arena.profile.techniques.is_empty(), "Profil invité : types, identifiants et tailles contrôlés")
	arena.save_guest_techniques([&"prison_givre", "inconnue"])
	arena.save_guest_techniques([&"prison_givre", "prison_givre"])
	var reloaded := PlayerProfile.load_or_migrate(path, {})
	t.check(reloaded.techniques == [&"prison_givre"] and reloaded.expeditions_played == 0,
		"Profil invité : relecture du gain unique dans le format solo")

	var guest := arena.spawn_guest(&"mage")
	# Épuise les reliques éligibles pour rendre le tirage de technique déterministe.
	guest.loadout.relics.assign(RelicDefs.ORDER)
	arena.net.mode = NetSync.Mode.HOST
	arena.world.techniques_unlocked.assign([&"prison_givre"])
	t.check(arena.roll_offer(guest).is_empty(), "Offres invité : catalogue de l’hôte ignoré")
	arena.world.techniques_unlocked.clear()
	arena.net.guest_techniques = PlayerProfile.network_techniques(reloaded.techniques)
	t.check(arena.roll_offer(guest) == {"kind": &"technique", "id": &"prison_givre"},
		"Offres invité : technique tirée de son profil")
	arena.net.mode = NetSync.Mode.SOLO
	arena.queue_free()
	await t.get_tree().process_frame
	var solo: TestArena = ARENA_SCENE.instantiate()
	solo.save_dir = dir
	solo.start_encounter = &"training"
	t.add_child(solo)
	t.check(solo.profile.techniques == [&"prison_givre"] and solo.world.techniques_unlocked.has(&"prison_givre"),
		"Retour en solo : le catalogue de l’arène contient le gain invité")
	solo.queue_free()
	await t.get_tree().process_frame
	SaveStore.clear(path)
	SaveStore.clear(SaveStore.world_path(dir))
	DirAccess.remove_absolute(dir)
