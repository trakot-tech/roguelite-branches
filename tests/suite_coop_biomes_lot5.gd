extends RefCounted


func run(t: Node) -> void:
	var profile := PlayerProfile.from_dict({"version": 1})
	t.check(profile.coop_receipts.is_empty(), "Gains V4 : lecture d'un ancien profil sans reçus")
	var dir := "user://test_coop_biomes_lot5_%d" % Time.get_ticks_usec()
	var path := PlayerProfile.path_for(dir)
	var batch := {"run1:2:7:1": {"hero": &"faucheuse", "xp": 12, "essence": 3, "stats": {&"kills": 1}},
		"run1:2:ame:puits": {"soul_biome": &"biome_puits", "soul_boss": &"mini_boss_puits"}}
	t.check(profile.commit_coop_rewards("", batch).is_empty() and profile.coop_receipts.is_empty()
		and _xp(profile) == 0 and profile.souls_count() == 0,
		"Gains V4 : sans écriture, aucun effet ni confirmation")
	var error_before := SaveStore.last_error
	var warning_before := SaveStore.last_warning
	t.check(DirAccess.make_dir_recursive_absolute(dir) == OK, "Gains V4 : dossier de test créé")
	# Un répertoire à l'emplacement du temporaire force une vraie erreur d'écriture.
	var barrier := path + ".tmp"
	t.check(DirAccess.make_dir_absolute(barrier) == OK, "Gains V4 : obstacle d'écriture créé")
	t.check(profile.commit_coop_rewards(path, batch).is_empty() and profile.coop_receipts.is_empty()
		and _xp(profile) == 0 and profile.souls_count() == 0,
		"Gains V4 : échec d'écriture sans gain ni reçu en mémoire")
	DirAccess.remove_absolute(barrier)
	t.check(profile.commit_coop_rewards(path, batch).size() == 2, "Gains V4 : nouvelle tentative confirmée")
	var reread := PlayerProfile.load_or_migrate(path, {})
	t.check(_xp(reread) == 12 and reread.progress.get("essence", 0) == 3 and reread.souls_count() == 1
		and reread.coop_receipts.size() == 2,
		"Gains V4 : XP, essence, âme de mini-boss et reçus relus ensemble")
	t.check(reread.commit_coop_rewards(path, batch).size() == 2 and _xp(reread) == 12,
		"Gains V4 : même lot confirmé après relecture sans second versement")
	var repeat_soul := {"run2:2:ame:puits": batch.get("run1:2:ame:puits", {})}
	t.check(reread.commit_coop_rewards(path, repeat_soul).size() == 1 and reread.souls_count() == 1,
		"Gains V4 : autre expédition, même mini-boss, une seule âme permanente")
	var final_profile := PlayerProfile.load_or_migrate(path, {})
	t.check(final_profile.to_dict() == reread.to_dict(),
		"Gains V4 : le profil relu contient les mêmes gains et reçus")
	SaveStore.clear(path)
	DirAccess.remove_absolute(dir)
	SaveStore.last_error = error_before
	SaveStore.last_warning = warning_before


func _xp(profile: PlayerProfile) -> int:
	return int(ProgressBook.hero(profile.progress, &"faucheuse").get("xp", 0))
