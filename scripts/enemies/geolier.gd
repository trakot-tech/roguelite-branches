class_name Geolier
extends TierBoss
## Chaque coup fixe ses zones au début de son annonce.

const SOLO_HP: int = 1120
const GUARDED_DAMAGE: float = 0.40
const GUARDED_MAGE_PROJECTILE_DAMAGE: float = 0.60
const SINGLE_GAP: float = 0.85
const LOCK_REACH: float = 60.0
const DRAG_REACH: float = 120.0
const LOCK_HEIGHT: float = 36.0
const GRID_WIDTH: float = 48.0
const DELAYED_WIDTH: float = 36.0
const GRID_SPACING: float = 80.0
const ESCAPE_MARGIN: float = 2.0
const PHASE_POSE_TIME: float = 0.45
const KNEEL_TIME: float = 0.40
const RISE_END: float = 0.75
const RETREAT_ART_SPEED: float = 42.0

var lock_strike := AttackSpec.make(&"geolier_verrou", &"melee", 0.85, 0.1, 1.35, 10)
var falling_grid := AttackSpec.make(&"geolier_grille", &"slam", 1.05, 0.1, 1.35, 12)
var delayed_grid := AttackSpec.make(&"geolier_grille_retardee", &"slam", 1.65, 0.1, 1.65, 8)
var double_grid := AttackSpec.make(&"geolier_double_grille", &"slam", 1.20, 0.1, 1.25, 12)
var counterweight_drag := AttackSpec.make(&"geolier_traine", &"melee", 1.10, 0.1, 1.85, 14)
var room_width: float = 640.0
var ceiling_y: float = 0.0
var floor_y: float = 320.0

var _strike_zones: Array[Rect2] = []
var _phase_pose_until: float = 0.0
var _follow_up: AttackSpec
var _recovery_after_parry: float = 0.0


func _init() -> void:
	_init_body(Vector2(34, 44))
	max_hp = SOLO_HP
	poise = 130
	stagger_time = 0.5
	body_color = WorldState.COLORS[WorldState.PUITS].darkened(0.1)
	show_banner = false
	turn_time = 0.45
	facing = -1
	phase_two_enabled = false  # le seuil est arbitré entre les coups
	z_index = 9  # les annonces restent devant les projectiles et effets de combat


func boss_title() -> String:
	var title: String = "Contrepoids libéré" if boss_phase == 2 else "Il garde le passage"
	if _is_open():
		title = "Ouverture"
	elif phase == Phase.WINDUP and current == delayed_grid:
		title = "Grille retardée"
	return "Le Geôlier — " + title


func _is_open() -> bool:
	return phase == Phase.RECOVERY or phase == Phase.STAGGER


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if info.source_slot > 0 and info.amount > 0 and not _is_open():
		var multiplier: float = GUARDED_DAMAGE
		if info.ability_id == &"mage_bolt" or info.ability_id == &"mage_shard":
			multiplier = GUARDED_MAGE_PROJECTILE_DAMAGE
		info = info.copy()
		info.amount = maxi(1, roundi(info.amount * multiplier))
	var remaining_opening: float = phase_time if phase == Phase.RECOVERY else 0.0
	var applied: bool = super(info, source)
	if phase == Phase.STAGGER:
		phase_time = maxf(phase_time, remaining_opening)
	return applied


func _think(delta: float) -> void:
	_release_counterweight()
	super(delta)


func next_gap() -> float:
	return GAP_FLOOR if boss_phase == 2 else SINGLE_GAP


func _on_attack_finished() -> void:
	_release_counterweight()
	super()
	if _clock < _phase_pose_until:
		return
	if current == lock_strike:
		_follow_up = double_grid if boss_phase == 2 else delayed_grid
	elif current == falling_grid:
		_follow_up = delayed_grid
	elif current == double_grid:
		_follow_up = counterweight_drag
	if _follow_up != null:
		_gap = GAP_FLOOR


func _on_staggered() -> void:
	_follow_up = null
	super()


func parried(time: float) -> void:
	# Hero diffère cet appel pour que tous les héros pris dans l'impact soient traités.
	if current != lock_strike or (phase != Phase.ACTIVE and phase != Phase.RECOVERY):
		return
	if coop and _clock < _guard_until:
		return  # la riposte du héros est déjà ouverte
	var recovery: float = recovery_time(current) if phase == Phase.ACTIVE else phase_time
	var duration: float = minf(time, stagger_time)
	if recovery <= duration:
		return
	_recovery_after_parry = recovery - duration
	phase = Phase.STAGGER
	phase_time = duration
	velocity.x = 0.0
	_on_staggered()


func _apply_coop_poise(delta: float = 0.0) -> void:
	super(delta)
	if _recovery_after_parry > 0.0:
		poise = 0  # une rupture d'équilibre ne prolonge pas cet étourdissement


