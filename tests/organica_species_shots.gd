extends Node2D
## Captures des 10 espèces d'Organica, une image par stade (Originel, Muté, Abomination).
## Dessin provisoire : de simples formes, en attendant les vraies planches.

const FLOOR_Y: float = 250.0
const LEVEL_FOR_STAGE: Array[StringName] = [
	OrganicaHostility.DORMANCE, OrganicaHostility.IRRITATION, OrganicaHostility.AGRESSION,
]

var out: String = "user://captures_organica"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		get_tree().quit(1)
		return
	var ambience := OrganicaAmbience.new()
	add_child(ambience)
	var ground := ColorRect.new()
	ground.position = Vector2(0, FLOOR_Y)
	ground.size = Vector2(640, 110)
	ground.color = Color("#352331")
	add_child(ground)
	var title := Label.new()
	title.position = Vector2(12, 8)
	title.add_theme_font_size_override("font_size", 14)
	add_child(title)
	var kinds: Array[StringName] = []
	for key: StringName in OrganicaBestiary.SPECIES:
		kinds.append(key)
	for stage: int in range(3):
		var level: StringName = LEVEL_FOR_STAGE[stage]
		ambience.setup(Rect2(0, 0, 640, 360), level, 6)
		ambience.clock = 0.2
		title.text = "Organica · stade %s (dessin provisoire)" % OrganicaBestiary.STAGE_NAMES[stage]
		var shown: Array[Node] = []
		for index: int in range(kinds.size()):
			var x: float = 32.0 + index * 64.0
			var beast: OrganicaBeast = OrganicaPopulation.create(kinds[index], stage, level)
			beast.position = Vector2(x, FLOOR_Y)
			add_child(beast)
			beast.set_physics_process(false)
			beast.facing = 1
			shown.append(beast)
			var name_label := Label.new()
			name_label.text = String(OrganicaBestiary.SPECIES[kinds[index]]["title"]).replace(" ", "\n")
			name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			name_label.add_theme_font_size_override("font_size", 9)
			name_label.size = Vector2(62, 40)
			name_label.position = Vector2(x - 31.0, FLOOR_Y + 8.0)
			add_child(name_label)
			shown.append(name_label)
		for _tick: int in 6:
			await get_tree().physics_frame
		for node: Node in shown:
			if node is CanvasItem:
				(node as CanvasItem).queue_redraw()
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path: String = out.path_join("especes_%d_%s.png" % [stage + 1, OrganicaBestiary.STAGE_NAMES[stage].to_lower()])
		if get_viewport().get_texture().get_image().save_png(path) != OK:
			push_error("Échec de l’écriture de %s" % path)
			get_tree().quit(1)
			return
		for node: Node in shown:
			node.queue_free()
		await get_tree().process_frame
	get_tree().quit()
