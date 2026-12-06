class_name BossVeilleur
extends TierBoss
## Le Veilleur reste sur son socle. Le relief de la Retenue ne change pas pendant le combat.

const SOLO_HP: int = 1200
const PHASE_TWO_RATIO: float = 0.66
const PHASE_THREE_RATIO: float = 0.33
const PHASE_PAUSE: float = 0.80
const COLUMN_WIDTH: float = 52.0
const ROOT_WIDTH: float = 40.0
const ROOT_PASSAGE: float = 48.0
const SWEEP_WIDTH: float = 120.0
const SWEEP_HEIGHT: float = 24.0
const IMPACT_TIME: float = 0.12
const OPENING: float = 1.20
const DRAIN_OPENING: float = 1.80
const ESCAPE_MARGIN: float = 2.0
const ESCAPE_STEP: float = 4.0
const RETRY_DELAY: float = 0.10
# Limites intérieures de la salle fixe, communes au boss et à sa réplique.
const ROOM: Rect2 = Rect2(16.0, 32.0, 608.0, 248.0)
const MAX_ZONES: int = 3

var valve := AttackSpec.make(&"veilleur_vanne", &"slam", 1.10, IMPACT_TIME, OPENING, 12)
var sweep := AttackSpec.make(&"veilleur_balai", &"melee", 1.00, IMPACT_TIME, OPENING, 12)
var roots := AttackSpec.make(&"veilleur_racines", &"slam", 1.20, IMPACT_TIME, 1.40, 10)
var drain_sweep := AttackSpec.make(&"veilleur_vidange", &"melee", 1.20, IMPACT_TIME, DRAIN_OPENING, 14)
var _zones: Array[Rect2] = []
var _last_root_series_started_with_valve: bool = false


func _init() -> void:
	_init_body(Vector2(48, 56))
	max_hp = SOLO_HP
	poise = 130
	phase_two_enabled = false
	show_banner = false
	body_color = Color("#57656d")
	z_index = 9


func boss_title() -> String:
	return "Le Veilleur"


func _think(delta: float) -> void:
	_update_team()
	_apply_coop_poise(delta)
	if _start_phase_pause():
		return
	_gap -= delta
	if _gap > 0.0 or not is_on_floor() or not is_instance_valid(target):
		return
	var preferred: AttackSpec = choose_attack()
	start_attack(preferred)
	if phase == Phase.IDLE:
		if boss_phase == 1:
			start_attack(valve if preferred == sweep else sweep)
		elif boss_phase == 2:
			start_attack(valve if preferred == roots else roots)
	if phase == Phase.WINDUP and boss_phase == 2:
		_last_root_series_started_with_valve = current == valve
	if phase == Phase.IDLE:
		_gap = RETRY_DELAY
		_focus_slot = 0


# Enemy redemande une cible à chaque pas, même pendant une annonce.
func _find_target() -> Hero:
	if phase == Phase.WINDUP or phase == Phase.ACTIVE:
		return target if is_instance_valid(target) else null
	return _least_attacked(alive_heroes())


func _update_team() -> void:
	if phase != Phase.IDLE or health.is_dead():
		return
	var previous_max: int = health.max_hp
	var previous_phase: int = _phase_for_hp()
	super()
	if health.max_hp == previous_max:
		return
	# Arrondir les PV au plus proche sans franchir un seuil par un changement d'équipe.
	var limit_two: int = floori(health.max_hp * PHASE_TWO_RATIO)
	var limit_three: int = floori(health.max_hp * PHASE_THREE_RATIO)
	match previous_phase:
		1: health.hp = maxi(health.hp, limit_two + 1)
		2: health.hp = clampi(health.hp, limit_three + 1, limit_two)
		3: health.hp = mini(health.hp, limit_three)
	_apply_coop_poise()


func choose_attack() -> AttackSpec:
	if boss_phase == 3:
		return valve
	if boss_phase == 2:
		return roots if _last_root_series_started_with_valve else valve
	# Introduit la colonne en premier. Le balayage se joue à portée, en alternance.
	if not _last_ids.is_empty() and _last_ids[-1] == valve.id and is_instance_valid(target):
		if absf(target.global_position.x - global_position.x) <= SWEEP_WIDTH:
			return sweep
	return valve


