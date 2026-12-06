class_name BossPuits
extends TierBoss
## Chef du Puits (camp défenseur) — PROVISOIRE [P] : lourd, lent, beaucoup de PV, terre/eau.
## Martèlement (coup devant + onde au sol à sauter), Jet de pierres (en cloche, marques au sol ;
## salve répartie contre un héros perché, toujours avec un trou), Charge du bélier (s'arrête au
## premier obstacle : brise un bloc fragile par sa force d'impact et reste un peu sonné ; un mur
## plein le sonne longuement et le rend vulnérable). Se retourne lentement : son dos est une
## ouverture. Valeurs [T].

const SIZE := Vector2(34, 44)
const SLAM_REACH: float = 58.0
const SLAM_HEIGHT: float = 36.0
const WAVE_SIZE := Vector2(12, 14)
const WAVE_SPEED: float = 190.0
const WAVE_LIFE: float = 3.0
const WAVE_DAMAGE: int = 11
const STONE_SIZE := Vector2(10, 10)
const STONE_FLIGHT: float = 0.9
const STONE_GRAVITY: float = 520.0
const STONE_MARK := Vector2(24, 32)
## Salve contre un héros perché : espacement des marques ; un trou d'au moins 30 px subsiste.
const STONE_SPREAD: float = 40.0
const CHARGE_SPEED: float = 380.0
const CHARGE_MAX: float = 480.0
const CHARGE_PATH_HEIGHT: float = 34.0
const IMPACT_FORCE: int = 3
const PILLAR_STUN: float = 0.6
const WALL_STUN: float = 1.4
## Sonné contre un mur plein : dégâts reçus ×1,5 (fenêtre de punition, utile à deux) [T].
const WALL_VULNERABLE: float = 1.5

var slam := AttackSpec.make(&"puits_slam", &"slam", 0.8, 0.12, 0.9, 18)
var stones := AttackSpec.make(&"puits_stones", &"volley", 0.75, 0.1, 0.8, 10)
var ram := AttackSpec.make(&"puits_ram", &"charge", 0.9, CHARGE_MAX / CHARGE_SPEED, 0.6, 18)

var _landings: Array[Vector2] = []
var _charge_from: float = 0.0
var _charge_to: float = 0.0
var _wall_stun: bool = false
## La charge annoncée finit contre un mur plein (sonné longuement à l'arrivée).
var _charge_blocked: bool = false


func _init() -> void:
	_init_body(SIZE)
	max_hp = 760
	move_speed = 52.0
	poise = 130
	stagger_time = 0.5
	body_color = WorldState.COLORS[WorldState.PUITS].darkened(0.1)
	faction = WorldState.PUITS
	turn_time = 0.45
	gap_min = 0.9
	gap_max = 1.4


func _ready() -> void:
	super()
	slam.knockback = Vector2(180, -200)
	stones.knockback = Vector2(90, -70)
	ram.knockback = Vector2(230, -170)


func boss_title() -> String:
	return title_override if title_override != "" else "Chef du Puits"


func net_type() -> StringName:
	return &"boss_puits"


func art_id() -> StringName:
	return &"boss_puits"


func attack_by_id(id: StringName) -> AttackSpec:
	for s: AttackSpec in [slam, stones, ram]:
		if s.id == id:
			return s
	return null


func receive_hit(info: DamageInfo, source: Node) -> bool:
	_vulnerable_mult = WALL_VULNERABLE if (_wall_stun and phase == Phase.STAGGER) else 1.0
	return super(info, source)


# --- Choix ----------------------------------------------------------------

func choose_attack() -> AttackSpec:
	var dx: float = absf(target.global_position.x - global_position.x)
	var w: Array[float] = [1.0, 1.0, 1.0]  # slam, stones, ram
	if target_elevated():
		w = [0.2, 3.0, 0.4]
	elif dx < SLAM_REACH + 12.0:
		w = [2.5, 0.4, 1.0]
	elif dx < 200.0:
		w = [0.5, 1.0, 2.0]
	else:
		w = [0.1, 2.0, 2.0]
	# Les pierres restent possibles d'affilée contre un héros perché (seule attaque qui l'atteint).
	return weighted_pick([slam, stones, ram], w, stones.id if target_elevated() else &"")


func _move_idle(delta: float) -> void:
	var dx: float = target.global_position.x - global_position.x
	if absf(dx) > 150.0:
		velocity.x = move_toward(velocity.x, signf(dx) * move_speed, 400.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 400.0 * delta)


