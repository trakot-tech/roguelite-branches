class_name SabreurKit
extends HeroKit
## Sabreur au katana [V] : combo libre au sol, attaque aérienne, onde tranchante à recharge.
## Kit et valeurs [P]/[T] (prototype J1-a).

const COMBO: Array[Dictionary] = [
	{"damage": 8, "size": Vector2(30, 18), "lock": 0.20, "knockback": 40.0},
	{"damage": 9, "size": Vector2(32, 18), "lock": 0.20, "knockback": 40.0},
	{"damage": 16, "size": Vector2(38, 24), "lock": 0.30, "knockback": 160.0},
]
const COMBO_WINDOW: float = 0.45
const GROUND_MOVE_FACTOR: float = 0.25
const AIR_HIT: Dictionary = {"damage": 10, "size": Vector2(34, 30), "lock": 0.22, "knockback": 60.0}
const ZONE_RADIUS: float = 52.0
## Force d'impact générique de la zone (blocs fragiles de résistance 1) [T].
const ZONE_IMPACT: int = 1
## Technique « Taillade montante » : zone verticale [T].
const UPCUT_SIZE := Vector2(56, 60)
const UPCUT_LAUNCH: float = 320.0
const ZONE_DAMAGE: int = 22
const ZONE_LOCK: float = 0.28
## Coup lourd (V2.2, valeurs [T]) : part au relâchement, jamais avant HEAVY_WINDUP ; chargé après CHARGE_TIME ;
## part seul à CHARGE_MAX. Il brise la garde (étiquette « guard_break »).
const HEAVY_WINDUP: float = 0.16
const CHARGE_TIME: float = 0.6
const CHARGE_MAX: float = 1.2
const CHARGE_MOVE_FACTOR: float = 0.3
const HEAVY_HIT: Dictionary = {"damage": 20, "size": Vector2(42, 26), "lock": 0.34, "knockback": 180.0}
const CHARGED_HIT: Dictionary = {"damage": 38, "size": Vector2(54, 30), "lock": 0.42, "knockback": 260.0}
const GUARD_BREAK: StringName = &"guard_break"
## Attaque plongeante : chute rapide, choc autour des pieds à l'arrivée.
const PLUNGE_SPEED: float = 380.0
const PLUNGE_DRIFT: float = 0.4
const PLUNGE_MAX: float = 2.0
const PLUNGE_HIT: Dictionary = {"damage": 24, "size": Vector2(68, 28), "lock": 0.26, "knockback": 140.0}
## Riposte : prochaine attaque (légère ou lourde) après une parade parfaite, dans Hero.RIPOSTE_TIME.
const RIPOSTE_HIT: Dictionary = {"damage": 32, "size": Vector2(50, 26), "lock": 0.28, "knockback": 200.0}
## Percée (technique rapide) : ruée horizontale, le coup touche tout le trajet à l'arrivée. Aucune invulnérabilité.
const QUICK_SPEED: float = 420.0
const QUICK_TIME: float = 0.18
const QUICK_HIT: Dictionary = {"damage": 18, "size": Vector2(90, 26), "lock": 0.16, "knockback": 60.0}
## Tempête de lames (ultime) : coups autour de soi à ces instants, le dernier plus fort ; intouchable jusqu'à la fin.
const ULT_TIMES: Array[float] = [0.15, 0.3, 0.45, 0.6, 0.8]
const ULT_RADIUS: float = 66.0
const ULT_DAMAGE: int = 12
const ULT_FINAL_DAMAGE: int = 30
const ULT_LOCK: float = 0.25
const PRECISION_ID: StringName = &"coupe_de_precision"
const PRECISION_SIZE := Vector2(124.0, 20.0)
const PRECISION_DAMAGE: int = 78
const PRECISION_LOCK: float = 0.35
const GUARD_MOVE_FACTOR: float = 0.3
const FX_TIME: float = 0.1
const ATTACK_POSES: Array[StringName] = [&"slash_up", &"slash_down", &"dash_exit", &"precision_cut"]
const BLADE_COLOR := Color(0.86, 0.89, 0.94)