func _phase_for_hp() -> int:
	if health.hp <= health.max_hp * PHASE_THREE_RATIO:
		return 3
	if health.hp <= health.max_hp * PHASE_TWO_RATIO:
		return 2
	return 1


func _start_phase_pause() -> bool:
	var next_phase: int = _phase_for_hp()
	if next_phase <= boss_phase or health.is_dead() or not _zones.is_empty():
		return false
	boss_phase = next_phase
	current = null
	phase = Phase.RECOVERY
	phase_time = PHASE_PAUSE
	_gap = 0.0  # La pause dépasse déjà le répit minimal entre les séries.
	_focus_slot = 0
	phase_changed.emit(boss_phase)
	return true


func start_attack(spec: AttackSpec) -> void:
	if phase != Phase.IDLE or not is_instance_valid(target) or target.is_dead() or target.absent:
		return
	var zones: Array[Rect2] = _zones_for(spec)
	if zones.is_empty():
		return
	if not _heroes_can_escape(zones, spec):
		if spec != roots or zones.size() != 2:
			return
		zones.pop_back()
		if not _heroes_can_escape(zones, spec):
			return
	_zones = zones
	_focus_slot = target.player_slot
	attacks_on[target.player_slot] = int(attacks_on.get(target.player_slot, 0)) + 1
	super(spec)


func _zones_for(spec: AttackSpec) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if spec == valve:
		var left: float = clampf(target.global_position.x - COLUMN_WIDTH / 2.0,
			ROOM.position.x, ROOM.end.x - COLUMN_WIDTH)
		zones.append(Rect2(left, ROOM.position.y, COLUMN_WIDTH, ROOM.size.y))
	elif spec == roots:
		var left: float = clampf(target.global_position.x - ROOT_WIDTH / 2.0,
			ROOM.position.x, ROOM.end.x - ROOT_WIDTH)
		var offset: float = ROOT_WIDTH + ROOT_PASSAGE
		if left + ROOT_WIDTH / 2.0 > ROOM.get_center().x:
			offset = -offset
		zones.append(Rect2(left, ROOM.position.y, ROOT_WIDTH, ROOM.size.y))
		zones.append(Rect2(left + offset, ROOM.position.y, ROOT_WIDTH, ROOM.size.y))
	elif _is_sweep(spec):
		var left: float = global_position.x if target.global_position.x >= global_position.x else global_position.x - SWEEP_WIDTH
		left = clampf(left, ROOM.position.x, ROOM.end.x - SWEEP_WIDTH)
		var right: float = left + SWEEP_WIDTH
		# Chaque tronçon épouse le sol. Les épaules commencent sur un bord de case.
		while left < right:
			var edge: float = minf(right, (floorf(left / TerrainGrid.CELL) + 1.0) * TerrainGrid.CELL)
			var floor_point: Vector2 = _floor_at((left + edge) / 2.0, ROOM.position.y + 1.0, ROOM.end.y + 2.0)
			if not floor_point.is_finite():
				return []
			if not zones.is_empty() and is_equal_approx(zones[-1].end.y, floor_point.y):
				var last: Rect2 = zones[-1]
				last.size.x = edge - last.position.x
				zones[-1] = last
			else:
				zones.append(Rect2(left, floor_point.y - SWEEP_HEIGHT, edge - left, SWEEP_HEIGHT))
			left = edge
	return zones


func _is_sweep(spec: AttackSpec) -> bool:
	return spec == sweep or spec == drain_sweep


func _floor_at(x: float, top: float, bottom: float) -> Vector2:
	var ray := PhysicsRayQueryParameters2D.create(Vector2(x, top), Vector2(x, bottom), Combat.WORLD_MASK)
	var hit: Dictionary = get_world_2d().direct_space_state.intersect_ray(ray)
	return hit.get("position", Vector2.INF)


