class_name ImpactSparks
extends Node2D
## Éclats au point de contact (tableau CB-20261218-09, priorité 2 : « le joueur doit voir où ça touche »).
## Purement visuel et local : l'hôte les pose sur un contact confirmé, l'invité quand les PV d'une cible baissent.
## Le nombre suit les dégâts (5 à 19 éclats), la vie 8 à 14 images ; « Secousses et flashs » réduit ou coupe.

const IVORY := Color(0.92, 0.98, 0.90)
const PALE_TEAL := Color(0.74, 0.91, 0.86)
const MIN_SPARKS := 5
const MAX_SPARKS := 19
## Recette : demandes d'éclats (même désactivés), pour compter les présentations sans en créer.
static var requests: int = 0

var _rays: Array[Vector3] = []  # x, y : direction ; z : longueur finale
var _life: float = 0.0
var _left: float = 0.0
var _side: int = 0


## Contact lourd (finisseurs : plantage, croissant, tir chargé) : grande planche au lieu de la petite.
const HEAVY_CONTACT := 24
const CONTACT_VFX: Dictionary = {&"sabreur": [&"sab_hit", &"sab_crit"], &"mage": [&"mage_hit", &"mage_burst"],
	&"faucheuse": [&"fau_hit", &"fau_crit"]}


## Pose des éclats sur `target` pour un coup de `amount` dégâts ; `side` : sens du coup (-1, 1) ou 0 si inconnu.
## `source` : héros auteur s'il est connu (hôte) ; sinon (invité) le héros le plus proche donne la couleur du contact.
static func spawn(target: Node2D, amount: int, side: int = 0, source: Node = null) -> void:
	requests += 1
	if target == null or not target.is_inside_tree() or amount <= 0:
		return
	var author: Hero = source as Hero if source is Hero else nearest_hero(target)
	if not target is Enemy:
		Sfx.play(Enemy.hit_sound(amount))  # mannequin et cibles hors Enemy : même son d'impact que les ennemis
	if author != null:
		author.note_combo_hit()  # compteur de coups : indépendant du réglage des effets
	var scale_fx: float = GameSettings.effects_scale()
	if scale_fx <= 0.0:
		return
	var parent := target.get_parent()
	if parent == null:
		return
	var fx := ImpactSparks.new()
	var count: int = clampi(4 + amount / 2, MIN_SPARKS, MAX_SPARKS)
	count = maxi(3, roundi(count * scale_fx))
	fx._side = side
	fx._life = (8.0 + minf(float(amount), 30.0) / 5.0) / 60.0
	fx._left = fx._life
	# Répartition déterministe (pas d'aléa : mêmes éclats chez l'hôte et l'invité pour un même coup).
	for i: int in count:
		var a: float = TAU * float(i) / float(count) + 0.37 * float(amount % 7)
		var d := Vector2.from_angle(a)
		if side != 0 and signf(d.x) != float(side):
			d.x *= 0.45  # gerbe orientée dans le sens du coup
		fx._rays.append(Vector3(d.x, d.y, 5.0 + float((i * 5 + amount) % 7)))
	fx.z_index = 20
	fx.top_level = true
	parent.add_child(fx)
	var body: Variant = target.get("body_size")
	var lift: float = (body as Vector2).y / 2.0 if body is Vector2 else 14.0
	fx.global_position = target.global_position + Vector2(0, -lift)
	var id := contact_vfx(author, amount)
	if id != &"":
		VfxBurst.play(parent, id, fx.global_position, side < 0)


## Planche de contact (VfxCatalog) selon le héros et la force du coup ; &"" si aucune.
static func contact_vfx(hero: Hero, amount: int) -> StringName:
	if hero == null or hero.data == null or not CONTACT_VFX.has(hero.data.hero_id):
		return &""
	return CONTACT_VFX[hero.data.hero_id][1 if amount >= HEAVY_CONTACT else 0]


static func nearest_hero(target: Node2D) -> Hero:
	var best: Hero = null
	var distance := INF
	for node: Node in target.get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h == null or not Combat.same_world(h, target):
			continue
		var d: float = h.global_position.distance_squared_to(target.global_position)
		if d < distance:
			distance = d
			best = h
	return best


func _process(delta: float) -> void:
	_left -= delta
	if _left <= 0.0:
		queue_free()
		return
	queue_redraw()


func _draw() -> void:
	var k: float = 1.0 - _left / _life  # 0 -> 1
	var reach: float = sqrt(k)
	var alpha: float = 1.0 - k * k
	for i: int in _rays.size():
		var r: Vector3 = _rays[i]
		var d := Vector2(r.x, r.y)
		var tip: Vector2 = (d * r.z * reach).round()
		var tail: Vector2 = (d * r.z * maxf(reach - 0.35, 0.0)).round()
		var col: Color = IVORY if i % 3 != 0 else PALE_TEAL
		draw_line(tail, tip, Color(col, alpha), 1.0)
	if k < 0.25:
		# Étoile de contact de 1 à 2 images.
		draw_rect(Rect2(-1, -1, 3, 3), Color(IVORY, 1.0 - k * 4.0))
