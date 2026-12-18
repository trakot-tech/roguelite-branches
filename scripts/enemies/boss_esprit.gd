class_name BossEsprit
extends TierBoss
## L'Esprit reste au pied du grand arbre. Seules les racines attaquent.

const SOLO_HP: int = 800
const SWEEP_REACH: float = 88.0
const SWEEP_HEIGHT: float = 24.0
const SHOOT_WIDTH: float = 32.0
const SHOOT_HEIGHT: float = 88.0
const SHOOT_SPACING: float = 88.0
const EDGE_MARGIN: float = 24.0
const SURFACE_STEP: float = 8.0
const ESCAPE_STEP: float = 4.0
const ESCAPE_MARGIN: float = 2.0
const PHASE_PAUSE: float = 0.8
const HEART_OPENING: float = 1.6
const MAX_ZONES: int = 24

var sweep := AttackSpec.make(&"esprit_balayage", &"melee", 1.0, 0.12, 0.85, 12)
var shoots := AttackSpec.make(&"esprit_pousses", &"slam", 1.15, 0.12, 0.85, 10)
var room_width: float = 640.0
var room_left: float = 0.0
var ceiling_y: float = 0.0

var _zones: Array[Rect2] = []
var _phase_pose_until: float = 0.0


func _init() -> void:
	_init_body(Vector2(42, 54))
	max_hp = SOLO_HP
	poise = 130
	show_banner = false
	phase_two_enabled = false
	body_color = Color("#52633d")
	z_index = 9


func boss_title() -> String:
	return "L’Esprit"


func _think(delta: float) -> void:
	_retract_roots()
	if _clock < _phase_pose_until:
		return
	super(delta)


func _on_attack_finished() -> void:
	super()
	_retract_roots()


func _retract_roots() -> void:
	if boss_phase != 1 or health.hp * 2 > health.max_hp or health.is_dead():
		return
	boss_phase = 2
	current = null
	phase_time = 0.0
	_zones.clear()
	_gap = maxf(_gap, GAP_FLOOR)
	_phase_pose_until = _clock + PHASE_PAUSE
	phase_changed.emit(2)


func receive_hit(info: DamageInfo, source: Node) -> bool:
	var opening: float = phase_time if boss_phase == 2 and phase == Phase.RECOVERY else 0.0
	var last_attack: AttackSpec = current
	var applied: bool = super(info, source)
	if opening > 0.0 and phase == Phase.STAGGER:
		# La rupture d'équilibre conserve le répit de TierBoss et la durée du cœur exposé.
		current = last_attack
		phase = Phase.RECOVERY
		phase_time = opening
	return applied


func _on_staggered() -> void:
	super()
	velocity.x = 0.0
	_zones.clear()


func choose_attack() -> AttackSpec:
	if not is_instance_valid(target):
		return null
	if absf(target.global_position.x - global_position.x) <= SWEEP_REACH and not target_elevated():
		return sweep
	return shoots


func start_attack(spec: AttackSpec) -> void:
	if not is_instance_valid(target) or _clock < _phase_pose_until:
		return
	var zones: Array[Rect2] = _zones_for(spec)
	if zones.is_empty() or not _heroes_can_escape(zones, spec):
		return
	_zones = zones
	super(spec)


func _zones_for(spec: AttackSpec) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if spec == sweep:
		var left: float = maxf(room_left + EDGE_MARGIN, global_position.x - SWEEP_REACH)
		var right: float = minf(room_left + room_width - EDGE_MARGIN, global_position.x + SWEEP_REACH)
		_append_ground_band(zones, left, right, SWEEP_HEIGHT)
	elif spec == shoots:
		var min_x: float = room_left + EDGE_MARGIN + SHOOT_WIDTH / 2.0
		var max_x: float = room_left + room_width - EDGE_MARGIN - SHOOT_WIDTH / 2.0
		var first: float = clampf(target.global_position.x, min_x, max_x)
		var second: float = first + (SHOOT_SPACING if first < global_position.x else -SHOOT_SPACING)
		if second < min_x or second > max_x:
			second = first * 2.0 - second
		if second < min_x or second > max_x:
			return zones
		for center: float in [first, second]:
			var left: float = center - SHOOT_WIDTH / 2.0
			_append_ground_band(zones, left, left + SHOOT_WIDTH, SHOOT_HEIGHT)
	return zones


