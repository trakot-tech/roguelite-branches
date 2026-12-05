class_name BossCretes
extends TierBoss
## Chef des Crêtes (camp assaillant) — PROVISOIRE [P] : mobile, moins de PV, feu.
## Bond ardent (saut sur la surface sous la cible — plateformes comprises — avec marque au sol ;
## refusé s'il ne resterait aucun endroit sûr), Traînée de braises (course rasante ≤ 200 px qui
## laisse un SOL BRÛLANT temporaire, propriété générique ; fenêtre de punition après), Lance de feu
## (estoc horizontal long ; s'arrête au premier obstacle, brise un bloc fragile par sa force
## d'impact). Immunisé au feu (propriété générique `element_immunities`). Valeurs [T].

const SIZE := Vector2(22, 34)
const LEAP_TIME: float = 0.6
const LEAP_APEX: float = 70.0
## Éclat de réception : demi-largeur ≤ 24 px (une plateforme de 90 px garde ≥ 20 px sûrs).
const SPLASH := Vector2(48, 20)
const LEAP_MARK := Vector2(48, 32)
## Bond : il faut au moins cette longueur sûre (ni feu ni éclat) sur la surface de la cible (une
## plateforme de 90 px garde ainsi ≥ 20 px sûrs ; la cible peut aussi en sauter).
const LEAP_SAFE_SPAN: float = 20.0
## Traînée : sol sûr laissé autour de la cible et dans un coin acculé.
const SAFE_SPAN: float = 64.0
## Surface plus étroite que ceci : bond annoncé NARROW_EXTRA_WINDUP plus tôt [T].
const NARROW_SURFACE: float = 48.0
const NARROW_EXTRA_WINDUP: float = 0.15
const TRAIL_MAX: float = 200.0
const TRAIL_SPEED: float = 330.0
const TRAIL_HEIGHT: float = 12.0
const TRAIL_LIFE: float = 3.0
const TRAIL_LIFE_P2: float = 4.0
## Les braises couvent avant de brûler (le héros traversé a le temps d'en sortir) [T].
const TRAIL_ARM: float = 0.5
const LANCE_REACH: float = 120.0
const LANCE_HEIGHT := Vector2(6.0, 24.0)
const IMPACT_FORCE: int = 3

var leap := AttackSpec.make(&"cretes_leap", &"slam", 0.75, LEAP_TIME, 0.6, 16)
var trail := AttackSpec.make(&"cretes_trail", &"charge", 0.75, TRAIL_MAX / TRAIL_SPEED, 1.0, 12)
var lance := AttackSpec.make(&"cretes_lance", &"melee", 0.75, 0.15, 0.7, 16)

var _leap_from: Vector2 = Vector2.ZERO
var _leap_to: Vector2 = Vector2.ZERO
var _trail_from: float = 0.0
var _trail_to: float = 0.0
var _lance_len: float = LANCE_REACH
## Bonds restants dans la série en cours (phase 2 / coop : deux bonds successifs).
var _extra_leaps: int = 0
var _leap_clock: float = 0.0


func _init() -> void:
	_init_body(SIZE)
	max_hp = 640
	move_speed = 95.0
	poise = 90
	stagger_time = 0.45
	body_color = WorldState.COLORS[WorldState.CRETES].darkened(0.05)
	faction = WorldState.CRETES
	element_immunities = [Hazard.FIRE]
	gap_min = 0.7
	gap_max = 1.1


func _ready() -> void:
	super()
	leap.knockback = Vector2(160, -200)
	trail.knockback = Vector2(150, -180)
	lance.knockback = Vector2(200, -120)


func boss_title() -> String:
	return title_override if title_override != "" else "Chef des Crêtes"


func net_type() -> StringName:
	return &"boss_cretes"


func art_id() -> StringName:
	return &"boss_cretes"


func attack_by_id(id: StringName) -> AttackSpec:
	for s: AttackSpec in [leap, trail, lance]:
		if s.id == id:
			return s
	return null


# --- Choix ----------------------------------------------------------------

