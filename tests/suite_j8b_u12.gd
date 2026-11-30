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
	var default_off: bool = not m.terrain_dug and m._terrain_button != null and m._terrain_button.text.begins_with("Terrain : classique")
	m._launch({"mode": "solo"})
	var solo_j7: bool = launched.size() == 1 and not bool(launched[0].get("generated", false))
	t.check(default_off and solo_j7, "u12 menu : interrupteur Terrain present, classique (J7) par defaut, Solo sans routes generees")
	m._terrain_button.pressed.emit()
	var on: bool = m.terrain_dug and m._terrain_button.text.contains("creusé")
	m._launch({"mode": "solo"})
	m._launch({"mode": "host"})
	m._launch({"mode": "client", "address": "127.0.0.1"})
	m._launch({"mode": "solo", "generated": false})
	t.check(on and launched.size() == 5, "u12 menu : le bouton bascule vers « creusé (essai J8) » (%d lancements)" % launched.size())
	if launched.size() == 5:
		t.check(bool(launched[1].get("generated", false)), "u12 menu : Solo avec terrain creuse -> routes generees")
		var host_ok: bool = bool(launched[2].get("generated", false)) or not m.coop_available()
		t.check(host_ok, "u12 menu : Heberger avec terrain creuse -> routes generees (ou repli solo sans coop)")
		t.check(not launched[3].has("generated") or launched[3]["mode"] != "client", "u12 menu : Rejoindre ne force jamais la geometrie (l'invite suit l'hote)")
		t.check(not bool(launched[4].get("generated", true)), "u12 menu : --legacy-routes (generated=false) garde la priorite sur le menu")
	m.queue_free()
	await t.get_tree().process_frame
