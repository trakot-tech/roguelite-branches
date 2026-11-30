extends RefCounted

const REQUIRED := "àâäçéèêëîïôöùûüÿæœÀÂÄÇÉÈÊËÎÏÔÖÙÛÜŸÆŒ«»’‘“”…–—·•×°←→↑↓✕○□△"
const CORPUS := "res://data/narration/pnj.json"


func run(runner: Node) -> void:
	var theme := load("res://ui/theme_principal.tres") as Theme
	runner.check(theme != null and theme.default_font == GameSettings.BODY_FONT
		and theme.default_font_size == GameSettings.FONT_NATIVE, "Polices : corps et taille du thème global")
	for font: FontFile in [GameSettings.BODY_FONT, GameSettings.TITLE_FONT]:
		runner.check(font != null, "Polices : ressource FontFile chargée")
		if font == null:
			continue
		var missing := ""
		for code: int in range(32, 127):
			if not font.has_char(code):
				missing += String.chr(code)
		for i: int in REQUIRED.length():
			if not font.has_char(REQUIRED.unicode_at(i)):
				missing += REQUIRED[i]
		runner.check(missing.is_empty(), "%s : glyphes requis (manquants : %s)" % [font.get_font_name(), missing])
		runner.check(font.antialiasing == TextServer.FONT_ANTIALIASING_NONE and not font.generate_mipmaps
			and font.hinting == TextServer.HINTING_NONE
			and font.subpixel_positioning == TextServer.SUBPIXEL_POSITIONING_DISABLED
			and not font.multichannel_signed_distance_field, "%s : import pixel" % font.get_font_name())

	var parsed: Variant = JSON.parse_string(FileAccess.get_file_as_string(CORPUS))
	runner.check(parsed is Dictionary and parsed.has("repliques"), "Polices : corpus des PNJ chargé")
	if not (parsed is Dictionary and parsed.has("repliques")):
		return

	var was_large: bool = GameSettings.large_text
	var dialogue := DialogueBox.new()
	runner.add_child(dialogue)
	runner.check(dialogue.text_font() == GameSettings.BODY_FONT, "Polices : thème reçu par la boîte de dialogue")
	for large: bool in [false, true]:
		GameSettings.large_text = large
		var sizes_ok := true
		for requested: int in range(10, 25):
			var size := GameSettings.font(requested)
			sizes_ok = sizes_ok and size > 0 and size % GameSettings.FONT_NATIVE == 0
		runner.check(sizes_ok and dialogue.text_size() == GameSettings.FONT_NATIVE * (2 if large else 1),
			"Polices : multiples de la taille native (agrandi : %s)" % large)
		var widest := ""
		var width := 0.0
		for reply: Dictionary in parsed["repliques"]:
			for box: String in reply["texte"]:
				for line: String in box.split("\n"):
					var measured := dialogue.measure(line)
					if measured > width:
						width = measured
						widest = line
		runner.check(width > 0 and width < 550.0 and width <= dialogue.text_width(),
			"Polices : %.0f px sur 550 (agrandi : %s) — %s" % [width, large, widest])
		var boxes: Array[String] = ["%s\n%s\n%s" % [widest, widest, widest]]
		var pages := dialogue.paginate(boxes)
		runner.check(pages.size() == 1 and pages[0].size() == 3,
			"Polices : trois lignes dans la même boîte (agrandi : %s)" % large)
	GameSettings.large_text = was_large
	dialogue.queue_free()
