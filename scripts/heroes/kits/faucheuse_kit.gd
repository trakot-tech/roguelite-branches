class_name FaucheuseKit
extends HeroKit
## V3.1 — la Faucheuse et Murmure, sa faux (cahier V3 §3). Valeurs [B] du cahier, à mesurer.
## Base = Sabreur : dégâts 110 %, vitesse d'attaque 110 %, portée de mêlée 150 %. Pas d'endurance ni de mana.
## Attaque : Moisson (3 coups 100/115/145 %). Lourde : Guillotine simple 180 % / chargée 260 % (brise la garde).
## Défense : Voile des morts (parade ; riposte parfaite 150 %). Rapide : Crochet funèbre (75 %, attire les petits
## ennemis, propulse vers les massifs). Interaction : Exécution d'un ennemi à 10 % de PV ou moins (jamais un chef).
## Tranchant extérieur : +25 % de dégâts sur ce que touche le dernier tiers de la lame.
## Invocation (technique puissante) et Légion spectrale (ultime) arrivent aux étapes V3.3.

## Attaque standard de référence : premier coup du Sabreur (8) × 110 %.
const STD: float = 8.8
const ATTACK_SPEED: float = 1.1
const REACH: float = 1.5
const COMBO: Array[Dictionary] = [
	{"pct": 1.0, "size": Vector2(45, 20), "lock": 0.20, "knockback": 40.0},
	{"pct": 1.15, "size": Vector2(48, 20), "lock": 0.20, "knockback": 40.0},
	{"pct": 1.45, "size": Vector2(57, 26), "lock": 0.30, "knockback": 160.0},
]
const COMBO_WINDOW: float = 0.45
const GROUND_MOVE_FACTOR: float = 0.25
const AIR_HIT: Dictionary = {"pct": 1.15, "size": Vector2(51, 32), "lock": 0.22, "knockback": 60.0}
## Tranchant extérieur : le dernier tiers de la portée frappe plus fort.
const OUTER_SHARE: float = 1.0 / 3.0
const OUTER_BONUS: float = 0.25
## Guillotine : coup vertical, part au relâchement ; chargée après CHARGE_TIME ; part seule à CHARGE_MAX.
const HEAVY_WINDUP: float = 0.16
const CHARGE_TIME: float = 0.6
const CHARGE_MAX: float = 1.2
const CHARGE_MOVE_FACTOR: float = 0.3
const HEAVY_HIT: Dictionary = {"pct": 1.8, "size": Vector2(54, 40), "lock": 0.34, "knockback": 160.0}
const CHARGED_HIT: Dictionary = {"pct": 2.6, "size": Vector2(66, 48), "lock": 0.42, "knockback": 240.0}
const GUARD_BREAK: StringName = &"guard_break"
## En l'air, la Guillotine plonge (comme le Sabreur) : 180 % à l'arrivée.
const PLUNGE_SPEED: float = 380.0
const PLUNGE_DRIFT: float = 0.4
const PLUNGE_MAX: float = 2.0
const PLUNGE_HIT: Dictionary = {"pct": 1.8, "size": Vector2(72, 28), "lock": 0.26, "knockback": 140.0}
## Voile des morts : riposte parfaite 150 %.
const RIPOSTE_HIT: Dictionary = {"pct": 1.5, "size": Vector2(60, 26), "lock": 0.28, "knockback": 200.0}
## Crochet funèbre : chaîne vers l'avant ; petit ennemi attiré devant elle, ennemi massif = elle est propulsée vers lui.
const HOOK_RANGE: float = 150.0
const HOOK_HEIGHT: float = 26.0
const HOOK_PCT: float = 0.75
const HOOK_PULL_GAP: float = 26.0
const HOOK_DASH_SPEED: float = 460.0
const HOOK_DASH_MAX: float = 0.4
## Surface du corps à partir de laquelle un ennemi est « massif » (le crochet ne le déplace pas).
const MASSIVE_AREA: float = 560.0
## Exécution : seuil de PV, portée devant elle, verrou de l'animation.
const EXECUTE_THRESHOLD: float = 0.10
const EXECUTE_REACH := Vector2(62, 30)
const EXECUTE_LOCK: float = 0.35
const FX_TIME: float = 0.1
const BLADE_COLOR := Color(0.62, 0.9, 1.0)
const BONE_COLOR := Color(0.86, 0.82, 0.72)
const CLOTH_COLOR := Color(0.12, 0.12, 0.17)


