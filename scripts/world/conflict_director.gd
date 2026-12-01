class_name ConflictDirector
extends Node
## Mise en scène autonome d'un épisode du conflit dans le carrefour (HÔTE / SOLO uniquement).
## Fait apparaître la réserve et les deux camps déjà aux prises, arbitre le premier engagement
## hostile de l'équipe (ordre déterministe), suit les pertes et déclare l'issue de la bataille.
## Ne décide RIEN par dialogue : les joueurs prennent parti uniquement par leurs coups.
## Si l'équipe s'en va avant la fin, l'issue est calculée hors présence (resolve_offscreen).

signal resolved(state: ConflictState)
signal engaged(state: ConflictState)

## Disposition dans le carrefour [P] : réserve au sol à l'ouest (sous le point d'observation de
## la route A), assaillants venus de l'est, fuite des porteurs par le bord est (arrivée de la route B).
const RESERVE_X: float = 300.0
const GROUND_Y: float = 320.0
const DEFENDER_X: float = 290.0
const RAIDER_X: float = 470.0
const CARRIER_X: float = 640.0
const ESCAPE_X: float = 1084.0
## Poste du guetteur (pieds) : passerelle est du carrefour (820..960, y 264) [P].
const LOOKOUT_POS := Vector2(890, 264)
## Durée maximale d'un épisode sur place avant repli des assaillants (calcul de forces) [T].
const TIME_LIMIT: float = 80.0
## Avantage d'initiative des assaillants dans le calcul hors présence [T].
const RAID_BONUS: float = 1.3
## Cuves affichées (charges) ; le niveau suit l'eau du monde.
const RESERVE_CAPACITY: int = 6
## Vue de proximité, dans la liste des acteurs du Carrefour uniquement.
const WITNESS_RANGE: float = 160.0

var state: ConflictState
var reserve: WaterReserve
var units: Array[FactionUnit] = []
var elapsed: float = 0.0

var _actors: Node2D
## Poste du guetteur et sortie des porteurs du secteur courant : ceux ci-dessus en J7 ; le carrefour creusé (J8)
## les déplace (sa passerelle est devient un gradin collé à la paroi), voir SiteDug.
var _lookout_pos: Vector2 = LOOKOUT_POS
var _escape_x: float = ESCAPE_X
var _pending: Array[Dictionary] = []
var _tick: int = 0
## Coups isolés reçus par un membre. Seule sa sortie vivante valide son rapport.
var _reports: Dictionary = {}


func _ready() -> void:
	# Après les héros, ennemis et projectiles : tous les coups de l'image sont connus avant l'arbitrage.
	process_physics_priority = Combat.PRIORITY_PROJECTILE + 10


## Prépare la scène : forces déterminées par le plan (état du monde), positions légèrement
## variées par une graine déterministe.
func start(p_state: ConflictState, actors: Node2D, layout: Dictionary = {}) -> void:
	_lookout_pos = layout.get("lookout", LOOKOUT_POS)
	_escape_x = float(layout.get("escape_x", ESCAPE_X))
	state = p_state
	if state.knowledge.is_empty():
		state.track_knowledge()
	state.witnessed = true
	_actors = actors
	var plan: Dictionary = state.plan
	var rng := RandomNumberGenerator.new()
	rng.seed = int(plan.get("seed", 1))
	reserve = WaterReserve.new()
	reserve.position = Vector2(RESERVE_X, GROUND_Y)
	# Niveau des cuves = eau réellement détenue par les défenseurs (état du monde).
	reserve.setup(state.defender, RESERVE_CAPACITY, int(plan.get("reserve_loads", RESERVE_CAPACITY)))
	actors.add_child(reserve)
	for i: int in int(plan["garrison"]):
		var u := _spawn(state.defender, FactionUnit.Role.DEFENDER, DEFENDER_X - 30.0 + i * 34.0 + rng.randf_range(-6, 6))
		u.post_x = u.position.x
	for i: int in int(plan["raiders"]):
		_spawn(state.attacker, FactionUnit.Role.RAIDER, RAIDER_X + i * 26.0 + rng.randf_range(-8, 8))
	for i: int in int(plan["carriers"]):
		_spawn(state.attacker, FactionUnit.Role.CARRIER, CARRIER_X + i * 30.0 + rng.randf_range(-6, 6))
	# Guetteur des défenseurs sur la passerelle est (au-dessus de la sortie des porteurs, près de
	# l'arrivée de la route B) : depuis B, les défenseurs sont atteignables sans traverser la mêlée.
	var lk := _spawn(state.defender, FactionUnit.Role.DEFENDER, _lookout_pos.x)
	lk.position = _lookout_pos
	lk.post_x = _lookout_pos.x
	lk.lookout = true
	lk.facing = -1


func _spawn(f: StringName, role: FactionUnit.Role, x: float) -> FactionUnit:
	var u := FactionUnit.new()
	u.configure(f, role)
	u.director = self
	u.position = Vector2(x, GROUND_Y)
	u.escape_x = _escape_x
	u.facing = 1 if f == state.defender else -1
	_actors.add_child(u)
	u.struck_by_player.connect(_on_struck_by_player)
	u.defeated.connect(_on_unit_defeated)
	u.carried_out.connect(_on_carried_out)
	units.append(u)
	return u


func _on_struck_by_player(unit: FactionUnit, slot: int, witnesses: Dictionary) -> void:
	state.team_hits[unit.faction] = int(state.team_hits.get(unit.faction, 0)) + 1
	_record_knowledge(unit, witnesses)
	state.record_offense(unit.faction, slot, _tick / float(Engine.physics_ticks_per_second))
	if not state.is_engaged():
		_pending.append({"slot": slot, "target": unit.faction})


