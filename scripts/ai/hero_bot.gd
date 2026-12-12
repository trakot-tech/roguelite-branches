class_name HeroBot
extends Node
## Pilote automatique d'un héros, réservé aux tests en situation, aux rapports d'équilibrage
## et à la vidéo de démonstration. Ce n'est pas une IA de jeu ni un compagnon.
## Il n'a accès qu'à ce qu'un joueur voit : les télégraphes exposés par get_threats(),
## et ne réagit qu'après un délai de réaction humain. Il écrit uniquement dans HeroIntent.

const HERO_HALF := Vector2(7, 15)
const SABREUR_RANGE: float = 24.0
const MAGE_MIN: float = 70.0
const MAGE_MAX: float = 160.0
const DANGER_MARGIN: float = 4.0

@export var hero: Hero
## Délai entre l'apparition d'un télégraphe et la première réaction [T].
@export var reaction_delay: float = 0.25
@export var offense_enabled: bool = true
@export var defense_enabled: bool = true
## V2.3 : le bot utilise aussi la technique rapide et l'ultime. Désactivé par défaut : les mesures V1 restent comparables.
@export var use_techniques: bool = false
## Erreur d'appréciation du timing (± s), tirée une fois par danger : un humain lit une barre
## qui se remplit, pas un chronomètre au centième.
@export var timing_noise: float = 0.08
@export var noise_seed: int = 7

var _rng := RandomNumberGenerator.new()
var _noise: Dictionary = {}

var last_action: String = ""
## Frames passées par catégorie (attaque / défense / approche…) pour les rapports.
var action_frames: Dictionary = {}

var _clock: float = 0.0
var _first_seen: Dictionary = {}
var _jump_hold: float = 0.0
## Intention écrite par le bot : celle du héros, ou une intention relais (test réseau : le bot
## de l'hôte calcule, l'invité renvoie l'intention par le VRAI canal réseau).
var out_intent: HeroIntent
var _out: HeroIntent


func _ready() -> void:
	# Doit écrire l'intention AVANT le _physics_process du héros.
	process_physics_priority = Combat.PRIORITY_BOT
	_rng.seed = noise_seed
	if hero != null:
		hero.use_device_input = false


func _physics_process(delta: float) -> void:
	if hero == null or not is_instance_valid(hero):
		return
	_out = out_intent if out_intent != null else hero.intent
	var it := _out
	if hero.is_dead() or hero.absent:
		it.move = 0.0
		it.interact_held = false
		it.attack_held = false
		return
	_clock += delta
	it.move = 0.0
	it.aim = Vector2.ZERO
	it.shoot = 0
	it.attack_held = false
	it.interact_held = false
	_jump_hold = maxf(_jump_hold - delta, 0.0)
	it.jump_held = _jump_hold > 0.0
	if hero.is_on_floor() and _jump_hold <= 0.0:
		_defensive_jump = false
		_defensive_jump_direction = 0.0
	var handled: bool = false
	# Debout dans un danger de sol (ronces, braises armées) : en sortir d'abord, sauf menace
	# imminente (un joueur ne reste pas à esquiver sur place dans les épines).
	var threats := _visible_threats()
	var imminent: bool = threats.any(func(th: Dictionary) -> bool: return float(th["time_to_hit"]) < 0.25 and (th["rect"] as Rect2).grow(6.0).has_point(hero.global_position + Vector2(0, -12)))
	if _nav_committed():
		# J8 : un mouvement de navigation planifié (saut, élan) n'est pas interrompu par l'esquive ni l'attaque :
		# les rejouer à moitié le fait rater (le bot retombait au point de départ sous le feu d'un lanceur).
		_navigate(delta)
		var cat0: String = last_action.get_slice(" ", 0)
		action_frames[cat0] = int(action_frames.get(cat0, 0)) + 1
		return
	if not imminent and _leave_hazard():
		handled = true
	elif defense_enabled:
		handled = _defend(threats)
	if not handled and _lair_jump_direction != 0.0:
		if not hero.is_on_floor() or _jump_hold > 0.0:
			it.move = _lair_jump_direction
			return
		_lair_jump_direction = 0.0
	if handled:
		if offense_enabled and not it.dodge_pressed:
			_keep_firing()
	elif _leave_hazard():
		pass
	elif revive_partner and _revive_ally():
		pass
	elif offense_enabled and _attack_descent_target():
		pass
	elif offense_enabled and (nav_arena == null or _enemy_engaged()):
		_attack()
	elif nav_arena != null:
		_navigate(delta)
	var category: String = last_action.get_slice(" ", 0)
	action_frames[category] = int(action_frames.get(category, 0)) + 1


# --- Navigation (tests de parcours) ----------------------------------------------
## Le bot suit le chemin de surfaces calculé par RunGraph (sauts simples uniquement) vers le
## prochain point de son plan, puis vers la sortie visée. Il combat les ennemis proches et à
## sa hauteur, relève son partenaire à terre. Outil de TEST : pas une IA de compagnon.

## Arène dont on lit le secteur courant (active la navigation).
var nav_arena: TestArena
## Points à visiter dans ce secteur (détours), puis sortie à atteindre.
var nav_points: Array[Vector2] = []
var nav_gate: StringName = &""
var revive_partner: bool = true
## Conflit (tests) : communauté que ce bot attaque volontairement (&"" = n'intervient pas).
## Il se défend toujours contre les combattants qui lui sont hostiles (marque -1).
var engage_faction: StringName = &""
## Demi-largeur du corps + marge, pour juger qu'on est vraiment hors d'un danger de sol.
const HAZARD_BODY_MARGIN: float = 9.0
const ENGAGE_RANGE: float = 170.0
const ENGAGE_HEIGHT: float = 40.0
const POINT_REACHED: float = 10.0
var _last_pos: Vector2 = Vector2.ZERO
var _stuck_time: float = 0.0
var _air_target_x: float = NAN
## Vrai si le saut en cours sert à éviter un danger (la défense garde alors la main en l'air).
var _defensive_jump: bool = false
var _defensive_jump_direction: float = 0.0
var _lair_jump_direction: float = 0.0


func set_plan(points: Array[Vector2], gate: StringName) -> void:
	nav_points = points.duplicate()
	nav_gate = gate
	_air_target_x = NAN
	_lair_jump_direction = 0.0
	_edge = {}
	_runup = {}


