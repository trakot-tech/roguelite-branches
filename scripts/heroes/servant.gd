class_name Servant
extends Enemy
## V3.3 — Serviteur de la Faucheuse : un vrai monstre vaincu, relevé en spectre (cahier V3 §5).
## Il garde l'apparence de son espèce (teinte spectrale), se bat seul contre les ennemis jusqu'à sa mort
## ou la fin de la salle. Les coups des héros ne le touchent jamais (pas de tir ami).
## Construit en code (pas de .tscn) : fabriqué tel quel par le registre réseau chez l'invité.

enum Cat { NORMAL, ELEMENT, ELITE, MINIBOSS }

## Part des PV et des dégâts de l'original, par catégorie (cahier, valeurs B).
const HP_SHARE: Array[float] = [0.80, 0.70, 0.60, 0.40]
const DMG_SHARE: Array[float] = [0.75, 0.65, 0.55, 0.40]
## Repli si l'original n'a aucune attaque lisible [choix V3.3].
const REF_DAMAGE: Array[int] = [10, 11, 14, 20]
## Sous le point de départ de plus que ça : tombé dans le vide, la place est libérée.
const FALL_LIMIT: float = 600.0
const ATTACK_RANGE: float = 26.0
const HIT_SIZE := Vector2(28, 22)
const DETECT: float = 420.0
const FOLLOW_GAP: float = 40.0
const ATTACK_REST: float = 0.6
## Cadavres : relevables pendant ce temps, une seule fois chacun [choix V3.3].
const CORPSE_TIME: float = 10.0
const SPECTRAL := Color(0.55, 0.85, 1.0, 0.85)
const FateArt := preload("res://scripts/visual/organica_fate_art.gd")

## Cadavres disponibles (hôte) : {"pos", "art", "species", "cat", "hp", "size", "until" (image physique)}.
static var corpses: Array[Dictionary] = []

var owner_slot: int = 1
## Hôte : la Faucheuse qui l'a relevé (compétences de voie) ; multiplicateur propre (Résurrection supérieure).
var owner_hero: Hero
var base_mult: float = 1.0
var art: StringName = &""
var species: StringName = &""
var cat: Cat = Cat.NORMAL
## Organica : stade de mutation gardé par le serviteur (-1 hors Organica).
var organica_stage: int = -1
var foe: Enemy
var _rest: float = 0.0
var _spawn_y: float = INF
var strike := AttackSpec.make(&"servant_strike", &"melee", 0.3, 0.12, 0.35, 8)


func _init() -> void:
	collision_layer = 0  # aucune couche : les tirs des héros le traversent (les ennemis le touchent par body_rect)
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14, 20)
	shape.shape = rect
	shape.position = Vector2(0, -10)
	add_child(shape)
	var hp := Health.new()
	hp.name = "Health"
	add_child(hp)
	move_speed = 95.0
	poise = 0


func _ready() -> void:
	super()
	remove_from_group(&"enemies")  # ni décompte de rencontre, ni cible des héros, ni âmes
	remove_from_group(Combat.THREAT_GROUP)  # ses coups ne menacent pas les héros (bots)
	add_to_group(&"servants")
	self_modulate = SPECTRAL


## Prépare le serviteur d'après un cadavre.
func configure(corpse: Dictionary, slot: int) -> void:
	owner_slot = slot
	art = corpse["art"]
	species = corpse["species"]
	cat = int(corpse["cat"]) as Cat
	max_hp = maxi(1, roundi(int(corpse["hp"]) * HP_SHARE[cat]))
	body_size = corpse.get("size", Vector2(16, 20))
	organica_stage = int(corpse.get("stage", -1))
	var ref: int = int(corpse.get("dmg", REF_DAMAGE[cat]))
	strike = AttackSpec.make(&"servant_strike", &"melee", 0.3, 0.12, 0.35, maxi(1, roundi(ref * DMG_SHARE[cat])))
	strike.knockback = Vector2(90, -40)
	if is_node_ready():
		health.max_hp = max_hp
		health.reset()


static func cat_of(e: Enemy) -> Cat:
	if e is Beast:
		var b := e as Beast
		if Bestiary.MINIBOSSES.has(b.species):
			return Cat.MINIBOSS
		if b.variant == Beast.Variant.ELITE:
			return Cat.ELITE
		if b.variant != Beast.Variant.NORMAL:
			return Cat.ELEMENT
	return Cat.NORMAL


## Places prises : 1 par serviteur (les chefs, 2 places, viendront avec la Prison des âmes).
static func places(_c: Cat) -> int:
	return 1


