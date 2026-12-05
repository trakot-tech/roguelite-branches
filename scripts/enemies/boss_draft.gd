class_name BossDraft
extends Enemy
## Boss PROVISOIRE (J1-b) : sert à éprouver télégraphes, esquives et parité Sabreur/Mage.
## Ce n'est aucun des deux chefs de faction du cahier (J4) : pas de nom, pas d'élément.
## Trois attaques, toutes télégraphiées et évitables de plusieurs façons :
##  - Charge : course au sol, posture basse → sauter par-dessus, esquiver à travers, plateforme.
##  - Frappe au sol : zone autour du boss puis deux ondes au sol annoncées par des flèches
##    → sortir de la zone, puis sauter l'onde (ou l'esquiver à travers).
##  - Salve : orbes tirés en cloche, qui retombent sur des marques posées sur la surface où se
##    tient la cible (sol OU plateforme) → s'écarter des marques. Une plateforme n'est donc
##    pas un refuge : si la cible est en hauteur, le boss privilégie la salve.
## Phase 2 sous 50 % PV : récupérations plus courtes, salve plus large ; télégraphes inchangés.
## Valeurs [T].

signal phase_changed(new_phase: int)

const CHARGE_SPEED: float = 400.0
const CHARGE_MAX: float = 300.0
const CHARGE_DAMAGE: int = 18
const CHARGE_PATH_HEIGHT: float = 30.0
## Posture basse pendant la charge : le visuel correspond à la zone de coup (sautable).
const CHARGE_BODY := Vector2(40, 30)
const SLAM_RADIUS: float = 60.0
const SLAM_DAMAGE: int = 20
const WAVE_SIZE := Vector2(12, 14)
const WAVE_SPEED: float = 200.0
const WAVE_DAMAGE: int = 12
const WAVE_LIFETIME: float = 2.5
## Les ondes naissent sous les flèches du télégraphe, hors de la zone de frappe.
const WAVE_SPAWN_OFFSET: float = SLAM_RADIUS + 6.0
const ORB_SIZE := Vector2(10, 10)
const ORB_SPEED: float = 200.0
const ORB_DAMAGE: int = 10
const ORB_LIFETIME: float = 3.0
const ORB_ORIGIN_HEIGHT: float = 50.0
## Tir en cloche : durée de vol fixe et gravité propre aux orbes.
const ORB_FLIGHT_TIME: float = 0.85
const ORB_GRAVITY: float = 520.0
## Cible plus haute que le boss de cette valeur = « en hauteur » (plateforme, saut).
const ELEVATED_TARGET: float = 20.0
## Écart entre points d'impact de la salve.
const ORB_LANDING_STEP: float = 36.0
const MARKER_SIZE := Vector2(24, 32)
const GAP_MIN: float = 0.6
const GAP_MAX: float = 1.0
const PHASE2_RECOVERY_MULT: float = 0.7

@export var rng_seed: int = 1

var charge := AttackSpec.make(&"boss_charge", &"charge", 0.75, CHARGE_MAX / CHARGE_SPEED, 0.8, CHARGE_DAMAGE)
var slam := AttackSpec.make(&"boss_slam", &"slam", 0.85, 0.12, 0.9, SLAM_DAMAGE)
var volley := AttackSpec.make(&"boss_volley", &"volley", 0.65, 0.1, 0.7, ORB_DAMAGE)
var title_override: String = ""
var boss_phase: int = 1
var rng := RandomNumberGenerator.new()

var _gap: float = 1.0
var _last_ids: Array[StringName] = []
var _charge_from: float = 0.0
var _charge_to: float = 0.0
var _landings: Array[Vector2] = []
var _stand_body: Vector2 = Vector2.ZERO
## Attaques lancées contre chaque joueur (slot → nombre) et joueur visé actuellement.
var attacks_on: Dictionary = {}
var _focus_slot: int = 0


func _ready() -> void:
	super()
	add_to_group(&"boss")
	rng.seed = rng_seed
	charge.knockback = Vector2(220, -160)
	slam.knockback = Vector2(180, -200)
	volley.knockback = Vector2(90, -60)
	_stand_body = body_size


func boss_title() -> String:
	return title_override if title_override != "" else "Boss provisoire"


func orb_count() -> int:
	return 3 if boss_phase == 1 else 5


func recovery_time(spec: AttackSpec) -> float:
	return spec.recovery * (PHASE2_RECOVERY_MULT if boss_phase == 2 else 1.0)


