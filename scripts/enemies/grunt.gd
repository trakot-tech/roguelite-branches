class_name Grunt
extends Enemy
## Ennemi de base (nom de travail, aucune faction en J1-b) : patrouille, repère le héros,
## s'approche et frappe devant lui après une préparation lisible. Punissable en récupération.
## J7 : combat collectif élémentaire (voir EnemyTactics) — tour de rôle, alerte, garde. Valeurs [T].

const DETECT_RANGE: float = 190.0
const ATTACK_RANGE: float = 30.0
const PATROL_RANGE: float = 50.0
const HIT_SIZE := Vector2(34, 22)
const ATTACK_COOLDOWN: float = 0.5
const ALERT_ICON_TIME: float = 0.7

var lunge := AttackSpec.make(&"grunt_strike", &"melee", 0.5, 0.12, 0.6, 12)

var _home_x: float = 0.0
var _patrol_dir: int = -1
var _rest: float = 0.0
## Tactique (hôte) : alerte reçue, garde levée, attente de son tour.
var alerted_until: float = -1.0
var guard_until: float = -1.0
var _guard_ready_at: float = 0.0
var _alert_icon_until: float = -1.0
var _waiting: bool = false
var _engaged: bool = false
var _last_alert_sent: float = -10.0
var _alert_hero: Hero
var _guarded: Grunt
## Chez l'invité : icônes reçues de l'hôte.
var _tactic_view: int = 0
## Brume des filets (MistDefs) : portée de détection réduite chez l'hôte ; 1.0 hors brume (valeur d'origine).
var detect_scale: float = 1.0


func _ready() -> void:
	super()
	_home_x = global_position.x
	lunge.knockback = Vector2(160, -110)


func receive_alert(hero: Hero) -> void:
	if _clock >= alerted_until:
		Sfx.play(&"alert")  # une fois par alerte, pas à chaque coup reçu par un voisin
	alerted_until = _clock + EnemyTactics.ALERT_TIME
	_alert_icon_until = _clock + ALERT_ICON_TIME
	_alert_hero = hero


## Cible : FIGÉE pendant tout le coup (préparation, coup, récupération) — un coup annoncé à un héros
## ne se retourne pas contre l'autre ; sinon, le héros qui a donné l'alerte, puis le plus proche.
func _find_target() -> Hero:
	if (phase == Phase.WINDUP or phase == Phase.ACTIVE or phase == Phase.RECOVERY) and target != null \
			and is_instance_valid(target) and not target.is_dead():
		return target
	if _clock < alerted_until and _alert_hero != null and is_instance_valid(_alert_hero) and not _alert_hero.is_dead():
		return _alert_hero
	return super()


func is_guarding() -> bool:
	return _clock < guard_until