## Hôte : un ennemi vaincu laisse un cadavre relevable (jamais un chef de faction, un serviteur ou un mannequin).
static func register_corpse(e: Enemy) -> void:
	if e is Servant or e is TierBoss or e is BossDraft or e is FactionUnit:
		return
	corpses.append({"pos": e.global_position, "parent": e.get_parent(), "art": e.art_id(), "species": (e as Beast).species if e is Beast else &"grunt",
		"cat": cat_of(e), "hp": e.health.max_hp, "size": e.body_size, "dmg": ref_damage(e),
		"until": Engine.get_physics_frames() + roundi(CORPSE_TIME * Engine.physics_ticks_per_second)})
	if e is OrganicaBeast:
		# Organica : le serviteur garde la mutation ; le même cadavre peut être mangé par un Dévoreur,
		# alors les deux listes partagent un jeton pour qu'il ne serve qu'une fois.
		corpses.back()["stage"] = (e as OrganicaBeast).stage
		corpses.back()["token"] = e.get_instance_id()
		var beast := e as OrganicaBeast
		if beast.registry != null and beast.monster_id >= 0:
			corpses.back()["registry"] = beast.registry
			corpses.back()["monster_id"] = beast.monster_id


## Dégâts de référence de l'original : moyenne de ses attaques (AttackSpec) × son multiplicateur.
static func ref_damage(e: Enemy) -> int:
	var total: int = 0
	var n: int = 0
	for p: Dictionary in e.get_property_list():
		var v: Variant = e.get(p["name"])
		if typeof(v) == TYPE_OBJECT and not is_instance_valid(v):
			continue  # cible ou nœud déjà libéré : rien à lire
		if v is AttackSpec and (v as AttackSpec).damage > 0:
			total += (v as AttackSpec).damage
			n += 1
	if n == 0:
		return REF_DAMAGE[cat_of(e)]
	return maxi(1, roundi(float(total) / n * e.damage_mult))


## Prend le cadavre le plus proche de `at` dans `reach` (une seule résurrection par cadavre).
static func take_corpse(at: Vector2, reach: float) -> Dictionary:
	_drop_expired()
	var best: int = -1
	var best_d: float = reach
	for i: int in corpses.size():
		var d: float = (corpses[i]["pos"] as Vector2).distance_to(at)
		if d <= best_d:
			best_d = d
			best = i
	if best < 0:
		return {}
	var c: Dictionary = corpses[best]
	corpses.remove_at(best)
	if c.has("registry"):
		(c["registry"] as OrganicaBestiary).raise_servant(int(c["monster_id"]))
	if c.has("token"):
		OrganicaCorpse.claim(c.get("parent") as Node if is_instance_valid(c.get("parent")) else null, int(c["token"]))
	return c


## Un cadavre d'Organica a été mangé : il ne peut plus être relevé.
static func forget_corpse(token: int) -> void:
	corpses.assign(corpses.filter(func(c: Dictionary) -> bool: return int(c.get("token", 0)) != token))


static func _drop_expired() -> void:
	var now: int = Engine.get_physics_frames()
	corpses.assign(corpses.filter(func(c: Dictionary) -> bool: return int(c["until"]) > now))


## Cadavres encore relevables (pour les dessiner).
static func live_corpses() -> Array[Dictionary]:
	_drop_expired()
	return corpses


static func clear_corpses() -> void:
	corpses.clear()


## Serviteurs vivants d'un joueur.
static func of_slot(tree: SceneTree, slot: int) -> Array[Servant]:
	var out: Array[Servant] = []
	for n: Node in tree.get_nodes_in_group(&"servants"):
		var s := n as Servant
		if s != null and s.owner_slot == slot and s.is_alive():
			out.append(s)
	return out


func art_id() -> StringName:
	return art


func _find_target() -> Hero:
	return null  # il ne vise jamais les héros


## Les coups des joueurs (et leurs effets) ne le touchent pas ; seuls les ennemis le blessent.
func receive_hit(info: DamageInfo, source: Node) -> bool:
	if info.source_slot > 0 or source is Hero or source is Servant:
		return false
	var landed: bool = super(info, source)
	if landed and not is_alive() and (source is Enemy or source is EnemyProjectile) and is_instance_valid(owner_hero) and owner_hero.kit is FaucheuseKit:
		(owner_hero.kit as FaucheuseKit).on_servant_slain(owner_hero, self)  # tué par un ennemi
	return landed