func choose_attack() -> AttackSpec:
	var dx: float = absf(target.global_position.x - global_position.x)
	var leap_ok: bool = _leap_target() != null
	var same_level: bool = absf(target.global_position.y - global_position.y) < 16.0
	var w: Array[float] = [1.0, 1.0, 1.0]  # leap, trail, lance
	if target_elevated():
		w = [3.0, 0.6, 0.0]
	elif dx < 60.0:
		w = [1.0, 1.2, 1.0]
	elif dx < LANCE_REACH:
		w = [1.0, 1.0, 2.2]
	else:
		w = [2.0, 1.2, 0.3]
	if not leap_ok:
		w[0] = 0.0
	if not same_level:
		w[2] = 0.0
	return weighted_pick([leap, trail, lance], w, leap.id if target_elevated() else &"")


## Garder une distance moyenne : il tourne autour de sa cible au lieu de rester collé.
func _move_idle(delta: float) -> void:
	var dx: float = target.global_position.x - global_position.x
	var desired: float = 0.0
	# Équité pour le corps à corps : il ne s'abrite pas dans ses propres braises (il en est
	# immunisé) ; entre deux attaques, il en sort, du côté le plus proche.
	var fire := _fire_under_me()
	if fire.has_area():
		var to_left: float = global_position.x - fire.position.x
		var to_right: float = fire.end.x - global_position.x
		desired = (-1.0 if to_left < to_right else 1.0) * move_speed
		velocity.x = move_toward(velocity.x, desired, 900.0 * delta)
		_gap = maxf(_gap, 0.15)
		return
	if absf(dx) > 170.0:
		desired = signf(dx) * move_speed
	elif absf(dx) < 50.0:
		desired = -signf(dx) * move_speed * 0.8
	if desired != 0.0 and is_on_floor() and not _floor_ahead(int(signf(desired))):
		desired = 0.0
	velocity.x = move_toward(velocity.x, desired, 700.0 * delta)


func _fire_under_me() -> Rect2:
	for n: Node in get_tree().get_nodes_in_group(&"hazards"):
		var hz := n as Hazard
		if hz != null and hz.element == Hazard.FIRE and hz.contains_feet(global_position):
			return hz.rect.grow(SIZE.x / 2.0 + 2.0)
	return Rect2()


func _floor_ahead(dir: int) -> bool:
	var from := global_position + Vector2(dir * (SIZE.x / 2.0 + 4.0), -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 16), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


# --- Bond : contrôle d'équité ------------------------------------------------

## Cible du bond (coop : la plus éloignée, récompense le placement croisé), ou null si le
## bond ne laisserait aucun endroit sûr à la cible (sol brûlant + éclat).
func _leap_target() -> Hero:
	var h: Hero = farthest_hero() if coop else target
	if h == null:
		return null
	var land := Vector2(h.global_position.x, surface_below(h.global_position))
	if safe_span_around(land) >= LEAP_SAFE_SPAN:
		return h
	# Cible sur une surface plus étroite que l'éclat (pilier, rebord) : elle peut toujours en sauter
	# si le sol voisin offre une zone sûre (ni feu ni éclat) ; sinon, bond refusé.
	if _surface_width(land) < SPLASH.x:
		for side: float in [-1.0, 1.0]:
			var gx: float = land.x + side * (SPLASH.x / 2.0 + 24.0)
			var ground := Vector2(gx, surface_below(Vector2(gx, land.y)))
			if ground.y > land.y + 8.0 and safe_span_around(ground) >= SAFE_SPAN:
				return h
	return null


## Plus longue portion continue de la surface autour de `land` qui n'est ni en feu ni dans
## l'éclat de réception (échantillonnée tous les 4 px sur ±160 px).
func safe_span_around(land: Vector2, extra_fire: Rect2 = Rect2()) -> float:
	var fires: Array[Rect2] = []
	if extra_fire.has_area():
		fires.append(extra_fire.grow(2.0))
	for n: Node in get_tree().get_nodes_in_group(&"hazards"):
		var hz := n as Hazard
		if hz != null and not hz.is_queued_for_deletion():
			fires.append(hz.rect.grow(2.0))
	var best: float = 0.0
	var run: float = 0.0
	var x: float = land.x - 160.0
	while x <= land.x + 160.0:
		var y: float = surface_below(Vector2(x, land.y - 8.0))
		var ok: bool = absf(y - land.y) < 3.0 and (extra_fire.has_area() or absf(x - land.x) > SPLASH.x / 2.0)
		if ok:
			for r: Rect2 in fires:
				if r.has_point(Vector2(x, y - 2.0)):
					ok = false
					break
		run = run + 4.0 if ok else 0.0
		best = maxf(best, run)
		x += 4.0
	return best


