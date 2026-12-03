extends Node
## Captures de l'écran « Commandes » (V2.1) : texte normal et agrandi. Rendu réel (pas headless), dossier --out=.

func _ready() -> void:
	var out: String = "user://captures_commandes"
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	DirAccess.make_dir_recursive_absolute(out)
	GameSettings.path_override = "user://test_commandes_shots.cfg"
	for large: bool in [false, true]:
		GameSettings.large_text = large
		var menu: Node = (load("res://scenes/ui/main_menu.tscn") as PackedScene).instantiate()
		add_child(menu)
		await _frames(30)
		var opt: OptionsPanel = _find(menu)
		if opt == null:
			printerr("panneau Options introuvable")
			break
		menu.show_screen(&"join")
		(menu._pad_keys["1"] as Button).grab_focus()
		await _frames(10)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("rejoindre_%s.png" % ("grand" if large else "normal")))
		menu.show_screen(&"options")
		await _frames(5)
		opt._commands.pressed.emit()
		opt._remap._preset.pressed.emit()
		opt._remap._preset.grab_focus()
		await _frames(20)
		await RenderingServer.frame_post_draw
		get_viewport().get_texture().get_image().save_png(out.path_join("commandes_%s.png" % ("grand" if large else "normal")))
		menu.queue_free()
		InputRemap.reset_all()
		await _frames(5)
	get_tree().quit()


func _find(n: Node) -> OptionsPanel:
	if n is OptionsPanel:
		return n
	for c: Node in n.get_children():
		var r: OptionsPanel = _find(c)
		if r != null:
			return r
	return null


func _frames(n: int) -> void:
	for i: int in n:
		await get_tree().process_frame