## Ennemi vivant assez proche et à notre hauteur pour être combattu.
func _enemy_engaged() -> bool:
	var e := _nearest_enemy()
	if e == null:
		return false
	if nav_arena != null and nav_arena.encounter == BiomeLayout.DESCENTE:
		if hero.data.kind == HeroData.Kind.MAGE or (e is Beast and (e as Beast).flying):
			return false
	# Ce boss garde sa position derrière les piliers. La porte verrouillée
	# ne fournit aucun point d’approche et le graphe omet les blocs destructibles.
	if e is Geolier and nav_arena != null and nav_arena.encounter in [SectorDefs.LAIR, BiomeLayout.BOSS]:
		return true
	var near: bool = absf(e.global_position.x - hero.global_position.x) <= ENGAGE_RANGE \
		and absf(e.global_position.y - hero.global_position.y) <= ENGAGE_HEIGHT
	if not near:
		return false
	# J8 : terrain sculpté — un ennemi proche peut être derrière un mur. On ne l'engage qu'avec une
	# ligne de vue ; le Sabreur, en plus, seulement s'il peut l'atteindre par un court trajet.
	var sim: ReachSim = nav_arena.nav_sim() if nav_arena != null else null
	if sim == null:
		return true
	if not _line_of_sight(sim.grid, hero.global_position + Vector2(0, -14), e.global_position + Vector2(0, -12)):
		return false
	if hero.data.kind == HeroData.Kind.MAGE and absf(e.global_position.y - hero.global_position.y) > 16.0:
		return false  # tirs horizontaux : un ennemi à un autre étage (sous la corniche) n'est pas touché, on poursuit la traversée
	if hero.data.kind == HeroData.Kind.SABREUR:
		var a := _spot_under(sim, hero.global_position)
		var b := sim.nearest_spot(e.global_position)
		if a.x < 0 or b.x < 0:
			return false
		var p := sim.path(a, b, false)
		if p.is_empty() or p.size() > 12:
			return false
	_track_engagement(e)
	return true


## Garde-fou de test : un ennemi engagé qui ne perd aucun PV pendant ENGAGE_STALL_S (tireur inatteignable, tirs qui
## n'arrivent pas, mur) est ignoré ENGAGE_IGNORE_S : le bot reprend sa traversée au lieu de s'y épuiser.
const ENGAGE_STALL_S: float = 8.0
const ENGAGE_IGNORE_S: float = 25.0
var _eng_id: int = 0
var _eng_hp: int = 0
var _eng_since: float = 0.0
var _ignore: Dictionary = {}


func _ignored_until(e: Enemy) -> float:
	return float(_ignore.get(e.get_instance_id(), -1.0))


func _track_engagement(e: Enemy) -> void:
	var id: int = e.get_instance_id()
	if e.health == null:
		return
	if id != _eng_id or e.health.hp < _eng_hp:
		_eng_id = id
		_eng_hp = e.health.hp
		_eng_since = _clock
	elif _clock - _eng_since > ENGAGE_STALL_S and not (e is FactionUnit):
		_ignore[id] = _clock + ENGAGE_IGNORE_S
		_eng_id = 0


func _line_of_sight(grid: TerrainGrid, a: Vector2, b: Vector2) -> bool:
	var n: int = maxi(1, int(a.distance_to(b) / 4.0))
	for i: int in range(1, n):
		var c := grid.to_cell(a.lerp(b, float(i) / n))
		if grid.is_solid(c.x, c.y):
			return false
	return true


## Tests de boucle complète (J6) : ramasser ses propres récompenses accessibles (piédestaux),
## y compris une trace du phénomène quand l'affleurement la rend atteignable.
var collect_rewards: bool = false
var approach_locked_gate_enemies: bool = false
const REWARD_GIVE_UP: float = 15.0
var _reward_tries: Dictionary = {}


func _reward_step(delta: float) -> bool:
	for node: Node in get_tree().get_nodes_in_group(&"pedestals"):
		var p := node as RewardPedestal
		if p == null or (p.owner_slot != hero.player_slot and p.owner_slot != RewardPedestal.FREE_SLOT) or p.is_taken or p.refused or p.is_queued_for_deletion():
			continue
		if p.offer_kind == &"relic" and hero.loadout.is_full():
			continue
		var id: int = p.get_instance_id()
		if float(_reward_tries.get(id, 0.0)) > REWARD_GIVE_UP:
			continue
		if p.is_on_it(hero) and hero.is_on_floor():
			_out.interact_held = true
			last_action = "recompense"
			return true
		var def: Dictionary = nav_arena.effective_def()
		var tsim: ReachSim = nav_arena.nav_sim()
		if tsim != null:
			var a := _spot_under(tsim, hero.global_position)
			var b := tsim.nearest_spot(p.global_position)
			if a.x < 0 or b.x < 0 or tsim.path(a, b, false).is_empty():
				continue
		elif RunGraph.surface_path(def, hero.global_position, p.global_position, false).is_empty():
			continue  # pas atteignable maintenant (trace hors affleurement)
		_reward_tries[id] = float(_reward_tries.get(id, 0.0)) + delta
		_go_to(p.global_position, delta)
		return true
	return false


func _navigate(delta: float) -> void:
	if collect_rewards and _reward_step(delta):
		return
	var goal: Vector2
	if not nav_points.is_empty():
		goal = nav_points[0]
		if hero.global_position.distance_to(goal) <= POINT_REACHED and hero.is_on_floor():
			nav_points.pop_front()
			return
	else:
		var gate := nav_arena.gate_by_id(nav_gate)
		if gate == null or not gate.is_open:
			if gate != null and (approach_locked_gate_enemies or nav_arena.encounter == BiomeLayout.DESCENTE):
				var target := _nearest_enemy()
				if is_instance_valid(target):
					if nav_arena.encounter == BiomeLayout.DESCENTE:
						_approach_descent_enemy(target, delta)
						return
					_go_to(target.global_position, delta)
					return
			if offense_enabled:
				_attack()
			return
		goal = RunGraph.gate_foot(gate.data)
		# En plein saut sur terrain généré, frôler la porte ne coupe pas le mouvement.
		if gate.contains(hero) and (hero.is_on_floor() or nav_arena.nav_sim() == null):
			last_action = "attend (sortie)"
			return
	if nav_arena.encounter in [SectorDefs.LAIR, BiomeLayout.BOSS] and hero.is_on_floor():
		var toward: float = signf(goal.x - hero.global_position.x)
		if _lair_breakable_ahead(toward):
			_advance_in_lair(toward)
			return
	_go_to(goal, delta)


## Dans la Descente, une cible mobile (vol, recul, chute) peut quitter les appuis du graphe.
func _approach_descent_enemy(target: Enemy, delta: float) -> void:
	var sim := nav_arena.nav_sim()
	if sim == null:
		_go_to(target.global_position, delta)
		return
	if _nav_committed():
		_go_to_terrain(sim, hero.global_position, delta)
		return
	if not hero.is_on_floor():
		return
	var current := _spot_under(sim, hero.global_position)
	if not sim.spots.has(current):
		_go_to_terrain(sim, target.global_position, delta)
		return
	var mage: bool = hero.data.kind == HeroData.Kind.MAGE
	var goal := _descent_combat_spot(sim, current, MageKit._aim_point(target), mage,
		hero.global_position, hero.facing)
	if not sim.spots.has(goal):
		var post: Vector2 = target.get_meta(TestArena.ROOM_POST, target.global_position)
		goal = _spot_under(sim, post)
	if sim.spots.has(goal):
		_go_to_terrain(sim, sim.spots[goal], delta)