## Production 04, lot B02 : essai des enchaînements CCCC et CTT du Sabreur de base. Coupé par défaut.
## Allumé, il change seulement le combo léger au sol (4 coups au lieu de 3) et les liens C/T ;
## la charge, la riposte, la plongée, la sortie d'esquive et les techniques restent celles du jeu.
static var pilot_p04: bool = false
## Valeurs du dossier P04 (combat/data/actions.json, sabreur.base) : verrou = image où le coup suivant peut partir, à 60 images/s.
const PILOT_COMBO: Array[Dictionary] = [
	{"damage": 8, "size": Vector2(30, 18), "lock": 12.0 / 60.0, "knockback": 40.0},
	{"damage": 9, "size": Vector2(32, 18), "lock": 12.0 / 60.0, "knockback": 40.0},
	{"damage": 10, "size": Vector2(32, 18), "lock": 13.0 / 60.0, "knockback": 40.0},
	{"damage": 16, "size": Vector2(38, 24), "lock": 18.0 / 60.0, "knockback": 160.0},
]
## [D] 10/12 (Conseil) : essai séparé « pilot_windup », coupé par défaut. Le coup léger touche après une
## courte préparation (2/2/3/4 images selon le rang dans le combo) au lieu de l'image de l'appui. La durée
## totale du coup ne change pas. Interrompu avant l'impact (esquive, garde, coup reçu) : pas de dégâts.
static var pilot_windup: bool = false
## P04 · B04 (essai, coupé par défaut, seulement avec pilot_p04) : T juste après CCC devient le finisseur F4,
## mais seulement si une voie du Sabreur est active. F4 = la lourde du jeu (10 images), qui clôt
## le combo. Sans voie, T reste une lourde libre. Aucun nouvel effet, aucun nouveau dégât.
static var pilot_b04: bool = false
const P04_HEAVY_TIMING := preload("res://scripts/heroes/p04_heavy_timing.gd")
## Game Feel V2 · M03 (essai, coupé par défaut, seulement avec pilot_p04) : petit pas en avant au départ
## de C1 (2 px), C4 (4 px) et H3 (4 px). Plus petites valeurs non nulles du dossier [T]. Seulement au sol,
## arrêté par un mur ou un autre corps (jamais poussé), jamais au-dessus du vide. 0 px interrupteur coupé.
static var pilot_m03: bool = false
## Game Feel V2 · M02 (essai, coupé par défaut) : la lourde appuyée trop tôt est gardée 12 images (comme le coup
## léger, plus petite valeur du dossier, au lieu de 7), et si C puis T sont appuyés pendant un coup, C part en premier.
static var pilot_m02: bool = false
const M03_C1: float = 2.0
const M03_C4: float = 4.0
const M03_H3: float = 4.0
const WINDUP_TICKS: Array[int] = [2, 2, 3, 4]
## Coup léger en préparation : {"t": secondes restantes, "center": décalage, "size", "info"}, ou vide.
var _pending_strike: Dictionary = {}
## H3 (2e lourd de CTT) : 12 images de préparation au lieu de 10 pour H2.
const PILOT_H3_WINDUP: float = 12.0 / 60.0

## Dégâts totaux d'un combo complet au sol (utilisé par les tests et rapports).
static func combo_total() -> int:
	var total: int = 0
	for hit: Dictionary in COMBO:
		total += int(hit["damage"])
	return total


## Effets visuels courts : {"rect": Rect2} ou {"radius": float}, + "t".
var _fx: Array[Dictionary] = []
var _precision_activation: int = 0
var _seen_precision_activation: int = 0


var _linked_heavy: bool = false
var _heavy_vertical: int = 0
var _return_window: float = 0.0
var _dash_exit_window: float = 0.0
## Essai P04 : temps restant pour enchaîner H3 après H2 (préfixe « CT »), et vrai si la lourde en cours est H3.
var _pilot_ct_window: float = 0.0
var _pilot_h3: bool = false
var _pilot_f4: bool = false