func _append_ground_band(zones: Array[Rect2], left: float, right: float, height: float) -> void:
	# Les bords de cases suivent les gradins. Les rectangles sont figés pour tout le coup.
	while left < right:
		var edge: float = minf(right, (floorf(left / SURFACE_STEP) + 1.0) * SURFACE_STEP)
		var ray := PhysicsRayQueryParameters2D.create(Vector2((left + edge) / 2.0, ceiling_y + 4.0),
			Vector2((left + edge) / 2.0, global_position.y + 128.0), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
		var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(ray)
		if not hit.is_empty():
			var floor_point: Vector2 = hit["position"]
			if not zones.is_empty():
				var last: Rect2 = zones[-1]
				if is_equal_approx(last.end.x, left) and is_equal_approx(last.end.y, floor_point.y):
					last.size.x = edge - last.position.x
					zones[-1] = last
					left = edge
					continue
			zones.append(Rect2(left, floor_point.y - height, edge - left, height))
		left = edge


func _heroes_can_escape(zones: Array[Rect2], spec: AttackSpec) -> bool:
	var terrain: Array[Rect2] = []
	for node: Node in get_tree().get_nodes_in_group(&"hazards"):
		var hazard := node as Hazard
		if is_instance_valid(hazard) and hazard.active and not hazard.is_queued_for_deletion():
			terrain.append(hazard.rect)
	for hero: Hero in alive_heroes():
		var body: Rect2 = hero._body_rect()
		# Un héros en l'air doit aussi disposer d'un refuge à l'atterrissage.
		if hero.is_on_floor() and _clear(body, zones) and _clear(body, terrain):
			continue
		if _can_walk_out(hero, zones, terrain, spec.windup):
			continue
		if spec != sweep or not _can_jump_out(hero, zones, terrain):
			return false
	return true


func _can_walk_out(hero: Hero, zones: Array[Rect2], terrain: Array[Rect2], warning: float) -> bool:
	var body: Rect2 = hero._body_rect()
	var feet := Vector2(body.get_center().x, body.end.y)
	var speed: float = hero.data.run_speed * 0.75
	for side: float in [-1.0, 1.0]:
		var distance: float = 0.0
		while distance <= speed * warning:
			var motion := Vector2(distance * side, 0.0)
			var crossing := Rect2(body.position + motion, body.size)
			if not _clear(crossing, terrain) or hero.test_move(hero.global_transform, motion):
				break
			var from: Vector2 = feet + motion - Vector2(0, 2.0)
			var remaining: float = warning - distance / speed
			var fall: float = minf(112.0, hero.data.gravity * remaining * remaining / 2.0)
			var ray := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, fall + 3.0),
				Combat.WORLD_MASK | Combat.PLATFORM_MASK)
			var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(ray)
			if not hit.is_empty():
				var floor_point: Vector2 = hit["position"]
				var drop: float = floor_point.y - feet.y
				var landing := Rect2(crossing.position + Vector2(0, drop), body.size)
				var edge: Transform2D = hero.global_transform
				edge.origin += motion
				if _clear(landing.grow(ESCAPE_MARGIN), zones) and _clear(crossing.merge(landing), terrain) \
						and (drop <= 2.0 or not hero.test_move(edge, Vector2(0, drop - 2.0))):
					return true
				# Au bord d'un gradin, la suite du trajet ne se fait plus à la même hauteur.
				if hero.is_on_floor() and drop > 3.0:
					break
			distance += ESCAPE_STEP
	return false


func _can_jump_out(hero: Hero, zones: Array[Rect2], terrain: Array[Rect2]) -> bool:
	if not hero.is_on_floor():
		return false
	var body: Rect2 = hero._body_rect()
	var apex_time: float = hero.data.jump_velocity / hero.data.gravity
	var apex: float = hero.data.jump_velocity * apex_time / 2.0
	var half_impact: float = sweep.active / 2.0
	var rise: float = apex - hero.data.gravity * half_impact * half_impact / 2.0
	var high := Rect2(body.position - Vector2(0, rise), body.size)
	return apex_time < sweep.windup + half_impact and _clear(high.grow(ESCAPE_MARGIN), zones) \
		and _clear(body.merge(Rect2(body.position - Vector2(0, apex), body.size)), terrain) \
		and not hero.test_move(hero.global_transform, Vector2(0, -apex))


func _clear(body: Rect2, zones: Array[Rect2]) -> bool:
	for zone: Rect2 in zones:
		if zone.intersects(body):
			return false
	return true


func _on_active_start(_spec: AttackSpec) -> void:
	_active_process(0.0)


func _active_process(_delta: float) -> void:
	for zone: Rect2 in _zones:
		hit_heroes_in(zone, false)


