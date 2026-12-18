class_name EnemyTactics
extends RefCounted
## Combat collectif ÉLÉMENTAIRE des ennemis de base (J7, première version) — pas une IA générale :
## trois règles lisibles et pédagogiques, chacune visible à l'écran.
## 1. Tour de rôle : un seul grunt PRÉPARE, PORTE ou RÉCUPÈRE d'un coup sur un même héros à la fois
##    (la récupération de l'un reste une vraie fenêtre de riposte, l'autre attend) ; un coup « vise »
##    un héros dès que sa zone le couvre (en coop, deux héros côte à côte ne prennent jamais deux
##    coups ensemble). Le grunt ne lance pas son coup si un projectile ou une autre attaque doit
##    frapper ce héros au même moment ; le lanceur ne tire pas pendant un coup de mêlée imminent.
## 2. Alerte : un grunt qui repère un héros ou qui est frappé (même de loin) lance un signal (icône
##    bleue) ; ses voisins accourent pendant quelques secondes.
## 3. Garde : un grunt s'interpose ENTRE le héros et un allié affaibli et lève sa garde (bouclier) :
##    les coups venant de ce côté sont réduits pour lui ET pour l'allié qu'il couvre. On le contourne
##    ou on utilise une attaque de zone. Seul l'hôte décide ; l'invité affiche les icônes.
## Les combattants des communautés (carrefour) n'en font pas partie : leur bataille reste désordonnée
## et ils ne visent un héros que s'il est hostile et tout proche [P].

const MAX_MELEE_PER_HERO: int = 1
## Distance d'attente du grunt qui patiente (hors de portée du coup).
const WAIT_DISTANCE: float = 52.0
const ALERT_RADIUS: float = 220.0
const ALERT_HEIGHT: float = 60.0
const ALERT_TIME: float = 4.0
const GUARD_TIME: float = 1.4
const GUARD_COOLDOWN: float = 6.0
const GUARD_DAMAGE_MULT: float = 0.5
const GUARD_ALLY_HP: float = 0.4
const GUARD_RANGE: float = 70.0
## Écart minimal entre deux menaces qui frappent le même héros (lisibilité, esquive possible) [T].
const STACK_MARGIN: float = 0.35

## P04 · B05 (essai, coupé par défaut) : les bêtes pilotes (rat géant, loup, sanglier) suivent le même
## tour de rôle que les grunts. Jamais les mini-chefs (le Patriarche a sa propre espèce) ni les boss.
## Une bête refusée n'annule rien : elle n'a pas encore annoncé son coup, elle se tient à distance.
static var pressure_pilot: bool = false
const PILOT_SPECIES: Array[StringName] = [&"rat_geant", &"loup", &"sanglier"]
const PRESSURE_RIPOSTE_FRAMES := 21
const PRESSURE_MAX_WAIT_FRAMES := 150
const PRESSURE_TICKS_PER_SECOND := 60.0
const PRESSURE_STRIKE_META := &"p04_pressure_strike"

const BIT_ALERT: int = 1
const BIT_GUARD: int = 2
const BIT_WAIT: int = 4


static func _hero_rect(hero: Hero) -> Rect2:
	return Rect2(hero.global_position + Vector2(-8, -30), Vector2(16, 30))


## Grunts dont un coup (préparation, coup, récupération) concerne ce héros : il le vise, ou sa
## zone le couvre (coop : les zones touchent tous les héros présents).
static func melee_busy_on(hero: Hero, except: Enemy, include_recovery: bool = true) -> int:
	var n: int = 0
	if hero == null:
		return 0
	var body := _hero_rect(hero)
	var world := Combat.world_of(hero)
	for node: Node in hero.get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e == null or e == except or not (e is Grunt or is_pilot(e)) or not e.is_alive():
			continue
		# [D] 11/12 Conseil : une bête pilote libère la file dès sa récupération (les grunts gardent la règle J7).
		var busy: bool = e.phase == Enemy.Phase.WINDUP or e.phase == Enemy.Phase.ACTIVE \
			or (include_recovery and e.phase == Enemy.Phase.RECOVERY and not is_pilot(e))
		if not busy or not Combat.in_world(world, e):
			continue
		if e.target == hero or _zone_covers(e, body):
			n += 1
		elif is_pilot(e) and Combat.in_world(world, e.target) and _side_by_side(e.target, hero):
			n += 1  # B05 : deux héros côte à côte comptent comme une seule cible (la zone peut tourner vers l'autre)
	return n


## Une autre menace annoncée (projectile, lanceur, chef, danger) frappera-t-elle ce héros dans la
## fenêtre [de, à] secondes ?
static func other_threat_hits(hero: Hero, from_t: float, to_t: float, except: Node) -> bool:
	var body := _hero_rect(hero).grow(6.0)
	var world := Combat.world_of(hero)
	for node: Node in hero.get_tree().get_nodes_in_group(Combat.THREAT_GROUP):
		if node == except or node is Grunt or is_pilot(node) or not node.has_method("get_threats") \
				or not Combat.in_world(world, node as Node2D):
			continue
		for th: Dictionary in node.get_threats():
			var t: float = float(th.get("time_to_hit", 99.0))
			if t >= from_t and t <= to_t and (th["rect"] as Rect2).intersects(body):
				return true
	return false