func _descent_combat_spot(sim: ReachSim, current: Vector2i, aim_point: Vector2, mage: bool,
		actual_feet: Vector2 = Vector2.INF, facing: int = 1) -> Vector2i:
	var reachable := sim.human_runs(current)
	var best := Vector2i(-1, -1)
	var best_score: float = INF
	for spot: Vector2i in sim.spots:
		if not reachable.has(sim.runs[spot]) or sim.hazard_spots.has(spot):
			continue
		var feet: Vector2 = sim.spots[spot]
		var dx: float = absf(aim_point.x - feet.x)
		var dy: float = aim_point.y - feet.y
		if mage:
			if dx > MAGE_MAX or absf(dy) > 140.0:
				continue
			# Un appui à moins de 3 px sur la même bande ne déclenche aucun déplacement.
			if sim.runs[spot] == sim.runs[current] and absf(feet.x - actual_feet.x) <= 3.0:
				continue
		elif dx > (20.0 if dy < -24.0 else SABREUR_RANGE) or dy > 4.0 or dy < -90.0:
			continue
		var score: float = feet.distance_to(sim.spots[current]) + (dx if not mage else absf(dx - MAGE_MIN))
		if score >= best_score:
			continue
		if mage:
			if _descent_mage_aim(sim.grid, feet, facing, aim_point) == 0:
				continue
		elif not _line_of_sight(sim.grid, feet + Vector2(0, -14), aim_point):
			continue
		best = spot
		best_score = score
	return best


## La commande de tir peut retourner le Mage AVANT l'émission. Valider le tir
## depuis la bouche correspondante avec la direction encodée et la largeur du projectile.
func _descent_mage_aim(grid: TerrainGrid, feet: Vector2, facing: int, aim_point: Vector2) -> int:
	for side: int in [facing, -facing]:
		var muzzle := feet + Vector2(side * MageKit.MUZZLE.x, MageKit.MUZZLE.y)
		var shot := aim_point - muzzle
		var encoded := HeroIntent.encode_aim(shot)
		if encoded == 0 or shot.length_squared() > MAGE_MAX * MAGE_MAX:
			continue
		var direction := Vector2.from_angle(TAU * float(encoded - 1) / HeroIntent.AIM_STEPS)
		var fired_side: int = int(signf(direction.x)) if absf(direction.x) > 0.1 else facing
		if fired_side != side:
			continue
		var end := muzzle + direction * shot.length()
		if _descent_bolt_clear(grid, muzzle, end):
			return encoded
	return 0


func _descent_bolt_clear(grid: TerrainGrid, muzzle: Vector2, end: Vector2) -> bool:
	var steps := maxi(1, ceili(muzzle.distance_to(end) / 2.0))
	for step: int in range(steps + 1):
		var center := muzzle.lerp(end, float(step) / steps)
		# Tester le cercle contre les cellules rocheuses voisines, y compris au départ.
		var radius := Projectile.RADIUS
		var first := grid.to_cell(center - Vector2.ONE * radius)
		var last := grid.to_cell(center + Vector2.ONE * radius)
		for y: int in range(first.y, last.y + 1):
			for x: int in range(first.x, last.x + 1):
				if not grid.is_solid(x, y):
					continue
				var cell := grid.cell_rect(x, y)
				if center.distance_squared_to(center.clamp(cell.position, cell.end)) <= radius * radius:
					return false
	return true


func _attack_descent_target() -> bool:
	if nav_arena == null or nav_arena.encounter != BiomeLayout.DESCENTE:
		return false
	var target := _nearest_enemy()
	if not is_instance_valid(target):
		return false
	var offset := MageKit._aim_point(target) - hero.global_position
	var flying: bool = target is Beast and (target as Beast).flying
	if hero.data.kind == HeroData.Kind.MAGE:
		var terrain := nav_arena.nav_sim()
		if terrain == null:
			return false
		var shot := _descent_mage_aim(terrain.grid, hero.global_position, hero.facing, MageKit._aim_point(target))
		if shot == 0:
			return false
		_track_engagement(target)
		if _ignored_until(target) > _clock:
			return false
		_out.shoot = shot
		_out.attack_pressed = true
		_out.attack_held = true
		var distance := absf(offset.x) - target.body_size.x / 2.0
		_use_techniques(distance < MageKit.STAR_REACH + 40.0 and absf(offset.y) < 30.0, true)
		last_action = "tir (visé)"
		return true
	if not flying or hero.data.kind != HeroData.Kind.SABREUR:
		return false
	if absf(offset.x) > 20.0 or offset.y < -90.0 or offset.y > 28.0:
		return false
	var sim := nav_arena.nav_sim()
	if sim == null or not _line_of_sight(sim.grid, hero.global_position + Vector2(0, -14), MageKit._aim_point(target)):
		return false
	if offset.y < -48.0:
		if hero.is_on_floor():
			_jump()
	else:
		var vertical: float = -1.0 if offset.y < -23.0 else (1.0 if offset.y > 1.0 else 0.0)
		_out.aim = Vector2(0, vertical)
		if vertical == 0.0:
			_out.move = signf(offset.x) * 0.25
		_out.attack_pressed = true
	last_action = "attaque (volant)"
	return true