func _enter_recovery() -> void:
	super()
	_zones.clear()
	if boss_phase != 2:
		return
	if current == shoots:
		# L'annonce précédente est terminée. Contrôler les positions après l'impact,
		# y compris si l'un des héros vient de trouver refuge près du tronc.
		var band: Array[Rect2] = _zones_for(sweep)
		for hero: Hero in alive_heroes():
			if not _clear(hero._body_rect(), band):
				start_attack(sweep)
				if phase == Phase.WINDUP:
					return
				break
	phase_time = HEART_OPENING


func telegraph_rects() -> Array[Rect2]:
	return _zones if current != null and (phase == Phase.WINDUP or phase == Phase.ACTIVE) else []


func art_id() -> StringName:
	return &"boss_esprit"


func art_anim() -> StringName:
	if phase == Phase.DEAD:
		return &"dead"
	if _clock < _phase_pose_until:
		return &"phase_change"
	match phase:
		Phase.WINDUP:
			if current != null:
				return &"sweep_windup" if current == sweep else &"shoots_windup"
		Phase.ACTIVE:
			if current != null:
				return &"sweep_active" if current == sweep else &"shoots_active"
		Phase.RECOVERY:
			if boss_phase == 2:
				return &"heart"
			return &"sweep_recovery" if current == sweep else &"idle"
	return &"idle"


func _draw() -> void:
	var crown_y: float = -body_size.y
	if not draw_body_art():
		crown_y = _draw_simple_body()
	if phase == Phase.DEAD:
		return
	_draw_telegraphs()
	if phase == Phase.WINDUP:
		_draw_exclamation(Vector2(0, crown_y - 18.0))
	_draw_health_bar()
	_draw_statuses()


func _draw_simple_body() -> float:
	var crown_y: float = -body_size.y
	var spread: float = 25.0
	var heart_open: bool = boss_phase == 2 and phase == Phase.RECOVERY
	if phase == Phase.DEAD:
		var fold: float = clampf(1.0 - phase_time / RETREAT_TIME, 0.0, 1.0)
		crown_y = lerpf(-36.0, -18.0, fold)
		spread = lerpf(16.0, 3.0, fold)
	elif _clock < _phase_pose_until:
		crown_y -= 8.0
		spread = 12.0
	elif phase == Phase.WINDUP:
		crown_y -= 4.0
		spread = 18.0
	elif phase == Phase.ACTIVE:
		crown_y += 7.0
		spread = 33.0
	elif phase == Phase.RECOVERY:
		crown_y += 16.0 if heart_open else 8.0
	var bark: Color = body_color
	if _flash > 0.0 and phase != Phase.DEAD and GameSettings.effects_scale() > 0.0:
		bark = GameSettings.flash_color(body_color)
	draw_rect(Rect2(-18.0, crown_y, 36.0, -crown_y), bark)
	for side: float in [-1.0, 1.0]:
		draw_line(Vector2(side * 7.0, crown_y + 13.0), Vector2(side * spread, crown_y - 4.0), bark, 7.0)
	if phase == Phase.DEAD:
		return crown_y
	if heart_open:
		draw_circle(Vector2(0, -22), 9.0, Color("#382820"))
		draw_circle(Vector2(0, -22), 6.0, Color("#ffd079"))
	return crown_y


func step(delta: float) -> void:
	super(delta)
	if phase == Phase.DEAD:
		queue_redraw()


func attack_by_id(id: StringName) -> AttackSpec:
	if id == sweep.id:
		return sweep
	if id == shoots.id:
		return shoots
	return null


func net_type() -> StringName:
	return &"boss_esprit"


func net_state() -> Dictionary:
	var state := super()
	state["ez"] = telegraph_rects().duplicate()
	state["ep"] = maxf(_phase_pose_until - _clock, 0.0)
	return state


func apply_net_state(state: Dictionary) -> void:
	super(state)
	boss_phase = clampi(boss_phase, 1, 2)
	_zones.clear()
	var raw: Variant = state.get("ez", [])
	var bounds := Rect2(global_position - Vector2(640.0, 640.0), Vector2(1280.0, 768.0))
	if raw is Array and current != null:
		for index: int in mini(raw.size(), MAX_ZONES):
			var zone: Variant = raw[index]
			if zone is Rect2 and zone.is_finite() and zone.has_area() and bounds.encloses(zone) \
					and zone.size.x <= SWEEP_REACH * 2.0 and zone.size.y <= SHOOT_HEIGHT:
				_zones.append(zone)
	var pause: Variant = state.get("ep", 0.0)
	var duration: float = float(pause) if pause is int or pause is float else 0.0
	_phase_pose_until = _clock + (clampf(duration, 0.0, PHASE_PAUSE) if is_finite(duration) else 0.0)