func clear_links(hero: Hero = null) -> void:
	if is_instance_valid(hero):
		hero.reset_combo()
	set_locked_pose(&"")
	_linked_heavy = false
	_heavy_vertical = 0
	_return_window = 0.0
	_dash_exit_window = 0.0
	_pilot_ct_window = 0.0
	_pilot_h3 = false
	_pilot_f4 = false
	_pending_strike = {}


func open_dash_exit() -> void:
	_dash_exit_window = COMBO_WINDOW


func tick_links(_hero: Hero, delta: float) -> void:
	_return_window = maxf(0.0, _return_window - delta)
	_dash_exit_window = maxf(0.0, _dash_exit_window - delta)
	_pilot_ct_window = maxf(0.0, _pilot_ct_window - delta)


func link_state() -> Dictionary:
	var state := {"linked": _linked_heavy, "vertical": _heavy_vertical,
		"return": _return_window, "exit": _dash_exit_window}
	if _pilot_ct_window > 0.0 or _pilot_h3:
		state["ct"] = _pilot_ct_window
		state["h3"] = _pilot_h3
	if _pilot_f4:
		state["f4"] = true
	return _store_pose(state)


func restore_links(state: Dictionary) -> void:
	var linked: Variant = state.get("linked", false)
	var vertical: Variant = state.get("vertical", 0)
	var followup: Variant = state.get("return", 0.0)
	var exit_window: Variant = state.get("exit", 0.0)
	_linked_heavy = linked if linked is bool else false
	_heavy_vertical = clampi(vertical, -1, 1) if vertical is int else 0
	_return_window = followup if followup is float else 0.0
	_dash_exit_window = exit_window if exit_window is float else 0.0
	var ct: Variant = state.get("ct", 0.0)
	var h3: Variant = state.get("h3", false)
	_pilot_ct_window = ct if ct is float else 0.0
	_pilot_h3 = h3 if h3 is bool else false
	_pilot_f4 = state.get("f4", false) == true
	_restore_pose(state, ATTACK_POSES)


func _vertical_pose(vertical: int) -> StringName:
	if vertical < 0:
		return &"slash_up"
	return &"slash_down" if vertical > 0 else &""


func _held_vertical(hero: Hero) -> int:
	return int(signf(hero.intent.aim.y)) if absf(hero.intent.aim.y) > 0.5 else 0


func _slash_center(hero: Hero, size: Vector2, height: float, vertical: int) -> Vector2:
	if vertical != 0:
		return Vector2(0, height + vertical * (6.0 + size.y / 2.0))
	return Vector2(hero.facing * (6.0 + size.x / 2.0), height)


func on_perfect_dodge(hero: Hero) -> void:
	hero.riposte_time = maxf(hero.riposte_time, Hero.RIPOSTE_TIME)