## Se rendre à un point par le chemin de surfaces (sans ronces si possible).
func _go_to(goal: Vector2, delta: float) -> void:
	# J8 : secteur généré — graphe du validateur (mouvements rejouables), pas le graphe de surfaces.
	var sim: ReachSim = nav_arena.nav_sim() if nav_arena != null else null
	if sim != null:
		_go_to_terrain(sim, goal, delta)
		return
	var def: Dictionary = nav_arena.effective_def()
	var surfs := RunGraph.surfaces(def)
	var path := RunGraph.surface_path(def, hero.global_position, goal, true)
	if path.is_empty():
		path = RunGraph.surface_path(def, hero.global_position, goal, false)
	var pos := hero.global_position
	# Détection de blocage : petit saut pour se dégager.
	if pos.distance_to(_last_pos) < 0.5 and hero.is_on_floor():
		_stuck_time += delta
	else:
		_stuck_time = 0.0
	_last_pos = pos
	if not hero.is_on_floor():
		if not is_nan(_air_target_x):
			_out.move = signf(_air_target_x - pos.x) if absf(_air_target_x - pos.x) > 3.0 else 0.0
		last_action = "navigation (air)"
		return
	if path.size() <= 1:
		_air_target_x = NAN
		_out.move = signf(goal.x - pos.x) if absf(goal.x - pos.x) > 4.0 else 0.0
		last_action = "navigation"
		if _stuck_time > 1.0:
			# Obstacle non cartographié (bloc fragile) : sauter PAR-DESSUS, vers le but.
			_air_target_x = goal.x
			_jump()
			_stuck_time = 0.0
		return
	var a: Rect2 = surfs[path[0]]["rect"]
	var b: Rect2 = surfs[path[1]]["rect"]
	var b_one_way: bool = surfs[path[1]]["one_way"]
	var a_one_way: bool = surfs[path[0]]["one_way"]
	var rise: float = a.position.y - b.position.y
	var lo: float = maxf(a.position.x, b.position.x)
	var hi: float = minf(a.end.x, b.end.x)
	var target_x: float
	last_action = "navigation"
	if rise > RunGraph.LEVEL_EPS:
		if b_one_way and hi - lo >= RunGraph.MIN_OVERLAP:
			# Sous la plateforme puis saut vertical à travers.
			target_x = clampf(pos.x, lo + 8.0, hi - 8.0)
			_out.move = signf(target_x - pos.x) if absf(target_x - pos.x) > 3.0 else 0.0
			if absf(target_x - pos.x) <= 6.0:
				_air_target_x = clampf(pos.x, b.position.x + 10.0, b.end.x - 10.0)
				_jump()
		else:
			# Saut depuis le bord, en direction de la surface visée.
			var dir: float = 1.0 if b.get_center().x > pos.x else -1.0
			var edge: float = a.end.x - 6.0 if dir > 0.0 else a.position.x + 6.0
			_out.move = dir
			var near_b: float = (b.position.x - pos.x) if dir > 0.0 else (pos.x - b.end.x)
			if absf(edge - pos.x) <= 24.0 or near_b <= 30.0:
				_air_target_x = clampf(pos.x + dir * 60.0, b.position.x + 10.0, b.end.x - 10.0)
				_jump()
	elif rise < -RunGraph.LEVEL_EPS:
		if hi - lo > 0.0 and a_one_way and pos.x >= b.position.x + 4.0 and pos.x <= b.end.x - 4.0:
			_out.aim = Vector2(0, 1)
			_out.jump_pressed = true  # bas + saut : descendre à travers la plateforme
			_air_target_x = pos.x
		else:
			target_x = clampf(pos.x, b.position.x + 10.0, b.end.x - 10.0)
			if hi - lo > 0.0:
				# Surface plus basse qui dépasse : sortir par le bord qui la surplombe.
				target_x = a.position.x - 10.0 if b.position.x < a.position.x - 4.0 else a.end.x + 10.0
			_out.move = signf(target_x - pos.x)
			_air_target_x = clampf(target_x, b.position.x + 10.0, b.end.x - 10.0)
			var gap: float = maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
			if gap > 40.0 and (absf(pos.x - a.end.x) < 16.0 or absf(pos.x - a.position.x) < 16.0):
				_jump()
	else:
		var dir2: float = 1.0 if b.get_center().x > pos.x else -1.0
		_out.move = dir2
		var gap2: float = maxf(0.0, maxf(b.position.x - a.end.x, a.position.x - b.end.x))
		if gap2 > 0.0 and (absf(pos.x - a.end.x) < 18.0 or absf(pos.x - a.position.x) < 18.0):
			_air_target_x = clampf(pos.x + dir2 * 70.0, b.position.x + 10.0, b.end.x - 10.0)
			_jump()
	if _stuck_time > 1.2:
		_jump()
		_stuck_time = 0.0


## --- Navigation J8 sur terrain généré -------------------------------------------------
## Le bot suit les étapes TOLÉRANTES du validateur : marcher jusqu'à l'appui de départ, rejouer la
## séquence d'entrées, reprendre depuis l'appui réellement atteint. Un mouvement raté est compté
## (nav_misses) ; raté trois fois, il est écarté et le chemin recalculé.

var debug_nav: bool = false
## Délai de retour d'une commande pour le pilote ENet qui observe la simulation hôte.
var nav_input_delay: float = 0.0


## Vrai pendant l'exécution d'un mouvement planifié sur terrain généré (saut en cours, élan lancé).
func _nav_committed() -> bool:
	if nav_arena == null or nav_arena.nav_sim() == null:
		return false
	if not _edge.is_empty():
		return true
	return not _runup.is_empty() and bool(_runup.get("running", false))


## Mouvements dont l'arrivée réelle n'est pas sur la bande prévue.
var nav_misses: Array = []
var _steps: Array = []
var _steps_goal := Vector2i(-9, -9)
var _steps_sim: ReachSim = null
var _fails: Dictionary = {}
var _banned_links: Dictionary = {}
var _edge: Dictionary = {}
var _edge_frame: int = 0
var _edge_from := Vector2i(-1, -1)
var _edge_stall: float = 0.0
var _runup: Dictionary = {}


func _go_to_terrain(sim: ReachSim, goal: Vector2, delta: float) -> void:
	if _steps_sim != sim:
		_edge = {}
		_runup = {}
	var pos := hero.global_position
	if not _edge.is_empty():
		_exec_edge(sim, delta)
		return
	if not _runup.is_empty():
		_step_runup(sim, delta)
		return
	if not hero.is_on_floor():
		last_action = "navigation (air)"
		return
	last_action = "navigation"
	if _steps_sim != sim:
		_steps_sim = sim
		_steps = []
		_steps_goal = Vector2i(-9, -9)
		_banned_links.clear()
		_fails.clear()
	var cur := _spot_under(sim, pos)
	var goal_k := sim.nearest_spot(goal)
	if goal_k.x < 0:
		goal_k = _spot_under(sim, goal)
	if cur.x < 0 or goal_k.x < 0:
		_out.move = signf(goal.x - pos.x) if absf(goal.x - pos.x) > 4.0 else 0.0
		last_action = "navigation (hors graphe)"
		return
	if sim.runs[cur] == sim.runs[goal_k]:
		_steps = []
		_out.move = signf(goal.x - pos.x) if absf(goal.x - pos.x) > 3.0 else 0.0
		return
	if _steps_goal != goal_k or _steps.is_empty() or sim.runs[_steps[0]["from"]] != sim.runs[cur]:
		var plan: Variant = sim.human_plan(cur, goal_k, _banned_links)
		_steps = plan if plan != null else _raw_steps(sim, cur, goal_k)
		_steps_goal = goal_k
		if debug_nav:
			print("    [nav] plan depuis %s : %d étapes%s" % [cur, _steps.size(), "" if plan != null else " (NON TOLÉRANT)"])
		if _steps.is_empty():
			last_action = "navigation (aucun chemin)"
			return
	var e: Dictionary = _steps[0]["e"]
	var from: Vector2i = _steps[0]["from"]
	var start: Vector2 = sim.spots[from]
	# Saut lancé : élan ; chute à petite vitesse : départ arrêté, direction tenue ensuite.
	if absf(float(e["vx0"])) > 100.0:
		_runup = {"e": e, "from": from, "start": start, "t": 0.0}
		_step_runup(sim, delta)
		return
	var dx: float = start.x - pos.x
	if absf(dx) > 2.0:
		_out.move = _nav_align_input(dx)
	elif absf(hero.velocity.x) > 12.0:
		_out.move = 0.0
	else:
		_begin_edge(sim, e, from)


