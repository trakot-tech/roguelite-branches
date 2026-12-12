class_name ProgressEffects
extends RefCounted
## V2.5 — effets de combat de la progression, appliqués par l'hôte aux coups des héros (Enemy.receive_hit) :
## dégâts (puissance, critique, dos, garde, riposte), états posés (saignement, brûlure, givre) et effets de
## victoire (soin, explosion). Les coups `derived` (états, explosions, reliques) ne sont pas amplifiés.

const CRIT_MULT: float = 1.5
const KILL_BLAST_RADIUS: float = 36.0
const KILL_BLAST_DAMAGE: int = 10
const STATUS_TIME: float = 2.0


static func hero_of(node: Node, slot: int) -> Hero:
	if slot <= 0 or node == null or not node.is_inside_tree():
		return null
	for n: Node in node.get_tree().get_nodes_in_group(&"heroes"):
		var h := n as Hero
		if h != null and h.player_slot == slot and not h.predicted \
				and (not node is Node2D or Combat.same_world(node as Node2D, h)):
			return h
	return null


static func scale_hit(target: Enemy, info: DamageInfo, source: Node) -> DamageInfo:
	if info.source_slot <= 0 or info.derived or info.amount <= 0:
		return info
	var h := hero_of(target, info.source_slot)
	if h == null:
		return info
	var s: Dictionary = h.stats
	var mult: float = 1.0 + float(s[&"power"])
	var id := String(info.ability_id)
	if id.contains("riposte") or id.contains("deflect"):
		mult += float(s[&"riposte_power"])
	if info.tag == SabreurKit.GUARD_BREAK:
		mult += float(s[&"guard_power"])
	var from: Node2D = source as Node2D
	if from != null and float(s[&"back_power"]) > 0.0 and absf(from.global_position.x - target.global_position.x) > 1.0 \
			and signf(from.global_position.x - target.global_position.x) != float(target.facing):
		mult += float(s[&"back_power"])
	if float(s[&"crit"]) > 0.0 and _roll(target, info, 1) < float(s[&"crit"]):
		mult *= CRIT_MULT
	if is_equal_approx(mult, 1.0):
		return info
	var out := info.copy()
	out.amount = maxi(1, roundi(info.amount * mult))
	return out


static func after_hit(target: Enemy, info: DamageInfo, killed: bool) -> void:
	var h := hero_of(target, info.source_slot)
	if h == null:
		return
	var s: Dictionary = h.stats
	if not killed:
		if float(s[&"bleed_chance"]) > 0.0 and _roll(target, info, 2) < float(s[&"bleed_chance"]):
			target.apply_status(&"saignement", STATUS_TIME, info.source_slot)
		if float(s[&"burn_chance"]) > 0.0 and _roll(target, info, 3) < float(s[&"burn_chance"]):
			target.apply_status(&"brulure", STATUS_TIME, info.source_slot)
		if float(s[&"frost_chance"]) > 0.0 and _roll(target, info, 4) < float(s[&"frost_chance"]):
			target.apply_status(&"givre", Enemy.FROST_TIME * 1.5, info.source_slot)
		return
	if float(s[&"kill_heal"]) > 0.0 and not h.is_dead():
		h.health.hp = mini(h.health.max_hp, h.health.hp + maxi(1, roundi(h.health.max_hp * float(s[&"kill_heal"]))))
	if float(s[&"kill_blast"]) > 0.0:
		var blast := DamageInfo.from_player(info.source_slot, KILL_BLAST_DAMAGE, &"explosion_victoire")
		blast.derived = true
		Combat.hit_circle(h, target.global_position + Vector2(0, -12), KILL_BLAST_RADIUS, blast, Combat.ENEMY_MASK)


## Tirage reproductible (même coup → même résultat) : pas de hasard caché, rejouable en test.
static func _roll(target: Enemy, info: DamageInfo, salt: int) -> float:
	var r := RandomNumberGenerator.new()
	r.seed = hash([target.get_instance_id(), target.health.hp, String(info.ability_id), info.amount, salt])
	return r.randf()
