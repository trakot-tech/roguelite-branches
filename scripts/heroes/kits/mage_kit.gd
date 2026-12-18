class_name MageKit
extends HeroKit
## Mage au grimoire [V] : projectile gratuit (tir maintenu), zone à recharge, esquive magique
## orientable (8 directions). Pas de mana [P]. Valeurs [T] (prototype J1-a).

const LINK_WINDOW: float = 0.45
const REPRISE_NOVA_RADIUS: float = 90.0
const REPRISE_NOVA_DAMAGE: int = 22
const REPRISE_ECHO_DELAY: float = 5.0 / 60.0
enum RepriseCast { NONE, GATHER, NOVA, COMBO_BOLT, HOLD_BOLT }
var _reprise_cast: int = RepriseCast.NONE
var _reprise_step: int = 0
var _reprise_window: float = 0.0
var _reprise_gather: float = 0.0
var _reprise_echo: Dictionary = {}

## [D] 11/12 Conseil · P04 B03 (essai, coupé par défaut) : C1 à C4 comptent les tirs vraiment partis après un
## nouvel appui (blocage 5 images et recharge inchangés). Le 4e tir (C4) garde 6 dégâts, rayon 5. Le combo casse
## après recharge + LINK_WINDOW sans tir, ou sur tir maintenu, esquive, coup reçu, lourde, tirs spéciaux.
static var pilot_p04: bool = false
## P04 B04 (essai, coupé par défaut, seulement avec pilot_p04) : T juste après CCC = F4, si une voie du Mage
## est active : le tir lourd du jeu (14), préparé en 12 images. Sans voie : tir lourd normal.
static var pilot_b04: bool = false
const P04_HEAVY_TIMING := preload("res://scripts/heroes/p04_heavy_timing.gd")
const PILOT_H3_WINDUP: float = 12.0 / 60.0
const PROJ_SPEED: float = 260.0
const PROJ_DAMAGE: int = 6
const PROJ_COOLDOWN: float = 0.2
const PROJ_LIFETIME: float = 1.0
const PROJ_LOCK: float = 0.08
const PROJ_MOVE_FACTOR: float = 0.85
const ZONE_OFFSET: float = 60.0
const WELL_LENS_OFFSET: float = 16.0
const ZONE_RADIUS: float = 36.0
## Force d'impact générique de la zone (blocs fragiles de résistance 1) [T].
const ZONE_IMPACT: int = 1
## Technique « Prison de givre » : durée du ralentissement [T].
const FROST_TIME: float = 3.0
const FROST_DAMAGE: int = 8
const ZONE_DAMAGE: int = 20
const ZONE_DELAY: float = 0.18
const ZONE_LOCK: float = 0.12
const ZONE_MOVE_FACTOR: float = 0.6
const FX_TIME: float = 0.12
const MAGIC_COLOR := Color(0.55, 0.85, 1.0)

## Tir lourd (V2.3, [T]) : part au relâchement ; chargé après CHARGE_TIME ; part seul à CHARGE_MAX. Le Mage reste mobile
## et peut sauter en chargeant. Il brise la garde, comme le coup lourd du Sabreur.
const HEAVY_WINDUP: float = 0.16
const CHARGE_TIME: float = 0.6
const CHARGE_MAX: float = 1.2
const CHARGE_MOVE_FACTOR: float = 0.65
const HEAVY_DAMAGE: int = 14
const CHARGED_DAMAGE: int = 32
const HEAVY_LOCK: float = 0.25
const HEAVY_RADIUS: float = 5.0
const CHARGED_RADIUS: float = 9.0
## Explosion plongeante : chute rapide, choc circulaire à l'arrivée.
const PLUNGE_SPEED: float = 380.0
const PLUNGE_DRIFT: float = 0.4
const PLUNGE_MAX: float = 2.0
const PLUNGE_RADIUS: float = 42.0
const PLUNGE_DAMAGE: int = 22
const PLUNGE_LOCK: float = 0.26
## Bouclier (V2.3, [T]) : de tous les côtés, le Mage reste mobile mais n'attaque pas ; il arrête un seul coup. Dans les premiers
## Hero.PARRY_PERFECT s : tir ennemi renvoyé, et le prochain tir est un tir chargé immédiat.
const SHIELD_TIME: float = 0.45
const SHIELD_MOVE_FACTOR: float = 0.7
const SHIELD_RADIUS: float = 22.0
const DEFLECT_DAMAGE: int = 18
## Éclats (technique rapide) : trois traits en éventail dans la direction visée.
const SHARD_COUNT: int = 3
const SHARD_SPREAD: float = 0.2
const SHARD_DAMAGE: int = 9
const SHARD_LOCK: float = 0.15
## Pluie d'étoiles (ultime) : explosions annoncées devant le Mage (ou sur sa cible), l'une après l'autre.
const STAR_OFFSETS: Array[float] = [-30.0, 0.0, 30.0, -15.0, 15.0, 0.0]
const STAR_FIRST: float = 0.25
const STAR_GAP: float = 0.15
const STAR_DAMAGE: int = 14
const STAR_REACH: float = 90.0
const STAR_LOCK: float = 0.3
const STAR_IFRAMES: float = 0.4
const BEAM_ID: StringName = &"rayon_bref_oriente"
const ATTACK_POSES: Array[StringName] = [
	&"shot_up", &"shot_down", &"shot_dash_exit", &"beam_cast", &"beam_up", &"beam_down", &"zone_cast",
	&"mage_cast_open", &"mage_cast_out", &"mage_cast_brace", &"mage_cast_recoil",
]
const AIM_POSE_THRESHOLD: float = 0.35
const BEAM_DAMAGE: int = 84
const BEAM_REACH: float = 132.0
const BEAM_WIDTH: float = 16.0
const BEAM_TIME: float = 0.20
const BEAM_LOCK: float = 0.35
## Visée automatique (V2.3, [T]) : portée, avantage de la cible déjà visée, poids de la hauteur, recul toléré.
const AUTO_RANGE: float = 240.0
const AUTO_STICKY: float = 50.0
const AUTO_HEIGHT_WEIGHT: float = 0.5
const AUTO_MAX_ANGLE: float = 1.2
const MUZZLE := Vector2(10, -17)
## Cible automatique précédente (stabilité) ; hôte et solo seulement.
var _target_id: int = 0

## Zones télégraphiées en attente : {"pos": Vector2 (global), "t": float}.
var _pending: Array[Dictionary] = []
var _fx: Array[Dictionary] = []