## Repli quand aucun chemin tolérant n'existe (géométries anciennes) : chemin quelconque.
func _raw_steps(sim: ReachSim, a: Vector2i, b: Vector2i) -> Array:
	var out: Array = []
	var p := sim.path(a, b, false)
	for i: int in range(1, p.size()):
		var e := sim.edge_between(p[i - 1], p[i])
		if not e.is_empty() and e["kind"] != &"walk":
			out.append({"from": p[i - 1], "e": e})
	return out


func _step_runup(sim: ReachSim, delta: float) -> void:
	var e: Dictionary = _runup["e"]
	var start: Vector2 = _runup["start"]
	var dir: float = signf(float(e["vx0"]))
	var rel: float = (hero.global_position.x - start.x) * dir  # < 0 : en deçà de l'appui
	_runup["t"] = float(_runup["t"]) + delta
	last_action = "navigation (élan)"
	if not hero.is_on_floor() or float(_runup["t"]) > 6.0:
		_runup = {}
		return
	if _runup.get("running", false):
		if rel >= -0.5:
			var from: Vector2i = _runup["from"]
			_runup = {}
			_begin_edge(sim, e, from)
			return
		_out.move = dir
		return
	# Se placer deux cellules en deçà (l'élan n'est simulé que si elles existent).
	var back: float = rel + 15.0
	if absf(back) > 2.0:
		_out.move = _nav_align_input(-back * dir)
	elif absf(hero.velocity.x) < 12.0:
		_runup["running"] = true
		_out.move = dir


func _nav_align_input(distance: float) -> float:
	if nav_input_delay > 0.0:
		return clampf(distance / maxf(12.0, hero.data.run_speed * nav_input_delay * 2.0), -1.0, 1.0)
	return signf(distance) * (1.0 if absf(distance) > 12.0 else 0.3)


func _spot_under(sim: ReachSim, p: Vector2) -> Vector2i:
	var k := sim.nearest_spot(p)
	if k.x >= 0:
		return k
	var c := sim.grid.to_cell(p + Vector2(0, 0.5))
	for dy: int in [0, 1, -1]:
		for dx: int in [0, -1, 1, -2, 2, -3, 3]:
			if sim.spots.has(Vector2i(c.x + dx, c.y + dy)):
				return Vector2i(c.x + dx, c.y + dy)
	return Vector2i(-1, -1)


func _begin_edge(sim: ReachSim, e: Dictionary, from: Vector2i) -> void:
	_edge = e
	_edge_from = from
	_edge_frame = 0
	_edge_stall = 0.0
	_exec_edge(sim, 0.0)


func _exec_edge(sim: ReachSim, delta: float) -> void:
	var e := _edge
	_edge_stall += delta
	var start: Vector2 = sim.spots.get(_edge_from, hero.global_position)
	var dropped: bool = e["kind"] != &"fall" or hero.global_position.y > start.y + 2.0
	# Avec le relais ENet, les premiers pas du robot précèdent l'application du saut chez l'hôte.
	var can_have_landed: bool = _edge_stall >= nav_input_delay and _edge_frame > 3
	if (can_have_landed and hero.is_on_floor() and dropped) or _edge_stall > 3.0:
		var real := _spot_under(sim, hero.global_position)
		_edge = {}
		var target_run: int = sim.runs.get(e["to"], -1)
		if target_run >= 0 and sim.runs.get(real, -1) == target_run:
			if not _steps.is_empty():
				_steps.pop_front()
			return
		var source_run: int = sim.runs.get(_edge_from, -1)
		if source_run < 0 or target_run < 0:
			_steps = []
			return
		var key := Vector2i(source_run, target_run)
		_fails[key] = int(_fails.get(key, 0)) + 1
		nav_misses.append({"from": _edge_from, "to": e["to"], "reel": hero.global_position, "kind": e["kind"], "e": e})
		if debug_nav:
			print("    [nav] RATÉ %s %s -> %s, arrivé en %s" % [e["kind"], _edge_from, e["to"], hero.global_position])
		if _fails[key] >= 3:
			_banned_links[key] = true
		_steps = []
		return
	var move: float = 0.0
	for m: Array in e["moves"]:
		if int(m[0]) <= _edge_frame:
			move = float(m[1])
	_out.move = move
	var drop: bool = e["drop"]
	if _edge_frame == 0 and (int(e["hold"]) > 0 or drop):
		_out.jump_pressed = true
	if drop and _edge_frame == 0:
		_out.aim = Vector2(0, 1)
	_out.jump_held = _edge_frame < int(e["hold"])
	_jump_hold = 0.0
	last_action = "navigation (%s)" % e["kind"]
	_edge_frame += 1


var _leave_dir: float = 0.0
var _leave_frame: int = -1000
var _leave_since: int = 0


## Dans les ronces : en sortir par le bord le plus proche avant toute autre chose.
func _leave_hazard() -> bool:
	var generated: bool = nav_arena != null and nav_arena.nav_sim() != null
	if generated and not _edge.is_empty() and not hero.is_on_floor():
		return false  # en plein saut prévu : ne pas le casser
	# Tous les dangers de sol présents (ronces du secteur et sol brûlant temporaire).
	for node: Node in get_tree().get_nodes_in_group(&"hazards"):
		var r: Rect2 = (node as Hazard).rect
		# Marge = demi-largeur du corps : les dégâts portent sur tout le corps, pas sur les pieds.
		# Sur terrain généré, le plan ne pose jamais le corps dans les ronces mais peut prendre son élan
		# au ras : seul un vrai contact compte (une marge plus large s'opposerait au plan sans fin).
		var zone: Rect2 = r.grow_individual(6.0, 0.0, 6.0, 0.0) if generated else r.grow(HAZARD_BODY_MARGIN)
		if zone.has_point(hero.global_position + Vector2(0, -0.5 if generated else -2.0)):
			var to_left: float = hero.global_position.x - r.position.x
			var to_right: float = r.end.x - hero.global_position.x
			# Un côté choisi une fois (sinon oscillation au milieu de la fosse) ; saut contre le bord.
			if not generated:
				_out.move = -1.0 if to_left < to_right else 1.0
				last_action = "sort des ronces"
				return true
			var now: int = Engine.get_physics_frames()
			if _leave_frame < now - 30:
				_leave_dir = -1.0 if to_left < to_right else 1.0
				_leave_since = now
			elif now - _leave_since > 70:  # bord infranchissable : essayer l'autre
				_leave_dir = -_leave_dir
				_leave_since = now
			_leave_frame = now
			_out.move = _leave_dir
			if hero.is_on_floor() and hero.is_on_wall():
				_out.jump_pressed = true
			_out.jump_held = hero.velocity.y < 0.0 or _out.jump_pressed
			last_action = "sort des ronces"
			return true
	return false