static func may_start_melee(attacker: Grunt, hero: Hero) -> bool:
	if melee_busy_on(hero, attacker) >= MAX_MELEE_PER_HERO:
		return false
	# Le coup portera après la préparation : aucune autre menace ne doit tomber au même moment.
	var hit_at: float = attacker.lunge.windup
	return not other_threat_hits(hero, hit_at - STACK_MARGIN, hit_at + attacker.lunge.active + STACK_MARGIN, attacker)


## Une des zones annoncées de l'ennemi couvre-t-elle ce corps ? (toutes les zones, pas seulement la première ;
## certaines espèces renvoient une liste non typée)
static func _zone_covers(e: Enemy, body: Rect2) -> bool:
	for r: Variant in e.telegraph_rects():
		if r is Rect2 and (r as Rect2).grow(4.0).intersects(body):
			return true
	return false


## P04 · B05 : deux héros assez proches pour qu'un coup destiné à l'un puisse toucher l'autre.
const SIDE_BY_SIDE: Vector2 = Vector2(40.0, 24.0)


static func _side_by_side(a: Hero, b: Hero) -> bool:
	var d: Vector2 = a.global_position - b.global_position
	return absf(d.x) <= SIDE_BY_SIDE.x and absf(d.y) <= SIDE_BY_SIDE.y


## P04 · B05 : bête suivant le tour de rôle (interrupteur allumé, espèce de la liste).
static func is_pilot(node: Object) -> bool:
	return pressure_pilot and node is Beast and PILOT_SPECIES.has((node as Beast).species)


## Horloge locale à chaque héros et à son World2D. Le début d'ACTIVE compte
## même pour un coup évité ; un vrai contact tardif protège à partir du contact.
static func note_pressure_strike(attacker: Beast) -> void:
	if not is_pilot(attacker):
		return
	var world := Combat.world_of(attacker)
	for node: Node in attacker.get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and not h.is_dead() and Combat.in_world(world, h) \
				and (h == attacker.target or _zone_covers(attacker, _hero_rect(h))):
			note_pressure_contact(attacker, h)


static func note_pressure_contact(attacker: Beast, hero: Hero) -> void:
	var world := Combat.world_of(attacker)
	if is_pilot(attacker) and Combat.in_world(world, hero):
		hero.set_meta(PRESSURE_STRIKE_META, [world.get_instance_id(), attacker.get_instance_id(), Engine.get_physics_frames()])


static func pressure_riposte_pending(hero: Hero, attacker: Beast) -> bool:
	var world := Combat.world_of(hero)
	if not is_pilot(attacker) or not Combat.in_world(world, attacker):
		return false
	var stamp: Array = hero.get_meta(PRESSURE_STRIKE_META, [])
	return stamp.size() == 3 and stamp[0] == world.get_instance_id() and stamp[1] != attacker.get_instance_id() \
		and Engine.get_physics_frames() - int(stamp[2]) < PRESSURE_RIPOSTE_FRAMES


## P04 · B05 : la bête pilote peut-elle annoncer ce coup ? Mêmes règles que le grunt, plus :
## celle qui attend depuis le plus longtemps le même héros passe en premier.
static func may_start_beast(attacker: Beast, spec: AttackSpec) -> bool:
	return turn_free(attacker) and pressure_spec_safe(attacker, spec)


## Éligibilité du coup, hors ordre de file : aucune priorité si ce coup n'est pas sûr.
static func pressure_spec_safe(attacker: Beast, spec: AttackSpec) -> bool:
	var hero := attacker.target
	if hero == null:
		return true
	if pressure_riposte_pending(hero, attacker):
		return false
	if _crosses_busy_hero(attacker, hero, spec):
		return false
	return not other_threat_hits(hero, spec.windup - STACK_MARGIN, spec.windup + spec.active + STACK_MARGIN, attacker)