var _trait_window: float = 0.0
var _linked_heavy: bool = false
var _return_window: float = 0.0
var _dash_exit_window: float = 0.0
var _exit_direction: Vector2 = Vector2.ZERO
var _perfect_dodge_window: float = 0.0
## Essai P04 : rang du dernier tir du combo (0 = aucun), nouvel appui depuis ce tir, temps écoulé depuis ce tir.
var _pilot_combo: int = 0
var _pilot_new_press: bool = false
var _pilot_since_shot: float = 0.0
var _pilot_f4: bool = false
var _pilot_h3: bool = false
var _pilot_shot_frame: int = -1
## Sonde de recette : un appel par vrai pas de charge, juste avant le tir.
var test_charge_sample: Callable
## Vrai quand le retour ouvert vient d'un tir lourd lié (C→T) : un T de plus y devient H3 (essai P04).
var _return_from_heavy: bool = false
## Voie du Mage reçue de l'hôte (chez l'invité, dont le héros n'a pas de résumé de progression).
var _remote_path: StringName = &""
var _net_hero: Hero


func clear_links(_hero: Hero = null) -> void:
	set_locked_pose(&"")
	_trait_window = 0.0
	_linked_heavy = false
	_return_window = 0.0
	_dash_exit_window = 0.0
	_exit_direction = Vector2.ZERO
	_perfect_dodge_window = 0.0
	_pilot_combo = 0
	_pilot_new_press = false
	_pilot_f4 = false
	_pilot_h3 = false
	_reprise_cast = RepriseCast.NONE
	_reprise_step = 0
	_reprise_window = 0.0
	_reprise_gather = 0.0
	_reprise_echo = {}
	# _return_from_heavy n'est pas remis ici : cancel_act() appelle clear_links() juste après que le tir lourd l'a posé.


func on_perfect_dodge(_hero: Hero) -> void:
	_perfect_dodge_window = LINK_WINDOW


func open_dash_exit() -> void:
	_dash_exit_window = LINK_WINDOW


func tick_links(hero: Hero, delta: float) -> void:
	_perfect_dodge_window = maxf(0.0, _perfect_dodge_window - delta)
	_trait_window = maxf(0.0, _trait_window - delta)
	_return_window = maxf(0.0, _return_window - delta)
	_dash_exit_window = maxf(0.0, _dash_exit_window - delta)
	_pilot_since_shot += delta
	_reprise_window = maxf(0.0, _reprise_window - delta)
	_reprise_gather = maxf(0.0, _reprise_gather - delta)
	if _reprise_window <= 0.0:
		_reprise_step = 0
	if not pilot_p04 and hero.state == Hero.State.LOCKED and hero.act == Hero.Act.NONE:
		# La planche entière alterne projection (jambe arrière tendue), reprise d'appui
		# (bassin redressé), puis fermeture. Aucun décalage d'entrée ou du projectile.
		var facing_pose: int = locked_pose_facing(hero.facing)
		if locked_pose == &"mage_cast_recoil":
			if (not _reprise_echo.is_empty() and float(_reprise_echo["t"]) <= 3.0 / 60.0) \
					or (_reprise_echo.is_empty() and hero._lock_time <= 3.0 / 60.0):
				set_locked_pose(&"mage_cast_brace", facing_pose)
		elif locked_pose == &"mage_cast_out" and hero._lock_time <= 3.0 / 60.0:
			set_locked_pose(&"mage_cast_brace", facing_pose)
		elif locked_pose == &"mage_cast_brace" and _reprise_echo.is_empty() and hero._lock_time <= 1.0 / 60.0:
			set_locked_pose(&"mage_cast_open", facing_pose)
	if not _reprise_echo.is_empty():
		_reprise_echo["t"] = float(_reprise_echo["t"]) - delta
		if hero.state != Hero.State.LOCKED or hero.act != Hero.Act.NONE:
			_reprise_echo = {}
		elif float(_reprise_echo["t"]) <= 0.00001:
			var dir: Vector2 = _reprise_echo["direction"]
			var echo_juice: StringName = _reprise_echo.get("juice", &"")
			_reprise_echo = {}
			if absf(dir.y) <= AIM_POSE_THRESHOLD:
				set_locked_pose(&"mage_cast_recoil", hero.facing)
			_fire_reprise_bolt(hero, dir, true, echo_juice)
	if hero.intent.attack_pressed and _pilot_shot_frame != Engine.get_physics_frames():
		_pilot_new_press = true  # l'appui qui vient de faire partir un tir n'est pas compté deux fois
	if _dash_exit_window <= 0.0:
		_exit_direction = Vector2.ZERO
	elif hero.intent.attack_pressed:
		_exit_direction = _manual_direction(hero)
		if _exit_direction == Vector2.ZERO:
			var move: float = hero.intent.move
			_exit_direction = Vector2(signf(move) if absf(move) > 0.2 else float(hero.facing), 0.0)


func link_state() -> Dictionary:
	var links := {"trait": _trait_window, "linked": _linked_heavy, "return": _return_window,
		"exit": _dash_exit_window, "exit_direction": _exit_direction}
	if _perfect_dodge_window > 0.0:
		links["perfect_dodge"] = _perfect_dodge_window
	if _pilot_combo > 0 or _pilot_new_press or _pilot_f4 or _pilot_h3:
		# L'ancien lecteur attend dans pc[3] l'indicateur commun F4/H3.
		links["pc"] = [_pilot_combo, _pilot_new_press, _pilot_since_shot, _pilot_f4 or _pilot_h3]
	if _pilot_h3:
		links["ch3"] = true
	if _return_from_heavy and _return_window > 0.0:  # hors du retour, il ne sert à rien : ne pas l'envoyer
		links["rfh"] = true  # relecture GPT de Bobby (11/12) : sans lui, l'invité recalculait mal le H3
	if _reprise_cast != RepriseCast.NONE or _reprise_step > 0 or _reprise_gather > 0.0 or not _reprise_echo.is_empty():
		var echo: Array = []
		if not _reprise_echo.is_empty():
			var d: Vector2 = _reprise_echo["direction"]
			echo = [snappedf(d.x, 0.001), snappedf(d.y, 0.001), roundi(float(_reprise_echo["t"]) * 1000.0)]
		# Forme compacte (budget d'instantané < 6000 octets) : minuteurs en ms entières, écho [dx, dy, t_ms].
		links["rm"] = [_reprise_cast, _reprise_step, roundi(_reprise_window * 1000.0), roundi(_reprise_gather * 1000.0), echo]
	return _store_pose(links)


