class_name Synergies
extends RefCounted
## Synergies Sabreur ↔ Mage (J5-c, provisoire) — dans les DEUX sens, sans toucher au solo.
## - Mage → Sabreur : l'explosion de zone du Mage pose une MARQUE ; un coup du Sabreur sur une
##   cible marquée la fait DÉTONER (dégâts + étourdissement, sauf chefs : dégâts seulement).
## - Sabreur → Mage : l'onde du Sabreur laisse une ENTAILLE ; un trait du Mage sur une cible
##   entaillée l'ÉCLATE en éclats qui touchent jusqu'à 2 autres ennemis proches (sinon la cible).
## Autonomie solo : un héros ne consomme jamais ses PROPRES états (rien ne change en solo, aucun
## malus). Le Sceau de coopération renforce la synergie (×1,5) et, seul, autorise une version
## atténuée (×0,5) avec ses propres états. Coups produits = `derived` (aucune chaîne).

const MARK_TIME: float = 4.0
const CUT_TIME: float = 4.0
const DETONATION_DAMAGE: int = 14
const DETONATION_STAGGER: float = 0.5
const SHARD_DAMAGE: int = 6
const SHARD_RANGE: float = 120.0
const SHARD_FALLBACK_DAMAGE: int = 10
const SEAL_MULT: float = 1.5
const SELF_MULT: float = 0.5

const SABREUR_HITS: Array[StringName] = [&"sabreur_slash", &"sabreur_wave", &"sabreur_upcut", &"sabreur_heavy", &"sabreur_charged", &"sabreur_plunge", &"sabreur_riposte",
	&"sabreur_rush", &"sabreur_ultimate"]


static func on_hit(enemy: Enemy, info: DamageInfo, hero: Hero) -> void:
	if not Combat.same_world(enemy, hero):
		return
	var slot: int = hero.player_slot
	var hero_id: StringName = hero.data.hero_id
	# 1) Consommer d'abord (un même coup ne pose et ne consomme pas le même état). Un état n'est
	#    consommé que si l'effet a VRAIMENT porté (sinon : ni perte, ni étourdissement, ni signe).
	if hero_id == &"sabreur" and SABREUR_HITS.has(info.ability_id) and enemy.has_status(&"marque"):
		var mult := _mult(hero, int(enemy.statuses[&"marque"]["src"]))
		if mult > 0.0 and _detonate(enemy, hero, mult, info.ability_id):
			enemy.consume_status(&"marque")
	elif hero_id == &"sabreur" and SABREUR_HITS.has(info.ability_id) and _own_with_seal(enemy, hero, &"entaille"):
		# Seul avec le Sceau : le Sabreur fait détoner SA propre entaille (version atténuée ×0,5).
		if _detonate(enemy, hero, SELF_MULT, info.ability_id):
			enemy.consume_status(&"entaille")
	elif hero_id == &"mage" and info.ability_id == &"mage_bolt" and _own_with_seal(enemy, hero, &"marque"):
		# Seul avec le Sceau : le Mage fait éclater SA propre marque (version atténuée ×0,5).
		if _shatter(enemy, hero, SELF_MULT):
			enemy.consume_status(&"marque")
	elif hero_id == &"mage" and info.ability_id == &"mage_bolt" and enemy.has_status(&"entaille"):
		var mult := _mult(hero, int(enemy.statuses[&"entaille"]["src"]))
		if mult > 0.0 and _shatter(enemy, hero, mult):
			enemy.consume_status(&"entaille")
	# 2) Poser les états (seulement par les capacités de zone).
	if info.ability_id == &"mage_burst":
		enemy.apply_status(&"marque", MARK_TIME, slot)
	elif info.ability_id == &"sabreur_wave" or info.ability_id == &"sabreur_upcut":
		enemy.apply_status(&"entaille", CUT_TIME, slot)


## Le héros joue-t-il seul (aucun partenaire présent) ? La version atténuée du Sceau n'existe
## qu'en solo : en coop, elle volerait les états destinés au partenaire.
static func _solo(hero: Hero) -> bool:
	for node: Node in hero.get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and h != hero and not h.absent:
			return false
	return true


