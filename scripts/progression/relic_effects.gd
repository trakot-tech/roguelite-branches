class_name RelicEffects
extends RefCounted
## Effets des reliques (J5-b) et des synergies entre héros (J5-c), déclenchés par les coups
## VALIDÉS par l'hôte (Enemy.receive_hit). Garde-fous : les coups produits ici sont `derived`
## (aucun redéclenchement : profondeur 1) ; un effet différé par héros au plus N par seconde.
## Toutes les décisions restent sur l'hôte (les kits n'infligent rien en prédiction).

const ECHO_EVERY: int = 4
const ECHO_EVERY_BOLT: int = 6
const ECHO_DELAY: float = 0.25
const ECHO_RADIUS: float = 26.0
const ECHO_DAMAGE: int = 6
const RIDGE_FROST_TIME: float = 0.6
const BURN_TIME: float = 2.5
const BLADE_DELAY: float = 0.4
const BLADE_SIZE := Vector2(40, 26)
const BLADE_DAMAGE: int = 10
const REACTION_RADIUS: float = 34.0
const REACTION_DAMAGE: int = 10
const REACTION_COOLDOWN: float = 1.5
const WIND_RADIUS: float = 48.0
## Plafond d'effets différés par héros et par seconde (aucune avalanche possible) [P].
const MAX_DEFERRED_PER_SECOND: int = 6


static func hero_for_slot(from: Node, slot: int) -> Hero:
	if slot <= 0 or not from.is_inside_tree():
		return null
	for node: Node in from.get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and h.player_slot == slot \
				and (not from is Node2D or Combat.same_world(from as Node2D, h)):
			return h
	return null


## Un coup d'un joueur a porté sur un ennemi (jamais appelé pour un coup `derived`).
static func on_enemy_hit(enemy: Enemy, info: DamageInfo) -> void:
	var hero := hero_for_slot(enemy, info.source_slot)
	if hero == null or hero.predicting:
		return
	Synergies.on_hit(enemy, info, hero)
	var lo: Loadout = hero.loadout
	if lo.relics.is_empty():
		return
	# Grimoire AVANT Braise : un état posé par ce même coup ne déclenche pas de réaction
	# (sinon Braise + Grimoire = une réaction à chaque trait).
	# Délai de réaction PAR CIBLE : avec Braise captive (qui repose la brûlure à chaque trait), au plus
	# une réaction toutes les REACTION_COOLDOWN secondes sur une même cible.
	if lo.has(&"grimoire_reactions") and info.ability_id == &"mage_bolt" and enemy._clock >= float(enemy.get_meta(&"reaction_until", -1.0)):
		# États élémentaires ; seul, le Mage peut aussi faire réagir SA marque (sinon le Grimoire serait
		# sans effet contre une créature immunisée au feu). En coop, la marque reste au partenaire.
		var reactive: Array[StringName] = [&"brulure", &"givre"]
		if Synergies._solo(hero) and enemy.has_status(&"marque") and int(enemy.statuses[&"marque"]["src"]) == hero.player_slot:
			reactive.append(&"marque")
		for st: StringName in reactive:
			if enemy.has_status(st):
				# L'état n'est consommé que si la réaction a bien lieu (plafond par seconde).
				if hero.schedule_effect(0.0, &"reaction", enemy.global_position + Vector2(0, -enemy.body_size.y / 2.0), info.ability_id):
					enemy.consume_status(st)
					enemy.set_meta(&"reaction_until", enemy._clock + REACTION_COOLDOWN)
				break
	if lo.has(&"braise_captive"):
		enemy.apply_status(&"brulure", BURN_TIME, hero.player_slot)
	if lo.has(&"echo_frappe"):
		hero.echo_count += 1
		# Le trait du Mage touche bien plus souvent qu'un coup de sabre : écho toutes les 6 touches.
		var every: int = ECHO_EVERY_BOLT if info.ability_id == &"mage_bolt" else ECHO_EVERY
		if hero.echo_count % every == 0:
			hero.schedule_effect(ECHO_DELAY, &"echo", enemy.global_position + Vector2(0, -enemy.body_size.y / 2.0), info.ability_id)
	if lo.has(&"lame_remanente") and info.tag == &"finisher":
		hero.schedule_effect(BLADE_DELAY, &"lame", enemy.global_position + Vector2(0, -14), info.ability_id)

	if lo.has(&"sel_des_cretes") and info.tag == &"finisher" and enemy.is_alive() and not (enemy is TierBoss or enemy is BossDraft or enemy is FactionUnit):
		enemy.apply_status(&"givre", RIDGE_FROST_TIME, hero.player_slot)


## Effet différé arrivé à échéance (Hero.step, hôte uniquement).
static func run_deferred(hero: Hero, kind: StringName, pos: Vector2, origin: StringName = &"") -> void:
	var slot: int = hero.player_slot
	match kind:
		&"echo":
			Combat.hit_circle(hero, pos, ECHO_RADIUS, _derived(slot, ECHO_DAMAGE, &"relique_echo", origin))
		&"lame":
			Combat.hit_rect(hero, pos, BLADE_SIZE, _derived(slot, BLADE_DAMAGE, &"relique_lame", origin))
		&"reaction":
			Combat.hit_circle(hero, pos, REACTION_RADIUS, _derived(slot, REACTION_DAMAGE, &"relique_reaction", origin))
		_:
			Synergies.run_deferred(hero, kind, pos)  # (aucun effet différé de synergie à ce jour)


## Esquive (hôte) : « Pas de vent » dissipe les projectiles ennemis tout proches.
static func on_dodge(hero: Hero) -> int:
	if hero.predicting or not hero.loadout.has(&"pas_de_vent"):
		return 0
	var n: int = 0
	for node: Node in hero.get_tree().get_nodes_in_group(Combat.THREAT_GROUP):
		# Les ondes au sol restent à sauter (contre-jeu prévu) : seuls les projectiles volants sont dissipés.
		if node is EnemyProjectile and Combat.same_world(hero, node as Node2D) and (node as EnemyProjectile).kind != &"wave" and (node as EnemyProjectile).global_position.distance_to(hero.global_position + Vector2(0, -12)) <= WIND_RADIUS:
			node.queue_free()
			n += 1
	return n


static func _derived(slot: int, amount: int, id: StringName, origin: StringName) -> DamageInfo:
	var info := DamageInfo.from_player(slot, amount, id)
	info.derived = true
	info.origin = origin
	return info


## Fer lesté : la zone étourdit brièvement les ennemis ORDINAIRES touchés (jamais un chef ni un
## coup déjà actif ; jamais un combattant non engagé).
const HEAVY_STAGGER: float = 0.4


static func heavy_stagger(hero: Hero, enemies: Array[Enemy]) -> void:
	if hero.predicting or not hero.loadout.has(&"fer_leste"):
		return
	for e: Enemy in enemies:
		if not Combat.same_world(hero, e) or e is TierBoss or e is BossDraft or not e.is_alive() or e.phase == Enemy.Phase.ACTIVE:
			continue
		if e is FactionUnit and not (e as FactionUnit).accepts_indirect_damage():
			continue
		e.phase = Enemy.Phase.STAGGER
		e.phase_time = HEAVY_STAGGER
		e.current = null
