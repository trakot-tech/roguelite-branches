extends RefCounted

const MENU := preload("res://scenes/ui/main_menu.tscn")


func run(t: Node) -> void:
	GameSettings.ensure_loaded()
	var old_intro := GameSettings.intro_seen
	var old_force_web := MainMenu.force_organica_web
	var old_force_no_coop := MainMenu.force_no_coop
	GameSettings.intro_seen = true
	MainMenu.force_organica_web = false
	MainMenu.force_no_coop = false
	var menu := MENU.instantiate() as MainMenu
	menu.dry_run = true
	t.add_child(menu)
	await t.get_tree().process_frame
	var main := _texts(menu)
	t.check(menu.current_screen() == &"main" and "Démo jouable" in main
		and "Essayer la Faucheuse (entraînement)" in main and "Essayer les Puits (solo)" in main
		and "V3" not in main and "V1" not in main,
		"CB22 D1 : menu natif, essais identifiables sans jargon")
	t.check("Héberger une partie" in main and "Rejoindre une partie" in main
		and menu.find_child("TryOrganicaWeb", true, false) == null,
		"CB22 D2 : menu PC, coop disponible, aucun bouton d’essai Organica Web")
	menu.show_screen(&"about")
	var about := _texts(menu)
	menu.show_screen(&"howto")
	var how := _texts(menu)
	var claims := ["Sabreur", "Mage", "Faucheuse", "Refuge", "Puits oubliés", "Crêtes brisées", "Forêt engloutie", "Retenue", "Veilleur", "coop à deux"]
	var readme := FileAccess.get_file_as_string("res://README.md").replace("**", "")
	var shared := true
	for marker: String in claims:
		shared = shared and marker in about and marker in how and marker in readme
	t.check(shared and "Options → Commandes" in about and "maintenir" in how,
		"CB22 D2 : héros, biomes, coop et commandes se recoupent dans les trois textes")
	var web := HowToPlay.platform_text(true)
	t.check("solo uniquement" in web and "Organica" in web and "sa propre sauvegarde" in web and "coop" not in web,
		"CB22 D2 : texte prévu pour navigateur, solo et sauvegarde d’essai à part")
	var button := menu.find_child("TryPuits", true, false) as Button
	t.check(button != null and button.text == "Essayer les Puits (solo)",
		"CB22 D1 : contrôle Puits identifiable indépendamment de sa chaîne de texte")
	menu.queue_free()
	await t.get_tree().process_frame
	MainMenu.force_no_coop = old_force_no_coop
	MainMenu.force_organica_web = old_force_web
	GameSettings.intro_seen = old_intro


func _texts(root: Node) -> String:
	var lines: Array[String] = []
	if root is CanvasItem and not root.is_visible_in_tree():
		return ""
	if root is Label or root is Button:
		lines.append(root.text)
	for child: Node in root.get_children():
		var line := _texts(child)
		if not line.is_empty():
			lines.append(line)
	return "\n".join(lines)
