extends RefCounted
## Contrôle CPU des trois canaux et de l'alignement avec les cases du catalogue.


func run(t: Node) -> void:
	const ID := &"faucheuse"
	var entry: Dictionary = SpriteCatalog.SHEETS[ID]
	var mask := Image.load_from_file(entry["voie"])
	var sheet := Image.load_from_file(entry["tex"])
	t.check(mask != null and sheet != null and mask.get_size() == sheet.get_size(),
		"Voies de la Faucheuse : masque RGB aligné sur la planche")
	if mask == null or sheet == null or mask.get_size() != sheet.get_size():
		return

	var size: Vector2i = entry["frame"]
	var valid := true
	for anim: StringName in entry["anims"]:
		var info: Dictionary = entry["anims"][anim]
		for column: int in range(mask.get_width() / size.x):
			var origin := Vector2i(column, int(info["row"])) * size
			var zones := Color(0, 0, 0)
			for y: int in range(origin.y, origin.y + size.y):
				for x: int in range(origin.x, origin.x + size.x):
					var pixel := mask.get_pixel(x, y)
					zones.r = maxf(zones.r, pixel.r)
					zones.g = maxf(zones.g, pixel.g)
					zones.b = maxf(zones.b, pixel.b)
					if pixel.r > 0.0 or pixel.g > 0.0:
						valid = valid and sheet.get_pixel(x, y).a > 0.0
			if column < int(info["frames"]):
				valid = valid and zones.r > 0.0 and zones.g > 0.0 and zones.b > 0.0
			else:
				valid = valid and zones.r == 0.0 and zones.g == 0.0 and zones.b == 0.0
	t.check(valid, "Voies de la Faucheuse : trois zones par pose, cases inutilisées vides, liserés et reflets sur la silhouette")