## Partenaire à terre : s'en approcher et maintenir « interagir » (sans danger urgent).
func _revive_ally() -> bool:
	var ally: Hero = null
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and h != hero and h.is_dead():
			ally = h
	if ally == null:
		return false
	var d: float = ally.global_position.distance_to(hero.global_position)
	if d <= Hero.REVIVE_RANGE - 8.0 and hero.is_on_floor():
		_out.interact_held = true
		last_action = "releve"
		return true
	if nav_arena != null:
		_go_to(ally.global_position, get_physics_process_delta_time())
	else:
		_out.move = signf(ally.global_position.x - hero.global_position.x)
	last_action = "rejoint (relever)"
	return true


# --- Perception -----------------------------------------------------------

func hero_rect() -> Rect2:
	return Rect2(hero.global_position - Vector2(HERO_HALF.x, HERO_HALF.y * 2.0), HERO_HALF * 2.0)


func _visible_threats() -> Array[Dictionary]:
	var ready_threats: Array[Dictionary] = []
	var seen_now: Dictionary = {}
	for node: Node in get_tree().get_nodes_in_group(Combat.THREAT_GROUP):
		if not node.has_method("get_threats"):
			continue
		for t: Dictionary in node.get_threats():
			var key := "%d_%s" % [t["id"], t["kind"]]
			seen_now[key] = true
			if not _first_seen.has(key):
				_first_seen[key] = _clock
				_noise[key] = _rng.randf_range(-timing_noise, timing_noise)
			if _clock - float(_first_seen[key]) >= reaction_delay:
				var perceived: Dictionary = t.duplicate()
				perceived["time_to_hit"] = maxf(float(t["time_to_hit"]) + float(_noise[key]), 0.0)
				ready_threats.append(perceived)
	for key: String in _first_seen.keys():
		if not seen_now.has(key):
			_first_seen.erase(key)
			_noise.erase(key)
	return ready_threats


## Temps estimé avant que le danger n'atteigne le héros.
func _impact_time(t: Dictionary) -> float:
	var speed: float = t["speed"]
	var ttk: float = t["time_to_hit"]
	if speed <= 0.0:
		return ttk
	var source: Vector2 = t["source"]
	var dist: float = absf(hero.global_position.x - source.x)
	if t["kind"] == &"orb" or t["kind"] == &"volley":
		dist = (hero.global_position + Vector2(0, -15)).distance_to(source)
	return ttk + maxf(dist - 20.0, 0.0) / speed


# --- Défense --------------------------------------------------------------

func _defend(threats: Array[Dictionary]) -> bool:
	var me := hero_rect()
	if _jump_hold > 0.0 and _defensive_jump_direction != 0.0:
		_out.move = _defensive_jump_direction
		return true
	# La mesure en salle de test n'a pas d'arène de navigation.
	var checked_geoliers: Array[int] = []
	for threat: Dictionary in threats:
		var id: Variant = threat["id"]
		if not id is int or checked_geoliers.has(id):
			continue
		# L'émetteur peut avoir disparu depuis l'annonce : vérifier avant de le convertir.
		var emitter: Object = instance_from_id(id)
		if not is_instance_valid(emitter):
			continue
		var boss := emitter as Geolier
		if boss != null:
			checked_geoliers.append(id)
			if _defend_geolier(boss, threats, me):
				return true
	var urgent: Dictionary = {}
	var best_time: float = INF
	for t: Dictionary in threats:
		var rect: Rect2 = t["rect"]
		if not rect.grow(DANGER_MARGIN).intersects(me):
			continue
		var when: float = _impact_time(t)
		if when < best_time:
			best_time = when
			urgent = t
	if urgent.is_empty():
		# En l'air au-dessus d'un danger : garder le saut long.
		return _jump_hold > 0.0 and not hero.is_on_floor() and _defensive_jump
	var kind: StringName = urgent["kind"]
	var source: Vector2 = urgent["source"]
	var away: float = signf(hero.global_position.x - source.x)
	if away == 0.0:
		away = -float(hero.facing)
	match kind:
		&"charge", &"wave":
			# Sauter par-dessus au bon moment, sinon esquiver à travers.
			if hero.is_on_floor() and best_time <= 0.3 and best_time >= 0.08:
				_jump()
				_defensive_jump = true
				last_action = "saut (%s)" % kind
			elif best_time < 0.08 and hero.dodge_cd.is_ready():
				_dodge(-away)
				last_action = "esquive a travers (%s)" % kind
			return true
		&"orb", &"volley":
			if _pushing_through():
				# Tireur hors de portée (autre étage) pendant la traversée : on ne recule pas devant ses tirs (le bot
				# faisait des allers-retours sans fin), on n'esquive qu'au dernier moment, en avançant.
				if best_time < 0.18 and hero.dodge_cd.is_ready():
					_dodge(float(hero.facing))
					last_action = "esquive en avancant (%s)" % kind
					return true
				return false
			if best_time < 0.18 and hero.dodge_cd.is_ready():
				_dodge(away if not hero.is_on_wall() else -away)
				last_action = "esquive (%s)" % kind
			else:
				_out.move = away if not hero.is_on_wall() else -away
				last_action = "s'ecarte (%s)" % kind
			return true
		_:
			# Coup au corps à corps / frappe au sol : sortir de la zone.
			var rect: Rect2 = urgent["rect"]
			var exit_dist: float = (rect.end.x - me.position.x) if away > 0.0 else (me.end.x - rect.position.x)
			var escape_dist: float = exit_dist + DANGER_MARGIN + 1.0
			if _escape_blocked(away * escape_dist):
				return _escape_ground_attack([rect], me, best_time, away, String(kind))
			var can_walk: bool = exit_dist <= hero.data.run_speed * maxf(best_time - 0.05, 0.0)
			if not can_walk and hero.dodge_cd.is_ready():
				_dodge(away)
				last_action = "esquive (%s)" % kind
			else:
				_out.move = away
				last_action = "recule (%s)" % kind
			return true


## Les colonnes restent fixes. Choisir une issue praticable dans l'ensemble des marques,
## puis rester à l'abri jusqu'à l'impact si l'approche y ferait rentrer.
func _defend_geolier(boss: Geolier, threats: Array[Dictionary], body: Rect2) -> bool:
	var zones: Array[Rect2] = []
	var when: float = INF
	for threat: Dictionary in threats:
		var id: Variant = threat["id"]
		if id is int and id == boss.get_instance_id():
			zones.append(threat["rect"])
			when = minf(when, float(threat["time_to_hit"]))
	if zones.is_empty():
		return false
	var toward: float = signf(boss.global_position.x - hero.global_position.x)
	var approach := Rect2(body.position + Vector2(toward * 24.0, 0), body.size)
	for zone: Rect2 in zones:
		if zone.grow(DANGER_MARGIN).intersects(body):
			var away: float = -toward if toward != 0.0 else -float(hero.facing)
			return _escape_ground_attack(zones, body, when, away, "Geôlier")
	for zone: Rect2 in zones:
		if zone.grow(DANGER_MARGIN).intersects(approach):
			last_action = "attend (Geôlier)"
			return true
	return false


