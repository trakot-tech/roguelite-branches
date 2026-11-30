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
const FX_TIME: float = 0.1
const BLADE_COLOR := Color(0.86, 0.89, 0.94)

## Dégâts totaux d'un combo complet au sol (utilisé par les tests et rapports).
static func combo_total() -> int:
	var total: int = 0
	for hit: Dictionary in COMBO:
		total += int(hit["damage"])
	return total


## Effets visuels courts : {"rect": Rect2} ou {"radius": float}, + "t".
var _fx: Array[Dictionary] = []


func primary(hero: Hero) -> bool:
	var grounded: bool = hero.is_on_floor()
	var hit: Dictionary = COMBO[hero.combo_step] if grounded else AIR_HIT
	var tier: int = hero.mastery_tier(Hero.RunMastery.Track.PRIMARY)
	var size: Vector2 = hit["size"]
	size.x += 2.0 * tier
	var center := Vector2(hero.facing * (6.0 + size.x / 2.0), -15.0 if grounded else -10.0)
	var info := DamageInfo.from_player(hero.player_slot, hit["damage"], &"sabreur_slash", Vector2(hero.facing * float(hit["knockback"]), -20.0))
	if grounded and hero.combo_step == COMBO.size() - 1:
		info.tag = &"finisher"  # coup final du combo (lu par Lame rémanente)
	if not hero.predicting:  # prédiction : jamais de dégâts (décidés par l'hôte)
		Combat.hit_rect(hero, hero.global_position + center, size, info, Combat.ENEMY_MASK, Hero.RunMastery.Track.PRIMARY)
	if grounded:
		hero.lock(hit["lock"], GROUND_MOVE_FACTOR)
		hero.advance_combo(float(hit["lock"]) + COMBO_WINDOW + 0.035 * tier, COMBO.size())
	else:
		hero.lock(hit["lock"], 1.0)
		hero.reset_combo()
	if not hero.replaying:
		_fx.append({"rect": Rect2(center - size / 2.0, size), "t": FX_TIME})
	return true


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


func tick(_hero: Hero, delta: float) -> void:
	if _fx.is_empty():
		return
	for fx: Dictionary in _fx:
		fx["t"] = float(fx["t"]) - delta
	_fx = _fx.filter(func(fx: Dictionary) -> bool: return float(fx["t"]) > 0.0)


func draw(hero: Hero) -> void:
	var f: float = hero.facing
	if not hero.sprite_drawn:  # katana géométrique (repli sans planche)
		hero.draw_line(Vector2(f * 5, -13), Vector2(f * 17, -22), BLADE_COLOR, 2.0)
	for fx: Dictionary in _fx:
		if fx.has("rect"):
			var r: Rect2 = fx["rect"]
			hero.draw_rect(r, Color(1, 1, 1, 0.35))
			hero.draw_rect(r, Color(1, 1, 1, 0.9), false, 1.0)
		else:
			hero.draw_arc(Vector2(0, -14), fx["radius"], 0.0, TAU, 32, Color(1, 0.9, 0.8, 0.9), 2.0)


func net_state() -> Dictionary:
	return {"fx": _fx.duplicate(true)}


func apply_net_state(state: Dictionary) -> void:
	_fx.assign(state.get("fx", []))
