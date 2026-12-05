class_name HeroStats
extends RefCounted
## V2.5 — modificateurs de combat d'un héros, calculés depuis ses talents, sa voie, son arme et ses améliorations
## d'expédition. Un seul endroit lit ces valeurs par effet (dégâts dans Enemy.receive_hit, esquive et recharges
## dans Hero, perçage dans Projectile…). Plafonds : rien ne devient absurde même en cumulant tout.

const CAPS: Dictionary = {
	&"power": 0.6, &"attack_speed": 0.4, &"bleed_chance": 0.5, &"burn_chance": 0.5, &"frost_chance": 0.5,
	&"kill_heal": 0.06, &"parry_window": 1.0, &"riposte_power": 1.0, &"guard_cd": -0.5, &"cooldowns": -0.3,
	&"dodge_reach": 0.5, &"dodge_strike": 1.0, &"dodge_charges": 1.0, &"pierce": 2.0, &"kill_blast": 1.0,
	&"shield_time": 0.6, &"crit": 0.25, &"back_power": 0.5, &"guard_power": 0.6,
}
## Puissance PERMANENTE dans power (talents et armes communes) plafonnée à +20 %.
const PERMANENT_POWER_CAP: float = 0.2


static func empty() -> Dictionary:
	var s: Dictionary = {}
	for k: StringName in CAPS:
		s[k] = 0.0
	return s


## summary : {"nodes", "path", "weapon"} (ProgressBook.combat_summary) ; upgrades : améliorations d'expédition.
## relic_bonus : bonus déjà plafonnés des reliques simples de la refonte (RelicStats.totals), vide sinon.
static func compute(hero_id: StringName, summary: Dictionary, upgrades: Array = [], relic_bonus: Dictionary = {}) -> Dictionary:
	var s := empty()
	var active_path := StringName(str(summary.get("path", "")))
	for id: Variant in summary.get("nodes", []):
		var n := ProgressDefs.node(hero_id, StringName(str(id)))
		if n.get("path", &"") != &"" and n["path"] != active_path:
			continue  # V3.4 : compétence d'une autre voie que la voie active : sans effet
		_add(s, n.get("fx", {}))
	var stages := ProgressDefs.weapon_stages(hero_id)
	var w: int = clampi(int(summary.get("weapon", 0)), 0, stages.size() - 1)
	for i: int in w + 1:
		_add(s, stages[i].get("fx", {}))
	s[&"power"] = minf(s[&"power"], PERMANENT_POWER_CAP)
	var path := StringName(str(summary.get("path", "")))
	if ProgressDefs.PATHS.has(path) and ProgressDefs.PATHS[path]["hero"] == hero_id:
		_add(s, ProgressDefs.PATHS[path]["fx"])
	for u: Variant in upgrades:
		var up: Dictionary = ProgressDefs.UPGRADES.get(StringName(str(u)), {})
		if not up.is_empty() and up["hero"] == hero_id:
			_add(s, up["fx"])
	_add(s, relic_bonus)
	for k: StringName in CAPS:
		var cap: float = CAPS[k]
		s[k] = clampf(s[k], minf(cap, 0.0), maxf(cap, 0.0))
	return s


static func _add(s: Dictionary, fx: Dictionary) -> void:
	for k: Variant in fx:
		var key := StringName(str(k))
		if s.has(key):
			s[key] = float(s[key]) + float(fx[k])
