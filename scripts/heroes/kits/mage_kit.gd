class_name MageKit
extends HeroKit
## Mage au grimoire [V] : projectile gratuit (tir maintenu), zone à recharge, esquive magique
## orientable (8 directions). Pas de mana [P]. Valeurs [T] (prototype J1-a).

const LINK_WINDOW: float = 0.45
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


func clear_links(_hero: Hero = null) -> void:
	_trait_window = 0.0
	_linked_heavy = false
	_return_window = 0.0
	_dash_exit_window = 0.0
	_exit_direction = Vector2.ZERO


func open_dash_exit() -> void:
	_dash_exit_window = LINK_WINDOW


func tick_links(hero: Hero, delta: float) -> void:
	_trait_window = maxf(0.0, _trait_window - delta)
	_return_window = maxf(0.0, _return_window - delta)
	_dash_exit_window = maxf(0.0, _dash_exit_window - delta)
	if _dash_exit_window <= 0.0:
		_exit_direction = Vector2.ZERO
	elif hero.intent.attack_pressed:
		_exit_direction = _manual_direction(hero)
		if _exit_direction == Vector2.ZERO:
			var move: float = hero.intent.move
			_exit_direction = Vector2(signf(move) if absf(move) > 0.2 else float(hero.facing), 0.0)


func link_state() -> Dictionary:
	return {"trait": _trait_window, "linked": _linked_heavy, "return": _return_window,
		"exit": _dash_exit_window, "exit_direction": _exit_direction}


func restore_links(state: Dictionary) -> void:
	var trait: Variant = state.get("trait", 0.0)
	var linked: Variant = state.get("linked", false)
	var followup: Variant = state.get("return", 0.0)
	var exit_window: Variant = state.get("exit", 0.0)
	var exit_direction: Variant = state.get("exit_direction", Vector2.ZERO)
	_trait_window = trait if trait is float else 0.0
	_linked_heavy = linked if linked is bool else false
	_return_window = followup if followup is float else 0.0
	_dash_exit_window = exit_window if exit_window is float else 0.0
	_exit_direction = exit_direction if exit_direction is Vector2 else Vector2.ZERO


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


func allows_hold_fire() -> bool:
	return true


