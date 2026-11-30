class_name NpcDefs
extends RefCounted
## PNJ du premier palier (docs/narration/PNJ.md) : planches, animations et lieux.
## Planches : art/npcs/NPCS.md — cases de 96 × 64 px, 6 colonnes, une rangée par animation, pivot (48, 56)
## (y = 56 = bord inférieur des pixels d'appui), regard vers la droite. Portraits 48 × 48.

const CELL := Vector2i(96, 64)
const PIVOT := Vector2(48, 56)
const COLUMNS: int = 6
const PORTRAIT_SIZE := Vector2i(48, 48)

## Ordre fixe (indices transmis à l'invité) : ne pas réordonner.
const ORDER: Array[StringName] = [&"vernelle", &"cabre", &"lisandre", &"neve", &"tracelin"]

## Animations : [nom, rangée, images, images/s, boucle, dernière image tenue] (NPCS.md, « Rangées et cadences »).
const DEFS: Dictionary = {
	&"vernelle": {
		"name": "Vernelle", "rows": 5, "body": 30,
		"anims": [["idle", 0, 6, 5.0, true], ["talk", 1, 4, 8.0, true], ["cane_tap", 2, 4, 8.0, false],
			["pull_rope", 3, 4, 8.0, false], ["walk", 4, 6, 8.0, true]],
		## Geste d'attente rejoué de temps en temps (repos).
		"idle_gesture": "cane_tap",
	},
	&"cabre": {
		"name": "Cabre", "rows": 4, "body": 37,
		"anims": [["idle", 0, 6, 5.0, true], ["talk", 1, 4, 8.0, true], ["notch", 2, 6, 8.0, false], ["walk", 3, 6, 8.0, true]],
		"idle_gesture": "notch",
		## Luge à brancard (64 × 24, pivot de bord (32, 24)), posée derrière lui.
		"prop": "res://art/npcs/cabre/cabre_luge.png", "prop_pivot": Vector2(32, 24), "prop_dx": -44.0,
	},
	&"lisandre": {
		"name": "Lisandre", "rows": 4, "body": 32,
		"anims": [["idle", 0, 6, 5.0, true], ["talk", 1, 4, 8.0, true], ["arms_crossed", 2, 4, 8.0, false, true],
			["inspect", 3, 6, 8.0, true]],
		"idle_gesture": "inspect",
	},
	&"neve": {
		"name": "Nève", "rows": 4, "body": 22,
		"anims": [["idle", 0, 6, 5.0, true], ["talk", 1, 4, 8.0, true], ["scoff", 2, 4, 8.0, false],
			["stand_up", 3, 6, 8.0, false, true]],
		"idle_gesture": "",
	},
	&"tracelin": {
		"name": "Tracelin", "rows": 4, "body": 33,
		"anims": [["idle", 0, 6, 5.0, true], ["talk", 1, 4, 8.0, true], ["freeze", 2, 4, 8.0, false], ["walk", 3, 6, 8.0, true]],
		"idle_gesture": "freeze",
		## Il marche lentement (aller-retour de quelques pas) et se fige parfois (PNJ.md §7).
		"wander": 18.0,
	},
}

## Lieux (PNJ.md §2, décision de placement de l'intégration) : secteur -> PNJ et abscisse souhaitée.
## Refuge : au sol (jamais sur une plateforme flottante, décision [V] du 29/11). Routes : zone sûre après l'entrée.
const REFUGE_X: Dictionary = {&"vernelle": 560.0, &"cabre": 820.0, &"tracelin": 230.0}
const ROUTE_NPC: Dictionary = {&"a1": &"neve", &"b1": &"lisandre"}


static func has(id: StringName) -> bool:
	return DEFS.has(id)


static func display_name(id: StringName) -> String:
	return String((DEFS.get(id, {}) as Dictionary).get("name", String(id)))


static func index_of(id: StringName) -> int:
	return ORDER.find(id)


static func sheet_path(id: StringName) -> String:
	return "res://art/npcs/%s/%s_sheet.png" % [id, id]


static func portrait_path(id: StringName) -> String:
	return "res://art/npcs/%s/%s_portrait.png" % [id, id]


## Texture importée ; repli sur le PNG brut si l'import n'a pas encore été fait sur cette machine (la CI réimporte).
static func texture(path: String) -> Texture2D:
	if _imported(path):
		var t := load(path) as Texture2D
		if t != null:
			return t
	if FileAccess.file_exists(path):
		var img := Image.load_from_file(path)
		if img != null and not img.is_empty():
			return ImageTexture.create_from_image(img)
	return null


static func _imported(path: String) -> bool:
	var imp: String = path + ".import"
	if not FileAccess.file_exists(imp):
		return ResourceLoader.exists(path)
	var cfg := ConfigFile.new()
	if cfg.load(imp) != OK:
		return false
	var dest: String = String(cfg.get_value("remap", "path", ""))
	return dest != "" and FileAccess.file_exists(dest)


## Planche découpée en SpriteFrames (une animation par rangée, cadences de NPCS.md).
static func build_frames(id: StringName) -> SpriteFrames:
	var sheet: Texture2D = texture(sheet_path(id))
	if sheet == null:
		return null
	var frames := SpriteFrames.new()
	frames.remove_animation(&"default")
	for a: Array in DEFS[id]["anims"]:
		var anim := StringName(a[0])
		frames.add_animation(anim)
		frames.set_animation_speed(anim, float(a[3]))
		frames.set_animation_loop(anim, bool(a[4]))
		for col: int in int(a[2]):
			var at := AtlasTexture.new()
			at.atlas = sheet
			at.region = Rect2(col * CELL.x, int(a[1]) * CELL.y, CELL.x, CELL.y)
			frames.add_frame(anim, at)
	return frames


static func anim_names(id: StringName) -> Array[StringName]:
	var out: Array[StringName] = []
	for a: Array in DEFS[id]["anims"]:
		out.append(StringName(a[0]))
	return out


## Animation non bouclée dont la dernière image est tenue (Lisandre bras croisés, Nève debout).
static func holds_last(id: StringName, anim: StringName) -> bool:
	for a: Array in DEFS[id]["anims"]:
		if StringName(a[0]) == anim:
			return a.size() > 5 and bool(a[5])
	return false