func _escape_blocked(travel: float) -> bool:
	return (hero.is_on_wall() and hero.get_wall_normal().x * travel < 0.0) \
		or hero.test_move(hero.global_transform, Vector2(travel, 0.0))


func _escape_ground_attack(zones: Array[Rect2], body: Rect2, when: float, away: float, label: String) -> bool:
	var exits: Array[float] = []
	var rise: float = 0.0
	for zone: Rect2 in zones:
		var danger := zone.grow(DANGER_MARGIN)
		if danger.intersects(body):
			rise = maxf(rise, body.end.y - danger.position.y + 1.0)
		var left: float = danger.position.x - body.end.x - 1.0
		var right: float = danger.end.x - body.position.x + 1.0
		if left < 0.0:
			exits.append(left)
		if right > 0.0:
			exits.append(right)

	var travel: float = 0.0
	var jump_travel: float = 0.0
	var apex_time: float = hero.data.jump_velocity / hero.data.gravity
	var lift: float = hero.data.jump_velocity * apex_time * 0.4
	var raised := hero.global_transform
	raised.origin.y -= lift
	var can_rise: bool = hero.is_on_floor() \
		and not hero.test_move(hero.global_transform, Vector2(0.0, -lift))
	for candidate: float in exits:
		var motion := Vector2(candidate, 0.0)
		var destination := Rect2(body.position + motion, body.size)
		if zones.any(func(zone: Rect2) -> bool: return zone.grow(DANGER_MARGIN).intersects(destination)):
			continue
		if not _escape_blocked(candidate):
			if travel == 0.0 or absf(candidate) < absf(travel):
				travel = candidate
		elif can_rise and not hero.test_move(raised, motion):
			if jump_travel == 0.0 or absf(candidate) < absf(jump_travel):
				jump_travel = candidate

	if travel != 0.0 and absf(travel) <= hero.data.run_speed * maxf(0.0, when - 0.08):
		_out.move = signf(travel)
		last_action = "dégage (%s)" % label
	elif travel == 0.0 and can_rise and rise <= lift and when >= apex_time * 0.75 and when <= apex_time:
		_jump()
		_defensive_jump = true
		last_action = "saut (%s)" % label
	elif travel == 0.0 and jump_travel != 0.0 and when >= apex_time + absf(jump_travel) / hero.data.run_speed:
		_defensive_jump_direction = signf(jump_travel)
		_out.move = _defensive_jump_direction
		_jump()
		_defensive_jump = true
		last_action = "saut par-dessus (%s)" % label
	elif when < hero.data.dodge_iframes * 0.75 and hero.dodge_cd.is_ready():
		var direction: float = signf(travel) if travel != 0.0 else away
		if travel == 0.0 and _escape_blocked(8.0 * direction):
			direction = -direction
		_dodge(direction)
		last_action = "esquive (%s)" % label
	elif travel != 0.0:
		_out.move = signf(travel)
		last_action = "dégage (%s)" % label
	else:
		last_action = "attend (%s)" % label
	return true


## Traversée d'un secteur généré sans ennemi à portée de combat : les tirs lointains ne font pas rebrousser chemin.
func _pushing_through() -> bool:
	return nav_arena != null and nav_arena.nav_sim() != null and not _enemy_engaged()


func _jump() -> void:
	_out.jump_pressed = true
	_out.jump_held = true
	_jump_hold = 0.4


func _dodge(direction: float) -> void:
	_out.move = direction
	_out.aim = Vector2(direction, 0)
	_out.dodge_pressed = true


# --- Attaque --------------------------------------------------------------

func _nearest_enemy() -> Enemy:
	var best: Enemy = null
	var best_d: float = INF
	var descent: bool = nav_arena != null and nav_arena.encounter == BiomeLayout.DESCENTE
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e == null or not e.is_alive() or _ignored_until(e) > _clock:
			continue
		var diff := e.global_position - hero.global_position
		var d: float = diff.length() if descent else absf(diff.x)
		if d < best_d:
			best_d = d
			best = e
	for node: Node in get_tree().get_nodes_in_group(&"faction_units"):
		var u := node as FactionUnit
		if u == null or not u.is_alive() or u.retreating:
			continue
		if u.faction != engage_faction and u.mark != -1:
			continue
		var du: float = absf(u.global_position.x - hero.global_position.x)
		if du < best_d and absf(u.global_position.y - hero.global_position.y) < 60.0:
			best_d = du
			best = u
	return best


## Le Mage continue de tirer en se déplaçant s'il fait déjà face à l'ennemi (mitraillage).
func _keep_firing() -> void:
	if hero.data.kind != HeroData.Kind.MAGE:
		return
	var target := _nearest_enemy()
	if target == null or not _clean_first_strike(target):
		return
	var toward: float = signf(target.global_position.x - hero.global_position.x)
	if target is Geolier and nav_arena != null and nav_arena.encounter in [SectorDefs.LAIR, BiomeLayout.BOSS]:
		_out.shoot = HeroIntent.encode_aim(MageKit._aim_point(target) - MageKit._muzzle(hero))
		_out.attack_held = MageKit._clear_shot(hero, target)
	elif toward == float(hero.facing):
		_out.attack_held = true


## Avant que l'équipe ait choisi son camp, un joueur qui veut soutenir une communauté vise :
## pas de tir si un combattant de l'AUTRE communauté est sur la trajectoire, pas d'attaque de zone
## près de lui (sinon le premier coup choisirait le mauvais camp). Outil de test.
func _clean_first_strike(target: Enemy) -> bool:
	if engage_faction == &"" or nav_arena == null or nav_arena.conflict == null or nav_arena.conflict.is_engaged():
		return true
	if not (target is FactionUnit):
		return true
	var hx: float = hero.global_position.x
	var lo: float = minf(hx, target.global_position.x) - 12.0
	var hi: float = maxf(hx, target.global_position.x) + 12.0
	for node: Node in get_tree().get_nodes_in_group(&"faction_units"):
		var u := node as FactionUnit
		if u == null or not u.is_alive() or u.faction == engage_faction:
			continue
		if absf(u.global_position.y - hero.global_position.y) < 34.0 and u.global_position.x >= lo and u.global_position.x <= hi:
			return false
	return true