# --- Déroulé ----------------------------------------------------------------

func _on_windup_start(spec: AttackSpec) -> void:
	if spec == leap:
		var h := _leap_target()
		if h == null:
			h = target
		_leap_from = global_position
		_leap_to = Vector2(h.global_position.x, surface_below(h.global_position))
		facing = 1 if _leap_to.x >= global_position.x else -1
		# Cible sur une surface étroite (pilier, rebord) : télégraphe allongé, le temps d'en sauter.
		if _surface_width(_leap_to) < NARROW_SURFACE:
			phase_time += NARROW_EXTRA_WINDUP
	elif spec == trail:
		facing = 1 if target.global_position.x >= global_position.x else -1
		_trail_from = global_position.x
		_trail_to = _trail_end()
	elif spec == lance:
		_lance_len = _lance_reach()


## Fin de traînée : ≤ TRAIL_MAX, avant un mur ou un bord de la surface.
func _trail_end() -> float:
	var x: float = global_position.x
	var step: float = 8.0
	var travelled: float = 0.0
	while travelled < TRAIL_MAX:
		var nx: float = x + facing * step
		var foot := Vector2(nx + facing * SIZE.x / 2.0, global_position.y)
		var wall := PhysicsRayQueryParameters2D.create(Vector2(x, global_position.y - 10.0), Vector2(nx + facing * SIZE.x / 2.0, global_position.y - 10.0), Combat.WORLD_MASK)
		if not get_world_2d().direct_space_state.intersect_ray(wall).is_empty():
			break
		if absf(surface_below(foot) - global_position.y) > 3.0:
			break
		x = nx
		travelled += step
	return x


