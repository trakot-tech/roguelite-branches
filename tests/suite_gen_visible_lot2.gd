extends RefCounted

const MENU_SCENE: PackedScene = preload("res://scenes/ui/main_menu.tscn")


func run(t: Node) -> void:
	var direct := FumeeExport.itinerary(false)
	var reserve := FumeeExport.itinerary(true)
	t.check(direct == [SectorDefs.START, BiomeLayout.ENTRY, BiomeLayout.CACHOT, BiomeLayout.DESCENTE,
		BiomeLayout.BOSS, BiomeLayout.EXIT, SectorDefs.START],
		"Lot 2 : le trajet direct traverse les Puits publics jusqu'au retour")
	t.check(reserve == [SectorDefs.START, BiomeLayout.ENTRY, BiomeLayout.CACHOT, BiomeLayout.RESERVE,
		BiomeLayout.CACHOT, BiomeLayout.DESCENTE, BiomeLayout.BOSS, BiomeLayout.EXIT, SectorDefs.START],
		"Lot 2 : le détour visite la Réserve et revient par le Cachot")
	t.check(not BiomeLayout.has_secret(51803) and BiomeLayout.has_secret(2),
		"Lot 2 : les graines CI couvrent les deux règles du Cachot secret")

	var menu: MainMenu = MENU_SCENE.instantiate()
	menu.dry_run = true
	menu.save_dir = "user://test_gen_visible_lot2_%d" % Time.get_ticks_usec()
	var original_quit: bool = t.get_tree().auto_accept_quit
	t.add_child(menu)
	var launches: Array[Dictionary] = []
	menu.launch_requested.connect(func(cfg: Dictionary) -> void: launches.append(cfg))
	menu._puits_smoke = {"seed": 2, "hero": &"mage", "detour": true}
	menu._start_puits_smoke()
	t.check(launches.size() == 1, "Lot 2 : le robot utilise le bouton solo du menu")
	if not launches.is_empty():
		var cfg: Dictionary = launches[0]
		t.check(cfg.get("hero", &"") == &"mage" and cfg.get("biome_rooms", false)
			and not cfg.get("experimental_biomes", true) and cfg.get("save_dir", "") == menu.save_dir,
			"Lot 2 : choix du Mage et démarrage des salles publiques dans le dossier du cas")
	menu.free()
	t.get_tree().auto_accept_quit = original_quit
