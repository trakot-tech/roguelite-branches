class_name Hazard
extends Node2D
## Danger de terrain PROVISOIRE : « ronces » (permanentes, issues du secteur) ou « sol brûlant »
## (temporaire, laissé par une attaque de feu). Toujours visible, blesse au contact quiconque s'y
## tient — héros ET ennemis (propriété générique du terrain [P], pas une règle réservée aux
## joueurs). Une créature immunisée contre l'élément (`Enemy.element_immunities`) n'est pas blessée.
## Héros : l'invulnérabilité après coup limite la fréquence ; l'esquive passe sans dégâts.
## Ennemis : délai par cible. Seul l'hôte (ou le solo) applique les dégâts.
## Ronces : un chemin sûr existe toujours (vérifié par RunGraph). Sol brûlant : s'éteint seul.

const DAMAGE: int = 8
const ENEMY_DAMAGE: int = 8
const ENEMY_COOLDOWN: float = 0.7
const KNOCKBACK := Vector2(70, -260)
const COLOR := Color(0.85, 0.35, 0.25)
const FIRE_COLOR := Color(1.0, 0.55, 0.15)
const BRAMBLES: StringName = &"ronces"
const FIRE: StringName = &"feu"
const ACID_ART_ELEMENT: StringName = &"acide"
const ACID_ART := "res://art/environment/organica/hearts/fx_acid.png"
static var _acid_looked_up := false
static var _acid_art: Texture2D


var rect: Rect2
## Faux chez l'invité : affichage seulement.
var active: bool = true
var element: StringName = BRAMBLES
## Durée restante ; < 0 = permanent (ronces du secteur).
var lifetime: float = -1.0
var duration: float = -1.0
## Délai avant de blesser (sol qui couve, visible, sans dégâts) : le temps d'en sortir [T].
var arm_delay: float = 0.0

var _shape := RectangleShape2D.new()
var _query := PhysicsShapeQueryParameters2D.new()
var _enemy_cooldowns: Dictionary = {}
var _clock: float = 0.0


func setup(p_rect: Rect2, p_active: bool, p_element: StringName = BRAMBLES, p_lifetime: float = -1.0, p_arm_delay: float = 0.0) -> void:
	arm_delay = p_arm_delay
	rect = p_rect
	active = p_active
	element = p_element
	lifetime = p_lifetime
	duration = p_lifetime


func is_temporary() -> bool:
	return duration > 0.0


func _ready() -> void:
	process_physics_priority = Combat.PRIORITY_ENEMY
	add_to_group(&"hazards")
	if is_temporary():
		# Danger créé en combat : répliqué à l'invité et annoncé comme menace (bots, tests).
		add_to_group(Combat.NET_ENTITY_GROUP)
		add_to_group(Combat.THREAT_GROUP)
	_rebuild_query()
	queue_redraw()


func _rebuild_query() -> void:
	_shape.size = rect.size
	_query.shape = _shape
	_query.collision_mask = Combat.HERO_MASK | Combat.ENEMY_MASK
	_query.transform = Transform2D(0.0, rect.get_center())


func _physics_process(delta: float) -> void:
	_clock += delta
	if is_temporary():
		queue_redraw()
	if not active:
		return
	if is_temporary():
		lifetime -= delta
		if lifetime <= 0.0:
			queue_free()
			return
	if not is_armed():
		return
	for key: int in _enemy_cooldowns.keys():
		_enemy_cooldowns[key] = float(_enemy_cooldowns[key]) - delta
		if float(_enemy_cooldowns[key]) <= 0.0:
			_enemy_cooldowns.erase(key)
	for result: Dictionary in get_world_2d().direct_space_state.intersect_shape(_query, 8):
		var target: Object = result.get("collider")
		if target is Hero:
			var hero := target as Hero
			if not hero.is_dodging():
				# Recul vers le bord le plus proche : on est éjecté HORS du danger, jamais repoussé dedans.
				var dir: float = -1.0 if hero.global_position.x - rect.position.x < rect.end.x - hero.global_position.x else 1.0
				hero.receive_hit(DamageInfo.make(DAMAGE, element, Vector2(KNOCKBACK.x * dir, KNOCKBACK.y)), self)
		elif target is Enemy:
			var enemy := target as Enemy
			var id: int = enemy.get_instance_id()
			if enemy.is_alive() and not _enemy_cooldowns.has(id) and not enemy.element_immunities.has(element):
				_enemy_cooldowns[id] = ENEMY_COOLDOWN
				enemy.receive_hit(DamageInfo.make(ENEMY_DAMAGE, element, Vector2.ZERO), self)