## Portée de la lance : jusqu'au premier obstacle plein (un pilier couvre — une fois).
func _lance_reach() -> float:
	var from := global_position + Vector2(facing * SIZE.x / 2.0, -(LANCE_HEIGHT.x + LANCE_HEIGHT.y) / 2.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(facing * LANCE_REACH, 0), Combat.WORLD_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	if hit.is_empty():
		return LANCE_REACH
	return absf(float(hit["position"].x) - from.x) + 6.0


func _on_active_start(spec: AttackSpec) -> void:
	if spec == leap:
		_leap_clock = 0.0
		collision_mask = 0  # trajectoire contrôlée ; reprise des collisions à la réception
	elif spec == lance:
		# La force d'impact s'exerce au bout de la lance : un bloc fragile cède (et a protégé).
		Combat.impact(self, lance_rect(), IMPACT_FORCE)


func step(delta: float) -> void:
	var was_charge: bool = phase == Phase.ACTIVE and current == trail
	super(delta)
	if was_charge and phase == Phase.RECOVERY:
		# La traînée dépend du déplacement réellement effectué, après les collisions.
		velocity.x = 0.0
		_lay_trail()


func _active_process(delta: float) -> void:
	if current == leap:
		_leap_clock += delta
		var u: float = clampf(_leap_clock / LEAP_TIME, 0.0, 1.0)
		var p: Vector2 = _leap_from.lerp(_leap_to, u)
		p.y -= LEAP_APEX * 4.0 * u * (1.0 - u)
		velocity = Vector2.ZERO
		global_position = p
		if u >= 1.0:
			collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
			hit_heroes_in(splash_rect())
	elif current == trail:
		var nx: float = move_toward(global_position.x, _trail_to, TRAIL_SPEED * delta)
		var x0: float = global_position.x
		velocity.x = (nx - x0) / delta if delta > 0.0 else 0.0
		hit_heroes_in(Rect2(global_position.x - SIZE.x / 2.0 - 3.0, global_position.y - SIZE.y, SIZE.x + 6.0, SIZE.y))
		if absf(nx - _trail_to) < 0.5:
			phase_time = 0.0
	elif current == lance:
		hit_heroes_in(lance_rect())


func _on_attack_finished() -> void:
	var was_leap: bool = current == leap
	super()
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	# Phase 2 ou coop : second bond, seulement après la réception du premier (+ délai ≥ 0,3 s).
	if was_leap and (boss_phase == 2 or coop) and _extra_leaps == 0:
		_extra_leaps = 1
		_gap = maxf(GAP_FLOOR, 0.3)
	elif was_leap:
		_extra_leaps = 0


func _think(delta: float) -> void:
	# Série de bonds : le second bond part une fois le délai écoulé, s'il reste équitable ;
	# aucune autre attaque ne peut s'intercaler pendant ce délai.
	if _extra_leaps > 0 and target != null:
		_gap -= delta
		velocity.x = move_toward(velocity.x, 0.0, 700.0 * delta)
		if _gap > 0.0 or not is_on_floor():
			return
		_extra_leaps = -1
		if _leap_target() != null:
			start_attack(leap)
			return
		_extra_leaps = 0  # second bond refusé (non équitable) : la série suivante reste possible
		_gap = next_gap()
		return
	super(delta)


## Sol brûlant sur le trajet parcouru (temporaire, propriété générique du terrain).
## Équité : la braise s'arrête toujours à SAFE_SPAN d'un mur/bord dans le sens de la course (un
## héros acculé n'est jamais piégé dans le feu), et n'est pas posée si elle ne laisserait pas
## SAFE_SPAN de sol sûr autour de la cible.
func _lay_trail() -> void:
	var d: float = signf(global_position.x - _trail_from)
	var start: float = _trail_from - d * SIZE.x / 2.0
	var stop: float = global_position.x + d * SIZE.x / 2.0
	if absf(global_position.x - _trail_from) < TRAIL_MAX - 1.0:
		stop -= d * SAFE_SPAN  # course arrêtée par un mur ou un bord : coin laissé sûr
	var x0: float = minf(start, stop)
	var x1: float = maxf(start, stop)
	if x1 - x0 < 16.0:
		return
	var r := Rect2(x0, global_position.y - TRAIL_HEIGHT, x1 - x0, TRAIL_HEIGHT)
	if target != null and safe_span_around(Vector2(target.global_position.x, surface_below(target.global_position)), r) < SAFE_SPAN:
		return
	var hz := Hazard.new()
	hz.setup(r, true, Hazard.FIRE, TRAIL_LIFE if boss_phase == 1 else TRAIL_LIFE_P2, TRAIL_ARM)
	get_parent().add_child(hz)


func _on_staggered() -> void:
	super()
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	_extra_leaps = 0


func splash_rect() -> Rect2:
	return Rect2(_leap_to.x - SPLASH.x / 2.0, _leap_to.y - SPLASH.y, SPLASH.x, SPLASH.y)


func lance_rect() -> Rect2:
	var x: float = global_position.x + (SIZE.x / 2.0 if facing > 0 else -SIZE.x / 2.0 - _lance_len)
	return Rect2(x, global_position.y - LANCE_HEIGHT.y, _lance_len, LANCE_HEIGHT.y - LANCE_HEIGHT.x)


func telegraph_rects() -> Array[Rect2]:
	if current == lance:
		return [lance_rect()]
	if current == trail:
		var x0: float = minf(_trail_from, _trail_to) - SIZE.x / 2.0
		var x1: float = maxf(_trail_from, _trail_to) + SIZE.x / 2.0
		return [Rect2(x0, global_position.y - SIZE.y, x1 - x0, SIZE.y)]
	if current == leap and phase == Phase.WINDUP:
		return []
	return []


func get_threats() -> Array[Dictionary]:
	var out := super()
	if current == leap and (phase == Phase.WINDUP or phase == Phase.ACTIVE):
		var ttk: float = (phase_time + LEAP_TIME) if phase == Phase.WINDUP else maxf(LEAP_TIME - _leap_clock, 0.0)
		out.append({"rect": Rect2(_leap_to.x - LEAP_MARK.x / 2.0, _leap_to.y - LEAP_MARK.y, LEAP_MARK.x, LEAP_MARK.y),
			"time_to_hit": ttk, "kind": &"slam", "source": _leap_from, "velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()})
	return out


func _draw_telegraphs() -> void:
	super()
	if current == leap and (phase == Phase.WINDUP or phase == Phase.ACTIVE):
		var p: float = windup_progress() if phase == Phase.WINDUP else 1.0
		var l := to_local(_leap_to)
		draw_rect(Rect2(l.x - SPLASH.x / 2.0, l.y - 3.0, SPLASH.x, 3.0), Color(GameSettings.warn_color(), 0.35 + 0.6 * p))
		draw_rect(Rect2(l.x - SPLASH.x / 2.0, l.y - SPLASH.y, SPLASH.x, SPLASH.y), Color(GameSettings.warn_color(), 0.08 + 0.15 * p))
		if GameSettings.colorblind_on():
			_draw_hatching(Rect2(l.x - SPLASH.x / 2.0, l.y - SPLASH.y, SPLASH.x, SPLASH.y))
		draw_arc(Vector2(l.x, l.y - 2.0), 16.0 - 9.0 * p, PI, TAU, 12, GameSettings.warn_color(), 1.0)


func _draw() -> void:
	super()
	if phase == Phase.DEAD:
		return
	# Lance (placeholder) : ramenée en arrière pendant la préparation de l'estoc.
	var back: float = -8.0 if (current == lance and phase == Phase.WINDUP) else 0.0
	var y: float = -(LANCE_HEIGHT.x + LANCE_HEIGHT.y) / 2.0
	draw_line(Vector2(facing * (back - 4.0), y), Vector2(facing * (SIZE.x / 2.0 + 14.0 + back), y), Color(0.9, 0.8, 0.6), 2.0)
	draw_colored_polygon(PackedVector2Array([Vector2(facing * (SIZE.x / 2.0 + 14.0 + back), y - 3.0), Vector2(facing * (SIZE.x / 2.0 + 20.0 + back), y), Vector2(facing * (SIZE.x / 2.0 + 14.0 + back), y + 3.0)]), Color(1.0, 0.6, 0.2))
	if current == leap and phase == Phase.WINDUP:
		draw_rect(Rect2(-SIZE.x / 2.0, -6.0, SIZE.x, 3.0), Color(1, 0.6, 0.2, 0.8))  # accroupi, prêt à bondir


func net_state() -> Dictionary:
	var s := super()
	if current == leap:
		s["lf"] = _leap_from
		s["lt"] = _leap_to
	elif current == trail:
		s["tf"] = _trail_from
		s["tt"] = _trail_to
	elif current == lance:
		s["ll"] = _lance_len
	return s


func apply_net_state(s: Dictionary) -> void:
	_leap_from = s.get("lf", _leap_from)
	_leap_to = s.get("lt", _leap_to)
	_trail_from = s.get("tf", _trail_from)
	_trail_to = s.get("tt", _trail_to)
	_lance_len = s.get("ll", _lance_len)
	super(s)


## Largeur de la surface (sol ou plateforme) qui porte `land` (échantillonnage tous les 4 px).
func _surface_width(land: Vector2) -> float:
	var w: float = 0.0
	for side: float in [-1.0, 1.0]:
		var d: float = 4.0
		while d <= 160.0 and absf(surface_below(Vector2(land.x + side * d, land.y - 8.0)) - land.y) < 3.0:
			d += 4.0
		w += d - 4.0
	return w


func _enter_recovery() -> void:
	# Garantir la réception du bond si la phase de vol expire avant son dernier pas.
	if current == leap and collision_mask == 0:
		global_position = _leap_to
		collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
		hit_heroes_in(splash_rect())
	var final_speed: float = velocity.x
	super()
	if current == trail:
		# Le pas de déplacement de cette image vient après le changement de phase.
		velocity.x = final_speed


func _die() -> void:
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK  # vaincu en plein bond : ne traverse pas le sol
	super()