func primary(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	var dash_exit: bool = _dash_exit_window > 0.0 and hero.intent.attack_pressed
	var grounded: bool = hero.is_on_floor()
	var combo: Array[Dictionary] = PILOT_COMBO if pilot_p04 else COMBO
	var step: int = combo.size() - 1 if _return_window > 0.0 else mini(hero.combo_step, combo.size() - 1)
	var hit: Dictionary = combo[step] if grounded and not dash_exit else AIR_HIT
	clear_links()
	if pilot_m03 and pilot_p04 and grounded and not dash_exit:
		if step == 0:
			step_forward(hero, M03_C1)
		elif step == combo.size() - 1:
			step_forward(hero, M03_C4)
	var tier: int = hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
	var size: Vector2 = hit["size"]
	size.x += 2.0 * tier
	var vertical: int = _held_vertical(hero)
	if vertical != 0:
		size = Vector2(size.y, size.x)
	var center := _slash_center(hero, size, -15.0 if grounded else -10.0, vertical)
	var info := DamageInfo.from_player(hero.player_slot, hit["damage"], &"sabreur_slash", Vector2(hero.facing * float(hit["knockback"]), -20.0))
	if grounded and not dash_exit and step == combo.size() - 1:
		info.tag = &"finisher"  # coup final du combo (lu par Lame rémanente)
	var delayed: bool = pilot_windup and grounded and not dash_exit
	if delayed:
		# Rang dans le combo : le dernier coup prend la préparation la plus longue.
		var rank: int = WINDUP_TICKS.size() - 1 if step == combo.size() - 1 else mini(step, WINDUP_TICKS.size() - 2)
		_pending_strike = {"t": float(WINDUP_TICKS[rank]) / 60.0, "center": center, "size": size, "info": info}
	elif not hero.predicting and not hero.replaying:
		Combat.hit_rect(hero, hero.global_position + center, size, info, Combat.ENEMY_MASK, Hero.RunMastery.Track.PRIMARY)
	var pose: StringName = &"dash_exit" if dash_exit else _vertical_pose(vertical)
	if grounded:
		hero.combo_step = 0 if dash_exit else step
		hero.lock(hit["lock"], GROUND_MOVE_FACTOR, pose)
		hero.advance_combo(float(hit["lock"]) + COMBO_WINDOW + 0.035 * tier, combo.size())
	else:
		hero.lock(hit["lock"], 1.0, pose)
		hero.reset_combo()
	if not hero.replaying:
		_fx.append({"rect": Rect2(center - size / 2.0, size), "t": FX_TIME, "attack_pose": pose != &""})
	return true


func _riposte(hero: Hero) -> bool:
	hero.riposte_time = 0.0
	hero.reset_combo()
	var size: Vector2 = RIPOSTE_HIT["size"]
	_end_act(hero, RIPOSTE_HIT, size, Vector2(hero.facing * (4.0 + size.x / 2.0), -15.0), DamageInfo.from_player(hero.player_slot,
		RIPOSTE_HIT["damage"], &"sabreur_riposte", Vector2(hero.facing * float(RIPOSTE_HIT["knockback"]), -40.0)))
	return true


func guard(hero: Hero) -> bool:
	if absf(hero.intent.move) > 0.2:
		hero.facing = 1 if hero.intent.move > 0.0 else -1
	hero.begin_act(Hero.Act.GUARD, GUARD_MOVE_FACTOR)
	return true


func tech(hero: Hero) -> bool:
	if absf(hero.intent.move) > 0.2:
		hero.facing = 1 if hero.intent.move > 0.0 else -1
	hero.begin_act(Hero.Act.QUICK, 0.0)
	return true


func default_ultimate_id() -> StringName:
	return &"tempete_de_lames"


func supports_ultimate(id: StringName) -> bool:
	return id == PRECISION_ID or super.supports_ultimate(id)


func launch_ultimate(hero: Hero, id: StringName) -> bool:
	if id != PRECISION_ID:
		return super.launch_ultimate(hero, id)
	if absf(hero.intent.move) > 0.2:
		hero.facing = int(signf(hero.intent.move))
	hero.lock(PRECISION_LOCK, 0.0, &"precision_cut")
	if hero.predicting or hero.predicted or hero.replaying or not hero.multiplayer.is_server():
		return true
	var center := _slash_center(hero, PRECISION_SIZE, -15.0, 0)
	var info := DamageInfo.from_player(hero.player_slot, PRECISION_DAMAGE, &"sabreur_precision",
		Vector2(hero.facing * 120.0, 0.0))
	Combat.hit_rect(hero, hero.global_position + center, PRECISION_SIZE, info)
	_precision_activation += 1
	_fx.append({"rect": Rect2(center - PRECISION_SIZE / 2.0, PRECISION_SIZE),
		"t": FX_TIME * 2.0, "precision_activation": _precision_activation})
	return true


func ultimate(hero: Hero) -> bool:
	hero.begin_act(Hero.Act.ULTIMATE, 0.0)
	if not hero.predicting:
		hero.health.grant_invulnerability(ULT_TIMES[-1] + 0.1)
	return true


func _tick_quick(hero: Hero) -> void:
	if hero.act_time < QUICK_TIME:
		hero.velocity = Vector2(hero.facing * QUICK_SPEED, 0.0)
		return
	var size: Vector2 = QUICK_HIT["size"]
	hero.velocity.x = 0.0
	_end_act(hero, QUICK_HIT, size, Vector2(-hero.facing * (size.x / 2.0 - 14.0), -15.0), DamageInfo.from_player(hero.player_slot,
		QUICK_HIT["damage"], &"sabreur_rush", Vector2(hero.facing * float(QUICK_HIT["knockback"]), -30.0)), &"")


func _tick_ultimate(hero: Hero, before: float) -> void:
	hero.velocity.y = minf(hero.velocity.y, 30.0)  # en l'air : presque suspendu
	for i: int in ULT_TIMES.size():
		if before >= ULT_TIMES[i] or hero.act_time < ULT_TIMES[i]:
			continue
		var last: bool = i == ULT_TIMES.size() - 1
		var info := DamageInfo.from_player(hero.player_slot, ULT_FINAL_DAMAGE if last else ULT_DAMAGE, &"sabreur_ultimate",
			Vector2(hero.facing * (240.0 if last else 10.0), -80.0 if last else -10.0))
		if not hero.predicting:
			Combat.hit_circle(hero, hero.global_position + Vector2(0, -14), ULT_RADIUS, info, Combat.ENEMY_MASK)
			Sfx.play(&"swing", 0.7 if last else 1.2)
		if not hero.replaying:
			_fx.append({"radius": ULT_RADIUS, "t": FX_TIME * (2.0 if last else 1.0)})
		if last:
			hero.cancel_act()
			hero.lock(ULT_LOCK, 0.0)


func parry_fx(perfect: bool) -> void:
	_fx.append({"spark": perfect, "t": FX_TIME * (2.0 if perfect else 1.0)})


func heavy(hero: Hero) -> bool:
	if hero.riposte_time > 0.0:
		return _riposte(hero)
	var link: bool = hero.combo_window_open()
	var h3: bool = pilot_p04 and _pilot_ct_window > 0.0
	var f4: bool = pilot_p04 and pilot_b04 and link and hero.combo_step == 3 and _return_window <= 0.0 \
		and ProgressDefs.active_path_of(hero) != &""
	if pilot_p04:
		# Essai P04 : seul C→T (H2) ouvre le retour lié et H3 ; après CC ou CCC, T est une lourde libre.
		link = link and hero.combo_step == 1 and _return_window <= 0.0
	clear_links()
	if hero.is_on_floor():
		if absf(hero.intent.move) > 0.2:
			hero.facing = 1 if hero.intent.move > 0.0 else -1
		hero.begin_act(Hero.Act.CHARGE, CHARGE_MOVE_FACTOR)
		_linked_heavy = link and not h3
		_pilot_h3 = h3
		_pilot_f4 = f4
		_heavy_vertical = _held_vertical(hero)
	else:
		hero.begin_act(Hero.Act.PLUNGE, PLUNGE_DRIFT)
	return true


func tick_act(hero: Hero, delta: float) -> void:
	var before: float = hero.act_time
	hero.act_time += delta
	if hero.act == Hero.Act.GUARD:
		if hero.act_time >= Hero.PARRY_TIME:
			hero.cancel_act()
		return
	if hero.act == Hero.Act.QUICK:
		_tick_quick(hero)
		return
	if hero.act == Hero.Act.ULTIMATE:
		_tick_ultimate(hero, before)
		return
	if hero.act == Hero.Act.CHARGE:
		if not hero.is_on_floor():
			hero.cancel_act()
			return
		if before < CHARGE_TIME and hero.act_time >= CHARGE_TIME and not hero.replaying:
			Sfx.play(&"charged")
		var ready: bool = hero.act_time >= (PILOT_H3_WINDUP if _pilot_h3 else HEAVY_WINDUP)
		if pilot_p04 and pilot_b04:
			ready = P04_HEAVY_TIMING.elapsed_frames(hero.act_time) >= (
				P04_HEAVY_TIMING.FOLLOWUP_FRAMES if _pilot_h3 else P04_HEAVY_TIMING.WINDUP_FRAMES)
		if hero.act_time >= CHARGE_MAX or (ready and not hero.intent.heavy_held):
			_heavy_strike(hero, hero.act_time >= CHARGE_TIME)
	elif hero.is_on_floor():
		_plunge_impact(hero)
	elif hero.act_time >= PLUNGE_MAX:
		hero.cancel_act()
	else:
		hero.velocity.y = PLUNGE_SPEED


func _heavy_strike(hero: Hero, charged: bool) -> void:
	var hit: Dictionary = CHARGED_HIT if charged else HEAVY_HIT
	var finish: bool = pilot_p04 and pilot_b04 and _pilot_f4 and not charged
	if pilot_p04 and pilot_b04 and not _pilot_h3 and not charged:
		hit = hit.duplicate()
		hit["lock"] = P04_HEAVY_TIMING.recovery_seconds()
	if pilot_m03 and pilot_p04 and _pilot_h3 and not charged:
		step_forward(hero, M03_H3)
	var size: Vector2 = hit["size"]
	if _heavy_vertical != 0:
		size = Vector2(size.y, size.x)
	var center := _slash_center(hero, size, -15.0, _heavy_vertical)
	var linked: bool = _linked_heavy
	var info := DamageInfo.from_player(hero.player_slot, hit["damage"], &"sabreur_charged" if charged else &"sabreur_heavy",
		Vector2(hero.facing * float(hit["knockback"]), -40.0))
	_end_act(hero, hit, size, center, info, GUARD_BREAK, &"precision_cut" if finish else _vertical_pose(_heavy_vertical), finish)
	if finish and not hero.replaying and GameSettings.effects_scale() > 0.0:
		_fx.append({"spark": false, "t": FX_TIME})
	if linked:
		_return_window = float(hit["lock"]) + COMBO_WINDOW
		if pilot_p04 and not charged:
			_pilot_ct_window = _return_window


func _plunge_impact(hero: Hero) -> void:
	var size: Vector2 = PLUNGE_HIT["size"]
	var center := Vector2(0, -size.y / 2.0)
	_end_act(hero, PLUNGE_HIT, size, center, DamageInfo.from_player(hero.player_slot, PLUNGE_HIT["damage"], &"sabreur_plunge",
		Vector2(hero.facing * float(PLUNGE_HIT["knockback"]), -80.0)))


func _end_act(hero: Hero, hit: Dictionary, size: Vector2, center: Vector2, info: DamageInfo, tag: StringName = GUARD_BREAK, pose: StringName = &"", finish: bool = false) -> void:
	info.tag = tag
	hero.cancel_act()
	hero.lock(hit["lock"], 0.0, pose)
	if not hero.predicting and not hero.replaying:
		Combat.hit_rect(hero, hero.global_position + center, size, info, Combat.ENEMY_MASK, Hero.RunMastery.Track.PRIMARY)
	if not hero.replaying:
		_fx.append({"rect": Rect2(center - size / 2.0, size), "t": FX_TIME * 1.5, "attack_pose": pose != &""})
		if tag == GUARD_BREAK:  # la percée a déjà vibré à l'appui
			hero.gesture.emit(&"heavy")
	if not hero.predicting:
		Sfx.play(&"break" if finish else &"swing", 0.75)


func zone(hero: Hero) -> bool:
	var heavy: bool = hero.loadout.has(&"fer_leste")  # relique : impact +1, recul accru
	var impact: int = ZONE_IMPACT + (1 if heavy else 0)
	var kb_mult: float = 1.4 if heavy else 1.0
	if hero.loadout.technique == &"taillade_montante":
		# Technique : zone verticale au-dessus du Sabreur, projette vers le haut.
		var up := Rect2(hero.global_position + Vector2(-UPCUT_SIZE.x / 2.0, -UPCUT_SIZE.y - 4.0), UPCUT_SIZE)
		var up_info := DamageInfo.from_player(hero.player_slot, ZONE_DAMAGE, &"sabreur_upcut", Vector2(hero.facing * 30.0, -320.0 * kb_mult))
		if not hero.predicting:
			Combat.hit_rect(hero, up.get_center(), up.size, up_info, Combat.ENEMY_MASK, Hero.RunMastery.Track.ZONE)
			# Projection réelle vers le haut (les chefs, trop lourds, y résistent).
			for e: Enemy in Combat.enemies_in_rect(hero, up):
				if not (e is TierBoss) and not (e is BossDraft):
					e.velocity.y = -UPCUT_LAUNCH
			Combat.impact(hero, up, impact)
		hero.lock(ZONE_LOCK, 0.0)
		hero.reset_combo()
		if not hero.replaying:
			_fx.append({"rect": Rect2(up.position - hero.global_position, up.size), "t": FX_TIME * 1.5})
		return true
	var info := DamageInfo.from_player(hero.player_slot, ZONE_DAMAGE, &"sabreur_wave", Vector2(hero.facing * 120.0 * kb_mult, -40.0))
	if not hero.predicting:
		Combat.hit_circle(hero, hero.global_position + Vector2(0, -14), ZONE_RADIUS, info, Combat.ENEMY_MASK, Hero.RunMastery.Track.ZONE)
		RelicEffects.heavy_stagger(hero, Combat.enemies_in_circle(hero, hero.global_position + Vector2(0, -14), ZONE_RADIUS))
		# Force d'impact générique (petite) : agit sur les blocs de très faible résistance.
		Combat.impact(hero, Rect2(hero.global_position + Vector2(-ZONE_RADIUS, -14.0 - ZONE_RADIUS), Vector2(ZONE_RADIUS, ZONE_RADIUS) * 2.0), impact)
	hero.lock(ZONE_LOCK, 0.0)
	hero.reset_combo()
	if not hero.replaying:
		_fx.append({"radius": ZONE_RADIUS, "t": FX_TIME * 1.5})
	return true


func tick(hero: Hero, delta: float) -> void:
	_tick_pending_strike(hero, delta)
	if _fx.is_empty():
		return
	for fx: Dictionary in _fx:
		fx["t"] = float(fx["t"]) - delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return float(fx["t"]) > 0.0)


