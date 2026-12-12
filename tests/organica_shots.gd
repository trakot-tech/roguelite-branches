extends Node2D
## Captures des 4 niveaux d'hostilité d'Organica (habillage provisoire),
## avec le cœur musculaire et un héros, plus l'annonce de chaque niveau.

const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const FLOOR_Y: float = 300.0

var out: String = "user://captures_organica"


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--out="):
			out = arg.substr(6)
	if DirAccess.make_dir_recursive_absolute(out) != OK:
		get_tree().quit(1)
		return
	var room := Rect2(0, 0, 640, 360)
	var ambience := OrganicaAmbience.new()
	add_child(ambience)
	var ground := ColorRect.new()
	ground.position = Vector2(0, FLOOR_Y)
	ground.size = Vector2(640, 60)
	ground.color = Color("#352331")
	add_child(ground)
	var floor_body := StaticBody2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(2000, 40)
	var collision := CollisionShape2D.new()
	collision.shape = shape
	floor_body.add_child(collision)
	floor_body.position = Vector2(320, FLOOR_Y + 20)
	add_child(floor_body)
	var label := Label.new()
	label.position = Vector2(12, 8)
	label.add_theme_font_size_override("font_size", 14)
	add_child(label)

	var hero: Hero = HERO_SCENE.instantiate()
	hero.use_device_input = false
	hero.data = SABREUR
	hero.position = Vector2(200, FLOOR_Y)
	add_child(hero)

	var names: Dictionary = {
		OrganicaHostility.DORMANCE: "1 · Dormance", OrganicaHostility.IRRITATION: "2 · Irritation",
		OrganicaHostility.AGRESSION: "3 · Agression", OrganicaHostility.AGONIE: "4 · Agonie",
	}
	var previous: StringName = &""
	for level: StringName in OrganicaHostility.LEVELS:
		ambience.setup(room, level, 6)
		ambience.clock = 0.2
		var heart := OrganicaHeart.new()
		heart.configure(&"musculaire", level)
		heart.position = Vector2(420, FLOOR_Y)
		add_child(heart)
		heart.set_physics_process(false)
		var cue: String = OrganicaHostility.cue(previous, level) if previous != &"" else OrganicaHostility.CUES[level]
		label.text = "%s\n%s\nCœur musculaire : %d PV, coups %d / %d" % [
			names[level], cue, heart.max_hp, heart.sweep.damage, heart.shoots.damage]
		for _tick: int in 6:
			await get_tree().physics_frame
		await get_tree().process_frame
		await RenderingServer.frame_post_draw
		var path: String = out.path_join("hostilite_%s.png" % String(level))
		if get_viewport().get_texture().get_image().save_png(path) != OK:
			push_error("Échec de l’écriture de %s" % path)
			get_tree().quit(1)
			return
		heart.queue_free()
		previous = level
	get_tree().quit()
