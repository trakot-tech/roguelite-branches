extends Node2D
## Unité 9 — captures avant/après de la planche pixel art (outil, pas un test).
## Lancement (écran virtuel requis) :
##   studio-display godot --path . --rendering-driver opengl3 --audio-driver Dummy res://tests/sprite_shots.tscn -- <dossier>
## Produit, à 640x360 puis agrandi x2 (nearest) : avant_formes.png (repli géométrique),
## apres_planche.png, apres_planche_daltonisme.png. Les rectangles blancs translucides devant le
## Sabreur sont les vraies zones de coup du code (contrôle de portée de la lame).

const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const LANCEUR_SCENE: PackedScene = preload("res://scenes/enemies/lanceur.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const UPSCALE: int = 2

var _out: String = "user://sprite_shots"
var _cast: Array[Node2D] = []


func _ready() -> void:
	var args := OS.get_cmdline_user_args()
	if not args.is_empty():
		_out = args[0]
	DirAccess.make_dir_recursive_absolute(_out)
	await _shoot()
	get_tree().quit()


func _draw() -> void:
	draw_rect(Rect2(0, 0, 640, 360), Color(0.16, 0.18, 0.22))
	for gy: float in [118.0, 228.0, 338.0]:
		draw_rect(Rect2(0, gy, 640, 22), Color(0.27, 0.29, 0.31))
		draw_rect(Rect2(0, gy, 640, 1), Color(0.42, 0.44, 0.45))


func _shoot() -> void:
	for mode: Array in [["avant_formes", false, 0], ["apres_planche", true, 0], ["apres_planche_daltonisme", true, 1]]:
		SpriteArt.enabled = mode[1]
		GameSettings.colorblind_mode = mode[2]
		_build()
		for i: int in 4:
			await get_tree().physics_frame
		await RenderingServer.frame_post_draw
		var image := get_viewport().get_texture().get_image()
		image.resize(image.get_width() * UPSCALE, image.get_height() * UPSCALE, Image.INTERPOLATE_NEAREST)
		image.save_png(_out.path_join(String(mode[0]) + ".png"))
		print("capture : ", _out.path_join(String(mode[0]) + ".png"))
		for n: Node2D in _cast:
			n.queue_free()
		_cast.clear()
		await get_tree().process_frame
	GameSettings.colorblind_mode = 0
	SpriteArt.enabled = true


func _hero(data: HeroData, pos: Vector2, setup: Callable) -> void:
	var h: Hero = HERO_SCENE.instantiate()
	h.data = data
	h.use_device_input = false
	add_child(h)
	h.process_mode = Node.PROCESS_MODE_DISABLED  # pose figée : aucune simulation
	h.global_position = pos
	setup.call(h)
	h.queue_redraw()
	_cast.append(h)


func _enemy(e: Enemy, pos: Vector2, setup: Callable) -> void:
	add_child(e)
	e.process_mode = Node.PROCESS_MODE_DISABLED
	e.global_position = pos
	setup.call(e)
	e.queue_redraw()
	_cast.append(e)


func _build() -> void:
	queue_redraw()
	var g1: float = 118.0
	var g2: float = 228.0
	var g3: float = 338.0
	# Rangée 1 : Sabreur (repos, course, coups 1 et 3 avec zone de coup réelle, aérien, esquive, blessé, à terre)
	_hero(SABREUR, Vector2(30, g1), func(_h: Hero) -> void: pass)
	_hero(SABREUR, Vector2(80, g1), func(h: Hero) -> void: h.velocity = Vector2(135, 0))
	_hero(SABREUR, Vector2(130, g1), func(h: Hero) -> void:
		h.state = Hero.State.LOCKED
		h.combo_step = 1
		h.kit.get("_fx").append({"rect": Rect2(Vector2(6, -24), Vector2(30, 18)), "t": 99.0}))
	_hero(SABREUR, Vector2(215, g1), func(h: Hero) -> void:
		h.state = Hero.State.LOCKED
		h.combo_step = 0
		h.kit.get("_fx").append({"rect": Rect2(Vector2(6, -27), Vector2(38, 24)), "t": 99.0}))
	_hero(SABREUR, Vector2(300, g1 - 20), func(h: Hero) -> void: h.velocity = Vector2(0, -200))
	_hero(SABREUR, Vector2(350, g1), func(h: Hero) -> void: h.state = Hero.State.DODGE)
	_hero(SABREUR, Vector2(410, g1), func(h: Hero) -> void: h.facing = -1)
	_hero(SABREUR, Vector2(460, g1), func(h: Hero) -> void:
		h.facing = -1
		h.velocity = Vector2(-135, 0))
	_hero(SABREUR, Vector2(520, g1), func(h: Hero) -> void: h.state = Hero.State.HURT)
	_hero(SABREUR, Vector2(590, g1), func(h: Hero) -> void: h.state = Hero.State.DEAD)
	# Rangée 2 : Mage
	_hero(MAGE, Vector2(30, g2), func(_h: Hero) -> void: pass)
	_hero(MAGE, Vector2(80, g2), func(h: Hero) -> void: h.velocity = Vector2(130, 0))
	_hero(MAGE, Vector2(130, g2), func(h: Hero) -> void: h.state = Hero.State.LOCKED)
	_hero(MAGE, Vector2(185, g2), func(h: Hero) -> void:
		h.state = Hero.State.LOCKED
		h.kit.get("_pending").append({"pos": h.global_position + Vector2(60, -14), "t": MageKit.ZONE_DELAY}))
	_hero(MAGE, Vector2(300, g2 - 20), func(h: Hero) -> void: h.velocity = Vector2(0, -200))
	_hero(MAGE, Vector2(350, g2 - 10), func(h: Hero) -> void: h.velocity = Vector2(0, 200))
	_hero(MAGE, Vector2(400, g2), func(h: Hero) -> void: h.state = Hero.State.DODGE)
	_hero(MAGE, Vector2(460, g2), func(h: Hero) -> void: h.facing = -1)
	_hero(MAGE, Vector2(520, g2), func(h: Hero) -> void: h.state = Hero.State.HURT)
	_hero(MAGE, Vector2(590, g2), func(h: Hero) -> void: h.state = Hero.State.DEAD)
	# Rangée 3 : ennemis et chefs (préparations avec télégraphes du code)
	_enemy(GRUNT_SCENE.instantiate(), Vector2(30, g3), func(e: Enemy) -> void: e.facing = 1)
	_enemy(GRUNT_SCENE.instantiate(), Vector2(75, g3), func(e: Enemy) -> void:
		e.facing = 1
		e.current = (e as Grunt).lunge
		e.phase = Enemy.Phase.WINDUP
		e.phase_time = 0.2)
	_enemy(GRUNT_SCENE.instantiate(), Vector2(160, g3), func(e: Enemy) -> void:
		e.facing = -1
		e.current = (e as Grunt).lunge
		e.phase = Enemy.Phase.ACTIVE)
	_enemy(LANCEUR_SCENE.instantiate(), Vector2(205, g3), func(e: Enemy) -> void: e.facing = -1)
	_enemy(LANCEUR_SCENE.instantiate(), Vector2(240, g3), func(e: Enemy) -> void:
		e.facing = -1
		e.phase = Enemy.Phase.WINDUP)
	_enemy(BossPuits.new(), Vector2(320, g3), func(e: Enemy) -> void: e.facing = 1)
	_enemy(BossPuits.new(), Vector2(400, g3), func(e: Enemy) -> void:
		e.facing = -1
		e.current = (e as BossPuits).slam
		e.phase = Enemy.Phase.WINDUP)
	_enemy(BossCretes.new(), Vector2(470, g3), func(e: Enemy) -> void: e.facing = 1)
	_enemy(BossCretes.new(), Vector2(540, g3), func(e: Enemy) -> void:
		e.facing = -1
		e.current = (e as BossCretes).lance
		e.phase = Enemy.Phase.WINDUP
		e.phase_time = 0.3)
	_enemy(BossCretes.new(), Vector2(605, g3), func(e: Enemy) -> void: e.phase = Enemy.Phase.STAGGER)
