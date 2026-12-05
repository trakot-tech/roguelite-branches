class_name Geolier
extends TierBoss
## Prototype de l'antre : chaque coup conserve ses zones d'annonce jusqu'à la récupération.

const LOCK_REACH: float = 60.0
const DRAG_REACH: float = 120.0
const LOCK_HEIGHT: float = 36.0
const GRID_WIDTH: float = 48.0
const GRID_SPACING: float = 80.0
const ESCAPE_MARGIN: float = 2.0
const PHASE_POSE_TIME: float = 0.45

var lock_strike := AttackSpec.make(&"geolier_verrou", &"melee", 0.85, 0.1, 0.9, 16)
var falling_grid := AttackSpec.make(&"geolier_grille", &"slam", 1.05, 0.1, 0.9, 18)
var double_grid := AttackSpec.make(&"geolier_double_grille", &"slam", 1.20, 0.1, 0.9, 18)
var counterweight_drag := AttackSpec.make(&"geolier_traine", &"melee", 1.10, 0.1, 1.4, 20)
var room_width: float = 640.0
var ceiling_y: float = 0.0
var floor_y: float = 320.0

var _strike_zones: Array[Rect2] = []
var _phase_pose_until: float = 0.0


func _init() -> void:
	_init_body(Vector2(34, 44))
	max_hp = 760
	poise = 130
	stagger_time = 0.5
	body_color = WorldState.COLORS[WorldState.PUITS].darkened(0.1)
	show_banner = false
	turn_time = 0.45
	facing = -1
	gap_min = GAP_FLOOR
	gap_max = GAP_FLOOR
	phase_two_enabled = false  # le seuil est arbitré entre les coups
	z_index = 9  # les annonces restent devant les projectiles et effets de combat


func boss_title() -> String:
	if boss_phase == 2:
		return "Le Geôlier — Contrepoids libéré"
	return "Le Geôlier — Il garde le passage"


func _think(delta: float) -> void:
	_release_counterweight()
	super(delta)


func _on_attack_finished() -> void:
	_release_counterweight()
	super()


func _release_counterweight() -> void:
	if boss_phase == 1 and health.hp * 2 <= health.max_hp and not health.is_dead():
		boss_phase = 2
		_phase_pose_until = _clock + PHASE_POSE_TIME
		Sfx.play(&"clang")
		phase_changed.emit(2)


func art_id() -> StringName:
	return &"geolier"


func art_anim() -> StringName:
	if phase == Phase.IDLE and _clock < _phase_pose_until:
		return &"phase_change"
	if current != null and (phase == Phase.WINDUP or phase == Phase.ACTIVE):
		var move: String = String(current.id).trim_prefix("geolier_")
		var suffix: String = "_windup" if phase == Phase.WINDUP else "_active"
		return StringName(move + suffix)
	return super()


func attack_by_id(id: StringName) -> AttackSpec:
	for spec: AttackSpec in [lock_strike, falling_grid, double_grid, counterweight_drag]:
		if id == spec.id:
			return spec
	return null


func choose_attack() -> AttackSpec:
	var hero_rect: Rect2 = target._body_rect()
	var lock_safe: bool = _can_escape_low(_low_zone(LOCK_REACH), hero_rect, lock_strike)
	var grid_spec: AttackSpec = double_grid if boss_phase == 2 else falling_grid
	var grid_safe: bool = _can_walk_out(_grid_zones(boss_phase == 2, hero_rect), hero_rect, grid_spec.windup)
	if boss_phase == 1:
		return weighted_pick([lock_strike, grid_spec], [3.0 if lock_safe else 0.0, 1.0 if grid_safe else 0.0])
	var drag_safe: bool = _can_escape_low(_low_zone(DRAG_REACH), hero_rect, counterweight_drag)
	return weighted_pick([lock_strike, grid_spec, counterweight_drag],
		[3.0 if lock_safe else 0.0, 1.0 if grid_safe else 0.0, 2.0 if drag_safe else 0.0])


func _low_zone(reach: float) -> Rect2:
	var left: float = global_position.x if facing > 0 else global_position.x - reach
	return Rect2(left, global_position.y - LOCK_HEIGHT, reach, LOCK_HEIGHT)


