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
	# Cases utilisées : les animations rangées (colonnes 0 à frames-1) et les poses uniques des combos
	# du 17/12 (« col »), posées dans des cases libres de rangées existantes.
	var used: Dictionary = {}
	var singles: Dictionary = {}
	for anim: StringName in entry["anims"]:
		var info: Dictionary = entry["anims"][anim]
		if info.has("col"):
			used[Vector2i(int(info["col"]), int(info["row"]))] = true
			singles[anim] = Vector2i(int(info["col"]), int(info["row"]))
		else:
			for column: int in int(info["frames"]):
				used[Vector2i(column, int(info["row"]))] = true
	# Pose unique sans lame : le rappel désarmé laisse les yeux seuls (« une lame absente laisse les yeux seuls »).
	const EYES_ONLY: Array[StringName] = [&"fau_recall_empty"]
	var valid := true
	var incomplete: Array[String] = []
	var rows: Dictionary = {}
	for anim: StringName in entry["anims"]:
		rows[int(entry["anims"][anim]["row"])] = true
	for row: int in rows:
		for column: int in range(mask.get_width() / size.x):
			var cell := Vector2i(column, row)
			var zones := _zones(mask, sheet, cell * size, size)
			valid = valid and zones["on_silhouette"]
			if used.has(cell):
				if singles.values().has(cell):
					continue  # contrôle dédié ci-dessous, une ligne par pose
				var c: Color = zones["channels"]
				if not (c.r > 0.0 and c.g > 0.0 and c.b > 0.0):
					incomplete.append("rangée %d colonne %d" % [row, column])
				valid = valid and c.r > 0.0 and c.g > 0.0 and c.b > 0.0
			else:
				var c2: Color = zones["channels"]
				valid = valid and c2.r == 0.0 and c2.g == 0.0 and c2.b == 0.0
	if not incomplete.is_empty():
		print("Voies de la Faucheuse : cases utilisées sans les trois canaux : ", ", ".join(incomplete))
	t.check(valid, "Voies de la Faucheuse : trois zones par pose, cases inutilisées vides, liserés et reflets sur la silhouette")
	for anim: StringName in singles:
		var cell: Vector2i = singles[anim]
		var zones := _zones(mask, sheet, cell * size, size)
		var c: Color = zones["channels"]
		var complete: bool = c.r > 0.0 and c.g > 0.0 and c.b > 0.0
		if anim in EYES_ONLY:
			complete = c.r > 0.0 and c.g == 0.0 and c.b == 0.0
		t.check(complete and zones["on_silhouette"],
			"Voies de la Faucheuse : pose unique %s, zones %s" % [anim, "des yeux seuls" if anim in EYES_ONLY else "complètes"])


## Canaux maximaux de la case et vérité « les liserés et reflets (R, G) tombent sur la silhouette ».
func _zones(mask: Image, sheet: Image, origin: Vector2i, size: Vector2i) -> Dictionary:
	var zones := Color(0, 0, 0)
	var on_silhouette := true
	for y: int in range(origin.y, origin.y + size.y):
		for x: int in range(origin.x, origin.x + size.x):
			var pixel := mask.get_pixel(x, y)
			zones.r = maxf(zones.r, pixel.r)
			zones.g = maxf(zones.g, pixel.g)
			zones.b = maxf(zones.b, pixel.b)
			if pixel.r > 0.0 or pixel.g > 0.0:
				on_silhouette = on_silhouette and sheet.get_pixel(x, y).a > 0.0
	return {"channels": zones, "on_silhouette": on_silhouette}
