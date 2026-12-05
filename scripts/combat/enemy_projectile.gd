class_name EnemyProjectile
extends Node2D
## Danger mobile ennemi (orbe, onde au sol). Touche chaque héros au plus une fois.
## Expose sa trajectoire proche via get_threats() pour la lisibilité (bots, tests).

const LOOKAHEAD: float = 0.5

var velocity: Vector2 = Vector2.ZERO
var size: Vector2 = Vector2(10, 10)
var info: DamageInfo
var lifetime: float = 2.0
var stops_on_world: bool = true
var kind: StringName = &"volley"
var color: Color = GameSettings.hostile_projectile_color()
## Identifiant du danger, partagé avec le télégraphe qui l'annonçait (continuité de lecture).
var threat_id: int = 0
## Gravité propre (tir en cloche) ; 0 = trajectoire droite.
var gravity: float = 0.0
## S'arrête sur une plateforme traversable, mais seulement en retombant (jamais en montant).
var lands_on_platforms: bool = false
## Un tir parable peut être arrêté sans être renvoyable.
var reflectable: bool = true

var _shape := RectangleShape2D.new()
var _query := PhysicsShapeQueryParameters2D.new()
var _hit: Dictionary = {}


func setup(p_kind: StringName, p_velocity: Vector2, p_size: Vector2, p_info: DamageInfo, p_lifetime: float, p_stops_on_world: bool) -> void:
	kind = p_kind
	velocity = p_velocity
	size = p_size
	info = p_info
	lifetime = p_lifetime
	stops_on_world = p_stops_on_world


func _ready() -> void:
	z_index = 6
	process_physics_priority = Combat.PRIORITY_PROJECTILE
	add_to_group(Combat.NET_ENTITY_GROUP)
	if threat_id == 0:
		threat_id = get_instance_id()
	add_to_group(Combat.THREAT_GROUP)
	_shape.size = size
	_query.shape = _shape
	_query.collide_with_bodies = true
	_query.collision_mask = Combat.HERO_MASK | (Combat.WORLD_MASK if stops_on_world else 0)


func hit_rect() -> Rect2:
	return Rect2(global_position - size / 2.0, size)


func can_be_parried() -> bool:
	return kind != &"wave" and not is_queued_for_deletion()


func get_threats() -> Array[Dictionary]:
	var start := hit_rect()
	var swept := start.merge(Rect2(start.position + velocity * LOOKAHEAD, size))
	var speed: float = velocity.length()
	return [{"rect": swept, "time_to_hit": 0.0, "kind": kind, "source": global_position,
		"velocity": velocity, "speed": speed, "id": threat_id}]


func _physics_process(delta: float) -> void:
	if is_queued_for_deletion():
		return
	lifetime -= delta
	if lifetime <= 0.0:
		queue_free()
		return
	velocity.y += gravity * delta
	global_position += velocity * delta
	_query.transform = Transform2D(0.0, global_position)
	var mask: int = Combat.HERO_MASK | (Combat.WORLD_MASK if stops_on_world else 0)
	if lands_on_platforms and velocity.y > 0.0:
		mask |= Combat.PLATFORM_MASK
	_query.collision_mask = mask
	for result: Dictionary in get_world_2d().direct_space_state.intersect_shape(_query, 8):
		var target: Object = result.get("collider", null)
		if not is_instance_valid(target):
			continue
		if target is Hero:
			# Marqué seulement si le coup passe (une frame d'i-frames n'immunise pas pour la suite).
			if not _hit.has(target) and target.receive_hit(info, self):
				_hit[target] = true
				if is_queued_for_deletion():
					return
		elif stops_on_world:
			queue_free()
			return


func _draw() -> void:
	var r := Rect2(-size / 2.0, size)
	if kind == &"wave":
		var pts := PackedVector2Array([Vector2(r.position.x, r.end.y), Vector2(0, r.position.y), Vector2(r.end.x, r.end.y)])
		draw_colored_polygon(pts, color)
		draw_polyline(pts, Color.WHITE, 1.0)
	else:
		draw_circle(Vector2.ZERO, size.x / 2.0, color)
		draw_circle(Vector2.ZERO, size.x / 2.0 - 2.0, Color(1, 0.9, 0.7))


func net_type() -> StringName:
	return &"eproj"


func net_state() -> Dictionary:
	return {"p": global_position, "v": velocity, "sz": size, "k": kind}


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	velocity = s["v"]
	size = s["sz"]
	kind = s["k"]
	queue_redraw()