func _grid_zones(paired: bool, hero_rect: Rect2) -> Array[Rect2]:
	var x: float = target.global_position.x
	var first := Rect2(x - GRID_WIDTH / 2.0, ceiling_y, GRID_WIDTH, floor_y - ceiling_y)
	var zones: Array[Rect2] = [first]
	if paired:
		# La suivante tombe plus loin du boss, du même côté que le héros.
		var side: float = -1.0 if x < global_position.x else 1.0
		var second := Rect2(first.position + Vector2(side * GRID_SPACING, 0.0), first.size)
		if second.position.x >= 0.0 and second.end.x <= room_width:
			zones.append(second)
			if not _can_walk_out(zones, hero_rect, double_grid.windup):
				zones.pop_back()
	return zones


func _can_walk_out(zones: Array[Rect2], hero_rect: Rect2, windup: float) -> bool:
	# La marge laisse tout le corps hors des marques, y compris dans l'intervalle.
	# La sonde tient compte des piliers, de la caisse et des gradins encore présents.
	var primary: Rect2 = zones[0]
	var left: float = primary.position.x - hero_rect.end.x - ESCAPE_MARGIN
	var right: float = primary.end.x - hero_rect.position.x + ESCAPE_MARGIN
	for travel: float in [left, right]:
		var motion := Vector2(travel, 0.0)
		if absf(travel) >= target.data.run_speed * windup * 0.75:
			continue
		var landing := Rect2(hero_rect.position + motion, hero_rect.size)
		if _outside_zones(landing, zones) and not target.test_move(target.global_transform, motion):
			return true
	return false


func _outside_zones(body: Rect2, zones: Array[Rect2]) -> bool:
	for zone: Rect2 in zones:
		if zone.intersects(body):
			return false
	return true


func _can_escape_low(zone: Rect2, hero_rect: Rect2, spec: AttackSpec) -> bool:
	if not zone.intersects(hero_rect):
		return false
	if _can_walk_out([zone], hero_rect, spec.windup):
		return true
	if not target.is_on_floor():
		return false
	var rise: float = hero_rect.end.y - zone.position.y + ESCAPE_MARGIN
	var apex_time: float = target.data.jump_velocity / target.data.gravity
	var apex: float = target.data.jump_velocity * apex_time / 2.0
	# Un saut tenu, centré sur l'impact, doit dégager les pieds pendant toute sa durée.
	var half_impact: float = spec.active / 2.0
	var clearance: float = apex - target.data.gravity * half_impact * half_impact / 2.0
	return rise < clearance and apex_time < spec.windup + half_impact \
		and not target.test_move(target.global_transform, Vector2(0.0, -apex))


func _on_windup_start(spec: AttackSpec) -> void:
	velocity.x = 0.0
	if spec == lock_strike or spec == counterweight_drag:
		var reach: float = LOCK_REACH if spec == lock_strike else DRAG_REACH
		_strike_zones = [_low_zone(reach)]
	else:
		_strike_zones = _grid_zones(spec == double_grid, target._body_rect())
	Sfx.play(&"clack" if spec == lock_strike else &"clang")


func _on_active_start(_spec: AttackSpec) -> void:
	_active_process(0.0)


func _active_process(_delta: float) -> void:
	for zone: Rect2 in _strike_zones:
		hit_heroes_in(zone)


func telegraph_rects() -> Array[Rect2]:
	return _strike_zones if phase == Phase.WINDUP or phase == Phase.ACTIVE else []


# --- Deux joueurs (lot 5, salle de test seulement) ------------------------

## Si l'invité part, le Geôlier repasse aux réglages solo en gardant la même part de vie.
func leave_team() -> void:
	if not coop:
		return
	var share: float = float(health.hp) / float(maxi(health.max_hp, 1))
	coop = false
	health.max_hp = max_hp
	health.hp = clampi(int(ceil(share * max_hp)), 1 if health.hp > 0 else 0, max_hp)


func net_type() -> StringName:
	return &"geolier"


## L'invité reçoit les zones annoncées calculées par l'hôte, et la pose du changement de phase.
func net_state() -> Dictionary:
	var s := super()
	s["gz"] = _strike_zones.duplicate()
	s["pu"] = maxf(_phase_pose_until - _clock, 0.0)
	return s


func apply_net_state(s: Dictionary) -> void:
	super(s)
	# Valeurs par défaut : un message sans ces champs reste lisible.
	var zones: Array[Rect2] = []
	var raw: Variant = s.get("gz", [])
	if raw is Array:
		for z: Variant in raw:
			if z is Rect2:
				zones.append(z)
	_strike_zones = zones
	var pose: Variant = s.get("pu", 0.0)
	_phase_pose_until = _clock + (float(pose) if pose is float or pose is int else 0.0)
	queue_redraw()