func receive_hit(info: DamageInfo, source: Node) -> bool:
	var applied: bool = super(info, source)
	if applied and boss_phase == 1 and health.hp * 2 <= health.max_hp and not health.is_dead():
		boss_phase = 2
		phase_changed.emit(2)
	return applied


func _stand_up() -> void:
	body_size = _stand_body


# --- Choix de la cible (coop) ----------------------------------------------

## Le boss répartit son attention : chaque attaque vise le héros debout qu'il a le moins
## attaqué (égalité → le plus proche). Aucun joueur ne peut se faire oublier, par exemple
## sur une plateforme pendant que son partenaire occupe le boss. En solo : toujours le même.
func _find_target() -> Hero:
	var alive: Array[Hero] = []
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and not h.is_dead():
			alive.append(h)
	if alive.is_empty():
		return null
	for h: Hero in alive:
		if h.player_slot == _focus_slot:
			return h
	_focus_slot = _least_attacked(alive).player_slot
	return _least_attacked(alive)


func _least_attacked(alive: Array[Hero]) -> Hero:
	var best: Hero = null
	for h: Hero in alive:
		if best == null:
			best = h
			continue
		var a: int = attacks_on.get(h.player_slot, 0)
		var b: int = attacks_on.get(best.player_slot, 0)
		if a < b or (a == b and h.global_position.distance_to(global_position) < best.global_position.distance_to(global_position)):
			best = h
	return best


func _rotate_focus() -> void:
	_focus_slot = 0  # recalculé au prochain _find_target


## Un étourdissement interrompt l'attaque : posture normale et délai avant la suivante.
func _on_staggered() -> void:
	_stand_up()
	_landings.clear()
	_gap = rng.randf_range(GAP_MIN, GAP_MAX)


# --- Choix d'attaque -----------------------------------------------------

func _think(delta: float) -> void:
	if target == null:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		return
	var dx: float = target.global_position.x - global_position.x
	facing = 1 if dx >= 0.0 else -1
	_gap -= delta
	if absf(dx) > 170.0:
		velocity.x = move_toward(velocity.x, facing * move_speed, 500.0 * delta)
	else:
		velocity.x = move_toward(velocity.x, 0.0, 500.0 * delta)
	if _gap > 0.0 or not is_on_floor():
		return
	var elevated: bool = target.global_position.y < global_position.y - ELEVATED_TARGET
	start_attack(pick_attack(absf(dx), elevated))


## Choix pondéré par la distance, tiré du RNG seedé ; jamais trois fois la même attaque.
## Cible en hauteur : la salve (la seule attaque qui l'atteint) devient prioritaire.
func pick_attack(distance: float, elevated: bool = false) -> AttackSpec:
	var specs: Array[AttackSpec] = [charge, slam, volley]
	var weights: Array[float] = [1.0, 1.0, 1.0]
	if elevated:
		weights = [0.3, 0.3, 3.0]
	elif distance < SLAM_RADIUS + 10.0:
		weights[1] = 2.5
	elif distance > 140.0:
		weights = [2.0, 0.3, 2.0]
	# Exception : la salve contre une cible en hauteur (seule attaque qui l'atteint ; sinon,
	# fenêtre garantie sans danger sur la plateforme).
	if _last_ids.size() >= 2 and _last_ids[-1] == _last_ids[-2] and not (elevated and _last_ids[-1] == volley.id):
		for i: int in specs.size():
			if specs[i].id == _last_ids[-1]:
				weights[i] = 0.0
	var total: float = 0.0
	for w: float in weights:
		total += w
	var roll: float = rng.randf() * total
	for i: int in specs.size():
		roll -= weights[i]
		if roll <= 0.0 and weights[i] > 0.0:
			return specs[i]
	return volley


func _on_attack_finished() -> void:
	_stand_up()
	_rotate_focus()
	_last_ids.append(current.id)
	if _last_ids.size() > 3:
		_last_ids.pop_front()
	_gap = rng.randf_range(GAP_MIN, GAP_MAX)


# --- Déroulé des attaques ------------------------------------------------

func _on_windup_start(spec: AttackSpec) -> void:
	if target != null:
		attacks_on[target.player_slot] = int(attacks_on.get(target.player_slot, 0)) + 1
	if spec == charge:
		body_size = CHARGE_BODY
		_charge_from = global_position.x
		_charge_to = _charge_end_x()
		spec.active = absf(_charge_to - _charge_from) / CHARGE_SPEED
	elif spec == volley:
		# Points d'impact figés au début du télégraphe (nombre compris) : ce qui est montré arrive.
		_landings.clear()
		var aim := target.global_position if target != null else global_position + Vector2(facing * 150.0, 0)
		var n: int = orb_count()
		for i: int in n:
			var x: float = aim.x + (i - (n - 1) / 2.0) * ORB_LANDING_STEP
			_landings.append(Vector2(x, _surface_below(Vector2(x, aim.y - 6.0)) - ORB_SIZE.y / 2.0))