# --- Déroulé ----------------------------------------------------------------

func _on_windup_start(spec: AttackSpec) -> void:
	_wall_stun = false
	if spec == stones:
		_plan_stones()
	elif spec == ram:
		_charge_from = global_position.x
		_charge_to = _charge_end()


## Contre un héros perché : salve étalée sur SA surface, avec un trou d'au moins 30 px
## (même principe que le boss provisoire). Au sol : une pierre sur la cible, et en coop phase 2
## une pierre par héros.
func _plan_stones() -> void:
	_landings.clear()
	if target == null:
		return
	if target_elevated():
		var n: int = 3 if boss_phase == 1 else 5
		# Une pierre EXACTEMENT sur la cible (rester immobile n'est jamais sûr) ; les autres de part et
		# d'autre, avec un trou (double espacement : ≥ 30 px dégagés) d'un côté tiré au hasard.
		var tx: float = target.global_position.x
		var xs: Array[float] = [tx]
		var hole_side: int = 1 if rng.randf() < 0.5 else -1
		var k: int = 1
		while xs.size() < n:
			for side: int in [-hole_side, hole_side]:
				if xs.size() >= n:
					break
				var off: float = k * STONE_SPREAD + (STONE_SPREAD if side == hole_side else 0.0)
				xs.append(tx + side * off)
			k += 1
		for x: float in xs:
			_landings.append(Vector2(x, surface_below(Vector2(x, target.global_position.y)) - STONE_SIZE.y / 2.0))
		return
	var victims: Array[Hero] = [target]
	if coop and boss_phase == 2:
		victims = alive_heroes()
	for h: Hero in victims:
		_landings.append(Vector2(h.global_position.x, surface_below(h.global_position) - STONE_SIZE.y / 2.0))