func _zone_is_safe() -> bool:
	if engage_faction == &"" or nav_arena == null or nav_arena.conflict == null or nav_arena.conflict.is_engaged():
		return true
	for node: Node in get_tree().get_nodes_in_group(&"faction_units"):
		var u := node as FactionUnit
		if u != null and u.is_alive() and u.faction != engage_faction and u.global_position.distance_to(hero.global_position) < 130.0:
			return false
	return true


func _attack() -> void:
	var target := _nearest_enemy()
	if target == null:
		return
	var dx: float = target.global_position.x - hero.global_position.x
	var dist: float = absf(dx) - target.body_size.x / 2.0
	var toward: float = signf(dx) if dx != 0.0 else float(hero.facing)
	if not _clean_first_strike(target):
		# Trajectoire encombrée par l'autre camp : se replacer sans frapper.
		_out.move = 0.0 if _hazard_ahead(toward) else toward
		if hero.is_on_floor() and _stuck_time > 0.6:
			_jump()
		last_action = "vise (%s)" % target.name
		return
	var lair_geolier: bool = target is Geolier and nav_arena != null and nav_arena.encounter in [SectorDefs.LAIR, BiomeLayout.BOSS]
	if lair_geolier:
		var close_enough: bool = dist <= SABREUR_RANGE if hero.data.kind == HeroData.Kind.SABREUR else dist <= MAGE_MAX
		if not close_enough or not MageKit._clear_shot(hero, target):
			_advance_in_lair(toward)
			return
	var tsim: ReachSim = nav_arena.nav_sim() if nav_arena != null and not lair_geolier else null
	if hero.data.kind == HeroData.Kind.SABREUR:
		if dist > SABREUR_RANGE:
			if tsim != null and (absf(target.global_position.y - hero.global_position.y) > 6.0 or not _edge.is_empty()):
				_go_to_terrain(tsim, target.global_position, 1.0 / 60.0)  # J8 : contourner le relief
			else:
				_out.move = 0.0 if _hazard_ahead(toward) else toward
			last_action = "approche"
		else:
			_out.move = toward * 0.25
			_out.attack_pressed = true
			if hero.zone_cd.is_ready() and dist < 40.0 and _zone_is_safe():
				_out.zone_pressed = true
			_use_techniques(dist < 40.0, dist < 60.0 and not _hazard_ahead(toward))
			last_action = "combo"
	else:
		var grimoire_zone: bool = _uses_grimoire_zone(target)
		if grimoire_zone and _try_grimoire_zone(target, toward):
			return
		if dist > MAGE_MAX:
			_out.move = 0.0 if _hazard_ahead(toward) else toward
			last_action = "approche"
		elif dist < MAGE_MIN and not hero.is_on_wall() and not lair_geolier:
			_out.move = 0.0 if _hazard_ahead(-toward, true) else -toward
			_out.attack_held = float(hero.facing) == toward
			last_action = "recule"
		else:
			_out.move = toward * 0.25 if not lair_geolier or dist > MAGE_MIN else 0.0
			if lair_geolier:
				_out.shoot = HeroIntent.encode_aim(MageKit._aim_point(target) - MageKit._muzzle(hero))
			_out.attack_held = true
			_out.attack_pressed = true
			if not grimoire_zone and hero.zone_cd.is_ready() and dist > 30.0 and dist < 85.0 and _zone_is_safe():
				_out.zone_pressed = true
			_use_techniques(dist < MageKit.STAR_REACH + 40.0, true)
			last_action = "tir"


## Les piliers (48 px) et la caisse sont des corps physiques absents du graphe.
## Garder l'élan du saut jusqu'au sol pour ne pas se rasseoir sur le bord du bloc.
func _advance_in_lair(toward: float) -> void:
	_out.move = toward
	last_action = "approche (Geôlier)"
	if hero.is_on_floor() and hero.test_move(hero.global_transform, Vector2(toward * 14.0, 0)):
		_lair_jump_direction = toward
		_jump()


func _lair_breakable_ahead(toward: float) -> bool:
	var collision := KinematicCollision2D.new()
	return hero.test_move(hero.global_transform, Vector2(toward * 14.0, 0), collision) \
		and collision.get_collider() is Breakable


func _use_techniques(ultimate_ok: bool, tech_ok: bool) -> void:
	if not use_techniques:
		return
	if ultimate_ok and hero.ultimate_ready() and _zone_is_safe():
		_out.ultimate_pressed = true
	elif tech_ok and hero.tech_cd.is_ready():
		_out.tech_pressed = true


func _uses_grimoire_zone(target: Enemy) -> bool:
	return target is BossCretes and not (target as BossCretes).coop \
		and hero.loadout.has(&"grimoire_reactions") and hero.loadout.technique == &"" and Synergies._solo(hero)


## Les Crêtes refusent la brûlure : toucher avec la zone ouvre la réaction à un prochain trait.
func _try_grimoire_zone(target: Enemy, toward: float) -> bool:
	if not hero.zone_cd.is_ready() or target.phase == Enemy.Phase.ACTIVE or not _zone_is_safe():
		return false
	var offset: float = MageKit.ZONE_OFFSET
	if hero.loadout.has(&"lentille_du_puits"):
		offset += MageKit.WELL_LENS_OFFSET
	var center := hero.global_position + Vector2(toward * offset, -14.0)
	var box := target.body_rect()
	var future_motion: Vector2 = target.velocity * MageKit.ZONE_DELAY
	box.position += future_motion
	var closest := center.clamp(box.position, box.end)
	if center.distance_squared_to(closest) >= MageKit.ZONE_RADIUS * MageKit.ZONE_RADIUS:
		return false
	_out.attack_held = true
	if float(hero.facing) != toward:
		# La zone lit l'orientation courante. Le tir peut orienter le héros avant le prochain essai.
		_out.move = toward * 0.25
		_out.attack_pressed = true
		last_action = "vise (grimoire)"
	else:
		_out.zone_pressed = true
		last_action = "zone (grimoire)"
	return true


## Un joueur prudent n'avance pas dans des braises (danger temporaire) pour attaquer :
## il attend à son bord (les braises s'éteignent) ou attaque depuis là où il est. En reculant,
## il n'entre dans AUCUN danger (ronces comprises).
func _hazard_ahead(direction: float, include_permanent: bool = false) -> bool:
	if direction == 0.0 or not hero.is_on_floor():
		return false
	var probe := hero.global_position + Vector2(direction * 14.0, 0)
	for node: Node in get_tree().get_nodes_in_group(&"hazards"):
		var hz := node as Hazard
		# Seulement les dangers temporaires (ils s'éteignent) ; les ronces se franchissent par la navigation.
		var zone: Rect2 = hz.rect.grow(HAZARD_BODY_MARGIN)
		if (include_permanent or hz.is_temporary()) and zone.has_point(probe + Vector2(0, -2)) and not zone.has_point(hero.global_position + Vector2(0, -2)):
			return true
	return false