## Hauteur de la première surface (décor plein ou plateforme) sous un point.
func _surface_below(from: Vector2) -> float:
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 600), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else global_position.y


## Fin de course : distance maximale, raccourcie par un mur (rayon vers le décor plein).
func _charge_end_x() -> float:
	var from := global_position + Vector2(0, -CHARGE_PATH_HEIGHT / 2.0)
	var to := from + Vector2(facing * (CHARGE_MAX + CHARGE_BODY.x / 2.0), 0)
	var query := PhysicsRayQueryParameters2D.create(from, to, Combat.WORLD_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	var end_x: float = global_position.x + facing * CHARGE_MAX
	if not hit.is_empty():
		end_x = float(hit["position"].x) - facing * (CHARGE_BODY.x / 2.0 + 1.0)
	return end_x


func _orb_origin() -> Vector2:
	return global_position + Vector2(facing * 10, -ORB_ORIGIN_HEIGHT)


func _on_active_start(spec: AttackSpec) -> void:
	if spec == slam:
		for dir: int in [-1, 1]:
			var info := DamageInfo.make(WAVE_DAMAGE, &"boss_wave", Vector2(dir * 140, -120))
			var pos := global_position + Vector2(dir * WAVE_SPAWN_OFFSET, -WAVE_SIZE.y / 2.0)
			_spawn(&"wave", Vector2(dir * WAVE_SPEED, 0), WAVE_SIZE, pos, WAVE_LIFETIME, false, info, get_instance_id() + dir)
	elif spec == volley:
		var origin := _orb_origin()
		for landing: Vector2 in _landings:
			# Vitesse initiale d'un tir en cloche qui atteint `landing` en ORB_FLIGHT_TIME.
			var t: float = ORB_FLIGHT_TIME
			var v0: Vector2 = (landing - origin) / t - Vector2(0, 0.5 * ORB_GRAVITY * t)
			var kb := Vector2(signf(v0.x) * 90.0, -60.0)
			_spawn(&"volley", v0, ORB_SIZE, origin, ORB_LIFETIME, true, DamageInfo.make(ORB_DAMAGE, &"boss_orb", kb), get_instance_id(), ORB_GRAVITY)
		_landings.clear()


func _active_process(delta: float) -> void:
	if current == charge:
		var nx: float = move_toward(global_position.x, _charge_to, CHARGE_SPEED * delta)
		velocity.x = (nx - global_position.x) / delta if delta > 0.0 else 0.0
		hit_heroes_in(charge_hit_rect())
	elif current == slam:
		# Dangereuse pendant toute la phase active affichée (un coup max par héros).
		hit_heroes_in(slam_rect())


func _spawn(kind: StringName, vel: Vector2, size: Vector2, pos: Vector2, life: float, stops: bool, info: DamageInfo, threat_id: int, gravity: float = 0.0) -> void:
	var p := EnemyProjectile.new()
	p.setup(kind, vel, size, info, life, stops)
	p.threat_id = threat_id
	p.gravity = gravity
	# Les orbes en cloche s'arrêtent aussi sur une plateforme en retombant (marques en hauteur).
	p.lands_on_platforms = gravity > 0.0
	get_parent().add_child(p)
	p.global_position = pos


func charge_hit_rect() -> Rect2:
	var w: float = CHARGE_BODY.x + 6.0
	return Rect2(global_position.x - w / 2.0, global_position.y - CHARGE_PATH_HEIGHT, w, CHARGE_PATH_HEIGHT)


func slam_rect() -> Rect2:
	return Rect2(global_position + Vector2(-SLAM_RADIUS, -SLAM_RADIUS * 0.8), Vector2(SLAM_RADIUS * 2.0, SLAM_RADIUS * 0.8))


## Points d'impact annoncés de la salve en cours (vide hors préparation).
func volley_landings() -> Array[Vector2]:
	return _landings.duplicate()


func telegraph_rects() -> Array[Rect2]:
	if current == charge:
		var x0: float = minf(_charge_from, _charge_to) - CHARGE_BODY.x / 2.0 - 3.0
		var x1: float = maxf(_charge_from, _charge_to) + CHARGE_BODY.x / 2.0 + 3.0
		return [Rect2(x0, global_position.y - CHARGE_PATH_HEIGHT, x1 - x0, CHARGE_PATH_HEIGHT)]
	if current == slam:
		return [slam_rect()]
	return []


func get_threats() -> Array[Dictionary]:
	var out: Array[Dictionary] = super()
	for t: Dictionary in out:
		if t["kind"] == &"charge":
			t["speed"] = CHARGE_SPEED
	if phase != Phase.WINDUP or current == null:
		return out
	if current == slam:
		# Ondes annoncées dès la préparation, depuis leur vrai point de départ.
		for dir: int in [-1, 1]:
			var edge := global_position + Vector2(dir * WAVE_SPAWN_OFFSET, 0)
			var x0: float = edge.x - WAVE_SIZE.x / 2.0 if dir > 0 else edge.x - 400.0 + WAVE_SIZE.x / 2.0
			out.append({"rect": Rect2(x0, edge.y - WAVE_SIZE.y, 400.0, WAVE_SIZE.y), "time_to_hit": phase_time,
				"kind": &"wave", "source": edge, "velocity": Vector2(dir * WAVE_SPEED, 0),
				"speed": WAVE_SPEED, "id": get_instance_id() + dir})
	elif current == volley and not _landings.is_empty():
		var zone := Rect2()
		for i: int in _landings.size():
			var mark := Rect2(_landings[i].x - MARKER_SIZE.x / 2.0, _landings[i].y + ORB_SIZE.y / 2.0 - MARKER_SIZE.y, MARKER_SIZE.x, MARKER_SIZE.y)
			zone = mark if i == 0 else zone.merge(mark)
		out.append({"rect": zone, "time_to_hit": phase_time + ORB_FLIGHT_TIME, "kind": &"volley",
			"source": global_position, "velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()})
	return out


# --- État réseau -----------------------------------------------------------

func net_type() -> StringName:
	return &"boss"


func attack_by_id(id: StringName) -> AttackSpec:
	for spec: AttackSpec in [charge, slam, volley]:
		if spec.id == id:
			return spec
	return null


func net_state() -> Dictionary:
	var s: Dictionary = super()
	s["cf"] = _charge_from
	s["ct"] = _charge_to
	s["ld"] = _landings.duplicate()
	s["bp"] = boss_phase
	return s


func apply_net_state(s: Dictionary) -> void:
	_charge_from = s["cf"]
	_charge_to = s["ct"]
	_landings.assign(s["ld"])
	boss_phase = s["bp"]
	super(s)


func _draw_telegraphs() -> void:
	super()
	if phase != Phase.WINDUP or current == null:
		return
	var p: float = windup_progress()
	var warn: Color = GameSettings.warn_color() if GameSettings.colorblind_on() else Color(1, 0.55, 0.45)
	if current == volley:
		var origin := to_local(_orb_origin())
		for landing: Vector2 in _landings:
			var local := to_local(landing)
			var ground_y: float = local.y + ORB_SIZE.y / 2.0
			# Trajectoire en cloche suggérée par un arc pointillé (sommet au-dessus du milieu).
			var apex := Vector2((origin.x + local.x) / 2.0, minf(origin.y, ground_y) - 40.0)
			var prev := origin
			for k: int in range(1, 9):
				var u: float = k / 8.0
				var pt: Vector2 = origin.lerp(apex, u).lerp(apex.lerp(Vector2(local.x, ground_y), u), u)
				if k % 2 == 1:
					draw_line(prev, pt, Color(warn, 0.35 + 0.5 * p), 1.0)
				prev = pt
			var mark := Rect2(local.x - MARKER_SIZE.x / 2.0, ground_y - 3.0, MARKER_SIZE.x, 3.0)
			draw_rect(mark, Color(warn, 0.3 + 0.6 * p))
			draw_arc(Vector2(local.x, ground_y - 2.0), 12.0 - 7.0 * p, PI, TAU, 10, warn, 1.0)
	elif current == slam:
		# Flèches des ondes, à leur point de naissance réel.
		for dir: int in [-1, 1]:
			var x: float = dir * WAVE_SPAWN_OFFSET
			draw_line(Vector2(x, -4), Vector2(x + dir * 18.0, -4), warn, 2.0)
			draw_line(Vector2(x + dir * 18.0, -4), Vector2(x + dir * 12.0, -9), warn, 2.0)