## Multiplicateur : partenaire = 1 (×1,5 avec le Sceau) ; ses propres états = 0, sauf seul avec
## le Sceau (×0,5).
static func _mult(hero: Hero, src: int) -> float:
	var seal: bool = hero.loadout.has(&"sceau_cooperation")
	if src != hero.player_slot:
		return SEAL_MULT if seal else 1.0
	return SELF_MULT if seal and _solo(hero) else 0.0


static func _own_with_seal(enemy: Enemy, hero: Hero, status: StringName) -> bool:
	return hero.loadout.has(&"sceau_cooperation") and _solo(hero) and enemy.has_status(status) \
		and int(enemy.statuses[status]["src"]) == hero.player_slot


## Détonation : vrai si elle a porté (une cible qui refuse le coup indirect n'est ni blessée,
## ni étourdie, et garde sa marque).
static func _detonate(enemy: Enemy, hero: Hero, mult: float, origin: StringName) -> bool:
	var info := DamageInfo.from_player(hero.player_slot, int(round(DETONATION_DAMAGE * mult)), &"synergie_detonation")
	info.derived = true
	info.origin = origin  # action d'origine du Sabreur (coup, onde, taillade)
	if not enemy.receive_hit(info, hero):
		return false
	# Même règle que l'étourdissement normal : jamais pendant un coup actif ; jamais un boss.
	if enemy.is_alive() and not (enemy is TierBoss) and not (enemy is BossDraft) and enemy.phase != Enemy.Phase.DEAD and enemy.phase != Enemy.Phase.ACTIVE:
		enemy.phase = Enemy.Phase.STAGGER
		enemy.phase_time = DETONATION_STAGGER
		enemy.current = null
	_flash(enemy, &"detonation", [enemy.global_position + Vector2(0, -enemy.body_size.y / 2.0)])
	return true


## Éclats : vrai si au moins un éclat a porté.
static func _shatter(enemy: Enemy, hero: Hero, mult: float) -> bool:
	var origin := enemy.global_position + Vector2(0, -enemy.body_size.y / 2.0)
	var others: Array[Enemy] = []
	var world := Combat.world_of(enemy)
	for n: Node in enemy.get_tree().get_nodes_in_group(&"enemies") + enemy.get_tree().get_nodes_in_group(&"faction_units"):
		var e := n as Enemy
		if e == null or e == enemy or not e.is_alive():
			continue
		# Les éclats ne visent jamais un combattant que l'équipe n'a pas engagé (aucun dégât indirect gratuit).
		if e is FactionUnit and not (e as FactionUnit).accepts_indirect_damage():
			continue
		if Combat.in_world(world, e) and e.global_position.distance_to(enemy.global_position) <= SHARD_RANGE:
			others.append(e)
	others.sort_custom(func(a: Enemy, b: Enemy) -> bool: return a.global_position.distance_to(enemy.global_position) < b.global_position.distance_to(enemy.global_position))
	var count: int = 3 if hero.loadout.has(&"sceau_cooperation") else 2
	var targets: Array[Vector2] = []
	if others.is_empty():
		var info := DamageInfo.from_player(hero.player_slot, int(round(SHARD_FALLBACK_DAMAGE * mult)), &"synergie_eclat")
		info.derived = true
		info.origin = &"mage_bolt"
		if enemy.receive_hit(info, hero):
			targets.append(origin)
	else:
		for i: int in mini(count, others.size()):
			var info := DamageInfo.from_player(hero.player_slot, int(round(SHARD_DAMAGE * mult)), &"synergie_eclat")
			info.derived = true
			info.origin = &"mage_bolt"
			if others[i].receive_hit(info, hero):
				targets.append(others[i].global_position + Vector2(0, -others[i].body_size.y / 2.0))
	if targets.is_empty():
		return false
	_flash(enemy, &"shards", [origin] + targets)
	return true


## Signe visuel court (hôte), répliqué à l'invité : détonation (anneau) ou éclats (traits).
static func _flash(enemy: Enemy, kind: StringName, points: Array) -> void:
	var fx := FxFlash.new()
	fx.setup(kind, points)
	enemy.get_parent().add_child(fx)


static func run_deferred(_hero: Hero, _kind: StringName, _pos: Vector2) -> void:
	pass