func restore_links(state: Dictionary) -> void:
	var trait_value: Variant = state.get("trait", 0.0)
	var linked: Variant = state.get("linked", false)
	var followup: Variant = state.get("return", 0.0)
	var exit_window: Variant = state.get("exit", 0.0)
	var exit_direction: Variant = state.get("exit_direction", Vector2.ZERO)
	var perfect_dodge: Variant = state.get("perfect_dodge", 0.0)
	_perfect_dodge_window = perfect_dodge if perfect_dodge is float else 0.0
	_trait_window = trait_value if trait_value is float else 0.0
	_linked_heavy = linked if linked is bool else false
	_return_window = followup if followup is float else 0.0
	_dash_exit_window = exit_window if exit_window is float else 0.0
	_exit_direction = exit_direction if exit_direction is Vector2 else Vector2.ZERO
	var pc: Variant = state.get("pc", [])
	var ok: bool = pc is Array and (pc as Array).size() == 4
	_pilot_combo = clampi(int(pc[0]), 0, 4) if ok and pc[0] is int else 0
	_pilot_new_press = ok and pc[1] == true
	_pilot_since_shot = float(pc[2]) if ok and pc[2] is float else 0.0
	# ch3 fait foi quand il existe ; les anciennes traces n'avaient que le bit
	# commun, avec le lien C→T actif pour F4 et absent pour H3.
	var legacy_finisher: bool = ok and pc[3] == true
	_pilot_h3 = state.get("ch3", legacy_finisher and not _linked_heavy) == true
	_pilot_f4 = legacy_finisher and _linked_heavy and not _pilot_h3
	_return_from_heavy = state.get("rfh", false) == true
	var reprise: Variant = state.get("rm", [])
	_reprise_cast = RepriseCast.NONE
	_reprise_step = 0
	_reprise_window = 0.0
	_reprise_gather = 0.0
	_reprise_echo = {}
	if reprise is Array and reprise.size() == 5:
		_reprise_cast = clampi(int(reprise[0]), RepriseCast.NONE, RepriseCast.HOLD_BOLT)
		_reprise_step = clampi(int(reprise[1]), 0, 3)
		_reprise_window = clampf(float(reprise[2]) / (1000.0 if reprise[2] is int else 1.0), 0.0, 1.0)
		_reprise_gather = clampf(float(reprise[3]) / (1000.0 if reprise[3] is int else 1.0), 0.0, 1.0)
		if reprise[4] is Array and (reprise[4] as Array).size() == 3:
			var e: Array = reprise[4]
			_reprise_echo = {"direction": Vector2(float(e[0]), float(e[1])).normalized(),
				"t": clampf(float(e[2]) / 1000.0, 0.0, REPRISE_ECHO_DELAY)}
		elif reprise[4] is Dictionary and reprise[4].get("direction") is Vector2:
			_reprise_echo = {"direction": (reprise[4]["direction"] as Vector2).normalized(),
				"t": clampf(float(reprise[4].get("t", 0.0)), 0.0, REPRISE_ECHO_DELAY)}
	_restore_pose(state, ATTACK_POSES)


func uses_aim() -> bool:
	return true


func _manual_direction(hero: Hero) -> Vector2:
	var manual: Vector2 = hero.intent.shoot_dir()
	if manual != Vector2.ZERO:
		return manual
	if absf(hero.intent.aim.y) > 0.5:
		var move: float = hero.intent.move
		var horizontal: float = signf(move) if absf(move) > 0.2 else float(hero.facing)
		return Vector2(horizontal, signf(hero.intent.aim.y)).normalized()
	return Vector2.ZERO


## Visée hybride : second stick, haut / bas, puis cible automatique ou tir de face.
func aim_direction(hero: Hero) -> Vector2:
	var manual: Vector2 = _manual_direction(hero)
	if manual != Vector2.ZERO:
		_target_id = 0
		return manual
	var foe: Enemy = auto_target(hero)
	_target_id = 0 if foe == null else foe.get_instance_id()
	if foe == null:
		return Vector2(hero.facing, 0)
	return (_aim_point(foe) - _muzzle(hero)).normalized()


## Ennemi le mieux placé DEVANT le héros, visible et à portée. Jamais un combattant neutre : viser à la place du joueur
## choisirait son camp.
func auto_target(hero: Hero) -> Enemy:
	var best: Enemy = null
	var best_score: float = INF
	for node: Node in hero.get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e == null or not e.is_alive() or e.get_world_2d() != hero.get_world_2d():
			continue
		if e is FactionUnit and not (e as FactionUnit).accepts_indirect_damage():
			continue
		var to: Vector2 = _aim_point(e) - _muzzle(hero)
		if to.length() > AUTO_RANGE or to.length() < 1.0 or absf(to.angle_to(Vector2(hero.facing, 0))) > AUTO_MAX_ANGLE:
			continue
		var score: float = to.length() + absf(to.y) * AUTO_HEIGHT_WEIGHT
		if e.get_instance_id() == _target_id:
			score -= AUTO_STICKY
		if score < best_score and _clear_shot(hero, e):
			best_score = score
			best = e
	return best


static func _muzzle(hero: Hero) -> Vector2:
	return hero.global_position + Vector2(hero.facing * MUZZLE.x, MUZZLE.y)


static func _aim_point(e: Enemy) -> Vector2:
	return e.global_position - Vector2(0, e.body_size.y / 2.0)


static func _clear_shot(hero: Hero, e: Enemy) -> bool:
	var query := PhysicsRayQueryParameters2D.create(_muzzle(hero), _aim_point(e), Combat.WORLD_MASK)
	return hero.get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## En prédiction, la visée manuelle suffit pour l'affichage. L'hôte confirme la visée automatique.
func _cast_direction(hero: Hero, visual_only: bool) -> Vector2:
	if not visual_only:
		return aim_direction(hero)
	var manual: Vector2 = _manual_direction(hero)
	return Vector2(hero.facing, 0.0) if manual == Vector2.ZERO else manual


func _shot_pose(direction: Vector2) -> StringName:
	if direction.y < -AIM_POSE_THRESHOLD:
		return &"shot_up"
	if direction.y > AIM_POSE_THRESHOLD:
		return &"shot_down"
	return &""


func _beam_pose(direction: Vector2) -> StringName:
	if direction.y < -AIM_POSE_THRESHOLD:
		return &"beam_up"
	if direction.y > AIM_POSE_THRESHOLD:
		return &"beam_down"
	return &"beam_cast"


func allows_hold_fire() -> bool:
	return true