func _step_inner(delta: float, frozen: bool, real_delta: float) -> void:
	super(delta, frozen, real_delta)
	if phase == Phase.IDLE and _recovery_after_parry > 0.0:
		phase = Phase.RECOVERY
		phase_time = maxf(0.0, _recovery_after_parry + phase_time)
		_recovery_after_parry = 0.0
		_apply_coop_poise()


func _release_counterweight() -> void:
	if boss_phase == 1 and health.hp * 2 <= health.max_hp and not health.is_dead():
		boss_phase = 2
		_follow_up = null
		_gap = maxf(_gap, GAP_FLOOR)
		_phase_pose_until = _clock + PHASE_POSE_TIME
		Sfx.play(&"clang")
		phase_changed.emit(2)


func art_id() -> StringName:
	return &"geolier"


func art_anim() -> StringName:
	if phase == Phase.DEAD:
		var elapsed: float = RETREAT_TIME - phase_time
		if elapsed < KNEEL_TIME:
			return &"dead"
		if elapsed < RISE_END:
			return &"rise"
		return &"retreat"
	if phase == Phase.IDLE and _clock < _phase_pose_until:
		return &"phase_change"
	if current != null:
		var move: String = String(current.id).trim_prefix("geolier_")
		match phase:
			Phase.WINDUP:
				return StringName(move + "_windup")
			Phase.ACTIVE:
				return StringName(move + "_active")
			Phase.RECOVERY:
				return StringName(move + "_recovery")
	return super()


func art_time(anim: StringName) -> float:
	# La fraction de l'annonce suit le même compteur que l'impact, y compris sous givre.
	# L'invité lit ce compteur dans l'état de combat déjà répliqué.
	if phase == Phase.WINDUP and current != null and current.windup > 0.0:
		return clampf(1.0 - phase_time / current.windup, 0.0, 1.0)
	if anim == &"phase_change":
		return clampf(1.0 - (_phase_pose_until - _clock) / PHASE_POSE_TIME, 0.0, 1.0)
	if anim == &"retreat":
		return RETREAT_TIME - phase_time - RISE_END
	return super(anim)


func step(delta: float) -> void:
	super(delta)
	if phase == Phase.DEAD:
		queue_redraw()


func _draw() -> void:
	if art_anim() == &"retreat" and SpriteArt.has_sheet(art_id()):
		# Déplacement du dessin seulement : le retrait conserve le cycle de défaite existant.
		var distance: float = art_time(&"retreat") * RETREAT_ART_SPEED
		var x: float = global_position.x
		var end_x: float = clampf(x - facing * distance, minf(x, 12.0), maxf(x, room_width - 12.0))
		draw_set_transform(Vector2(end_x - x, 0.0), 0.0, Vector2(-1.0, 1.0))
		draw_body_art()
		draw_set_transform(Vector2.ZERO)
		return
	super()


func attack_by_id(id: StringName) -> AttackSpec:
	for spec: AttackSpec in [lock_strike, falling_grid, delayed_grid, double_grid, counterweight_drag]:
		if id == spec.id:
			return spec
	return null


func _attack_is_parryable() -> bool:
	# Seul le coup direct du verrou se pare. Grilles, double chute et traîne sont imparables.
	return current == lock_strike


func _draw_exclamation(pos: Vector2) -> void:
	if not _attack_is_parryable():
		super(pos)
		return
	var label: String = "Parable"
	var font: Font = GameSettings.BODY_FONT
	var size: int = GameSettings.FONT_NATIVE
	var width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
	var at := pos + Vector2(-width * 0.5, 0.0)
	draw_string_outline(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, 4, Color.BLACK)
	draw_string(font, at, label, HORIZONTAL_ALIGNMENT_LEFT, -1, size, Color.WHITE)


func choose_attack() -> AttackSpec:
	if target == null:
		return null
	if _follow_up != null:
		var follow_up: AttackSpec = _follow_up
		_follow_up = null
		if _can_use(follow_up):
			return follow_up
		if follow_up == counterweight_drag and _can_use(delayed_grid):
			return delayed_grid
	var grid: AttackSpec = double_grid if boss_phase == 2 else falling_grid
	var specs: Array[AttackSpec] = [lock_strike, grid]
	var weights: Array[float] = [3.0, 3.0]
	if boss_phase == 2:
		specs.append(counterweight_drag)
		weights.append(2.0)
	for i: int in specs.size():
		if not _can_use(specs[i]):
			weights[i] = 0.0
	# La colonne étroite peut encore offrir une sortie quand la grille large échoue.
	var picked: AttackSpec = weighted_pick(specs, weights)
	if picked == null and _can_use(delayed_grid):
		return delayed_grid
	return picked


func _can_use(spec: AttackSpec) -> bool:
	var zones: Array[Rect2] = _zones_for(spec)
	var body: Rect2 = target._body_rect()
	# À distance, la grille retardée coupe l'approche à hauteur de la cible.
	body.position.x += _delayed_grid_offset(spec)
	if not zones[0].intersects(body):
		return false
	return _heroes_can_escape(zones, spec)