func _heroes_can_escape(zones: Array[Rect2], spec: AttackSpec) -> bool:
	var heroes: Array[Hero] = alive_heroes()
	if heroes.is_empty():
		return false
	for hero: Hero in heroes:
		if not hero.is_on_floor():
			if _airborne_can_reach(hero, zones, spec.windup):
				return false
			continue
		if _clear(hero._body_rect().grow(ESCAPE_MARGIN), zones):
			continue
		if _can_walk_out(hero, zones, spec.windup):
			continue
		if not _is_sweep(spec) or not _can_jump_out(hero, zones, spec.windup):
			return false
	return true


## Enveloppe prudente jusqu'à l'impact, y compris un changement de direction en l'air.
func _airborne_can_reach(hero: Hero, zones: Array[Rect2], warning: float) -> bool:
	var body: Rect2 = hero._body_rect().grow(ESCAPE_MARGIN)
	var speed: float = maxf(absf(hero.velocity.x), hero.data.run_speed * hero.kit.move_mult(hero))
	var reach: float = speed * warning
	var dodge_time: float = minf(hero.data.dodge_duration, maxf(0.0, warning - hero.dodge_cd.remaining))
	reach += dodge_time * maxf(0.0, hero.data.dodge_speed * hero.dodge_reach() - speed)
	# La salle a un sol continu. Inclure la retombée et la remontée encore possible.
	var rise: float = minf(0.0, hero.velocity.y) * warning
	var possible := Rect2(body.position + Vector2(-reach, rise),
		Vector2(body.size.x + 2.0 * reach, maxf(body.size.y - rise, ROOM.end.y - body.position.y - rise)))
	return not _clear(possible, zones)


func _can_walk_out(hero: Hero, zones: Array[Rect2], warning: float) -> bool:
	var body: Rect2 = hero._body_rect()
	var speed: float = hero.data.run_speed * 0.75
	var floor_hit := KinematicCollision2D.new()
	for side: float in [-1.0, 1.0]:
		var walk: Transform2D = hero.global_transform
		var elapsed: float = 0.0
		var stride := Vector2(ESCAPE_STEP * side, 0.0)
		while elapsed + ESCAPE_STEP / speed <= warning:
			if hero.test_move(walk, stride):
				break
			walk.origin += stride
			elapsed += ESCAPE_STEP / speed
			# La forme entière du héros garde son appui jusqu'à quitter le rebord.
			var down := Vector2(0, ROOM.end.y - body.end.y + 3.0)
			if not hero.test_move(walk, down, floor_hit):
				break
			var drop: float = maxf(0.0, floor_hit.get_travel().y)
			walk.origin.y += drop
			elapsed += sqrt(2.0 * drop / hero.data.gravity)
			var landing := Rect2(body.position + walk.origin - hero.global_position, body.size)
			if elapsed <= warning and _clear(landing.grow(ESCAPE_MARGIN), zones):
				return true
	return false


func _can_jump_out(hero: Hero, zones: Array[Rect2], warning: float) -> bool:
	var apex_time: float = hero.data.jump_velocity / hero.data.gravity
	var rise: float = hero.data.jump_velocity * apex_time / 2.0
	var motion := Vector2(0, -rise)
	var body: Rect2 = hero._body_rect()
	var high := Rect2(body.position + motion, body.size)
	return apex_time < warning and _clear(high.grow(ESCAPE_MARGIN), zones) \
		and not hero.test_move(hero.global_transform, motion)


func _clear(body: Rect2, zones: Array[Rect2]) -> bool:
	for zone: Rect2 in zones:
		if zone.intersects(body):
			return false
	return true


func _on_active_start(_spec: AttackSpec) -> void:
	for zone: Rect2 in _zones:
		hit_heroes_in(zone, false)
		if phase == Phase.DEAD:
			return


func _enter_recovery() -> void:
	_zones.clear()
	# La suite a sa propre cible et sa propre vérification, une fois la colonne effacée.
	if current == valve and (boss_phase == 3 or (boss_phase == 2 and _phase_for_hp() == 2)):
		phase = Phase.IDLE
		_update_team()
		target = _find_target()
		start_attack(drain_sweep if boss_phase == 3 else roots)
		if phase == Phase.WINDUP:
			return
	super()