## Fin de charge : premier obstacle plein devant (mur ou bloc fragile), plafonnée à CHARGE_MAX.
func _charge_end() -> float:
	var from := global_position + Vector2(0, -SIZE.y * 0.4)
	var to := from + Vector2(facing * CHARGE_MAX, 0)
	var query := PhysicsRayQueryParameters2D.create(from, to, Combat.WORLD_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	var end_x: float = to.x
	_charge_blocked = false
	if not hit.is_empty():
		end_x = float(hit["position"].x) - facing * (SIZE.x / 2.0 + 1.0)
		_charge_blocked = not (hit["collider"] is Breakable)
	return end_x


func _stone_origin() -> Vector2:
	return global_position + Vector2(facing * 8, -SIZE.y - 6.0)


func _on_active_start(spec: AttackSpec) -> void:
	if spec == slam:
		var dirs: Array[int] = [facing]
		if boss_phase == 2:
			dirs = [-1, 1]
		for d: int in dirs:
			var pos := global_position + Vector2(d * (SLAM_REACH + 6.0), -WAVE_SIZE.y / 2.0)
			spawn_projectile(&"wave", Vector2(d * WAVE_SPEED, 0), WAVE_SIZE, pos, WAVE_LIFE,
				DamageInfo.make(WAVE_DAMAGE, &"puits_wave", Vector2(d * 140.0, -160.0)))
	elif spec == stones:
		var origin := _stone_origin()
		for land: Vector2 in _landings:
			var v0: Vector2 = (land - origin) / STONE_FLIGHT - Vector2(0, 0.5 * STONE_GRAVITY * STONE_FLIGHT)
			spawn_projectile(&"volley", v0, STONE_SIZE, origin, 3.0, DamageInfo.make(stones.damage, stones.id, Vector2(signf(v0.x) * 90.0, -70.0)), STONE_GRAVITY)
		_landings.clear()


func _active_process(delta: float) -> void:
	if current == slam:
		hit_heroes_in(slam_rect())
	elif current == ram:
		var front := Rect2(global_position.x + (SIZE.x / 2.0 - 2.0 if facing > 0 else -SIZE.x / 2.0 - 8.0), global_position.y - SIZE.y + 4.0, 10.0, SIZE.y - 8.0)
		hit_heroes_in(charge_hit_rect())
		# Force d'impact devant lui : un bloc fragile cède et arrête la charge.
		if Combat.impact(self, front, IMPACT_FORCE) > 0:
			_end_charge(PILLAR_STUN, false)
			return
		var nx: float = move_toward(global_position.x, _charge_to, CHARGE_SPEED * delta)
		velocity.x = (nx - global_position.x) / delta if delta > 0.0 else 0.0
		if (absf(nx - _charge_to) < 0.5 and _charge_blocked) or is_on_wall():
			# Arrêt contre un mur plein (pas en bout de course libre) : longuement sonné et vulnérable.
			_end_charge(WALL_STUN, true)


func _end_charge(stun: float, wall: bool) -> void:
	velocity.x = 0.0
	current = null
	phase = Phase.STAGGER
	phase_time = stun
	_wall_stun = wall
	_gap = next_gap()
	_focus_slot = 0
	_last_ids.append(ram.id)
	if _last_ids.size() > 3:
		_last_ids.pop_front()


func charge_hit_rect() -> Rect2:
	var w: float = SIZE.x + 6.0
	return Rect2(global_position.x - w / 2.0, global_position.y - CHARGE_PATH_HEIGHT, w, CHARGE_PATH_HEIGHT)


func slam_rect() -> Rect2:
	var x: float = global_position.x + (0.0 if facing > 0 else -SLAM_REACH)
	return Rect2(x, global_position.y - SLAM_HEIGHT, SLAM_REACH, SLAM_HEIGHT)


func telegraph_rects() -> Array[Rect2]:
	if current == slam:
		return [slam_rect()]
	if current == ram:
		var x0: float = minf(_charge_from, _charge_to) - SIZE.x / 2.0 - 3.0
		var x1: float = maxf(_charge_from, _charge_to) + SIZE.x / 2.0 + 3.0
		return [Rect2(x0, global_position.y - CHARGE_PATH_HEIGHT, x1 - x0, CHARGE_PATH_HEIGHT)]
	return []


func get_threats() -> Array[Dictionary]:
	var out := super()
	if current == stones and phase == Phase.WINDUP:
		for land: Vector2 in _landings:
			out.append({"rect": Rect2(land.x - STONE_MARK.x / 2.0, land.y + STONE_SIZE.y / 2.0 - STONE_MARK.y, STONE_MARK.x, STONE_MARK.y),
				"time_to_hit": phase_time + STONE_FLIGHT, "kind": &"volley", "source": global_position,
				"velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()})
	return out


func _draw_telegraphs() -> void:
	super()
	if current == stones and phase == Phase.WINDUP:
		var p: float = windup_progress()
		for land: Vector2 in _landings:
			var l := to_local(land)
			var gy: float = l.y + STONE_SIZE.y / 2.0
			draw_rect(Rect2(l.x - STONE_MARK.x / 2.0, gy - 3.0, STONE_MARK.x, 3.0), Color(GameSettings.warn_color(), 0.3 + 0.6 * p))
			draw_arc(Vector2(l.x, gy - 2.0), 12.0 - 7.0 * p, PI, TAU, 10, GameSettings.warn_color(), 1.0)


func _draw() -> void:
	super()
	if phase == Phase.DEAD:
		return
	# Masse (placeholder) : levée pendant la préparation du martèlement.
	var raised: bool = current == slam and phase == Phase.WINDUP
	var hx: float = facing * (SIZE.x / 2.0 + 4.0)
	var hy: float = -SIZE.y - 10.0 if raised else -SIZE.y * 0.45
	draw_line(Vector2(facing * SIZE.x * 0.3, -SIZE.y * 0.55), Vector2(hx, hy), Color(0.75, 0.72, 0.65), 3.0)
	draw_rect(Rect2(hx - 6.0, hy - 5.0, 12.0, 10.0), Color(0.45, 0.42, 0.4))
	if _wall_stun and phase == Phase.STAGGER:
		draw_string(GameSettings.BODY_FONT, Vector2(-10, -SIZE.y - 18.0), "* *", HORIZONTAL_ALIGNMENT_LEFT, -1, GameSettings.FONT_NATIVE, Color(1, 0.95, 0.5))


func net_state() -> Dictionary:
	var s := super()
	if current == stones:
		s["ld"] = _landings.duplicate()
	if current == ram:
		s["cf"] = _charge_from
		s["ct"] = _charge_to
	s["ws"] = _wall_stun
	if not title_override.is_empty():
		s["title"] = title_override
	return s


func apply_net_state(s: Dictionary) -> void:
	_landings.assign(s.get("ld", []))
	_charge_from = s.get("cf", _charge_from)
	_charge_to = s.get("ct", _charge_to)
	_wall_stun = s.get("ws", false)
	var title: Variant = s.get("title", "")
	title_override = title if title is String and title.length() <= 32 else ""
	super(s)
