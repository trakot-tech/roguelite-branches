class_name Parasite
extends Beast
## Parasite du néant (palier corruption) : s'attache à une autre créature proche et la renforce (dégâts +30 %)
## tant qu'il vit ; sans hôte, il crache sur le héros. Contre-jeu : priorité tactique, le tuer coupe le lien.

const LINK_RANGE: float = 130.0
const SEEK_RANGE: float = 240.0
const BOOST: float = 1.3

var spit := AttackSpec.make(&"parasite_crachat", &"volley", 0.6, 0.1, 0.7, 6)
var host: Enemy
var _host_pos: Vector2 = Vector2.INF


func _setup_species() -> void:
	species = &"parasite"
	max_hp = 26
	move_speed = 55.0
	poise = 8
	body_size = Vector2(12, 10)
	body_color = Color(0.3, 0.15, 0.4)
	detect_range = 220.0
	attack_rest = 1.2


func attacks() -> Array[AttackSpec]:
	return [spit]


func _think(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	_keep_host()
	if host != null:
		var to: float = host.global_position.x - global_position.x
		velocity.x = move_toward(velocity.x, 0.0 if absf(to) < 40.0 else signf(to) * move_speed, 500.0 * delta)
		if target != null and _rest <= 0.0 and _sees(target) and is_on_floor():
			facing = 1 if target.global_position.x > global_position.x else -1
			start_attack(spit)
		return
	super(delta)


func _keep_host() -> void:
	if host != null and (not is_instance_valid(host) or not host.is_alive() or host.global_position.distance_to(global_position) > LINK_RANGE * 1.5):
		_unlink()
	if host == null:
		var best: Enemy = null
		for node: Node in get_tree().get_nodes_in_group(&"enemies"):
			var e := node as Enemy
			if e == null or e == self or e is Parasite or e is TierBoss or not e.is_alive():
				continue
			var d: float = e.global_position.distance_to(global_position)
			if d < SEEK_RANGE and (best == null or d < best.global_position.distance_to(global_position)):
				best = e
		if best != null and best.global_position.distance_to(global_position) <= LINK_RANGE:
			host = best
			host.damage_mult *= BOOST
	_host_pos = host.global_position if host != null else Vector2.INF


func _unlink() -> void:
	if host != null and is_instance_valid(host):
		host.damage_mult /= BOOST
	host = null


func _die() -> void:
	_unlink()
	_host_pos = Vector2.INF
	super()


func _pick_attack(d: Vector2) -> AttackSpec:
	return spit if absf(d.x) <= 170.0 and absf(d.y) < 50.0 else null


func _preferred_distance() -> float:
	return 120.0


func _on_active_start(_spec: AttackSpec) -> void:
	var dir := Vector2(facing, 0)
	if target != null:
		dir = (target.global_position + Vector2(0, -10) - global_position).normalized()
	var p := EnemyProjectile.new()
	p.setup(&"volley", dir * 170.0, Vector2(8, 8), DamageInfo.make(roundi(spit.damage * damage_mult), spit.id, Vector2(signf(dir.x) * 60.0, -40), attack_element()), 1.8, true)
	p.threat_id = get_instance_id()
	get_parent().add_child(p)
	p.global_position = global_position + Vector2(facing * 6, -6)


func net_state() -> Dictionary:
	var s := super()
	s["hl"] = _host_pos
	return s


func apply_net_state(s: Dictionary) -> void:
	_host_pos = s.get("hl", Vector2.INF)
	super(s)


func _draw_species(col: Color) -> void:
	if _host_pos != Vector2.INF and phase != Phase.DEAD:
		var to := to_local(_host_pos + Vector2(0, -12))
		for i: int in 6:
			var u: float = i / 5.0
			draw_circle(Vector2(0, -5).lerp(to, u) + Vector2(0, sin(_clock * 8.0 + i) * 2.0), 1.5, Color(0.7, 0.3, 1.0, 0.8))
	draw_circle(Vector2(0, -5), 5.0, col)
	for i: int in 4:
		var a: float = _clock * 4.0 + i * TAU / 4.0
		draw_line(Vector2(0, -5), Vector2(cos(a) * 8.0, -5 + sin(a) * 4.0), col.lightened(0.2), 1.0)
	draw_circle(Vector2(facing * 2, -6), 1.5, Color(0.9, 0.5, 1.0))