func recovery_time(spec: AttackSpec) -> float:
	if boss_phase == 3 and spec == valve:
		return DRAIN_OPENING
	return super(spec)


func _on_attack_finished() -> void:
	if current != null:
		super()
	_start_phase_pause()


func receive_hit(info: DamageInfo, source: Node) -> bool:
	var opening: float = phase_time if phase == Phase.RECOVERY else 0.0
	var last_attack: AttackSpec = current
	var applied: bool = super(info, source)
	if opening > 0.0 and phase == Phase.STAGGER:
		current = last_attack
		phase = Phase.RECOVERY
		phase_time = opening
	elif last_attack == drain_sweep and phase == Phase.STAGGER:
		current = last_attack
		_enter_recovery()
	return applied


func _on_staggered() -> void:
	super()
	velocity.x = 0.0
	_zones.clear()


func telegraph_rects() -> Array[Rect2]:
	return _zones if current != null and (phase == Phase.WINDUP or phase == Phase.ACTIVE) else []


func _step_inner(delta: float, frozen: bool, real_delta: float) -> void:
	# La vanne reste visible jusqu'au retour. Le Veilleur mort ne simule plus de combat.
	if phase != Phase.DEAD:
		super(delta, frozen, real_delta)


func art_id() -> StringName:
	return &"boss_veilleur"


func art_anim() -> StringName:
	match phase:
		Phase.DEAD:
			return &"dead"
		Phase.RECOVERY:
			return &"phase_change" if current == null else &"open_crible"
		Phase.WINDUP, Phase.ACTIVE:
			if current == valve:
				return &"valve_windup" if phase == Phase.WINDUP else &"valve_active"
			if _is_sweep(current):
				return &"sweep_windup" if phase == Phase.WINDUP else &"sweep_active"
			if current == roots:
				return &"roots_windup" if phase == Phase.WINDUP else &"roots_active"
	return &"idle"


func _draw_simple_body() -> void:
	var plate: Color = body_color
	if _flash > 0.0 and GameSettings.effects_scale() > 0.0:
		plate = GameSettings.flash_color(plate)
	var top: float = -body_size.y
	var arm: Vector2 = Vector2(25, -24)
	var grille := Color("#26373d")
	if phase == Phase.DEAD:
		top = -23.0
		arm = Vector2(32, -4)
	elif phase == Phase.RECOVERY:
		arm = Vector2(33, -5)
		if current == null:
			arm = Vector2(12, -54)
			grille = Color("#99c9c2")
		elif boss_phase == 3:
			arm = Vector2(38, -2)
			grille = Color("#e5c986")
	elif phase == Phase.WINDUP:
		arm = Vector2(14, -65) if current == valve else Vector2(27, -16)
	elif phase == Phase.ACTIVE:
		arm = Vector2(18, -6) if current == valve else Vector2(49, -10)
	var end := Vector2(arm.x * facing, arm.y)
	draw_rect(Rect2(-23.0, top, 46.0, -top), plate)
	draw_rect(Rect2(-17.0, top + 8.0, 34.0, 10.0), grille)
	draw_line(Vector2(16 * facing, top + 17), end, plate.lightened(0.25), 9.0)
	draw_rect(Rect2(end - Vector2(7, 7), Vector2(14, 14)), plate.lightened(0.4))


func _draw() -> void:
	var painted: bool = draw_body_art()
	if not painted:
		_draw_simple_body()
	if phase == Phase.DEAD:
		if not SpriteArt.enabled or not ResourceLoader.exists("res://art/enemies/boss_final/retenue.png"):
			var water := SectorDecor.prop("water_reserve")
			if water != null:
				draw_texture_rect_region(water, Rect2(37, -20, 3, 21), Rect2(75, 12, 3, 18))
				draw_texture_rect_region(water, Rect2(39, -2, 60, 3), Rect2(71, 22, 18, 3))
		return
	_draw_telegraphs()
	if phase == Phase.WINDUP:
		_draw_exclamation(Vector2(0, -89.0 if painted and current == valve else -body_size.y - 15.0))
		for zone: Rect2 in _zones:
			var local := Rect2(to_local(zone.position), zone.size)
			if not GameSettings.colorblind_on():
				_draw_hatching(local)
			if _is_sweep(current):
				for x: int in range(10, int(local.size.x) - 6, 20):
					var tip := Vector2(local.position.x + x, local.get_center().y)
					for side: float in [-1.0, 1.0]:
						draw_line(tip - Vector2(facing * 6.0, side * 4.0), tip, GameSettings.warn_edge(), 2.0)
	_draw_health_bar()
	_draw_statuses()