## Essai pilot_windup : le coup en préparation touche quand son temps est écoulé, à la position actuelle.
## Le héros doit être encore dans son coup (verrouillé) : une esquive, une garde ou un coup reçu l'ont effacé.
func _tick_pending_strike(hero: Hero, delta: float) -> void:
	if _pending_strike.is_empty():
		return
	if hero.state != Hero.State.LOCKED:
		_pending_strike = {}
		return
	_pending_strike["t"] = float(_pending_strike["t"]) - delta
	if float(_pending_strike["t"]) > 0.0001:
		return
	var strike: Dictionary = _pending_strike
	_pending_strike = {}
	if not hero.predicting:
		Combat.hit_rect(hero, hero.global_position + strike["center"], strike["size"], strike["info"],
			Combat.ENEMY_MASK, Hero.RunMastery.Track.PRIMARY)


func draw(hero: Hero) -> void:
	var f: float = hero.facing
	if not hero.sprite_drawn:  # katana géométrique (repli sans planche)
		hero.draw_line(Vector2(f * 5, -13), Vector2(f * 17, -22), BLADE_COLOR, 2.0)
	if hero.act == Hero.Act.CHARGE:
		# Jauge de charge : arc clair qui se ferme, plein et plus épais quand le coup chargé est prêt.
		var ratio: float = clampf(hero.act_time / CHARGE_TIME, 0.0, 1.0)
		draw_charge(hero, ratio)
	elif hero.act == Hero.Act.GUARD:
		# Garde : arc devant le héros, épais et clair tant que la parade parfaite est possible.
		var sharp: bool = hero.act_time <= Hero.PARRY_PERFECT
		var mid: float = 0.0 if f > 0 else PI
		hero.draw_arc(Vector2(0, -15), 18.0, mid - 1.1, mid + 1.1, 12, Color(BLADE_COLOR, 1.0 if sharp else 0.5), 4.0 if sharp else 2.0)
	elif hero.act == Hero.Act.PLUNGE:
		hero.draw_line(Vector2(0, -6), Vector2(0, -40), Color(BLADE_COLOR, 0.55), 3.0)
	if hero.riposte_time > 0.0:
		hero.draw_arc(Vector2(0, -38), 3.0, 0.0, TAU, 8, BLADE_COLOR, 2.0)
	var effects: float = GameSettings.effects_scale()
	for fx: Dictionary in _fx:
		if fx.has("spark"):
			var at := Vector2(f * 16.0, -17.0)
			var reach: float = 14.0 if fx["spark"] else 7.0
			for k: int in 6:
				hero.draw_line(at, at + Vector2.from_angle(TAU * k / 6.0) * reach, Color(1, 1, 1, 0.9), 2.0)
		elif fx.has("rect"):
			var r: Rect2 = fx["rect"]
			var attack_effect: Variant = fx.get("attack_pose", false)
			var scalable: bool = (attack_effect is bool and attack_effect) or fx.has("precision_activation")
			var opacity: float = effects if scalable else 1.0
			hero.draw_rect(r, Color(1, 1, 1, 0.35 * opacity))
			hero.draw_rect(r, Color(1, 1, 1, 0.9 * opacity), false, 1.0)
		else:
			hero.draw_arc(Vector2(0, -14), fx["radius"], 0.0, TAU, 32, Color(1, 0.9, 0.8, 0.9), 2.0)