static func dmg(pct: float) -> int:
	return roundi(STD * pct)


## Dégâts totaux d'un combo complet au sol, hors tranchant (tests et rapports).
static func combo_total() -> int:
	var total: int = 0
	for hit: Dictionary in COMBO:
		total += dmg(hit["pct"])
	return total


## Effets visuels courts : {"rect": Rect2} / {"chain": Vector2 (bout, local)} / {"spark": bool}, + "t".
var _fx: Array[Dictionary] = []

## V3.2 — jauge d'âmes (états, Éveil) et doubles spectraux en attente (hôte).
var gauge := SoulGauge.new()
## Double spectral : reproduit 40 % du coup, 250 ms plus tard, au même endroit. Jamais de double d'un double.
const DOUBLE_SHARE: float = 0.40
const DOUBLE_DELAY: float = 0.25
var _echoes: Array[Dictionary] = []
var _last_awake: bool = false


func soul_gauge() -> SoulGauge:
	return gauge


## Nombre de doubles par coup : 0 normalement, 1 pendant l'Éveil, 2 pendant l'ultime, 3 avec les deux.
func double_count(_hero: Hero) -> int:
	return (1 if gauge.awakened else 0) + (2 if ult_time > 0.0 else 0)


func on_kill(_hero: Hero, enemy: Enemy) -> void:
	var gain: float = SoulGauge.kill_gain(enemy)
	if enemy.killer_tag == &"servant":
		gain *= SERVANT_GAIN  # tué par un serviteur : moitié du gain
	gauge.add(gain)


# --- V3.3 : Invocation des morts (bouton de zone) -----------------------------------------

const RAISE_REACH: float = 140.0
const SERVANT_GAIN: float = 0.5
const BASE_PLACES: int = 2
const AWAKE_PLACES: int = 4


## Places de serviteurs : 2, ou 4 pendant l'Éveil.
func capacity(_hero: Hero) -> int:
	return AWAKE_PLACES if gauge.awakened else BASE_PLACES


func places_used(hero: Hero) -> int:
	var n: int = 0
	for s: Servant in Servant.of_slot(hero.get_tree(), hero.player_slot):
		n += Servant.places(s.cat)
	return n


## Relève le cadavre le plus proche (sans dépenser d'âmes). Refusé sans cadavre ou sans place libre :
## la recharge n'est alors pas consommée.
func zone(hero: Hero) -> bool:
	if places_used(hero) >= capacity(hero):
		return false
	if hero.predicting:
		# Invité : même décision que l'hôte d'après les cadavres reçus ; l'hôte consomme le cadavre.
		if not _near_corpse(hero):
			return false
		hero.lock(0.25, 0.0)
		return true
	var corpse := Servant.take_corpse(hero.global_position, RAISE_REACH)
	if corpse.is_empty():
		return false
	var s := Servant.new()
	s.configure(corpse, hero.player_slot)
	s.position = corpse["pos"]
	s.facing = hero.facing
	var parent: Node = corpse.get("parent") as Node if is_instance_valid(corpse.get("parent")) else hero.get_parent()
	parent.add_child(s)  # avec les ennemis de la salle : il disparaît avec elle
	if not hero.replaying:
		_fx.append({"raise": corpse["pos"] - hero.global_position, "t": FX_TIME * 4.0})
		Sfx.play(&"charged", 0.6)
	hero.lock(0.25, 0.0)
	return true


## Points des cadavres relevables : liste de l'hôte, ou copie reçue par l'invité.
var _remote_corpses: Array = []


func _corpse_points(hero: Hero) -> Array:
	if hero.predicting or hero.predicted:
		return _remote_corpses
	var out: Array = []
	for c: Dictionary in Servant.live_corpses():
		out.append(c["pos"])
	return out


func _near_corpse(hero: Hero) -> bool:
	for p: Variant in _corpse_points(hero):
		if (p as Vector2).distance_to(hero.global_position) <= RAISE_REACH:
			return true
	return false


## Perte de l'Éveil : les serviteurs en trop disparaissent (les plus récents d'abord).
func _trim_servants(hero: Hero) -> void:
	var mine := Servant.of_slot(hero.get_tree(), hero.player_slot)
	var extra: int = places_used(hero) - capacity(hero)
	var i: int = mine.size() - 1
	while extra > 0 and i >= 0:
		extra -= Servant.places(mine[i].cat)
		mine[i].dismiss()
		i -= 1