func witnesses_to(target: FactionUnit) -> Dictionary:
	var seen: Dictionary = {}
	for witness: FactionUnit in units:
		if witness == target or not is_instance_valid(witness) or not witness.is_alive():
			continue
		if witness.global_position.distance_squared_to(target.global_position) <= WITNESS_RANGE * WITNESS_RANGE:
			seen[witness.faction] = true
	return seen


func _record_knowledge(target: FactionUnit, seen: Dictionary) -> void:
	if seen.has(WorldState.opposing(target.faction)):
		state.remember_hit("debt", target.faction, state.resolved)
	if seen.has(target.faction):
		state.remember_hit("grudge", target.faction, state.resolved)
	elif target.is_alive():
		var id := target.get_instance_id()
		var report: Dictionary = _reports.get(id, {})
		report[state.resolved] = int(report.get(state.resolved, 0)) + 1
		_reports[id] = report


func _on_unit_defeated(enemy: Enemy) -> void:
	var u := enemy as FactionUnit
	if u == null:
		return
	_reports.erase(u.get_instance_id())
	if u.faction == state.attacker:
		state.attacker_losses += 1
	else:
		state.defender_losses += 1
	if u.carrying and reserve != null:
		reserve.give_back()  # l'outre tombe : l'eau reste au carrefour
		u.carrying = false


func _on_carried_out(u: FactionUnit) -> void:
	if not u.is_alive() or not units.has(u):
		return
	var id := u.get_instance_id()
	var report: Dictionary = _reports.get(id, {})
	for late: bool in report:
		state.remember_hit("grudge", u.faction, late, report[late])
	_reports.erase(id)
	if not state.resolved:
		state.loads += 1
	units.erase(u)
	u.remove_from_group(&"faction_units")
	u.remove_from_group(Combat.THREAT_GROUP)
	u.queue_free()


func _arbitrate_pending() -> void:
	if not _pending.is_empty():
		var was_engaged: bool = state.is_engaged()
		state.arbitrate(_pending, _tick)
		_pending.clear()
		if not was_engaged and state.is_engaged():
			_announce_engagement()


func _physics_process(delta: float) -> void:
	_tick += 1
	_arbitrate_pending()
	if state.resolved:
		return
	elapsed += delta
	var defenders: int = _alive(state.defender, -1, false)  # le guetteur ne garde pas la réserve
	var raiders: int = _alive(state.attacker, FactionUnit.Role.RAIDER)
	var carriers: int = _alive(state.attacker, FactionUnit.Role.CARRIER)
	if defenders == 0:
		state.sacked = true
		_finish(state.attacker, "battle")
	elif state.loads >= int(state.plan["loads_to_win"]):
		_finish(state.attacker, "battle")
	elif raiders == 0 and carriers == 0:
		_finish(state.defender, "battle")
	elif elapsed >= TIME_LIMIT:
		_finish(_force_winner(), "battle")


func _alive(f: StringName, role: int, count_lookout: bool = true) -> int:
	var n: int = 0
	for u: FactionUnit in units:
		if is_instance_valid(u) and u.is_alive() and u.faction == f and (role < 0 or u.role == role) and (count_lookout or not u.lookout):
			n += 1
	return n


## Rapport de forces (PV restants) avec avantage d'initiative des assaillants.
func _force_winner() -> StringName:
	var att: float = state.loads * 40.0
	var def: float = 0.0
	for u: FactionUnit in units:
		if not is_instance_valid(u) or not u.is_alive() or u.lookout:
			continue
		var w: float = float(u.health.hp) if u.role != FactionUnit.Role.CARRIER else 10.0
		if u.faction == state.attacker:
			att += w
		else:
			def += w
	return state.attacker if att * RAID_BONUS >= def else state.defender


## Les héros quittent le carrefour (ou tombent) avant la fin : l'épisode se termine sans eux.
func resolve_offscreen() -> void:
	if state != null and not state.resolved:
		_arbitrate_pending()
		_finish(_force_winner(), "offscreen")


## Épisode jamais vu (équipe tombée avant le carrefour) : forces du plan, mêmes règles.
static func resolve_unwitnessed(s: ConflictState) -> void:
	if s.resolved:
		return
	var p: Dictionary = s.plan
	var att: float = int(p["raiders"]) * float(FactionUnit.ROLE_STATS[FactionUnit.Role.RAIDER]["hp"]) + int(p["carriers"]) * 10.0
	var def: float = int(p["garrison"]) * float(FactionUnit.ROLE_STATS[FactionUnit.Role.DEFENDER]["hp"])
	s.attacker_losses = 1
	s.defender_losses = 1
	s.resolve(s.attacker if att * RAID_BONUS >= def else s.defender, "offscreen")


func _finish(winner: StringName, where: String) -> void:
	state.resolve(winner, where)
	# Fin de l'épisode : les assaillants repartent par l'est (avec leur butin s'ils l'ont emporté),
	# les défenseurs survivants regagnent leur poste. L'hostilité envers l'équipe demeure.
	for u: FactionUnit in units:
		if is_instance_valid(u) and u.is_alive() and u.faction == state.attacker:
			u.retreating = true
	resolved.emit(state)


## Bascule « indécis → camp » : l'arène l'annonce par un fait observable (pas de choix).
func _announce_engagement() -> void:
	engaged.emit(state)
