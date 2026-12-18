class_name Projectile
extends Node2D
## Projectile simple : avance, touche le premier ennemi ou le décor, puis disparaît.

## Première touche acceptée, ou dernière image de vol sans cible touchée.
signal flight_resolved(hit: bool)

const RADIUS: float = 4.0

var velocity: Vector2 = Vector2.ZERO
var info: DamageInfo
var mastery_owner: Hero
## Juice déjà déclenché par ce tir (un tir perçant ne fige pas le lanceur à chaque cible).
var _juiced: bool = false
var lifetime: float = 1.0
var color: Color = Color(0.6, 0.85, 1.0)
var radius: float = RADIUS
var crescent_facing: int = 0
var mage_bolt_facing: Vector2 = Vector2.ZERO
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
				if is_instance_valid(mastery_owner) and target is Node2D:
					ImpactSparks.spawn(target as Node2D, info.amount, int(signf(velocity.x)), mastery_owner)
				if not _juiced and is_instance_valid(mastery_owner) and Combat.same_world(self, mastery_owner):
					_juiced = true  # un seul retour par tir, même perçant
					Juice.landed(mastery_owner, info)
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
	if mage_bolt_facing != Vector2.ZERO:
		var d := mage_bolt_facing.normalized()
		var cross := d.orthogonal()
		var fx: float = GameSettings.effects_scale()
		draw_colored_polygon(PackedVector2Array([d * 14, d * 1 + cross * 5, -d * (10 + 12 * fx), d - cross * 5]),
			Color(0.45, 0.36, 0.96))
		draw_polyline(PackedVector2Array([-d * 13 + cross * 3, -d * 2 + cross * 2, d * 11]),
			Color(0.55, 0.85, 1.0), 2.0, false)
		draw_line(-d * 6, d * 11, Color(0.98, 0.94, 1.0), 1.0)
		return
	if crescent_facing != 0:
		var effects: float = GameSettings.effects_scale()
		var spine := PackedVector2Array()
		var edge := PackedVector2Array()
		var inner := PackedVector2Array()
		var f := float(crescent_facing)
		var tall := lerpf(14.0, 25.0, effects)
		for i: int in range(25):
			var u: float = float(i) / 24.0
			var phi: float = lerpf(-1.32, 1.32, u)
			var pos := Vector2(f * (cos(phi) * 28.0 - 16.0), sin(phi) * tall)
			var taper := pow(sin(PI * u), 1.15)
			spine.append(pos)
			edge.append(pos + Vector2(f * 2.0 * taper, 0))
			inner.append(pos - Vector2(f * (3.0 + 8.0 * effects) * taper, 0))
		inner.reverse()
		edge.append_array(inner)
		draw_colored_polygon(edge, Color(color.lerp(Color(0.19, 0.79, 0.73), 0.52), 0.65))
		draw_polyline(spine, Color(1.0, 0.91, 0.72), 1.0, false)
		return
	draw_circle(Vector2.ZERO, radius, color)
	draw_circle(Vector2.ZERO, radius - 2.0, Color.WHITE)


func net_type() -> StringName:
	return &"proj"


func net_state() -> Dictionary:
	var result := {"p": global_position, "c": color, "r": radius}
	if crescent_facing != 0:
		result["cf"] = crescent_facing
	if mage_bolt_facing != Vector2.ZERO:
		result["m"] = roundi(mage_bolt_facing.angle() * 1000.0)
	return result


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	color = s["c"]
	radius = clampf(float(s.get("r", RADIUS)), RADIUS, 16.0)
	var facing: Variant = s.get("cf", 0)
	crescent_facing = clampi(facing, -1, 1) if facing is int else 0
	var angle: Variant = s.get("m", null)
	mage_bolt_facing = Vector2.from_angle(float(angle) / 1000.0) if angle is int else Vector2.ZERO
	queue_redraw()