## P04 · M06 : à deux, un bond ou une charge vers un héros ne part pas si l'AUTRE héros, déjà frappé, se trouve
## sur sa trajectoire (entre la bête et sa cible, ou juste derrière la cible) : jamais deux coups sur un même héros.
static func _crosses_busy_hero(attacker: Beast, hero: Hero, spec: AttackSpec = null) -> bool:
	var from: float = attacker.global_position.x
	var to: float = hero.global_position.x
	var dir: float = signf(to - from)
	# Une charge continue loin derrière sa cible (relevé du 11/12 : le sanglier visait J2 et traversait J1).
	# +24 px : la zone de la charge dépasse son point d'arrivée d'une demi-largeur de corps, et le héros a la sienne.
	var reach: float = maxf(absf(to - from) + 40.0, attacker.lane_reach(spec) + 24.0 if spec != null and attacker.lane_reach(spec) > 0.0 else 0.0)
	var world := Combat.world_of(attacker)
	for node: Node in attacker.get_tree().get_nodes_in_group(&"heroes"):
		var other := node as Hero
		if other == hero or not Combat.in_world(world, other) or absf(other.global_position.y - attacker.global_position.y) > 40.0:
			continue
		var along: float = (other.global_position.x - from) * dir
		if along > 0.0 and along <= reach and (pressure_riposte_pending(other, attacker) \
				or melee_busy_on(other, attacker) >= MAX_MELEE_PER_HERO):
			return true
	return false


## P04 · B05 : le héros visé est libre et aucune bête pilote n'attend ce héros depuis plus longtemps.
static func turn_free(attacker: Beast) -> bool:
	var hero := attacker.target
	if hero == null:
		return true
	if melee_busy_on(hero, attacker) >= MAX_MELEE_PER_HERO:
		return false
	var world := Combat.world_of(attacker)
	for node: Node in attacker.get_tree().get_nodes_in_group(&"enemies"):
		var b := node as Beast
		if b == null or b == attacker or not is_pilot(b) or not b.is_alive() or b.target != hero \
				or not Combat.in_world(world, b):
			continue
		var candidate := b.pressure_ready_spec()
		if candidate == null or not pressure_spec_safe(b, candidate):
			continue
		if attacker.pressure_queue_since < 0 or b.pressure_queue_since < attacker.pressure_queue_since \
				or (b.pressure_queue_since == attacker.pressure_queue_since and b.get_instance_id() < attacker.get_instance_id()):
			return false
	return true


## Héros sous la menace d'un coup de mêlée imminent (le lanceur attend son tour).
static func hero_under_melee_threat(hero: Hero) -> bool:
	return melee_busy_on(hero, null, false) > 0


## Alerte : les grunts voisins (même hauteur) accourent vers ce héros pendant ALERT_TIME.
static func alert_allies(src: Enemy, hero: Hero) -> int:
	var n: int = 0
	var world := Combat.world_of(src)
	if not Combat.in_world(world, hero):
		return 0
	for node: Node in src.get_tree().get_nodes_in_group(&"enemies"):
		var g := node as Grunt
		if g == null or g == src or not g.is_alive() or not Combat.in_world(world, g):
			continue
		var d: Vector2 = g.global_position - src.global_position
		if absf(d.x) <= ALERT_RADIUS and absf(d.y) <= ALERT_HEIGHT and g.alerted_until < g._clock + 0.5:
			g.receive_alert(hero)
			n += 1
	return n


## Allié affaibli, tout proche, menacé par ce héros (candidat à la garde) ?
static func weak_ally_near(guard: Enemy, hero: Hero) -> Enemy:
	var world := Combat.world_of(guard)
	if not Combat.in_world(world, hero):
		return null
	for node: Node in guard.get_tree().get_nodes_in_group(&"enemies"):
		var a := node as Grunt
		if a == null or a == guard or not a.is_alive() or not Combat.in_world(world, a):
			continue
		if float(a.health.hp) > float(a.health.max_hp) * GUARD_ALLY_HP:
			continue
		if absf(a.global_position.x - guard.global_position.x) > GUARD_RANGE or absf(a.global_position.y - guard.global_position.y) > 20.0:
			continue
		if absf(hero.global_position.x - a.global_position.x) <= 60.0 and absf(hero.global_position.y - a.global_position.y) <= 40.0:
			return a
	return null


## Un gardien couvre-t-il cette cible contre un coup venant de `from_x` ? (il se tient entre les deux)
static func covered_by_guard(target: Grunt, from_x: float) -> bool:
	var world := Combat.world_of(target)
	for node: Node in target.get_tree().get_nodes_in_group(&"enemies"):
		var g := node as Grunt
		if g == null or g == target or not g.is_alive() or not g.is_guarding() or not Combat.in_world(world, g):
			continue
		if absf(g.global_position.y - target.global_position.y) > 20.0:
			continue
		var lo: float = minf(from_x, target.global_position.x)
		var hi: float = maxf(from_x, target.global_position.x)
		if g.global_position.x > lo and g.global_position.x < hi:
			return true
	return false


## Coup brise-garde (V2.2) : baisse la garde de la cible et de ses gardiens tout proches.
static func break_guard(target: Grunt) -> void:
	var world := Combat.world_of(target)
	for node: Node in target.get_tree().get_nodes_in_group(&"enemies"):
		var g := node as Grunt
		if g != null and g.is_guarding() and Combat.in_world(world, g) \
				and (g == target or g.global_position.distance_to(target.global_position) <= GUARD_RANGE):
			g.guard_until = -1.0