# --- V3.3 : Légion spectrale (ultime) et Dévoreur ------------------------------------------

const ULT_TIME: float = 6.0
## Le Dévoreur mord 4 fois pendant l'ultime : 4 × 100 % = 400 % de l'attaque standard au total.
const DEVOUR_BITES: int = 4
const DEVOUR_PCT: float = 1.0
const DEVOUR_REACH: float = 180.0
var ult_time: float = 0.0
var _bites_left: int = 0
var _bite_cd: float = 0.0


func ultimate(hero: Hero) -> bool:
	ult_time = ULT_TIME
	_bites_left = DEVOUR_BITES
	_bite_cd = 0.4
	hero.lock(0.3, 0.0)
	if not hero.replaying and not hero.predicting:
		Sfx.play(&"charged", 0.5)
	return true


## Le Dévoreur n'attaque que pendant l'ultime : il mord l'ennemi le plus proche à portée.
func _tick_devourer(hero: Hero, delta: float) -> void:
	if ult_time <= 0.0:
		return
	ult_time = maxf(0.0, ult_time - delta)
	_bite_cd -= delta
	if _bites_left <= 0 or _bite_cd > 0.0 or hero.predicted or hero.predicting:
		return
	var best: Enemy = null
	var best_d: float = DEVOUR_REACH
	for n: Node in hero.get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Enemy
		if e == null or not e.is_alive():
			continue
		var d: float = e.global_position.distance_to(hero.global_position)
		if d < best_d:
			best_d = d
			best = e
	if best == null:
		return
	var info := DamageInfo.from_player(hero.player_slot, _d(DEVOUR_PCT), &"faucheuse_devoreur", Vector2(hero.facing * 120.0, -60.0))
	info.tag = &"devoreur"
	if not best.receive_hit(info, hero):
		_bite_cd = 0.2  # refusée (cible intangible…) : la morsure n'est pas perdue
		return
	_bites_left -= 1
	_bite_cd = (ULT_TIME - 0.8) / DEVOUR_BITES
	_fx.append({"bite": best.global_position - hero.global_position, "t": FX_TIME * 2.0})


func on_hurt(hero: Hero, amount: int) -> void:
	gauge.lose_for_damage(amount, hero.health.max_hp)


func on_perfect_dodge(_hero: Hero) -> void:
	gauge.add(SoulGauge.GAIN_PERFECT_DODGE)


func reset_run(_hero: Hero) -> void:
	gauge.reset()
	_echoes.clear()
	ult_time = 0.0
	_bites_left = 0


func clear_pending() -> void:
	_echoes.clear()
	ult_time = 0.0  # le Dévoreur ne mord pas dans la salle suivante
	_bites_left = 0
	_fx.clear()


## +1 âme par coup accepté sur un chef (Moisson, Guillotine, Crochet…), au plus une fois par seconde ; pas pour un double.
func on_hit_landed(_hero: Hero, enemy: Enemy, info: DamageInfo) -> void:
	if is_main_boss(enemy) and info.tag != &"double" and not info.derived:
		gauge.boss_hit()


func move_mult(_hero: Hero) -> float:
	return 1.0 + gauge.bonus("move")


## Dégâts d'un coup avec le bonus d'état de la jauge.
func _d(pct: float) -> int:
	return roundi(STD * pct * (1.0 + gauge.bonus("damage")))


## Vitesse d'attaque : base ×1,1, puis bonus d'état.
func _speed() -> float:
	return ATTACK_SPEED * (1.0 + gauge.bonus("speed"))


## Portée : les zones de coup s'allongent avec le bonus d'état.
func _reach(size: Vector2) -> Vector2:
	return Vector2(size.x * (1.0 + gauge.bonus("reach")), size.y)


# --- Moisson -----------------------------------------------------------------------

