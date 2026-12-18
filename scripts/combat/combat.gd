class_name Combat
extends RefCounted
## Requêtes de touche instantanées (pas d'Area2D) : résultat immédiat et reproductible.
## À appeler pendant _physics_process. Les cibles exposent receive_hit(info, source) -> bool.

const WORLD_MASK: int = 1
const HERO_MASK: int = 1 << 1
const ENEMY_MASK: int = 1 << 2
## Plateformes traversables par le dessous (séparées du décor plein pour la descente).
const PLATFORM_MASK: int = 1 << 3
const MAX_RESULTS: int = 32
## Ordre de simulation explicite (process_physics_priority) : entrées du bot, puis héros,
## puis ennemis, puis projectiles. Identique en jeu et en test ; prérequis du déterminisme hôte.
const PRIORITY_BOT: int = -10
const PRIORITY_HERO: int = 0
const PRIORITY_ENEMY: int = 10
const PRIORITY_PROJECTILE: int = 20
## Groupe des nœuds exposant get_threats() (télégraphes lisibles par les bots et les tests).
const THREAT_GROUP: StringName = &"threats"
## Groupe des entités dont l'état est diffusé à l'invité en coop.
const NET_ENTITY_GROUP: StringName = &"net_entities"


## Les coordonnées de deux SubViewport indépendants ne sont pas comparables.
static func world_of(node: Node2D) -> World2D:
	return node.get_world_2d() if is_instance_valid(node) and node.is_inside_tree() else null


## Les parcours capturent leur monde une fois, puis lisent chaque candidat utile au plus une fois.
static func in_world(reference: World2D, node: Node2D) -> bool:
	return reference != null and world_of(node) == reference


static func same_world(a: Node2D, b: Node2D) -> bool:
	return in_world(world_of(a), b)


## `adjust` (facultatif, V3) : appelé pour chaque cible, retourne le coup à lui appliquer (ex. tranchant extérieur).
static func hit_rect(source: Node2D, center: Vector2, size: Vector2, info: DamageInfo, mask: int = ENEMY_MASK, mastery_track: int = -1, adjust: Callable = Callable()) -> int:
	var shape := RectangleShape2D.new()
	shape.size = size
	return hit_shape(source, shape, Transform2D(0.0, center), info, mask, mastery_track, adjust)


static func hit_circle(source: Node2D, center: Vector2, radius: float, info: DamageInfo, mask: int = ENEMY_MASK, mastery_track: int = -1, adjust: Callable = Callable()) -> int:
	var shape := CircleShape2D.new()
	shape.radius = radius
	return hit_shape(source, shape, Transform2D(0.0, center), info, mask, mastery_track, adjust)


## Applique le coup une fois par cible touchée ; retourne le nombre de cibles affectées.
static func hit_shape(source: Node2D, shape: Shape2D, xform: Transform2D, info: DamageInfo, mask: int, mastery_track: int = -1, adjust: Callable = Callable()) -> int:
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = xform
	query.collision_mask = mask
	query.collide_with_bodies = true
	query.collide_with_areas = false
	var results := source.get_world_2d().direct_space_state.intersect_shape(query, MAX_RESULTS)
	var seen: Dictionary = {}
	var hits: int = 0
	var hit_enemy: bool = false
	for result: Dictionary in results:
		var target: Object = result.get("collider")
		if target == null or seen.has(target):
			continue
		seen[target] = true
		var used: DamageInfo = adjust.call(target, info) if adjust.is_valid() else info
		if target.has_method("receive_hit") and target.receive_hit(used, source):
			hits += 1
			if source is Hero and target is Node2D:
				ImpactSparks.spawn(target as Node2D, used.amount, int(signf(used.knockback.x)), source)
			hit_enemy = hit_enemy or (mastery_track >= 0 and target is Enemy)
	if hit_enemy and not info.derived and source is Hero:
		(source as Hero).record_mastery(mastery_track)
	if hits > 0 and source is Hero:
		Juice.landed(source as Hero, info)
	return hits


## Impact sur le décor (propriété générique) : brise les blocs fragiles touchés dont la résistance
## est ≤ `force`. Retourne le nombre de blocs brisés. Hôte/solo seulement.
static func impact(source: Node2D, rect: Rect2, force: int) -> int:
	if force <= 0:
		return 0
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, rect.get_center())
	query.collision_mask = WORLD_MASK
	var n: int = 0
	for result: Dictionary in source.get_world_2d().direct_space_state.intersect_shape(query, MAX_RESULTS):
		var target: Object = result.get("collider")
		if target != null and target.has_method("receive_impact") and target.receive_impact(force):
			n += 1
	return n


## Ennemis vivants dont le corps recoupe un cercle (pour appliquer un état sans dégâts).
static func enemies_in_circle(source: Node2D, center: Vector2, radius: float) -> Array[Enemy]:
	var shape := CircleShape2D.new()
	shape.radius = radius
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, center)
	query.collision_mask = ENEMY_MASK
	var out: Array[Enemy] = []
	for result: Dictionary in source.get_world_2d().direct_space_state.intersect_shape(query, MAX_RESULTS):
		var e := result.get("collider") as Enemy
		if e != null and e.is_alive() and not out.has(e):
			out.append(e)
	return out


## Ennemis vivants dont le corps recoupe un rectangle.
static func enemies_in_rect(source: Node2D, rect: Rect2) -> Array[Enemy]:
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, rect.get_center())
	query.collision_mask = ENEMY_MASK
	var out: Array[Enemy] = []
	for result: Dictionary in source.get_world_2d().direct_space_state.intersect_shape(query, MAX_RESULTS):
		var e := result.get("collider") as Enemy
		if e != null and e.is_alive() and not out.has(e):
			out.append(e)
	return out
