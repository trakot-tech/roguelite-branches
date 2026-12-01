class_name MageKit
extends HeroKit
## Mage au grimoire [V] : projectile gratuit (tir maintenu), zone à recharge, esquive magique
## orientable (8 directions). Pas de mana [P]. Valeurs [T] (prototype J1-a).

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

## Zones télégraphiées en attente : {"pos": Vector2 (global), "t": float}.
var _pending: Array[Dictionary] = []
var _fx: Array[Dictionary] = []


func allows_hold_fire() -> bool:
	return true


func primary(hero: Hero) -> bool:
	if not hero.primary_cd.is_ready():
		return false
	var dir := Vector2(hero.facing, 0)
	if hero.intent.aim.y < -0.5:
		dir = Vector2(hero.facing, -1).normalized()
	elif hero.intent.aim.y > 0.5 and not hero.is_on_floor():
		dir = Vector2(hero.facing, 1).normalized()
	if not hero.predicting:  # prédiction : le projectile réel viendra de l'hôte
		var projectile := Projectile.new()
		var speed: float = PROJ_SPEED + 12.0 * hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
		var lifetime: float = PROJ_LIFETIME * PROJ_SPEED / speed
		projectile.mastery_owner = hero
		projectile.setup(dir * speed, DamageInfo.from_player(hero.player_slot, PROJ_DAMAGE, &"mage_bolt"), lifetime, MAGIC_COLOR)
		hero.get_parent().add_child(projectile)
		projectile.global_position = hero.global_position + Vector2(hero.facing * 10, -17)
	hero.primary_cd.start(PROJ_COOLDOWN)
	hero.lock(PROJ_LOCK, PROJ_MOVE_FACTOR)
	return true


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
					Combat.hit_circle(hero, blast["pos"], ZONE_RADIUS, DamageInfo.from_player(hero.player_slot, int(blast["damage"]), &"mage_burst"), Combat.ENEMY_MASK, Hero.RunMastery.Track.ZONE)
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
	for blast: Dictionary in _pending:
		hero.draw_arc(hero.to_local(blast["pos"]), ZONE_RADIUS, 0.0, TAU, 32, Color(MAGIC_COLOR, 0.8), 1.0)
	for fx: Dictionary in _fx:
		hero.draw_circle(hero.to_local(fx["pos"]), ZONE_RADIUS, Color(MAGIC_COLOR, 0.45))


func net_state() -> Dictionary:
	return {"p": _pending.duplicate(true), "fx": _fx.duplicate(true)}


func apply_net_state(state: Dictionary) -> void:
	_pending.assign(state.get("p", []))
	_fx.assign(state.get("fx", []))