func primary(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	var grounded: bool = hero.is_on_floor()
	var hit: Dictionary = COMBO[hero.combo_step] if grounded else AIR_HIT
	var tier: int = hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
	var size: Vector2 = _reach(hit["size"])
	size.x += 2.0 * tier
	var center := Vector2(hero.facing * (6.0 + size.x / 2.0), -15.0 if grounded else -10.0)
	var info := DamageInfo.from_player(hero.player_slot, _d(hit["pct"]), &"faucheuse_moisson", Vector2(hero.facing * float(hit["knockback"]), -20.0))
	if grounded and hero.combo_step == COMBO.size() - 1:
		info.tag = &"finisher"
	_reap(hero, center, size, info, Hero.RunMastery.Track.PRIMARY)
	var lock: float = float(hit["lock"]) / _speed()
	if grounded:
		hero.lock(lock, GROUND_MOVE_FACTOR)
		hero.advance_combo(lock + COMBO_WINDOW + 0.035 * tier, COMBO.size())
	else:
		hero.lock(lock, 1.0)
		hero.reset_combo()
	if not hero.replaying:
		_fx.append({"rect": Rect2(center - size / 2.0, size), "t": FX_TIME, "arc": true})
	return true


## Coup de faux : le dernier tiers de la lame (tranchant extérieur) frappe à +25 %. Hôte seulement.
func _reap(hero: Hero, center: Vector2, size: Vector2, info: DamageInfo, track: int = -1) -> void:
	if hero.predicting:
		return
	var origin_x: float = hero.global_position.x
	var reach: float = absf(center.x) + size.x / 2.0
	var edge: float = reach * (1.0 - OUTER_SHARE)
	var f: int = hero.facing
	var at: Vector2 = hero.global_position + center
	_strike(hero, at, size, info, origin_x, edge, f, track)
	# Double spectral : rejoue 40 % du coup un peu plus tard, au même endroit (jamais le double d'un double).
	if info.tag != &"double":
		for i: int in double_count(hero):
			var echo := info.copy()
			echo.amount = maxi(1, roundi(info.amount * DOUBLE_SHARE))
			echo.tag = &"double"
			echo.derived = true  # coup secondaire : ne relance ni reliques ni effets de touche
			_echoes.append({"t": DOUBLE_DELAY * (i + 1), "at": at, "size": size, "info": echo, "origin_x": origin_x, "edge": edge, "f": f})


func _strike(hero: Hero, at: Vector2, size: Vector2, info: DamageInfo, origin_x: float, edge: float, f: int, track: int = -1) -> void:
	Combat.hit_rect(hero, at, size, info, Combat.ENEMY_MASK, track,
		func(target: Object, base: DamageInfo) -> DamageInfo:
			var node := target as Node2D
			if node == null or (node.global_position.x - origin_x) * f < edge:
				return base
			var outer := base.copy()
			outer.amount = roundi(base.amount * (1.0 + OUTER_BONUS))
			return outer)


func _riposte(hero: Hero) -> bool:
	hero.riposte_time = 0.0
	hero.reset_combo()
	var size: Vector2 = RIPOSTE_HIT["size"]
	_end_act(hero, RIPOSTE_HIT, Vector2(hero.facing * (4.0 + size.x / 2.0), -15.0), DamageInfo.from_player(hero.player_slot,
		_d(RIPOSTE_HIT["pct"]), &"faucheuse_riposte", Vector2(hero.facing * float(RIPOSTE_HIT["knockback"]), -40.0)))
	return true


# --- Guillotine ----------------------------------------------------------------------

func heavy(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	if hero.is_on_floor():
		if absf(hero.intent.move) > 0.2:
			hero.facing = 1 if hero.intent.move > 0.0 else -1
		hero.begin_act(Hero.Act.CHARGE, CHARGE_MOVE_FACTOR)
	else:
		hero.begin_act(Hero.Act.PLUNGE, PLUNGE_DRIFT)
	return true


func _guillotine(hero: Hero, charged: bool) -> void:
	var hit: Dictionary = CHARGED_HIT if charged else HEAVY_HIT
	var size: Vector2 = hit["size"]
	var center := Vector2(hero.facing * (4.0 + size.x / 2.0), -size.y / 2.0)
	var info := DamageInfo.from_player(hero.player_slot, _d(hit["pct"]), &"faucheuse_guillotine_chargee" if charged else &"faucheuse_guillotine",
		Vector2(hero.facing * float(hit["knockback"]), -40.0))
	_end_act(hero, hit, center, info)


func _plunge_impact(hero: Hero) -> void:
	var size: Vector2 = PLUNGE_HIT["size"]
	_end_act(hero, PLUNGE_HIT, Vector2(0, -size.y / 2.0), DamageInfo.from_player(hero.player_slot, _d(PLUNGE_HIT["pct"]),
		&"faucheuse_plongee", Vector2(hero.facing * float(PLUNGE_HIT["knockback"]), -80.0)))


func _end_act(hero: Hero, hit: Dictionary, center: Vector2, info: DamageInfo, tag: StringName = GUARD_BREAK) -> void:
	var size: Vector2 = _reach(hit["size"])
	center.x *= size.x / maxf(1.0, (hit["size"] as Vector2).x)
	info.tag = tag
	hero.cancel_act()
	hero.lock(float(hit["lock"]) / _speed(), 0.0)
	_reap(hero, center, size, info, Hero.RunMastery.Track.PRIMARY)
	if not hero.replaying:
		_fx.append({"rect": Rect2(center - size / 2.0, size), "t": FX_TIME * 1.5})
		if tag == GUARD_BREAK:
			hero.gesture.emit(&"heavy")
	if not hero.predicting:
		Sfx.play(&"swing", 0.7)


# --- Voile des morts, Crochet funèbre --------------------------------------------------

func guard(hero: Hero) -> bool:
	if absf(hero.intent.move) > 0.2:
		hero.facing = 1 if hero.intent.move > 0.0 else -1
	hero.begin_act(Hero.Act.GUARD, 0.3)
	return true


func parry_fx(perfect: bool) -> void:
	_fx.append({"spark": perfect, "t": FX_TIME * (2.0 if perfect else 1.0)})


## Massif : chefs, mini-chefs, et toute créature au corps assez grand.
static func is_massive(e: Enemy) -> bool:
	if e is TierBoss or e is BossDraft:
		return true
	if e is Beast and Bestiary.MINIBOSSES.has((e as Beast).species):
		return true
	return e.body_size.x * e.body_size.y >= MASSIVE_AREA


func tech(hero: Hero) -> bool:
	if absf(hero.intent.move) > 0.2:
		hero.facing = 1 if hero.intent.move > 0.0 else -1
	var f: int = hero.facing
	var rect := Rect2(hero.global_position + Vector2(0.0 if f > 0 else -HOOK_RANGE, -15.0 - HOOK_HEIGHT / 2.0), Vector2(HOOK_RANGE, HOOK_HEIGHT))
	var target: Enemy = null
	var best: float = INF
	for e: Enemy in enemies_in(hero, rect):
		var d: float = absf(e.global_position.x - hero.global_position.x)
		if d < best:
			best = d
			target = e
	var tip := Vector2(f * HOOK_RANGE, -15.0)
	hero.act_target = Vector2.INF
	if target != null:
		tip = target.global_position - hero.global_position + Vector2(0, -10)
		if not hero.predicting:
			var info := DamageInfo.from_player(hero.player_slot, _d(HOOK_PCT), &"faucheuse_crochet", Vector2.ZERO)
			target.receive_hit(info, hero)
		if is_massive(target):
			# Propulsée vers lui : s'arrête juste devant.
			hero.act_target = target.global_position - Vector2(f * HOOK_PULL_GAP, 0)
			hero.begin_act(Hero.Act.QUICK, 0.0)
		elif not hero.predicting and target.is_alive():
			target.global_position.x = hero.global_position.x + f * HOOK_PULL_GAP
			target.velocity = Vector2.ZERO
			hero.lock(0.2, 0.0)
		else:
			hero.lock(0.2, 0.0)
	else:
		hero.lock(0.2, 0.0)
	if not hero.replaying:
		_fx.append({"chain": tip, "t": FX_TIME * 2.5})
	return true


func _tick_hook_dash(hero: Hero) -> void:
	if hero.act_target == Vector2.INF or hero.act_time >= HOOK_DASH_MAX:
		hero.velocity = Vector2.ZERO
		hero.cancel_act()
		return
	var dx: float = hero.act_target.x - hero.global_position.x
	if absf(dx) < 8.0:
		hero.velocity = Vector2.ZERO
		hero.cancel_act()
		return
	hero.velocity = Vector2(signf(dx) * HOOK_DASH_SPEED, 0.0)


func tick_act(hero: Hero, delta: float) -> void:
	var before: float = hero.act_time
	hero.act_time += delta
	match hero.act:
		Hero.Act.GUARD:
			if hero.act_time >= Hero.PARRY_TIME:
				hero.cancel_act()
		Hero.Act.QUICK:
			_tick_hook_dash(hero)
		Hero.Act.CHARGE:
			if not hero.is_on_floor():
				hero.cancel_act()
				return
			if before < CHARGE_TIME and hero.act_time >= CHARGE_TIME and not hero.replaying:
				Sfx.play(&"charged")
			if hero.act_time >= CHARGE_MAX or (hero.act_time >= HEAVY_WINDUP and not hero.intent.heavy_held):
				_guillotine(hero, hero.act_time >= CHARGE_TIME)
		Hero.Act.PLUNGE:
			if hero.is_on_floor():
				_plunge_impact(hero)
			elif hero.act_time >= PLUNGE_MAX:
				hero.cancel_act()
			else:
				hero.velocity.y = PLUNGE_SPEED
		_:
			hero.cancel_act()


# --- Exécution (bouton d'interaction) ----------------------------------------------------

## Ennemis vivants dont le corps recoupe `rect`, d'après leur position et leur taille (et non par requête physique :
## chez l'invité, les corps répliqués sont hors de la simulation ; l'invité trouve ainsi les mêmes cibles que l'hôte).
static func enemies_in(hero: Hero, rect: Rect2) -> Array[Enemy]:
	var out: Array[Enemy] = []
	for node: Node in hero.get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e != null and e.is_alive() and e.body_rect().intersects(rect):
			out.append(e)
	return out

## Seuil d'exécution (V3.4 : la Moissonneuse écarlate le porte à 15 %).
func execute_threshold(_hero: Hero) -> float:
	return EXECUTE_THRESHOLD


## Jamais sur un chef de faction ni sur le chef d'essai (« boss principaux ») ; les mini-chefs, oui.
static func is_main_boss(e: Enemy) -> bool:
	return e is TierBoss or e is BossDraft


func execution_target(hero: Hero) -> Enemy:
	var f: int = hero.facing
	var rect := Rect2(hero.global_position + Vector2(0.0 if f > 0 else -EXECUTE_REACH.x, -EXECUTE_REACH.y), EXECUTE_REACH)
	var limit: float = execute_threshold(hero)
	var best: Enemy = null
	for e: Enemy in enemies_in(hero, rect):
		if is_main_boss(e) or e is FactionUnit or e.health.is_invulnerable():
			continue
		if e is Beast and (e as Beast).intangible:
			continue
		if float(e.health.hp) > float(e.health.max_hp) * limit:
			continue
		if best == null or absf(e.global_position.x - hero.global_position.x) < absf(best.global_position.x - hero.global_position.x):
			best = e
	return best


func can_execute(hero: Hero) -> bool:
	return execution_target(hero) != null


func execute(hero: Hero) -> bool:
	var e: Enemy = execution_target(hero)
	if e == null:
		return false
	if not hero.predicting:
		# Montant écrasant : une garde ou une carapace (x0,15) ne peut pas laisser la cible en vie.
		var info := DamageInfo.from_player(hero.player_slot, maxi(e.health.hp, e.health.max_hp) * 10, &"faucheuse_execution", Vector2(hero.facing * 60.0, -60.0))
		info.tag = &"execution"
		if not e.receive_hit(info, hero):
			return false  # coup refusé (cible devenue intouchable) : rien n'est consommé, B garde son rôle
		Sfx.play(&"break", 0.8)
	hero.cancel_act()
	hero.reset_combo()
	hero.lock(EXECUTE_LOCK, 0.0)
	if not hero.replaying:
		_fx.append({"soul": e.global_position - hero.global_position, "t": FX_TIME * 4.0})
		hero.gesture.emit(&"heavy")
	return true


# --- Dessin et réseau ---------------------------------------------------------------------

func tick(hero: Hero, delta: float) -> void:
	var was_awake: bool = gauge.awakened
	gauge.tick(delta)
	_tick_devourer(hero, delta)
	if not hero.predicted and not hero.predicting and (was_awake or _last_awake) and not gauge.awakened:
		_trim_servants(hero)
	_last_awake = gauge.awakened
	if not _echoes.is_empty():
		for e: Dictionary in _echoes:
			e["t"] = float(e["t"]) - delta
		for e: Dictionary in _echoes.filter(func(x: Dictionary) -> bool: return float(x["t"]) <= 0.0):
			_strike(hero, e["at"], e["size"], e["info"], e["origin_x"], e["edge"], e["f"])
			_fx.append({"echo": Rect2(e["at"] - hero.global_position - (e["size"] as Vector2) / 2.0, e["size"]), "t": FX_TIME})
		_echoes = _echoes.filter(func(x: Dictionary) -> bool: return float(x["t"]) > 0.0)
	if _fx.is_empty():
		return
	for fx: Dictionary in _fx:
		fx["t"] = float(fx["t"]) - delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return float(fx["t"]) > 0.0)


## Silhouette provisoire (V3.1, en attendant la planche V3.8) : capuche, cape déchirée, cheveux bleu glacier,
## Murmure environ 1,5 fois sa taille (manche de bois, lame spectrale, crâne au talon de la lame).
func draw(hero: Hero) -> void:
	var f: float = hero.facing
	if ult_time > 0.0:
		# Légion spectrale : le Dévoreur plane au-dessus d'elle (gueule ouverte), offensif seulement pendant l'ultime.
		var dv := Vector2(-f * 14.0, -58.0)
		hero.draw_circle(dv, 13.0, Color(0.56, 0.85, 0.96, 0.25))
		hero.draw_arc(dv, 13.0, 0.0, TAU, 18, Color(BLADE_COLOR, 0.8), 2.0)
		hero.draw_rect(Rect2(dv + Vector2(-6, -3), Vector2(3, 3)), BLADE_COLOR)
		hero.draw_rect(Rect2(dv + Vector2(3, -3), Vector2(3, 3)), BLADE_COLOR)
	if hero.player_slot == RewardPedestal.local_slot:
		# Cadavres relevables à portée : une petite âme bleue au-dessus de chacun (invité : copie reçue de l'hôte).
		for p: Variant in _corpse_points(hero):
			var cp: Vector2 = (p as Vector2) - hero.global_position
			if cp.length() <= RAISE_REACH:
				hero.draw_circle(cp + Vector2(0, -8), 3.0, Color(BLADE_COLOR, 0.7))
	if gauge.awakened:
		# Éveil : aura bleu glacier qui respire autour d'elle (pas de minuterie : elle dure tant que la jauge tient).
		var pulse: float = 0.5 + 0.5 * sin(Time.get_ticks_msec() / 260.0)
		hero.draw_circle(Vector2(0, -16), 22.0 + 2.0 * pulse, Color(0.56, 0.85, 0.96, 0.10 + 0.06 * pulse * GameSettings.effects_scale()))
	if not hero.sprite_drawn:
		hero.draw_colored_polygon(PackedVector2Array([Vector2(-8, 0), Vector2(8, 0), Vector2(6, -22), Vector2(0, -32), Vector2(-6, -22)]), CLOTH_COLOR)
		for k: int in 3:
			hero.draw_line(Vector2(-7 + k * 6, 0), Vector2(-9 + k * 6, 3), CLOTH_COLOR, 2.0)
		hero.draw_line(Vector2(f * 2, -27), Vector2(f * -4, -20), Color(0.7, 0.9, 1.0), 2.0)
		hero.draw_rect(Rect2(f * 2 - 1.0, -26, 2, 2), BLADE_COLOR)
		var top := Vector2(f * 9, -42)
		hero.draw_line(Vector2(f * 5, 2), top, Color(0.42, 0.3, 0.2), 2.0)
		hero.draw_circle(top, 2.5, BONE_COLOR)
		var pts := PackedVector2Array()
		for i: int in 9:
			var a: float = lerpf(0.0, 1.9, i / 8.0)
			pts.append(top + Vector2(f * sin(a) * 20.0, -cos(a) * 9.0 + 6.0))
		hero.draw_polyline(pts, BLADE_COLOR, 2.0)
	if hero.act == Hero.Act.CHARGE:
		var ratio: float = clampf(hero.act_time / CHARGE_TIME, 0.0, 1.0)
		var full: bool = ratio >= 1.0
		hero.draw_arc(Vector2(0, -15), 20.0, -PI / 2.0, -PI / 2.0 + TAU * ratio, 24, Color(BLADE_COLOR, 1.0 if full else 0.6), 3.0 if full else 1.0)
	elif hero.act == Hero.Act.GUARD:
		var sharp: bool = hero.act_time <= Hero.PARRY_PERFECT
		hero.draw_circle(Vector2(0, -15), 17.0, Color(BLADE_COLOR, 0.25 if sharp else 0.12))
		hero.draw_arc(Vector2(0, -15), 17.0, 0.0, TAU, 20, Color(BLADE_COLOR, 0.9 if sharp else 0.4), 2.0)
	if hero.riposte_time > 0.0:
		hero.draw_arc(Vector2(0, -38), 3.0, 0.0, TAU, 8, BLADE_COLOR, 2.0)
	# Invite d'exécution : B au-dessus de l'ennemi achevable (local seulement).
	if hero.player_slot == RewardPedestal.local_slot and hero.state == Hero.State.NORMAL:
		var e: Enemy = execution_target(hero)
		if e != null:
			var at: Vector2 = e.global_position - hero.global_position + Vector2(-4, -e.body_size.y - 16.0)
			hero.draw_string(GameSettings.BODY_FONT, at, InputHints.key(&"interact"), HORIZONTAL_ALIGNMENT_LEFT, -1, 10, BLADE_COLOR)
	for fx: Dictionary in _fx:
		if fx.has("spark"):
			var at := Vector2(f * 16.0, -17.0)
			var reach: float = 14.0 if fx["spark"] else 7.0
			for k: int in 6:
				hero.draw_line(at, at + Vector2.from_angle(TAU * k / 6.0) * reach, Color(BLADE_COLOR, 0.9), 2.0)
		elif fx.has("chain"):
			hero.draw_dashed_line(Vector2(f * 6, -15), fx["chain"], Color(0.75, 0.75, 0.8), 2.0, 4.0)
		elif fx.has("echo"):
			var er: Rect2 = fx["echo"]
			hero.draw_rect(er, Color(0.56, 0.85, 0.96, 0.18))
			hero.draw_rect(er, Color(0.56, 0.85, 0.96, 0.6), false, 1.0)
		elif fx.has("raise"):
			# Cercle de résurrection au sol, là où le monstre se relève.
			var rp: Vector2 = fx["raise"]
			var k: float = float(fx["t"]) / (FX_TIME * 4.0)
			hero.draw_arc(rp + Vector2(0, -2), 14.0 + 8.0 * (1.0 - k), 0.0, TAU, 20, Color(BLADE_COLOR, 0.8 * k), 2.0)
		elif fx.has("bite"):
			# Morsure du Dévoreur : deux mâchoires spectrales qui se referment sur la cible.
			var bp: Vector2 = fx["bite"] + Vector2(0, -14)
			var o: float = 10.0 * float(fx["t"]) / (FX_TIME * 2.0)
			hero.draw_arc(bp + Vector2(0, -o), 12.0, PI * 0.15, PI * 0.85, 10, Color(BLADE_COLOR, 0.9), 3.0)
			hero.draw_arc(bp + Vector2(0, o), 12.0, PI * 1.15, PI * 1.85, 10, Color(BLADE_COLOR, 0.9), 3.0)
		elif fx.has("soul"):
			var p: Vector2 = fx["soul"]
			hero.draw_circle(p + Vector2(0, -12.0 - (1.0 - float(fx["t"]) / (FX_TIME * 4.0)) * 20.0), 4.0, Color(BLADE_COLOR, 0.8))
		elif fx.has("rect"):
			var r: Rect2 = fx["rect"]
			if fx.get("arc", false):
				var c := Vector2(0, r.get_center().y)
				var mid: float = 0.0 if f > 0 else PI
				hero.draw_arc(c, r.size.x + 6.0, mid - 0.9, mid + 0.9, 14, Color(BLADE_COLOR, 0.8), 3.0)
			else:
				hero.draw_rect(r, Color(BLADE_COLOR, 0.25))
				hero.draw_rect(r, Color(BLADE_COLOR, 0.9), false, 1.0)


func net_state() -> Dictionary:
	var cp: Array = []
	for c: Dictionary in Servant.live_corpses():
		cp.append(c["pos"])
	return {"fx": _fx.duplicate(true), "sg": gauge.snapshot(), "ult": ult_time, "cp": cp}


func apply_net_state(state: Dictionary) -> void:
	_fx.assign(state.get("fx", []))
	if state.has("sg"):
		gauge.restore(state["sg"])
	ult_time = float(state.get("ult", 0.0))
	_remote_corpses = state.get("cp", [])