## Le point (pieds) est-il dans le danger ?
func contains_feet(pos: Vector2) -> bool:
	return rect.grow(2.0).has_point(pos + Vector2(0, -2))


## Sol brûlant : zone dangereuse active (lue par les bots et les tests, comme un télégraphe actif).
func get_threats() -> Array[Dictionary]:
	if not is_temporary():
		return []
	return [{"rect": rect.grow_individual(0, 18, 0, 0), "time_to_hit": maxf(arm_delay - (duration - lifetime), 0.0), "kind": &"ground", "source": rect.get_center(),
		"velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()}]


func _draw() -> void:
	if element == ACID_ART_ELEMENT and _draw_organica_acid():
		return
	if element == FIRE:
		_draw_fire()
		return
	draw_rect(Rect2(rect.position.x, rect.end.y - 3.0, rect.size.x, 3.0), COLOR.darkened(0.4))
	var n: int = int(rect.size.x / 8.0)
	for i: int in n:
		var x: float = rect.position.x + i * 8.0
		var pts := PackedVector2Array([Vector2(x, rect.end.y), Vector2(x + 4.0, rect.position.y), Vector2(x + 8.0, rect.end.y)])
		draw_colored_polygon(pts, COLOR)


## Couche visuelle du vrai danger acide, sans changement de délai ni de zone.
func _draw_organica_acid() -> bool:
	if not SpriteArt.enabled:
		return false
	if not _acid_looked_up:
		_acid_looked_up = true
		if ResourceLoader.exists(ACID_ART, "Texture2D"):
			_acid_art = ResourceLoader.load(ACID_ART, "Texture2D") as Texture2D
	if _acid_art == null or _acid_art.get_size() != Vector2(56,8):
		return false
	var armed := is_armed()
	var fade := clampf(lifetime / 0.55, 0.40, 1.0) if lifetime >= 0.0 else 1.0
	draw_texture_rect(_acid_art, rect, false, Color(1.0,1.0,1.0,fade if armed else 0.32))
	var y := rect.end.y - 1.0
	if armed:
		draw_line(Vector2(rect.position.x,y),Vector2(rect.end.x,y),Color(GameSettings.warn_edge(),0.85),1.0)
	else:
		var x := rect.position.x
		while x < rect.end.x:
			draw_line(Vector2(x,y),Vector2(minf(x+2.0,rect.end.x),y),Color("#8d826a"),1.0)
			x += 5.0
	return true


## Flammes basses qui vacillent et pâlissent à l'approche de l'extinction (fin lisible).
func _draw_fire() -> void:
	var fade: float = clampf(lifetime / 0.8, 0.35, 1.0) if lifetime >= 0.0 else 1.0
	if not is_armed():
		fade = 0.3  # braises qui couvent : visibles, pas encore dangereuses
	draw_rect(Rect2(rect.position.x, rect.end.y - 3.0, rect.size.x, 3.0), Color(0.55, 0.15, 0.05, fade))
	var n: int = int(rect.size.x / 6.0)
	for i: int in n:
		var x: float = rect.position.x + i * 6.0
		var h: float = rect.size.y * (1.0 - 0.45 * GameSettings.effects_scale() * (1.0 - absf(sin(_clock * 9.0 + i * 1.7))))
		var pts := PackedVector2Array([Vector2(x, rect.end.y), Vector2(x + 3.0, rect.end.y - h), Vector2(x + 6.0, rect.end.y)])
		draw_colored_polygon(pts, Color(FIRE_COLOR, fade))
		draw_line(Vector2(x + 3.0, rect.end.y), Vector2(x + 3.0, rect.end.y - h * 0.5), Color(1, 0.9, 0.5, fade), 1.0)


func net_type() -> StringName:
	return &"hazard"


func net_state() -> Dictionary:
	return {"r": rect, "el": element, "lt": snappedf(lifetime, 0.05), "du": duration, "ad": arm_delay}


func apply_net_state(s: Dictionary) -> void:
	active = false  # chez l'invité : affichage seulement
	element = s["el"]
	lifetime = s["lt"]
	duration = s["du"]
	arm_delay = s.get("ad", 0.0)
	if rect != s["r"]:
		rect = s["r"]
		if is_node_ready():
			_rebuild_query()
	queue_redraw()


func is_armed() -> bool:
	return not is_temporary() or duration - lifetime >= arm_delay
