class_name Projectile
extends Node2D
## Projectile simple : avance, touche le premier ennemi ou le décor, puis disparaît.

## Première touche acceptée, ou dernière image de vol sans cible touchée.
signal flight_resolved(hit: bool)

const RADIUS: float = 4.0

var velocity: Vector2 = Vector2.ZERO
var info: DamageInfo
var mastery_owner: Hero
var lifetime: float = 1.0
var color: Color = Color(0.6, 0.85, 1.0)
var radius: float = RADIUS
var crescent_facing: int = 0
## V2.5 : ennemis encore traversables, et ceux déjà touchés par ce tir.
var pierce: int = 0
var _pierced: Dictionary = {}
var _flight_resolved: bool = false

var _shape := CircleShape2D.new()
var _query := PhysicsShapeQueryParameters2D.new()


func setup(p_velocity: Vector2, p_info: DamageInfo, p_lifetime: float, p_color: Color) -> void:
	velocity = p_velocity
	info = p_info
	lifetime = p_lifetime
	color = p_color


func _ready() -> void:
	z_index = 5
	process_physics_priority = Combat.PRIORITY_PROJECTILE
	add_to_group(Combat.NET_ENTITY_GROUP)
	_shape.radius = radius
	_query.shape = _shape
	_query.collision_mask = Combat.WORLD_MASK | Combat.ENEMY_MASK
	_query.collide_with_bodies = true


func _physics_process(delta: float) -> void:
	lifetime -= delta
	if lifetime <= 0.0:
		_resolve_flight(false)
		queue_free()
		return
	global_position += velocity * delta
	_query.transform = Transform2D(0.0, global_position)
	var results := get_world_2d().direct_space_state.intersect_shape(_query, 4)
	for result: Dictionary in results:
		var target: Object = result.get("collider")
		if _pierced.has(target):
			continue
		if target != null and target.has_method("receive_hit"):
			var landed: bool = target.receive_hit(info, self)
			if landed:
				_resolve_flight(true)
			if landed and not info.derived and target is Enemy and Combat.same_world(self, mastery_owner):
				mastery_owner.record_mastery(Hero.RunMastery.Track.PRIMARY)
			# V2.5 : un tir perçant traverse un ennemi touché (jamais le décor).
			if landed and pierce > 0:
				pierce -= 1
				_pierced[target] = true
				continue
		_resolve_flight(false)
		queue_free()
		return


func _resolve_flight(hit: bool) -> void:
	if not _flight_resolved:
		_flight_resolved = true
		flight_resolved.emit(hit)


func _draw() -> void:
	if crescent_facing != 0:
		var points := PackedVector2Array()
		for i: int in range(13):
			var phi: float = lerpf(-1.15, 1.15, float(i) / 12.0)
			points.append(Vector2(float(crescent_facing) * (cos(phi) * 21.0 - 12.0), sin(phi) * 14.0))
		draw_polyline(points, color, 3.0, false)
		return
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius - 2.0, Color.WHITE)


func net_type() -> StringName:
	return &"proj"


func net_state() -> Dictionary:
	var result := {"p": global_position, "c": color, "r": radius}
	if crescent_facing != 0:
		result["cf"] = crescent_facing
	return result


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	color = s["c"]
	radius = clampf(float(s.get("r", RADIUS)), RADIUS, 16.0)
	var facing: Variant = s.get("cf", 0)
	crescent_facing = clampi(facing, -1, 1) if facing is int else 0
	queue_redraw()