func attack_by_id(id: StringName) -> AttackSpec:
	if id == valve.id:
		return valve
	if id == sweep.id:
		return sweep
	if id == roots.id:
		return roots
	if id == drain_sweep.id:
		return drain_sweep
	return null


func net_type() -> StringName:
	return &"boss_veilleur"


func net_state() -> Dictionary:
	var state := super()
	state["vz"] = telegraph_rects().duplicate()
	if phase == Phase.WINDUP or phase == Phase.ACTIVE:
		state["vt"] = _focus_slot
	return state


func apply_net_state(state: Dictionary) -> void:
	var first_snapshot: bool = not _net_applied
	var previous_phase: Phase = phase
	var previous_attack: AttackSpec = current
	var snapshot: Dictionary = state.duplicate()
	var raw_boss_phase: Variant = state.get("bp", 1)
	snapshot["bp"] = clampi(raw_boss_phase, 1, 3) if raw_boss_phase is int else 1
	snapshot["fa"] = &""
	var raw_phase: Variant = state.get("ph", Phase.IDLE)
	snapshot["ph"] = clampi(raw_phase, Phase.IDLE, Phase.DEAD) if raw_phase is int else Phase.IDLE
	var raw_attack: Variant = state.get("a", &"")
	snapshot["a"] = raw_attack if raw_attack is StringName or raw_attack is String else &""
	var raw_slot: Variant = state.get("vt", 0)
	_focus_slot = raw_slot if raw_slot is int and raw_slot in [1, 2] else 0
	var raw_facing: Variant = state.get("f", 1)
	snapshot["f"] = -1 if raw_facing is int and raw_facing < 0 else 1
	var raw_max_hp: Variant = state.get("mhp", SOLO_HP)
	var hp_limit: int = roundi(SOLO_HP * COOP_HP_MULT)
	snapshot["mhp"] = clampi(raw_max_hp, 1, hp_limit) if raw_max_hp is int else SOLO_HP
	var raw_hp: Variant = state.get("hp", snapshot["mhp"])
	snapshot["hp"] = clampi(raw_hp, 0, snapshot["mhp"]) if raw_hp is int else snapshot["mhp"]
	var raw_time: Variant = state.get("pt", 0.0)
	var duration: float = float(raw_time) if raw_time is int or raw_time is float else 0.0
	snapshot["pt"] = clampf(duration, 0.0, DRAIN_OPENING) if is_finite(duration) else 0.0
	super(snapshot)
	_zones.clear()
	var raw_zones: Variant = state.get("vz", [])
	if current == null or (phase != Phase.WINDUP and phase != Phase.ACTIVE) or not raw_zones is Array:
		return
	var width: float = ROOT_WIDTH if current == roots else COLUMN_WIDTH
	var height: float = ROOM.size.y
	var count: int = 2 if current == roots else 1
	if _is_sweep(current):
		width = SWEEP_WIDTH
		height = SWEEP_HEIGHT
		count = MAX_ZONES
	for index: int in mini(raw_zones.size(), count):
		var zone: Variant = raw_zones[index]
		if zone is Rect2 and zone.is_finite() and zone.has_area() and ROOM.encloses(zone) \
				and zone.size.x <= width and zone.size.y <= height:
			_zones.append(zone)
	# Enemy joue déjà le son pour une nouvelle entrée en WINDUP après le premier instantané.
	if phase == Phase.WINDUP and not _zones.is_empty():
		if first_snapshot or (previous_phase == Phase.WINDUP and previous_attack != current):
			Sfx.play(&"warn")