func primary(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	if not hero.primary_cd.is_ready():
		return false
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
	if not hero.predicting and not hero.replaying:
		var dir: Vector2 = exit_direction if dash_exit else aim_direction(hero)
		var projectile := Projectile.new()
		if dash_exit or linked_return:
			projectile.radius = HEAVY_RADIUS
		var speed: float = PROJ_SPEED + 12.0 * hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
		var lifetime: float = PROJ_LIFETIME * PROJ_SPEED / speed
		projectile.mastery_owner = hero
		projectile.pierce = int(hero.stats[&"pierce"])
		projectile.setup(dir * speed, DamageInfo.from_player(hero.player_slot, PROJ_DAMAGE, &"mage_bolt"), lifetime, MAGIC_COLOR)
		hero.get_parent().add_child(projectile)
		projectile.global_position = _muzzle(hero)
	hero.primary_cd.start(PROJ_COOLDOWN)
	hero.lock(PROJ_LOCK, PROJ_MOVE_FACTOR)
	return true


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


func ultimate(hero: Hero) -> bool:
	hero.lock(STAR_LOCK, 0.0)
	hero.health.grant_invulnerability(STAR_IFRAMES)
	if hero.predicting:
		return true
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
	var linked: bool = _trait_window > 0.0
	clear_links()
	if hero.is_on_floor():
		hero.begin_act(Hero.Act.CHARGE, CHARGE_MOVE_FACTOR)
		_linked_heavy = linked
	else:
		hero.begin_act(Hero.Act.PLUNGE, PLUNGE_DRIFT)
	return true


func tick_act(hero: Hero, delta: float) -> void:
	var before: float = hero.act_time
	hero.act_time += delta
	if hero.act == Hero.Act.GUARD:
		if hero.act_time >= SHIELD_TIME * (1.0 + float(hero.stats[&"shield_time"])):
			hero.cancel_act()
	elif hero.act == Hero.Act.CHARGE:
		var aimed: Vector2 = _manual_direction(hero)
		if absf(aimed.x) > 0.1:
			hero.facing = 1 if aimed.x > 0.0 else -1
		if before < CHARGE_TIME and hero.act_time >= CHARGE_TIME and not hero.replaying:
			Sfx.play(&"charged")
		if hero.act_time >= CHARGE_MAX or (hero.act_time >= HEAVY_WINDUP and not hero.intent.heavy_held):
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
	var linked: bool = _linked_heavy
	hero.cancel_act()
	if linked:
		_return_window = HEAVY_LOCK + LINK_WINDOW
	hero.lock(HEAVY_LOCK, PROJ_MOVE_FACTOR)
	hero.primary_cd.start(PROJ_COOLDOWN)
	if not hero.replaying:
		hero.gesture.emit(&"heavy")
	if hero.predicting or hero.replaying:
		return
	var dir: Vector2 = aim_direction(hero)
	var info := DamageInfo.from_player(hero.player_slot, CHARGED_DAMAGE if charged else HEAVY_DAMAGE,
		&"mage_charged" if charged else &"mage_heavy", Vector2(signf(dir.x) * (160.0 if charged else 80.0), -30.0))
	info.tag = SabreurKit.GUARD_BREAK
	var bolt := Projectile.new()
	bolt.mastery_owner = hero
	bolt.pierce = int(hero.stats[&"pierce"])
	bolt.radius = CHARGED_RADIUS if charged else HEAVY_RADIUS
	bolt.setup(dir * PROJ_SPEED, info, PROJ_LIFETIME, MAGIC_COLOR)
	hero.get_parent().add_child(bolt)
	bolt.global_position = _muzzle(hero)
	Sfx.play(&"swing", 0.8)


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


func draw(hero: Hero) -> void:
	var f: float = hero.facing
	if not hero.sprite_drawn:  # grimoire géométrique (repli sans planche)
		hero.draw_rect(Rect2(f * 7 - (0 if f > 0 else 6), -17, 6, 7), Color(0.45, 0.3, 0.6))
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
		hero.draw_circle(Vector2(f * MUZZLE.x, MUZZLE.y), 2.0 + ratio * 6.0, Color(MAGIC_COLOR, 0.95 if ratio >= 1.0 else 0.6))
		if ratio >= 1.0:
			hero.draw_arc(Vector2(f * MUZZLE.x, MUZZLE.y), 11.0, 0.0, TAU, 16, Color.WHITE, 1.0)
	elif hero.act == Hero.Act.PLUNGE:
		hero.draw_line(Vector2(0, -6), Vector2(0, -40), Color(MAGIC_COLOR, 0.55), 3.0)
	for blast: Dictionary in _pending:
		hero.draw_arc(hero.to_local(blast["pos"]), ZONE_RADIUS, 0.0, TAU, 32, Color(MAGIC_COLOR, 0.8), 1.0)
	for fx: Dictionary in _fx:
		if fx.has("shield"):
			hero.draw_arc(Vector2(0, -15), SHIELD_RADIUS + (8.0 if fx["shield"] else 3.0), 0.0, TAU, 28, Color(1, 1, 1, 0.9), 3.0)
			continue
		hero.draw_circle(hero.to_local(fx["pos"]), float(fx.get("r", ZONE_RADIUS)), Color(MAGIC_COLOR, 0.45))


func net_state() -> Dictionary:
	return {"p": _pending.duplicate(true), "fx": _fx.duplicate(true)}


func apply_net_state(state: Dictionary) -> void:
	_pending.assign(state.get("p", []))
	_fx.assign(state.get("fx", []))