func _think(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	_waiting = false
	var alerted: bool = _clock < alerted_until
	var reach: float = DETECT_RANGE * detect_scale * (2.0 if alerted else 1.0)
	if target != null and absf(target.global_position.x - global_position.x) <= reach \
			and absf(target.global_position.y - global_position.y) <= 60.0:
		if not _engaged:
			_engaged = true
			_alert_icon_until = _clock + ALERT_ICON_TIME
			Sfx.play(&"alert")
			EnemyTactics.alert_allies(self, target)
		var dx: float = target.global_position.x - global_position.x
		# Garde : un allié affaibli tout proche est menacé -> s'interposer, garde levée.
		if _clock >= _guard_ready_at and not is_guarding():
			var weak := EnemyTactics.weak_ally_near(self, target)
			if weak != null:
				guard_until = _clock + EnemyTactics.GUARD_TIME
				_guard_ready_at = _clock + EnemyTactics.GUARD_COOLDOWN
				_guarded = weak
		if is_guarding():
			facing = 1 if dx >= 0.0 else -1
			# Se placer ENTRE le héros et l'allié affaibli (à 20 px de l'allié, côté héros).
			var stand: float = target.global_position.x - signf(dx) * (ATTACK_RANGE * 0.8)
			if _guarded != null and is_instance_valid(_guarded) and _guarded.is_alive():
				stand = _guarded.global_position.x + signf(target.global_position.x - _guarded.global_position.x) * 20.0
			velocity.x = move_toward(velocity.x, clampf((stand - global_position.x) * 4.0, -move_speed, move_speed), 600.0 * delta)
			return
		facing = 1 if dx >= 0.0 else -1
		if absf(dx) <= ATTACK_RANGE and _rest <= 0.0 and is_on_floor():
			if EnemyTactics.may_start_melee(self, target):
				velocity.x = 0.0
				start_attack(lunge)
				return
			_waiting = true
		# Attendre son tour hors de portée, de préférence du côté opposé à l'allié qui frappe (tenaille).
		if not EnemyTactics.may_start_melee(self, target) and absf(dx) <= EnemyTactics.WAIT_DISTANCE + 20.0:
			_waiting = true
			var side: float = _flank_side()
			var spot: float = target.global_position.x + side * EnemyTactics.WAIT_DISTANCE
			var want: float = clampf((spot - global_position.x) * 3.0, -move_speed, move_speed)
			if is_on_floor() and want != 0.0 and not _floor_ahead(1 if want > 0.0 else -1):
				want = 0.0
			velocity.x = move_toward(velocity.x, want, 600.0 * delta)
			return
		var desired: float = 0.0 if absf(dx) <= ATTACK_RANGE * 0.7 else facing * move_speed
		# Ne pas se jeter dans le vide en poursuivant : on garde le combat sur les corniches.
		if desired != 0.0 and is_on_floor() and not _floor_ahead(facing):
			desired = 0.0
		velocity.x = move_toward(velocity.x, desired, 600.0 * delta)
		return
	_engaged = false
	# Patrouille autour du point d'apparition.
	if absf(global_position.x - _home_x) > PATROL_RANGE:
		_patrol_dir = 1 if global_position.x < _home_x else -1
	if is_on_wall() or (is_on_floor() and not _floor_ahead(_patrol_dir)):
		_patrol_dir = -_patrol_dir
	facing = _patrol_dir
	velocity.x = move_toward(velocity.x, _patrol_dir * move_speed * 0.5, 400.0 * delta)


## Côté d'attente : à l'opposé du grunt qui prépare son coup (s'il y en a un), sinon de son côté.
func _flank_side() -> float:
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var g := node as Grunt
		if g != null and g != self and g.target == target and (g.phase == Phase.WINDUP or g.phase == Phase.ACTIVE):
			return -signf(g.global_position.x - target.global_position.x) if g.global_position.x != target.global_position.x else 1.0
	return signf(global_position.x - target.global_position.x) if global_position.x != target.global_position.x else 1.0


## Coup reçu : alerte des voisins ; garde levée = dégâts DE FACE réduits (lisible : bouclier).
func receive_hit(info: DamageInfo, source: Node) -> bool:
	if source is Node2D:
		var sx: float = (source as Node2D).global_position.x
		var from_front: bool = signf(sx - global_position.x) == float(facing)
		# Garde : le gardien lui-même (de face) ET l'allié qu'il couvre (coup venant de son côté).
		if (is_guarding() and from_front) or EnemyTactics.covered_by_guard(self, sx):
			if info.tag == SabreurKit.GUARD_BREAK:
				# Coup lourd du Sabreur : la garde (la sienne ou celle qui le couvre) tombe et ne réduit rien.
				EnemyTactics.break_guard(self)
			else:
				var reduced := info.copy()
				reduced.amount = maxi(1, int(round(info.amount * EnemyTactics.GUARD_DAMAGE_MULT)))
				info = reduced
	var applied: bool = super(info, source)
	# Alerte : par le héros qui frappe, même de loin (projectile du Mage : son auteur).
	var striker: Hero = source as Hero
	if striker == null and info.source_slot > 0:
		for node: Node in get_tree().get_nodes_in_group(&"heroes"):
			if (node as Hero).player_slot == info.source_slot:
				striker = node as Hero
	if applied and is_alive() and striker != null and _clock - _last_alert_sent >= 1.0:
		_last_alert_sent = _clock
		_alert_icon_until = _clock + ALERT_ICON_TIME
		EnemyTactics.alert_allies(self, striker)
	return applied


## Y a-t-il un appui juste devant (sol ou plateforme) ?
func _floor_ahead(dir: int) -> bool:
	var from := global_position + Vector2(dir * (body_size.x / 2.0 + 4.0), -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 16), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func telegraph_rects() -> Array[Rect2]:
	var x: float = global_position.x + (4.0 if facing > 0 else -4.0 - HIT_SIZE.x)
	return [Rect2(Vector2(x, global_position.y - HIT_SIZE.y), HIT_SIZE)]


func _active_process(_delta: float) -> void:
	hit_heroes_in(telegraph_rects()[0])


func net_type() -> StringName:
	return &"grunt"


func art_id() -> StringName:
	return &"grunt"


func attack_by_id(id: StringName) -> AttackSpec:
	return lunge if id == lunge.id else null


func _on_attack_finished() -> void:
	_rest = ATTACK_COOLDOWN


## Un étourdissement réarme aussi le délai avant la prochaine attaque (et rompt la garde).
func _on_staggered() -> void:
	_rest = ATTACK_COOLDOWN
	guard_until = -1.0


func tactic_bits() -> int:
	var b: int = 0
	b |= EnemyTactics.BIT_ALERT if _clock < _alert_icon_until else 0
	b |= EnemyTactics.BIT_GUARD if is_guarding() else 0
	b |= EnemyTactics.BIT_WAIT if _waiting else 0
	return b


func net_state() -> Dictionary:
	var s := super()
	s["tc"] = tactic_bits()
	return s


func apply_net_state(s: Dictionary) -> void:
	var was_applied: bool = _net_applied
	super(s)
	var bits: int = int(s.get("tc", 0))
	# Invité : même son d'alerte que chez l'hôte, au moment où le signal apparaît.
	if was_applied and (bits & EnemyTactics.BIT_ALERT) != 0 and (_tactic_view & EnemyTactics.BIT_ALERT) == 0:
		Sfx.play(&"alert")
	_tactic_view = bits


func _draw() -> void:
	super()
	var bits: int = tactic_bits() if process_mode != Node.PROCESS_MODE_DISABLED else _tactic_view
	var top: float = -body_size.y
	if bits & EnemyTactics.BIT_ALERT:
		# Signal d'alerte (bleu, distinct du « ! » jaune de préparation) : trois arcs.
		for i: int in 3:
			draw_arc(Vector2(0, top - 10.0), 4.0 + i * 3.0, -PI * 0.85, -PI * 0.15, 6, Color(0.45, 0.8, 1.0, 0.95 - i * 0.2), 2.0)
	if bits & EnemyTactics.BIT_GUARD:
		# Garde : bouclier devant (côté protégé), lisible sans texte.
		var sx: float = body_size.x / 2.0 + 1.0 if facing > 0 else -body_size.x / 2.0 - 6.0
		draw_rect(Rect2(sx, top + 2.0, 5.0, body_size.y - 4.0), Color(0.55, 0.75, 1.0, 0.85))
		draw_rect(Rect2(sx, top + 2.0, 5.0, body_size.y - 4.0), Color.WHITE, false, 1.0)