func _zones_for(spec: AttackSpec) -> Array[Rect2]:
	if spec == lock_strike or spec == counterweight_drag:
		return [_low_zone(LOCK_REACH if spec == lock_strike else DRAG_REACH)]
	return _grid_zones(spec)


func _low_zone(reach: float) -> Rect2:
	var left: float = global_position.x if facing > 0 else global_position.x - reach
	return Rect2(left, global_position.y - LOCK_HEIGHT, reach, LOCK_HEIGHT)


func _grid_zones(spec: AttackSpec) -> Array[Rect2]:
	var x: float = target.global_position.x
	var width: float = DELAYED_WIDTH if spec == delayed_grid else GRID_WIDTH
	var first := Rect2(x + _delayed_grid_offset(spec) - width / 2.0, ceiling_y, width, floor_y - ceiling_y)
	var zones: Array[Rect2] = [first]
	if spec == double_grid:
		var side: float = -1.0 if x < global_position.x else 1.0
		var second := Rect2(first.position + Vector2(side * GRID_SPACING, 0.0), first.size)
		if second.position.x >= 0.0 and second.end.x <= room_width:
			zones.append(second)
			if not _heroes_can_escape(zones, spec):
				zones.pop_back()
	return zones


func _delayed_grid_offset(spec: AttackSpec) -> float:
	var dx: float = target.global_position.x - global_position.x
	if spec != delayed_grid or absf(dx) - body_size.x / 2.0 <= LOCK_REACH:
		return 0.0
	# Laisser entre le repère du héros et le bord de la colonne une demi-grille large.
	return -signf(dx) * (DELAYED_WIDTH / 2.0 + GRID_WIDTH / 2.0)


func _heroes_can_escape(zones: Array[Rect2], spec: AttackSpec) -> bool:
	for hero: Hero in alive_heroes():
		var body: Rect2 = hero._body_rect()
		if _outside_zones(body, zones) or _can_walk_out(hero, zones, spec.windup):
			continue
		if spec.kind != &"melee" or not _can_jump_out(hero, zones[0], spec):
			return false
	return true


func _can_walk_out(hero: Hero, zones: Array[Rect2], windup: float) -> bool:
	# Tester les deux bords de chaque marque, y compris si l'invité occupe la seconde.
	var body: Rect2 = hero._body_rect()
	for zone: Rect2 in zones:
		if not zone.intersects(body):
			continue
		var left: float = zone.position.x - body.end.x - ESCAPE_MARGIN
		var right: float = zone.end.x - body.position.x + ESCAPE_MARGIN
		for travel: float in [left, right]:
			var motion := Vector2(travel, 0.0)
			if absf(travel) >= hero.data.run_speed * windup * 0.75:
				continue
			var landing := Rect2(body.position + motion, body.size)
			if landing.position.x >= 0.0 and landing.end.x <= room_width \
					and _outside_zones(landing, zones) and not hero.test_move(hero.global_transform, motion):
				return true
	return false


func _outside_zones(body: Rect2, zones: Array[Rect2]) -> bool:
	for zone: Rect2 in zones:
		if zone.intersects(body):
			return false
	return true


func _can_jump_out(hero: Hero, zone: Rect2, spec: AttackSpec) -> bool:
	if not hero.is_on_floor():
		return false
	var rise: float = hero._body_rect().end.y - zone.position.y + ESCAPE_MARGIN
	var apex_time: float = hero.data.jump_velocity / hero.data.gravity
	var apex: float = hero.data.jump_velocity * apex_time / 2.0
	# Un saut tenu, centré sur l'impact, doit dégager les pieds pendant toute sa durée.
	var half_impact: float = spec.active / 2.0
	var clearance: float = apex - hero.data.gravity * half_impact * half_impact / 2.0
	return rise < clearance and apex_time < spec.windup + half_impact \
		and not hero.test_move(hero.global_transform, Vector2(0.0, -apex))


func _on_windup_start(spec: AttackSpec) -> void:
	_follow_up = null
	velocity.x = 0.0
	_strike_zones = _zones_for(spec)
	Sfx.play(&"clack" if spec == lock_strike else &"clang")


func _on_active_start(_spec: AttackSpec) -> void:
	_active_process(0.0)


func _active_process(_delta: float) -> void:
	for zone: Rect2 in _strike_zones:
		hit_heroes_in(zone, _attack_is_parryable())


func telegraph_rects() -> Array[Rect2]:
	return _strike_zones if phase == Phase.WINDUP or phase == Phase.ACTIVE else []


# --- Deux joueurs ------------------------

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


## L'invité reçoit les zones annoncées, la pose du changement de phase et l’étendard éventuel.
func net_state() -> Dictionary:
	var s := super()
	s["gz"] = telegraph_rects().duplicate()
	s["pu"] = maxf(_phase_pose_until - _clock, 0.0)
	if show_banner:
		s["gb"] = true
	return s


func apply_net_state(s: Dictionary) -> void:
	super(s)
	# Valeurs par défaut : un message sans ces champs reste lisible.
	var banner: Variant = s.get("gb", false)
	show_banner = banner is bool and banner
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