func _think(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	if _spawn_y == INF:
		_spawn_y = global_position.y
	if global_position.y > _spawn_y + FALL_LIMIT:
		dismiss()  # tombé dans le vide : sa place se libère
		return
	foe = _nearest_foe()
	if foe == null:
		_follow_owner(delta)
		return
	var dx: float = foe.global_position.x - global_position.x
	facing = 1 if dx >= 0.0 else -1
	var in_reach: bool = foe.body_rect().intersects(telegraph_rects()[0])
	if absf(dx) <= ATTACK_RANGE + foe.body_size.x / 2.0 and in_reach and _rest <= 0.0 and is_on_floor():
		velocity.x = 0.0
		start_attack(strike)
		_rest = ATTACK_REST
		return
	_walk(delta)


## Avance vers `facing` sans se jeter d'une plateforme.
func _walk(delta: float) -> void:
	var desired: float = facing * move_speed
	if is_on_floor() and not _floor_ahead(facing):
		desired = 0.0
	velocity.x = move_toward(velocity.x, desired, 600.0 * delta)


func _floor_ahead(dir: int) -> bool:
	var from := global_position + Vector2(dir * (body_size.x / 2.0 + 4.0), -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 16), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _follow_owner(delta: float) -> void:
	var owner_hero: Hero = null
	for n: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := n as Hero
		if Combat.same_world(self, h) and h.player_slot == owner_slot:
			owner_hero = h
	if owner_hero == null:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		return
	var dx: float = owner_hero.global_position.x - global_position.x
	if absf(dx) <= FOLLOW_GAP:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		return
	facing = 1 if dx > 0.0 else -1
	_walk(delta)


func _nearest_foe() -> Enemy:
	var best: Enemy = null
	var best_d: float = DETECT
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Enemy
		if not Combat.same_world(self, e) or not e.is_alive():
			continue
		var d: float = e.global_position.distance_to(global_position)
		if d < best_d:
			best_d = d
			best = e
	return best


func telegraph_rects() -> Array[Rect2]:
	var x: float = global_position.x + (2.0 if facing > 0 else -2.0 - HIT_SIZE.x)
	return [Rect2(Vector2(x, global_position.y - HIT_SIZE.y), HIT_SIZE)]


## Un coup par attaque, sur les ennemis de la zone. Crédité à la Faucheuse (coup secondaire, étiquette « servant »).
func _active_process(_delta: float) -> void:
	if not _hit_targets.is_empty() or current == null:
		return
	var rect: Rect2 = telegraph_rects()[0]
	for n: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := n as Enemy
		if not Combat.same_world(self, e) or not e.is_alive() or _hit_targets.has(e) or not e.body_rect().intersects(rect):
			continue
		var mult: float = base_mult
		if Combat.same_world(self, owner_hero) and owner_hero.kit is FaucheuseKit:
			mult *= (owner_hero.kit as FaucheuseKit).servant_damage_mult(owner_hero)
		var info := DamageInfo.from_player(owner_slot, maxi(1, roundi(current.damage * mult)), &"servant_strike",
			Vector2(current.knockback.x * (1 if e.global_position.x >= global_position.x else -1), current.knockback.y))
		info.derived = true
		info.tag = &"servant"
		if e.receive_hit(info, self):
			_hit_targets[e] = true


func draw_body_art() -> bool:
	# La réplique ne connaît pas ces deux champs : garder son repli existant
	# plutôt que d'inférer l'espèce ou le stade depuis les dégâts ou les PV.
	var atlas := FateArt.texture(species, organica_stage)
	if atlas == null:
		return super()
	var moving := phase == Phase.IDLE and absf(velocity.x) >= 5.0
	var column := (4 if moving else 0) + posmod(floori(SpriteArt.now() * (8.0 if moving else 4.0)), 4)
	if phase == Phase.DEAD:
		column = 0
	# La teinte spectrale de _ready couvre déjà le dessin et la disparition.
	FateArt.draw_pose(self, atlas, organica_stage, column, Vector2.ONE, facing < 0)
	return true


func net_type() -> StringName:
	return &"servant"


func net_state() -> Dictionary:
	var s := super()
	s["art"] = art
	s["o"] = owner_slot
	s["c"] = int(cat)
	return s


func apply_net_state(s: Dictionary) -> void:
	art = StringName(String(s.get("art", "")))
	owner_slot = int(s.get("o", 1))
	cat = int(s.get("c", 0)) as Cat
	super(s)


## Renvoyé (perte de l'Éveil) : il s'efface comme une mort, sans cadavre ni âmes.
func dismiss() -> void:
	if not is_alive():
		return
	health.hp = 0
	_die()