func primary(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		var fired: bool = _riposte(hero)
		if fired and not hero.predicting and not hero.replaying:
			Sfx.play(&"swing", 1.15)
		return fired
	if hero.primary_cd.remaining > 0.0:
		return false
	var empowered: bool = _perfect_dodge_window > 0.0
	_perfect_dodge_window = 0.0
	var exit_direction: Vector2 = _exit_direction
	var dash_exit: bool = exit_direction != Vector2.ZERO and _dash_exit_window > 0.0
	var linked_return: bool = _return_window > 0.0
	_return_window = 0.0
	if dash_exit:
		_dash_exit_window = 0.0
		_exit_direction = Vector2.ZERO
		if absf(exit_direction.x) > 0.1:
			hero.facing = int(signf(exit_direction.x))
	_trait_window = PROJ_LOCK + LINK_WINDOW
	var c4: bool = _pilot_step(hero, empowered or dash_exit or linked_return)
	var visual_only: bool = not _reprise_authority(hero)
	var dir: Vector2 = exit_direction if dash_exit else _cast_direction(hero, visual_only)
	if not pilot_p04 and not empowered and not dash_exit and not linked_return:
		var fresh: bool = _pilot_new_press or hero.intent.attack_pressed
		_pilot_new_press = false
		_pilot_shot_frame = Engine.get_physics_frames()
		_reprise_gather = 0.0
		_reprise_step = _reprise_step + 1 if fresh else 0
		var double: bool = fresh and _reprise_step >= 3
		_reprise_window = PROJ_COOLDOWN + LINK_WINDOW if fresh else 0.0
		var cast_pose: StringName = _shot_pose(dir)
		if cast_pose == &"":
			cast_pose = &"mage_cast_recoil" if double or _reprise_step == 2 else &"mage_cast_out"
		var c4_pair: bool = _reprise_step >= 4
		if _reprise_step >= 4:
			_reprise_step = 0
		_fire_reprise_bolt(hero, dir, false, &"mage_c4a" if c4_pair else &"")
		hero.primary_cd.start(PROJ_COOLDOWN)
		hero.lock(maxf(PROJ_LOCK, 9.0 / 60.0) if double else PROJ_LOCK, PROJ_MOVE_FACTOR, cast_pose)
		if double:
			_reprise_echo = {"t": REPRISE_ECHO_DELAY, "direction": dir, "juice": &"mage_c4b" if c4_pair else &"mage_c3b"}
		return true
	if not pilot_p04:
		_reprise_step = 0
		_reprise_window = 0.0
		_reprise_gather = 0.0
		_reprise_echo = {}
	if not visual_only and empowered:
		_emit_heavy_bolt(hero, dir, false)
	elif not visual_only:
		var projectile := Projectile.new()
		if dash_exit or linked_return or c4:
			projectile.radius = HEAVY_RADIUS
		var speed: float = PROJ_SPEED + 12.0 * hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
		var lifetime: float = PROJ_LIFETIME * PROJ_SPEED / speed
		projectile.mastery_owner = hero
		projectile.pierce = int(hero.stats[&"pierce"])
		projectile.setup(dir * speed, DamageInfo.from_player(hero.player_slot, PROJ_DAMAGE, &"mage_bolt"), lifetime, MAGIC_COLOR)
		hero.get_parent().add_child(projectile)
		projectile.global_position = _muzzle(hero)
		Sfx.play(&"swing", 1.15)
	hero.primary_cd.start(PROJ_COOLDOWN)
	hero.lock(PROJ_LOCK, PROJ_MOVE_FACTOR, &"shot_dash_exit" if dash_exit else _shot_pose(dir))
	return true


func _reprise_authority(hero: Hero) -> bool:
	return not hero.predicting and not hero.predicted and not hero.replaying and hero.multiplayer.is_server()


func _fire_reprise_bolt(hero: Hero, direction: Vector2, echo: bool, juice: StringName = &"") -> void:
	if not _reprise_authority(hero):
		return
	var bolt := Projectile.new()
	var speed: float = PROJ_SPEED + 12.0 * hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
	bolt.mastery_owner = hero
	bolt.pierce = int(hero.stats[&"pierce"])
	var bolt_info := DamageInfo.from_player(hero.player_slot, PROJ_DAMAGE, &"mage_bolt")
	bolt_info.juice = juice
	bolt.setup(direction * speed, bolt_info,
		PROJ_LIFETIME * PROJ_SPEED / speed, MAGIC_COLOR)
	hero.get_parent().add_child(bolt)
	bolt.global_position = _muzzle(hero)
	bolt.flight_resolved.connect(_show_bolt_impact.bind(bolt, false), CONNECT_ONE_SHOT)
	Sfx.play(&"swing", 1.35 if echo else 1.15)


func _show_bolt_impact(hit: bool, bolt: Projectile, charged: bool) -> void:
	if not hit or not is_instance_valid(bolt) or GameSettings.effects_scale() <= 0.0:
		return
	_fx.append({"pos": bolt.global_position, "m": 2 if charged else 1, "t": 0.18})


func tech(hero: Hero) -> bool:
	var aimed: Vector2 = _manual_direction(hero)
	if absf(aimed.x) > 0.1:
		hero.facing = 1 if aimed.x > 0.0 else -1
	hero.lock(SHARD_LOCK, PROJ_MOVE_FACTOR)
	if hero.predicting:
		return true
	var dir: Vector2 = aim_direction(hero)
	for k: int in SHARD_COUNT:
		var shard := Projectile.new()
		shard.mastery_owner = hero
		var angle: float = SHARD_SPREAD * (k - (SHARD_COUNT - 1) / 2.0)
		shard.setup(dir.rotated(angle) * PROJ_SPEED, DamageInfo.from_player(hero.player_slot, SHARD_DAMAGE, &"mage_shard"), PROJ_LIFETIME, MAGIC_COLOR)
		hero.get_parent().add_child(shard)
		shard.global_position = _muzzle(hero)
	return true


func default_ultimate_id() -> StringName:
	return &"pluie_d_etoiles"


func supports_ultimate(id: StringName) -> bool:
	return id == BEAM_ID or super.supports_ultimate(id)


func launch_ultimate(hero: Hero, id: StringName) -> bool:
	if id != BEAM_ID:
		return super.launch_ultimate(hero, id)
	var visual_only: bool = hero.predicting or hero.predicted or hero.replaying or not hero.multiplayer.is_server()
	var direction: Vector2 = _cast_direction(hero, visual_only)
	if direction.is_zero_approx():
		direction = Vector2(hero.facing, 0.0)
	var pose_facing: int = int(signf(direction.x)) if absf(direction.x) > 0.1 else 0
	hero.lock(BEAM_LOCK, 0.0, _beam_pose(direction), pose_facing)
	if visual_only:
		return true
	var origin := hero.global_position + Vector2(0.0, MUZZLE.y)
	var angle := direction.angle()
	var space := hero.get_world_2d().direct_space_state
	var shape := RectangleShape2D.new()
	shape.size = Vector2(1.0, BEAM_WIDTH)
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(angle, origin)
	query.collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	if not space.intersect_shape(query, 1).is_empty():
		return true  # Le départ du rayon touche déjà le décor.
	query.motion = direction * BEAM_REACH
	var travel := space.cast_motion(query)
	var reach: float = BEAM_REACH * travel[0]
	if reach <= 0.0:
		return true

	shape.size = Vector2(reach, BEAM_WIDTH)
	var info := DamageInfo.from_player(hero.player_slot, BEAM_DAMAGE, &"mage_beam")
	Combat.hit_shape(hero, shape, Transform2D(angle, origin + direction * reach / 2.0), info, Combat.ENEMY_MASK)
	_fx.append({"pos": origin, "r": 0.0, "beam_end": origin + direction * reach, "t": BEAM_TIME})
	return true


func ultimate(hero: Hero) -> bool:
	hero.lock(STAR_LOCK, 0.0)
	if hero.predicting:
		return true
	hero.health.grant_invulnerability(STAR_IFRAMES)
	var foe: Enemy = auto_target(hero) if hero.intent.shoot_dir() == Vector2.ZERO else null
	var center: Vector2 = _aim_point(foe) if foe != null else _muzzle(hero) + aim_direction(hero) * STAR_REACH
	for k: int in STAR_OFFSETS.size():
		_pending.append({"pos": center + Vector2(STAR_OFFSETS[k], 0), "t": STAR_FIRST + STAR_GAP * k,
			"damage": STAR_DAMAGE, "ability": &"mage_star"})
	return true


func guard(hero: Hero) -> bool:
	hero.begin_act(Hero.Act.GUARD, SHIELD_MOVE_FACTOR)
	return true


func guards_all_sides() -> bool:
	return true


func deflect(hero: Hero, shot: EnemyProjectile) -> void:
	if shot.velocity.length() < 1.0:
		return
	var back := Projectile.new()
	back.mastery_owner = hero
	var info := DamageInfo.from_player(hero.player_slot, DEFLECT_DAMAGE, &"mage_deflect")
	back.setup(-shot.velocity.normalized() * PROJ_SPEED, info, PROJ_LIFETIME, MAGIC_COLOR)
	back.radius = HEAVY_RADIUS
	hero.get_parent().add_child.call_deferred(back)
	back.position = hero.position + Vector2(0, MUZZLE.y)


func parry_fx(perfect: bool) -> void:
	_fx.append({"shield": perfect, "t": FX_TIME * (2.0 if perfect else 1.0), "pos": Vector2.ZERO})


func heavy(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	# Combos du 17/12 (CB-20261217-02, GPT de Bobby) : au sol comme en l'air, Triangle bref seul ne fait rien,
	# Triangle tenu = tir chargé, Triangle après les tirs = nova ou projectile lourd. Plus d'ancien plongeon.
	if not pilot_p04:
		var kind: int = RepriseCast.HOLD_BOLT
		if _reprise_gather > 0.0:
			kind = RepriseCast.NOVA
		elif _reprise_window > 0.0 and _reprise_step == 1:
			kind = RepriseCast.GATHER
		elif _reprise_window > 0.0 and _reprise_step == 3:
			kind = RepriseCast.COMBO_BOLT
		clear_links()
		hero.begin_act(Hero.Act.CHARGE, CHARGE_MOVE_FACTOR)
		_reprise_cast = kind
		set_locked_pose(&"zone_cast" if kind in [RepriseCast.GATHER, RepriseCast.NOVA] else _beam_pose(_cast_direction(hero, true)), hero.facing)
		return true
	var linked: bool = _trait_window > 0.0
	var f4: bool = pilot_p04 and pilot_b04 and linked and _pilot_combo == 3 and active_path(hero) != &""
	# Essai P04 · H3 : T pendant le retour ouvert par un C→T lié = tir lourd du jeu (14) préparé en 12 images.
	var h3: bool = pilot_p04 and not linked and _return_window > 0.0 and _return_from_heavy
	clear_links()
	if hero.is_on_floor():
		hero.begin_act(Hero.Act.CHARGE, CHARGE_MOVE_FACTOR)
		_linked_heavy = linked
		_pilot_f4 = f4
		_pilot_h3 = h3
	else:
		hero.begin_act(Hero.Act.PLUNGE, PLUNGE_DRIFT)
	return true


func tick_act(hero: Hero, delta: float) -> void:
	var before: float = hero.act_time
	hero.act_time += delta
	if _reprise_cast != RepriseCast.NONE and hero.act == Hero.Act.CHARGE:
		_tick_reprise_cast(hero, before)
		return
	if hero.act == Hero.Act.GUARD:
		if hero.act_time >= SHIELD_TIME * (1.0 + float(hero.stats[&"shield_time"])):
			hero.cancel_act()
	elif hero.act == Hero.Act.CHARGE:
		var aimed: Vector2 = _manual_direction(hero)
		if absf(aimed.x) > 0.1:
			hero.facing = 1 if aimed.x > 0.0 else -1
		if before < CHARGE_TIME and hero.act_time >= CHARGE_TIME and not hero.replaying:
			Sfx.play(&"charged")
		var windup: float = PILOT_H3_WINDUP if _pilot_h3 else HEAVY_WINDUP
		var ready: bool = hero.act_time >= windup
		if pilot_p04 and pilot_b04:
			var frames := P04_HEAVY_TIMING.FOLLOWUP_FRAMES if _pilot_h3 else P04_HEAVY_TIMING.WINDUP_FRAMES
			windup = float(frames) / P04_HEAVY_TIMING.TICKS_PER_SECOND
			ready = P04_HEAVY_TIMING.elapsed_frames(hero.act_time) >= frames
		var fires: bool = hero.act_time >= CHARGE_MAX or (ready and not hero.intent.heavy_held)
		if test_charge_sample.is_valid():
			test_charge_sample.call(hero.act_time, windup, hero.intent.heavy_held, _pilot_f4 or _pilot_h3, fires)
		if fires:
			_heavy_shot(hero, hero.act_time >= CHARGE_TIME)
	elif hero.act == Hero.Act.PLUNGE:
		if hero.is_on_floor():
			_plunge_blast(hero)
		elif hero.act_time >= PLUNGE_MAX:
			hero.cancel_act()
		else:
			hero.velocity.y = PLUNGE_SPEED
	else:
		hero.cancel_act()


func _tick_reprise_cast(hero: Hero, before: float) -> void:
	var aimed := _manual_direction(hero)
	if absf(aimed.x) > 0.1:
		hero.facing = 1 if aimed.x > 0.0 else -1
	match _reprise_cast:
		RepriseCast.GATHER:
			if hero.act_time + 0.00001 >= 10.0 / 60.0:
				hero.cancel_act()
				hero.lock(6.0 / 60.0, PROJ_MOVE_FACTOR, &"zone_cast")
				_reprise_gather = 0.70
				if not hero.replaying and GameSettings.effects_scale() > 0.0:
					_fx.append({"pos": hero.global_position, "nova": -1, "t": 0.24})
		RepriseCast.NOVA:
			if hero.act_time + 0.00001 >= 5.0 / 60.0:
				_reprise_nova(hero)
		RepriseCast.COMBO_BOLT:
			if hero.act_time + 0.00001 >= 14.0 / 60.0:
				_heavy_shot(hero, true)
		RepriseCast.HOLD_BOLT:
			var charged: bool = hero.act_time + 0.00001 >= CHARGE_TIME
			if not hero.intent.heavy_held:
				if charged:
					_heavy_shot(hero, true)
				else:
					hero.cancel_act()
			elif hero.act_time >= CHARGE_MAX:
				_heavy_shot(hero, true)
			elif charged and before < CHARGE_TIME - 0.00001 and _reprise_authority(hero):
				Sfx.play(&"charged")


func _reprise_nova(hero: Hero) -> void:
	var center := hero.global_position + Vector2(0, -14)
	hero.cancel_act()
	hero.lock(0.26, 0.0, &"zone_cast")
	if _reprise_authority(hero):
		var info := DamageInfo.from_player(hero.player_slot, REPRISE_NOVA_DAMAGE, &"mage_nova", Vector2(0, -50))
		var affected: Array = []
		var sample := func(target: Object, damage: DamageInfo) -> DamageInfo:
			if target is Enemy or target is TrainingDummy:
				affected.append([target, target.health.hp, target.global_position])
			return damage
		Combat.hit_circle(hero, center, REPRISE_NOVA_RADIUS, info, Combat.ENEMY_MASK,
			Hero.RunMastery.Track.PRIMARY, sample)
		if GameSettings.effects_scale() > 0.0:
			# Un signe par côté effectivement touché, le plus proche ; la recette ne modifie aucun dégât.
			var resonances: Dictionary = {}
			for entry: Array in affected:
				var target: Node2D = entry[0]
				var pos: Vector2 = entry[2]
				if not is_instance_valid(target) or target.health.hp >= int(entry[1]):
					continue
				var side: int = -1 if pos.x < center.x else 1
				if not resonances.has(side) or pos.distance_squared_to(center) < Vector2(resonances[side]).distance_squared_to(center):
					resonances[side] = pos
			for position: Vector2 in resonances.values():
				_fx.append({"pos": position + Vector2(0, -13), "m": 3, "t": 0.18})
		Sfx.play(&"break", 0.76)
	if not hero.replaying:
		hero.gesture.emit(&"heavy")
		if GameSettings.effects_scale() > 0.0:
			_fx.append({"pos": hero.global_position, "nova": 1, "t": 0.44})


## Après un bouclier parfait : tir chargé immédiat, une seule fois.
func _riposte(hero: Hero) -> bool:
	hero.riposte_time = 0.0
	clear_links()
	var aimed: Vector2 = _manual_direction(hero)
	if absf(aimed.x) > 0.1:
		hero.facing = 1 if aimed.x > 0.0 else -1
	_heavy_shot(hero, true)
	return true


func _heavy_shot(hero: Hero, charged: bool) -> void:
	var track_b4 := hero.act == Hero.Act.CHARGE and Hero.b4_heavy_enabled(HeroData.Kind.MAGE)
	var linked: bool = _linked_heavy
	var finish: bool = pilot_p04 and pilot_b04 and _pilot_f4 and not charged
	var recovery: float = P04_HEAVY_TIMING.recovery_seconds() if pilot_p04 and pilot_b04 and not _pilot_h3 and not charged else HEAVY_LOCK
	_pilot_f4 = false
	_pilot_combo = 0
	_return_from_heavy = linked
	hero.cancel_act()
	if linked:
		_return_window = recovery + LINK_WINDOW
	var visual_only: bool = not _reprise_authority(hero)
	var dir: Vector2 = _cast_direction(hero, visual_only)
	hero.lock(recovery, PROJ_MOVE_FACTOR, _beam_pose(dir) if finish or (charged and not pilot_p04) else _shot_pose(dir))
	hero.primary_cd.start(PROJ_COOLDOWN)
	if not hero.replaying:
		hero.gesture.emit(&"heavy")
		if finish and GameSettings.effects_scale() > 0.0:
			_fx.append({"shield": false, "t": FX_TIME})
	if visual_only:
		if track_b4:
			hero.b4_start_mage_bolt(null, PROJ_LIFETIME)
		return
	_emit_heavy_bolt(hero, dir, charged, finish, track_b4)


func _emit_heavy_bolt(hero: Hero, dir: Vector2, charged: bool, finish: bool = false, track_b4: bool = false) -> void:
	var info := DamageInfo.from_player(hero.player_slot, CHARGED_DAMAGE if charged else HEAVY_DAMAGE,
		&"mage_charged" if charged else &"mage_heavy", Vector2(signf(dir.x) * (160.0 if charged else 80.0), -30.0))
	info.tag = SabreurKit.GUARD_BREAK
	var bolt := Projectile.new()
	bolt.mastery_owner = hero
	bolt.pierce = int(hero.stats[&"pierce"])
	bolt.radius = CHARGED_RADIUS if charged else HEAVY_RADIUS
	bolt.setup(dir * PROJ_SPEED, info, PROJ_LIFETIME, MAGIC_COLOR)
	if track_b4:
		hero.b4_start_mage_bolt(bolt, PROJ_LIFETIME)
	hero.get_parent().add_child(bolt)
	bolt.global_position = _muzzle(hero)
	if charged and not pilot_p04:
		bolt.mage_bolt_facing = dir
		bolt.flight_resolved.connect(_show_bolt_impact.bind(bolt, true), CONNECT_ONE_SHOT)
	Sfx.play(&"break" if finish else &"swing", 0.8)


func _plunge_blast(hero: Hero) -> void:
	hero.cancel_act()
	hero.lock(PLUNGE_LOCK, 0.0)
	var at: Vector2 = hero.global_position + Vector2(0, -14)
	if not hero.replaying:
		hero.gesture.emit(&"heavy")
		_fx.append({"pos": at, "t": FX_TIME, "r": PLUNGE_RADIUS})
	if hero.predicting or hero.replaying:
		return
	var info := DamageInfo.from_player(hero.player_slot, PLUNGE_DAMAGE, &"mage_plunge", Vector2(hero.facing * 120.0, -80.0))
	info.tag = SabreurKit.GUARD_BREAK
	Combat.hit_circle(hero, at, PLUNGE_RADIUS, info, Combat.ENEMY_MASK, Hero.RunMastery.Track.PRIMARY)
	Sfx.play(&"swing", 0.75)


func zone(hero: Hero) -> bool:
	if not hero.predicting:
		var conduit: bool = hero.loadout.technique == TechniqueDefs.AMBER
		var offset: float = ZONE_OFFSET + (48.0 if conduit else 0.0)
		if hero.loadout.technique == &"" and hero.loadout.has(&"lentille_du_puits"):
			offset += WELL_LENS_OFFSET
		_pending.append({"pos": hero.global_position + Vector2(hero.facing * offset, -14), "t": ZONE_DELAY,
			"damage": 12 if conduit else ZONE_DAMAGE,
			"frost": hero.loadout.technique == &"prison_givre", "heavy": hero.loadout.has(&"fer_leste")})
	hero.lock(ZONE_LOCK, ZONE_MOVE_FACTOR)
	return true


func dodge_direction(hero: Hero) -> Vector2:
	var aim: Vector2 = hero.intent.aim
	if hero.is_on_floor() and aim.y > 0.0:
		aim.y = 0.0
	if aim.length() < 0.3:
		return Vector2(hero.facing, 0)
	return aim.normalized()


func tick(hero: Hero, delta: float) -> void:
	_net_hero = hero
	if hero.is_dead():
		_pending.clear()
	if _pending.is_empty() and _fx.is_empty():
		return
	for blast: Dictionary in _pending:
		blast["t"] = float(blast["t"]) - delta
		if float(blast["t"]) <= 0.0:
			if not hero.predicting:
				if bool(blast.get("frost", false)):
					# Technique « Prison de givre » : gèle au lieu d'exploser (8 dégâts, ralentit 3 s ; chefs 1,2 s).
					Combat.hit_circle(hero, blast["pos"], ZONE_RADIUS, DamageInfo.from_player(hero.player_slot, FROST_DAMAGE, &"mage_frost"), Combat.ENEMY_MASK, Hero.RunMastery.Track.ZONE)
					for e: Enemy in Combat.enemies_in_circle(hero, blast["pos"], ZONE_RADIUS):
						e.apply_status(&"givre", FROST_TIME, hero.player_slot)
						# Zone du Mage : pose aussi la marque (la synergie Mage -> Sabreur reste disponible).
						e.apply_status(&"marque", Synergies.MARK_TIME, hero.player_slot)
				else:
					Combat.hit_circle(hero, blast["pos"], ZONE_RADIUS, DamageInfo.from_player(hero.player_slot, int(blast["damage"]), blast.get("ability", &"mage_burst")), Combat.ENEMY_MASK, Hero.RunMastery.Track.ZONE)
					RelicEffects.heavy_stagger(hero, Combat.enemies_in_circle(hero, blast["pos"], ZONE_RADIUS))
				Combat.impact(hero, Rect2(blast["pos"] - Vector2(ZONE_RADIUS, ZONE_RADIUS), Vector2(ZONE_RADIUS, ZONE_RADIUS) * 2.0), ZONE_IMPACT + (1 if bool(blast.get("heavy", false)) else 0))
			_fx.append({"pos": blast["pos"], "t": FX_TIME})
	_pending = _pending.filter(func(b: Dictionary) -> bool: return float(b["t"]) > 0.0)
	for fx: Dictionary in _fx:
		fx["t"] = float(fx["t"]) - delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return float(fx["t"]) > 0.0)


var _b4_owner: WeakRef


func bind_b4_owner(hero: Hero) -> void:
	_b4_owner = weakref(hero)


func clear_pending() -> void:
	var owner: Hero = _b4_owner.get_ref() as Hero if _b4_owner != null else null
	if owner != null and owner.kit == self:
		owner.b4_clear_mage_bolt()
	_b4_owner = null
	clear_links()
	_target_id = 0
	_pending.clear()
	_fx.clear()


func draw(hero: Hero) -> void:
	var f: float = hero.facing
	if not hero.sprite_drawn:  # point de magie, pas de grimoire dessiné en repli
		hero.draw_circle(Vector2(f * 10, -16), 2.0, MAGIC_COLOR)
	if hero.riposte_time > 0.0:
		hero.draw_arc(Vector2(0, -38), 3.0, 0.0, TAU, 8, MAGIC_COLOR, 2.0)
	if hero.state == Hero.State.DODGE:  # téléportation : halo le long du trajet
		for k: int in 3:
			hero.draw_circle(Vector2(0, -15) - hero.velocity.normalized() * 12.0 * k, 9.0 - 2.5 * k, Color(MAGIC_COLOR, 0.5 - 0.13 * k))
	if hero.act == Hero.Act.GUARD:
		var sharp: bool = hero.act_time <= Hero.PARRY_PERFECT
		hero.draw_circle(Vector2(0, -15), SHIELD_RADIUS, Color(MAGIC_COLOR, 0.18))
		hero.draw_arc(Vector2(0, -15), SHIELD_RADIUS, 0.0, TAU, 28, Color.WHITE if sharp else MAGIC_COLOR, 3.0 if sharp else 1.0)
	elif hero.act == Hero.Act.CHARGE:
		var ratio: float = clampf(hero.act_time / CHARGE_TIME, 0.0, 1.0)
		if not pilot_p04:
			_draw_arcane_charge(hero, f, ratio)
		else:
			hero.draw_circle(Vector2(f * MUZZLE.x, MUZZLE.y), 2.0 + ratio * 6.0, Color(MAGIC_COLOR, 0.95 if ratio >= 1.0 else 0.6))
			if ratio >= 1.0:
				hero.draw_arc(Vector2(f * MUZZLE.x, MUZZLE.y), 11.0, 0.0, TAU, 16, Color.WHITE, 1.0)
	elif hero.act == Hero.Act.PLUNGE:
		hero.draw_line(Vector2(0, -6), Vector2(0, -40), Color(MAGIC_COLOR, 0.55), 3.0)
	for blast: Dictionary in _pending:
		hero.draw_arc(hero.to_local(blast["pos"]), ZONE_RADIUS, 0.0, TAU, 32, Color(MAGIC_COLOR, 0.8), 1.0)
	for fx: Dictionary in _fx:
		if fx.has("m"):
			_draw_bolt_impact(hero, fx)
			continue
		if fx.has("nova"):
			_draw_reprise_nova(hero, fx)
			continue
		if fx.has("shield"):
			hero.draw_arc(Vector2(0, -15), SHIELD_RADIUS + (8.0 if fx["shield"] else 3.0), 0.0, TAU, 28, Color(1, 1, 1, 0.9), 3.0)
			continue
		var beam_end: Variant = fx.get("beam_end", null)
		if beam_end is Vector2:
			var start := hero.to_local(fx["pos"])
			var end := hero.to_local(beam_end)
			var effects: float = GameSettings.effects_scale()
			if effects > 0.0:
				hero.draw_line(start, end, Color(MAGIC_COLOR, 0.65 * effects), BEAM_WIDTH * effects)
				hero.draw_line(start, end, Color.WHITE, 2.0)
		else:
			hero.draw_circle(hero.to_local(fx["pos"]), float(fx.get("r", ZONE_RADIUS)), Color(MAGIC_COLOR, 0.45))


func _draw_arcane_charge(hero: Hero, f: float, ratio: float) -> void:
	if hero.act_time < 0.10:
		return
	var effects: float = GameSettings.effects_scale()
	if effects <= 0.0:
		return
	var at := Vector2(f * MUZZLE.x, MUZZLE.y)
	var a: float = smoothstep(0.10, 0.82, ratio) * effects
	var gold := Color(1.0, 0.79, 0.44, a)
	var arcane := Color(0.60, 0.44, 1.0, a)
	for ring: int in 3:
		var points := PackedVector2Array()
		for j: int in range(24):
			var angle: float = float(j) * TAU / 24.0 + hero.act_time * (3.0 + ring)
			var pos := Vector2(cos(angle) * (8.0 + ring * 3.0), sin(angle) * (3.0 + ring))
			points.append(at + pos.rotated(f * (float(ring) - 1.0) * 0.82) * (0.50 + 0.50 * ratio))
		points.append(points[0])
		hero.draw_polyline(points, arcane if ring != 1 else gold, 1.0, false)
	for j: int in 8:
		var theta: float = float(j) * TAU / 8.0 + hero.act_time * 7.0
		var point := at + Vector2.from_angle(theta) * lerpf(19, 7, ratio) * Vector2(1.0, 0.62)
		hero.draw_rect(Rect2(point, Vector2(2, 1)), gold)
	hero.draw_circle(at, 2.0 + ratio * 3.5, Color(0.94, 0.96, 1.0, a))


func _draw_bolt_impact(hero: Hero, fx: Dictionary) -> void:
	var age: float = 1.0 - clampf(float(fx["t"]) / 0.18, 0.0, 1.0)
	var a: float = GameSettings.effects_scale() * (1.0 - age)
	if a <= 0.0:
		return
	var at: Vector2 = hero.to_local(fx["pos"])
	if int(fx["m"]) == 3:
		var r: float = lerpf(5.0, 17.0, age)
		hero.draw_arc(at, r, 0.10, TAU + 0.10, 20, Color(0.71, 0.46, 1.0, a * 0.8), 1.0)
		for j: int in 5:
			var dir := Vector2.from_angle(0.6 + j * 1.28)
			hero.draw_line(at + dir * 4.0, at + dir * r, Color(1.0, 0.78, 0.49, a * 0.86), 1.0)
		return
	var heavy: bool = int(fx["m"]) == 2
	var span: float = lerpf(2, 19 if heavy else 9, age)
	for i: int in (8 if heavy else 5):
		var d := Vector2.from_angle(float(i) * 2.39996)
		hero.draw_line(at + d * span * 0.58, at + d * span, Color(0.94, 0.77, 1.0, a), 1.0)
	hero.draw_arc(at, span, 0.3, 5.3, 16, Color(0.54, 0.82, 1.0, a), 1.0)


func _draw_reprise_nova(hero: Hero, fx: Dictionary) -> void:
	var effects := GameSettings.effects_scale()
	if effects <= 0.0:
		return
	var gather: bool = int(fx["nova"]) < 0
	var time: float = clampf(float(fx["t"]) / (0.24 if gather else 0.44), 0.0, 1.0)
	var age: float = 1.0 - time
	var radius: float = 26.0 if gather else lerpf(31.0, REPRISE_NOVA_RADIUS, 1.0 - pow(time, 3.0))
	var center: Vector2 = hero.to_local(fx["pos"]) + Vector2(0, -3)
	var violet := Color(0.68, 0.40, 0.95, effects * time)
	var brass := Color(1.0, 0.74, 0.44, effects * time)
	for i: int in range(8):
		var outer := PackedVector2Array()
		var inner := PackedVector2Array()
		for j: int in range(13):
			var u: float = float(j) / 12.0
			var angle: float = (float(i) + lerpf(0.065, 0.94, u)) * PI / 4.0
			var radial := Vector2(cos(angle), sin(angle) * 0.20)
			outer.append(center + radial * (radius + sin(u * TAU) * 1.5))
			inner.append(center + radial * (radius * 0.79))
			if j in [3, 6, 9]:
				hero.draw_line(inner[-1], inner[-1] + radial * (3.0 if j != 6 else 6.0), brass, 1.0)
		hero.draw_polyline(outer, violet, 2.0, false)
		hero.draw_polyline(inner, Color(brass, brass.a * 0.72), 1.0, false)
		hero.draw_line(inner[0], outer[0], brass, 1.0)
		hero.draw_line(inner[-1], outer[-1], brass, 1.0)
	if gather:
		return
	for k: int in 3:
		var theta: float = float(k) * TAU / 3.0 + age * 0.85 + 0.25
		var radial := Vector2(cos(theta), sin(theta) * 0.20)
		var root := center + radial * (radius * 0.86)
		var g := root + Vector2(0, -9.0 - age * 10.0)
		hero.draw_line(root, g, Color(violet, violet.a * 0.65), 1.0)
		match k:
			0:
				hero.draw_polyline(PackedVector2Array([g + Vector2(-4, 2), g + Vector2(0, -4), g + Vector2(4, 2), g + Vector2(0, 5), g + Vector2(-4, 2)]), brass, 1.0, false)
			1:
				hero.draw_polyline(PackedVector2Array([g + Vector2(-4, -3), g + Vector2(3, -3), g + Vector2(-3, 3), g + Vector2(4, 3)]), brass, 1.0, false)
			2:
				hero.draw_polyline(PackedVector2Array([g + Vector2(-4, 3), g + Vector2(-3, -2), g + Vector2(0, 2), g + Vector2(3, -2), g + Vector2(4, 3)]), brass, 1.0, false)


func net_state() -> Dictionary:
	var s := {"p": _pending.duplicate(true), "fx": _fx.duplicate(true)}
	if pilot_b04 and _net_hero != null and is_instance_valid(_net_hero) and active_path(_net_hero) != &"":
		s["pa"] = active_path(_net_hero)  # P04 B04 : l'invité doit connaître la voie pour prévoir F4
	return _store_pose(s)


## Voie active du Mage : lue dans sa progression (hôte, solo) ou reçue de l'hôte (invité).
func active_path(hero: Hero) -> StringName:
	if hero.progress_summary.is_empty():
		return _remote_path
	return ProgressDefs.active_path_of(hero)


## Essai P04 : avance le combo pour un tir qui part. Vrai si c'est le 4e tir (C4).
func _pilot_step(hero: Hero, special: bool) -> bool:
	if not pilot_p04:
		return false
	var fresh: bool = _pilot_new_press or hero.intent.attack_pressed
	var in_time: bool = _pilot_since_shot <= (hero.primary_cd.duration if hero.primary_cd.duration > 0.0 else PROJ_COOLDOWN) + LINK_WINDOW
	if special or not fresh:
		_pilot_combo = 0  # tir maintenu sans nouvel appui, ou tir spécial : le combo repart de zéro
	elif _pilot_combo >= 1 and _pilot_combo < 4 and in_time:
		_pilot_combo += 1
	else:
		_pilot_combo = 1
	_pilot_new_press = false
	_pilot_since_shot = 0.0
	_pilot_shot_frame = Engine.get_physics_frames()
	return _pilot_combo == 4


func apply_net_state(state: Dictionary) -> void:
	_remote_path = StringName(str(state.get("pa", "")))
	_pending.assign(state.get("p", []))
	_fx.assign(state.get("fx", []))
	_restore_pose(state, ATTACK_POSES)


## Concentration d'énergie autour de la Mage tant qu'elle tient le Triangle (tir lourd en charge).
func art_vfx(hero: Hero) -> Array:
	if hero.act != Hero.Act.CHARGE or hero.act_time < 0.1 or _reprise_cast != RepriseCast.NONE:
		return []
	return [[&"mage_charge", Vector2(hero.facing * 2.0, 0.0), hero.act_time - 0.1, hero.facing < 0, true]]
