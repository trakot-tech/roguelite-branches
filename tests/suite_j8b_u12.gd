extends RefCounted
## J8-b unité 12 (préparation de la recette humaine) : interrupteur « Terrain » du menu.
## Désactivé par défaut (le jeu reste en J7) ; activé, il demande les routes générées pour Solo et Héberger,
## jamais pour Rejoindre (l'invité suit l'hôte) ; un argument explicite garde la priorité.

const MENU_SCENE: PackedScene = preload("res://scenes/ui/main_menu.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	var dir: String = "user://u12_menu"
	DirAccess.make_dir_recursive_absolute(dir)
	var m: MainMenu = MENU_SCENE.instantiate()
	m.dry_run = true
	m.save_dir = dir
	t.add_child(m)
	for i: int in 3:
		await t.get_tree().process_frame
	var launched: Array[Dictionary] = []
	m.launch_requested.connect(func(cfg: Dictionary) -> void: launched.append(cfg))
	# Décision [V] du 30/11 : terrain creusé par défaut, aucun choix de terrain à plateformes proposé au joueur.
	var no_choice: bool = m._terrain_button == null
	m._launch({"mode": "solo", "biomes": false})
	m._launch({"mode": "host"})
	m._launch({"mode": "client", "address": "127.0.0.1"})
	m._launch({"mode": "solo", "biomes": false, "generated": false})
	t.check(m.terrain_dug and no_choice and launched.size() == 4, "u12 menu : terrain creuse par defaut, aucun bouton de terrain classique (%d lancements)" % launched.size())
	if launched.size() == 4:
		t.check(bool(launched[0].get("generated", false)), "u12 menu : Solo -> routes generees (terrain creuse)")
		var host_ok: bool = bool(launched[1].get("generated", false)) or not m.coop_available()
		t.check(host_ok, "u12 menu : Heberger -> routes generees (ou repli solo sans coop)")
		t.check(not launched[2].has("generated") or launched[2]["mode"] != "client", "u12 menu : Rejoindre ne force jamais la geometrie (l'invite suit l'hote)")
		t.check(not bool(launched[3].get("generated", true)), "u12 menu : --legacy-routes (generated=false, tests seulement) garde la priorite")
	m.queue_free()
	await t.get_tree().process_frame
