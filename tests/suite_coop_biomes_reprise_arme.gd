extends "res://tests/suite_coop_biomes_lot7.gd"


func run(t: Node) -> void:
	var dir := "user://test_coop_reprise_arme_%d" % Time.get_ticks_usec()
	var cfg := {"mode": "host", "bind": "127.0.0.1", "port": 0, "hero": &"sabreur",
		"save_dir": dir, "net_test": true, "guide": false, "no_journal": true}
	MainMenu._configure_flow(cfg, false)
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": SEED}}),
		"Reprise des armes : monde de recette écrit")
	var arena := _open(t, cfg)
	var guest := arena.spawn_guest(&"mage")
	arena.net.reserve_for(TOKEN)
	var entered := arena._travel_to_sector(BiomeLayout.ENTRY, "arrival", true)
	var host_upgrade := &"autel_lame_remanente"
	var guest_upgrade := &"autel_grimoire_reactions"
	t.check(entered and arena.hero.loadout.add_weapon_upgrade(host_upgrade, &"sabreur")
		and guest.loadout.add_weapon_upgrade(guest_upgrade, &"mage"),
		"Reprise des armes : amélioration distincte pour chaque place")
	arena.write_recovery("arrival")
	var snap := SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(TestArena._is_coop_recovery(snap) and arena.recovery_problem(snap) == "",
		"Reprise des armes : seuil coop public valide")
	await t._cleanup(arena)

	cfg["recovery"] = "resume"
	arena = _open(t, cfg)
	guest = arena.hero_for_slot(NetSync.GUEST_SLOT)
	t.check(arena.encounter == BiomeLayout.ENTRY and arena.coop_biomes_active
		and arena.hero.loadout.weapon_upgrades == [host_upgrade]
		and is_instance_valid(guest) and guest.absent and guest.loadout.weapon_upgrades == [guest_upgrade],
		"Reprise des armes : les deux places retrouvent leur amélioration après redémarrage")
	await t._cleanup(arena)
	for file: String in DirAccess.get_files_at(dir):
		DirAccess.remove_absolute(dir.path_join(file))
	DirAccess.remove_absolute(dir)