func draw_charge(hero: Hero, ratio: float) -> void:
	var full: bool = ratio >= 1.0
	hero.draw_arc(Vector2(0, -15), 20.0, -PI / 2.0, -PI / 2.0 + TAU * ratio, 24, Color(BLADE_COLOR, 1.0 if full else 0.6), 3.0 if full else 1.0)


func net_state() -> Dictionary:
	var state := {"fx": _fx.duplicate(true)}
	return _store_pose(state)


func apply_net_state(state: Dictionary) -> void:
	_fx.assign(state.get("fx", []))
	_restore_pose(state, ATTACK_POSES)


func apply_net_precision_fx(state: Dictionary) -> void:
	var effects: Variant = state.get("fx", null)
	if not effects is Array:
		return
	for effect: Variant in effects:
		if not effect is Dictionary:
			continue
		var activation: Variant = effect.get("precision_activation")
		if activation is int and activation > _seen_precision_activation and effect.get("rect") is Rect2:
			_seen_precision_activation = activation
			_fx.append({"rect": effect["rect"], "t": FX_TIME * 2.0, "precision_activation": activation})


## M03 : avance le héros de `px` vers l'avant, au sol seulement. Le pas est balayé (il s'arrête contre
## un mur ou un autre corps) et refusé si le sol ne continue pas sous le point d'arrivée. Renvoie la distance faite.
static func step_forward(hero: Hero, px: float) -> float:
	if px <= 0.0 or not hero.is_on_floor():
		return 0.0
	var motion := Vector2(float(hero.facing) * px, 0.0)
	var hit := hero.move_and_collide(motion, true)
	if hit != null:
		motion = hit.get_travel()
	if absf(motion.x) < 0.5:
		return 0.0
	var space := hero.get_world_2d().direct_space_state
	var foot := hero.global_position + motion + Vector2(float(hero.facing) * 6.0, -2.0)
	var down := PhysicsRayQueryParameters2D.create(foot, foot + Vector2(0, 8), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	if space.intersect_ray(down).is_empty():
		return 0.0  # bord d'un vide : pas de pas
	hero.global_position += motion
	return absf(motion.x)
