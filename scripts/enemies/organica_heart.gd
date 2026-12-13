class_name OrganicaHeart
extends BossEsprit
## Premier cœur d'Organica : le cœur musculaire (lot 6, essai hors jeu public).
## Il reprend les gestes sûrs de l'Esprit : une contraction au contact (bande au sol,
## qu'on peut sauter) et des ondes qui jaillissent du sol plus loin. Après la
## mi-vie, il reste exposé un moment après chaque série. Sa force suit
## l'hostilité d'Organica au moment de son réveil.

const BASE_HP: int = 600
const BASE_CONTRACTION: int = 12
const BASE_WAVE: int = 10
## Conséquence persistante après la destruction (cahier §3), appliquée au lot 7.
const FACTS: Dictionary = {
	&"musculaire": {"title": "Cœur musculaire", "consequence": &"effondrements"},
	&"nerveux": {"title": "Cœur nerveux", "consequence": &"chocs"},
	&"blinde": {"title": "Cœur blindé", "consequence": &"fragilite"},
	&"corrosif": {"title": "Cœur corrosif", "consequence": &"fuites"},
	&"immunitaire": {"title": "Cœur immunitaire", "consequence": &"riposte"},
	&"symbiotique": {"title": "Cœur symbiotique", "consequence": &"liberation"},
	&"mutant": {"title": "Cœur mutant", "consequence": &"mutation"},
}
## Propriétés qu'un cœur mutant peut emprunter (2 distinctes, gardées toute l'expédition).
const MUTANT_POOL: Array[StringName] = [
	&"musculaire", &"nerveux", &"blinde", &"corrosif", &"immunitaire", &"symbiotique",
]
## Cœur symbiotique : soin des monstres liés à chaque série terminée.
const LINK_RANGE: float = 240.0
const LINK_MEND: float = 0.10
## Cœur corrosif : flaques d'acide laissées au pied des décharges.
const ACID: StringName = &"acide"
const ACID_HEIGHT: float = 8.0
const ACID_LIFE: float = 3.0
const ACID_ARM: float = 0.6
## Cœur immunitaire : une décharge de plus toutes les 2 séries, 2 au plus.
const IMMUNE_MAX_EXTRA: int = 2
## Cœur blindé : part des dégâts qui traverse l'armure hors des ouvertures.
const ARMOR_PASS: float = 0.25

var kind: StringName = &"musculaire"
## Propriétés empruntées par un cœur mutant (vide sinon).
var traits: Array[StringName] = []
## Séries d'attaques terminées (renforts du cœur immunitaire).
var series: int = 0
var hostility: StringName = OrganicaHostility.DORMANCE

## Rendu du bloc expérimental, décidé par l'hôte. Aucun effet sur les PV ni l'IA.
var block_visible_scars := false
var organica_beat_art := false


const BEAT_SHEET := "res://art/environment/organica/heart.png"
const BEAT_CELL := Vector2(64, 64)
const BEAT_SHEET_SIZE := Vector2(256, 64)
const BEAT_CYCLE_SECONDS := 1.8
# Quatre dessins du même cœur : repos, contraction, détente, ouverture du
# second battement. Deux accents courts, puis un repos nettement plus long.
const BEAT_POSES: Array[int] = [0, 1, 2, 0, 1, 3, 2, 0]
const BEAT_ENDS: Array[float] = [0.18, 0.26, 0.36, 0.51, 0.59, 0.70, 0.82]
static var _beat_asset_looked_up := false
static var _beat_asset: Texture2D
const BEAT_VARIANTS := "res://art/environment/organica/hearts/"
const NERVE_FX := "res://art/environment/organica/hearts/fx_nerve.png"
const VARIANT_SCAR_FIT := {
	&"blinde": Vector3(0.7, 0.75, 0.09),
	&"corrosif": Vector3(0.7, 0.59, 0.12),
	&"immunitaire": Vector3(0.7, 0.75, 0.09),
	&"mutant": Vector3(0.74, 0.71, 0.09),
	&"nerveux": Vector3(0.7, 0.63, 0.15),
	&"symbiotique": Vector3(0.58, 0.67, 0.18),
}
static var _beat_variants: Dictionary = {}
static var _nerve_fx_checked := false
static var _nerve_fx: Texture2D



static func _beat_frame(seconds: float) -> int:
	if not is_finite(seconds):
		return 0
	var elapsed := fposmod(maxf(seconds, 0.0), BEAT_CYCLE_SECONDS)
	for i: int in BEAT_ENDS.size():
		if elapsed < BEAT_ENDS[i]:
			return BEAT_POSES[i]
	return BEAT_POSES.back()


static func _beat_source(seconds: float) -> Rect2:
	return Rect2(Vector2(float(_beat_frame(seconds)) * BEAT_CELL.x, 0), BEAT_CELL)


static func _beat_sheet_compatible(texture: Texture2D) -> bool:
	return texture != null and texture.get_size() == BEAT_SHEET_SIZE


func _block_beat_texture() -> Texture2D:
	if not (block_visible_scars or organica_beat_art) or not SpriteArt.enabled:
		return null
	var variant_texture := _get_beat_variant(kind)
	if variant_texture != null:
		return variant_texture
	if not _beat_asset_looked_up:
		_beat_asset_looked_up = true
		if ResourceLoader.exists(BEAT_SHEET, "Texture2D"):
			var texture := ResourceLoader.load(BEAT_SHEET, "Texture2D") as Texture2D
			if _beat_sheet_compatible(texture):
				_beat_asset = texture
	return _beat_asset


static func _get_beat_variant(requested: StringName) -> Texture2D:
	if not VARIANT_SCAR_FIT.has(requested):
		return null
	if not _beat_variants.has(requested):
		var path := "%s%s.png" % [BEAT_VARIANTS, requested]
		var texture := ResourceLoader.load(path, "Texture2D") as Texture2D if ResourceLoader.exists(path, "Texture2D") else null
		_beat_variants[requested] = texture if _beat_sheet_compatible(texture) else null
	return _beat_variants[requested] as Texture2D


func _painted_scar_point(p: Vector2) -> Vector2:
	var fit: Vector3 = VARIANT_SCAR_FIT.get(kind, Vector3.ZERO)
	if fit == Vector3.ZERO or _get_beat_variant(kind) == null:
		return atlas_scar_point(p)
	return p * Vector2(fit.x, fit.y) + Vector2(0, fit.z)


## À appeler avant l'ajout à la scène : les PV sont fixés au premier _ready.
func configure(heart_kind: StringName, level: StringName, borrowed: Array[StringName] = []) -> bool:
	if not FACTS.has(heart_kind) or OrganicaHostility.rank(level) < 0:
		return false
	if heart_kind == &"mutant":
		if borrowed.size() != 2 or borrowed[0] == borrowed[1] \
				or not MUTANT_POOL.has(borrowed[0]) or not MUTANT_POOL.has(borrowed[1]):
			return false
		traits.assign(borrowed)
	elif not borrowed.is_empty():
		return false
	kind = heart_kind
	hostility = level
	var factors: Vector2 = OrganicaHostility.heart_scale(level)
	max_hp = int(round(BASE_HP * factors.x))
	sweep.damage = int(round(BASE_CONTRACTION * factors.y))
	shoots.damage = int(round(BASE_WAVE * factors.y))
	return true


func _init() -> void:
	super()
	max_hp = BASE_HP
	body_color = Color("#a13c49")
	sweep.id = &"coeur_contraction"
	shoots.id = &"coeur_ondes"
	sweep.damage = BASE_CONTRACTION
	shoots.damage = BASE_WAVE


## Les 2 propriétés d'un cœur mutant, tirées de la graine de l'expédition.
static func mutant_traits(run_seed: int) -> Array[StringName]:
	var rng := RandomNumberGenerator.new()
	rng.seed = run_seed
	var pool: Array[StringName] = MUTANT_POOL.duplicate()
	var first: StringName = pool.pop_at(rng.randi_range(0, pool.size() - 1))
	var second: StringName = pool[rng.randi_range(0, pool.size() - 1)]
	var picked: Array[StringName] = [first, second]
	return picked


## Vrai si ce cœur a la propriété, en propre ou empruntée (cœur mutant).
func has_trait(property_id: StringName) -> bool:
	return kind == property_id or traits.has(property_id)


## Conséquences après destruction : 2 pour le cœur mutant, sinon 1.
func consequences() -> Array[StringName]:
	var result: Array[StringName] = []
	if kind == &"mutant":
		for borrowed: StringName in traits:
			result.append(FACTS[borrowed]["consequence"])
	else:
		result.append(FACTS[kind]["consequence"])
	return result


## Cœur blindé : l'armure s'ouvre seulement pendant la récupération qui suit un coup.
func armor_open() -> bool:
	return not has_trait(&"blinde") or phase == Phase.RECOVERY or phase == Phase.STAGGER or phase == Phase.DEAD


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if armor_open() or info == null:
		return super(info, source)
	var reduced: DamageInfo = info.copy()
	reduced.amount = maxi(1, int(floor(info.amount * armor_pass())))
	return super(reduced, source)


## Décharges en plus des 2 de base : 1 pour le cœur nerveux ; pour le cœur
## immunitaire, 1 de plus toutes les 2 séries terminées, 2 au plus.
func extra_columns() -> int:
	var extra: int = 0
	if has_trait(&"nerveux"):
		extra += 1
	if has_trait(&"immunitaire"):
		extra += series / 2
	return mini(extra_cap(), extra)


## Les décharges en plus s'alignent de l'autre côté de la première, loin du cœur.
## Le contrôle de fuite de l'Esprit refuse l'attaque si aucun refuge ne reste.
func _zones_for(spec: AttackSpec) -> Array[Rect2]:
	var zones: Array[Rect2] = super(spec)
	var extra: int = extra_columns()
	if extra == 0 or spec != shoots or zones.is_empty() or not is_instance_valid(target):
		return zones
	var min_x: float = room_left + EDGE_MARGIN + SHOOT_WIDTH / 2.0
	var max_x: float = room_left + room_width - EDGE_MARGIN - SHOOT_WIDTH / 2.0
	var first: float = clampf(target.global_position.x, min_x, max_x)
	var away: float = -1.0 if first < global_position.x else 1.0
	for index: int in range(1, extra + 1):
		var center: float = first + away * SHOOT_SPACING * index
		if center < min_x or center > max_x:
			break
		var left: float = center - SHOOT_WIDTH / 2.0
		_append_ground_band(zones, left, left + SHOOT_WIDTH, SHOOT_HEIGHT)
	return zones


func _on_attack_finished() -> void:
	series += 1
	super()
	if has_trait(&"symbiotique"):
		mend_linked()


## Cœur symbiotique : soigne les autres monstres proches de 10 % de leurs PV.
## Renvoie le nombre de monstres soignés.
func mend_linked() -> int:
	return mend_around(self, mend_share())


## Soigne de `share` les monstres proches de `healer`, dans sa salle. Sert aussi au Ver
## primordial qui a absorbé un cœur symbiotique. Renvoie le nombre de monstres soignés.
static func mend_around(healer: Enemy, share: float) -> int:
	var mended: int = 0
	if healer == null or not healer.is_inside_tree():
		return 0
	for node: Node in healer.get_tree().get_nodes_in_group(&"enemies"):
		var other := node as Enemy
		if not is_instance_valid(other) or other == healer or other.health == null or other.health.is_dead():
			continue
		if other.global_position.distance_to(healer.global_position) > LINK_RANGE or not OrganicaBeast.same_room(healer, other):
			continue
		if other.health.hp >= other.health.max_hp:
			continue
		other.health.hp = mini(other.health.max_hp, other.health.hp + maxi(1, roundi(other.health.max_hp * share)))
		mended += 1
	return mended


## Cœur corrosif : à la fin des décharges, une flaque d'acide reste au pied de
## chaque colonne. Elle ne blesse qu'après un court délai, jamais sous un héros.
func _enter_recovery() -> void:
	var finished: AttackSpec = current
	var drops: Array[Rect2] = []
	if has_trait(&"corrosif") and finished == shoots:
		for zone: Rect2 in _zones:
			drops.append(Rect2(zone.position.x, zone.end.y - ACID_HEIGHT, zone.size.x, ACID_HEIGHT))
	super()
	for drop: Rect2 in drops:
		lay_acid(drop)


func lay_acid(area: Rect2) -> Hazard:
	for hero: Hero in alive_heroes():
		if hero._body_rect().intersects(area):
			return null
	# Le cœur ne se blesse pas avec son propre acide.
	var own := Rect2(global_position - Vector2(body_size.x / 2.0, body_size.y), body_size)
	if own.intersects(area):
		return null
	var parent := get_parent()
	if parent == null:
		return null
	var puddle := Hazard.new()
	puddle.setup(area, true, ACID, acid_life(), ACID_ARM)
	parent.add_child(puddle)
	return puddle


## Réglages des pouvoirs. Le Cœur primordial les renforce pour son pouvoir dominant.
func armor_pass() -> float:
	return ARMOR_PASS


func extra_cap() -> int:
	return IMMUNE_MAX_EXTRA


func mend_share() -> float:
	return LINK_MEND


func acid_life() -> float:
	return ACID_LIFE


func boss_title() -> String:
	return String(FACTS[kind]["title"])


func consequence() -> StringName:
	return FACTS[kind]["consequence"]


## Le cœur du bloc a une animation spéciale, pas la planche de l’Esprit.
func art_id() -> StringName:
	return &""


func _draw_simple_body() -> float:
	var atlas := _block_beat_texture()
	var beat := 1.0 if atlas != null else 1.0 + 0.06 * sin(_clock * TAU * 1.2)
	var radius := 22.0 * beat
	var center := Vector2(0, -body_size.y / 2.0)
	if phase == Phase.DEAD:
		radius *= clampf(phase_time / RETREAT_TIME, 0.3, 1.0)
	elif phase == Phase.WINDUP:
		radius *= 0.9
	elif phase == Phase.ACTIVE:
		radius *= 1.15
	var flashes := _flash > 0.0 and phase != Phase.DEAD and GameSettings.effects_scale() > 0.0
	if atlas == null:
		var flesh := GameSettings.flash_color(body_color) if flashes else body_color
		draw_circle(center, radius + 3.0, Color("#30151e"))
		draw_circle(center, radius, flesh)
		draw_circle(center + Vector2(-6, -6), radius * 0.3, Color("#d26b70"))
	else:
		# Même emprise centrée que le disque historique de 50 px, avec son
		# échelle de phase. Aucun des dessins ne change les colliders.
		var half := Vector2.ONE * (radius * 25.0 / 22.0)
		draw_texture_rect_region(atlas, Rect2(center - half, half * 2.0), _beat_source(SpriteArt.now() if GameSettings.effects_scale() > 0.0 else 0.0),
			Color.WHITE, false, true)
		if flashes:
			draw_arc(center, radius, 0.0, TAU, 28, GameSettings.flash_color(body_color), 1.5)
	if boss_phase == 2 and phase == Phase.RECOVERY:
		if atlas == null:
			draw_circle(center, radius * 0.45, Color("#e6d9bd"))
		else:
			# Garde le repère d'ouverture sans repeindre le sprite en blanc.
			draw_arc(center, radius * 0.45, 0.0, TAU, 22, Color("#e6d9bd"), 1.5)
	if atlas != null:
		_draw_armor_emphasis(center, radius)
	if block_visible_scars:
		_draw_block_scars(center, radius, atlas != null)
	else:
		_draw_scars(center, radius, atlas != null)
	return center.y - radius


## L'armure affichée dépend du trait réel : pas de fausse armure du Mutant.
## Les plaques du sprite restent mates ; l'ouverture ajoute deux repères clairs
## à l'extérieur des fissures lorsque le calcul existant laisse entrer un coup.
func _draw_armor_emphasis(center: Vector2, radius: float) -> void:
	if net_type() != &"organica_heart" or not has_trait(&"blinde") or phase == Phase.DEAD:
		return
	var open := armor_open()
	if not open and kind != &"mutant":
		return
	var c := Color("#d1b3a5") if open else Color("#8c7880")
	for side: int in [-1, 1]:
		var f := float(side)
		var x := radius * f * (0.88 if open else 0.69)
		var y := 2.0 if open else 0.0
		draw_polyline(PackedVector2Array([center + Vector2(x - f * 4.0, y - 6.0),
			center + Vector2(x + f * 1.0, y - 2.0), center + Vector2(x + f * 2.0, y + 3.0)]), c, 2.0)


func _draw_telegraphs() -> void:
	super()
	# Ne remplace jamais l'annonce rouge. Cette texture existe uniquement pendant
	# la décharge réelle et est rognée aux limites déjà simulées.
	if net_type() != &"organica_heart" or phase != Phase.ACTIVE or current != shoots or not has_trait(&"nerveux") or not SpriteArt.enabled:
		return
	if not _nerve_fx_checked:
		_nerve_fx_checked = true
		if ResourceLoader.exists(NERVE_FX, "Texture2D"):
			_nerve_fx = ResourceLoader.load(NERVE_FX, "Texture2D") as Texture2D
	if _nerve_fx == null or _nerve_fx.get_size() != Vector2(24, 80):
		return
	for rect: Rect2 in telegraph_rects():
		var ink := Rect2(to_local(rect.position), rect.size).grow(-2.0)
		if ink.has_area():
			draw_texture_rect(_nerve_fx, ink, false, Color(1.0,1.0,1.0,0.68))


## [D] 10/12 (Conseil) : la blessure se voit. Une fissure par palier franchi (75, 50, 25 % de vie).
static func scar_tier(hp: int, max_hp: int) -> int:
	if max_hp <= 0:
		return 0
	var tier: int = 0
	for limit: float in [0.75, 0.5, 0.25]:
		if hp <= int(max_hp * limit):
			tier += 1
	return tier


const SCARS: Array = [
	[Vector2(-0.6, -0.5), Vector2(-0.1, 0.0), Vector2(-0.3, 0.5)],
	[Vector2(0.5, -0.6), Vector2(0.15, -0.1), Vector2(0.55, 0.3)],
	[Vector2(-0.2, 0.7), Vector2(0.2, 0.25), Vector2(0.05, -0.35)],
]


static func atlas_scar_point(p: Vector2) -> Vector2:
	# La chair peinte n’est pas circulaire : garder la fente dans son alpha,
	# même dans les poses plus étroites. Le secours conserve ses repères.
	return p * Vector2(0.74, 0.75) + Vector2(0, 0.10)


func _draw_scars(center: Vector2, radius: float, painted: bool = false) -> void:
	if phase == Phase.DEAD:
		return
	for index: int in scar_tier(health.hp, health.max_hp):
		var line := PackedVector2Array()
		for point: Vector2 in SCARS[index]:
			line.append(center + (_painted_scar_point(point) if painted else point) * radius)
		draw_polyline(line, Color("#1a0a10"), 2.0)


## Trois silhouettes distinctes : fente gauche, fente droite, éclat du bas.
## Le cœur fait ~44 px de large à l'échelle 1×. Les branches et les lèvres
## épaisses restent lisibles en bas contraste ou sans distinguer les teintes.
const BLOCK_SCAR_SHAPES: Array = [
	[
		[Vector2(-0.63, -0.66), Vector2(-0.42, -0.46), Vector2(-0.52, -0.23),
			Vector2(-0.32, -0.07), Vector2(-0.47, 0.21), Vector2(-0.35, 0.39)],
		[Vector2(-0.52, -0.23), Vector2(-0.71, -0.07), Vector2(-0.68, 0.12)],
	],
	[
		[Vector2(0.52, -0.66), Vector2(0.31, -0.48), Vector2(0.47, -0.22),
			Vector2(0.31, 0.03), Vector2(0.59, 0.24), Vector2(0.55, 0.42)],
		[Vector2(0.47, -0.22), Vector2(0.73, -0.15), Vector2(0.68, 0.04)],
	],
	[
		[Vector2(-0.34, 0.77), Vector2(-0.23, 0.56), Vector2(-0.04, 0.65),
			Vector2(0.06, 0.39), Vector2(0.22, 0.59), Vector2(0.37, 0.75)],
		[Vector2(0.06, 0.39), Vector2(-0.07, 0.24), Vector2(-0.02, 0.12)],
	],
]
const BLOCK_SCAR_LIP := Color("#ffc39c")
const BLOCK_SCAR_CLEFT := Color("#210d19")


func _draw_block_scars(center: Vector2, radius: float, painted: bool = false) -> void:
	if phase == Phase.DEAD:
		return
	var width := maxf(2.5, radius * 0.14) * (0.85 if painted else 1.0)
	for index: int in scar_tier(health.hp, health.max_hp):
		for stroke: Array in BLOCK_SCAR_SHAPES[index]:
			var line := PackedVector2Array()
			for point: Vector2 in stroke:
				line.append(center + (_painted_scar_point(point) if painted else point) * radius)
			draw_polyline(line, BLOCK_SCAR_LIP, width + (1.8 if painted else 2.4), false)
			draw_polyline(line, BLOCK_SCAR_CLEFT, width, false)


func attack_by_id(id: StringName) -> AttackSpec:
	if id == sweep.id:
		return sweep
	if id == shoots.id:
		return shoots
	return null


func net_state() -> Dictionary:
	var snapshot: Dictionary = super()
	snapshot["heart_kind"] = kind
	snapshot["heart_traits"] = traits
	if block_visible_scars:
		snapshot["block_visible_scars"] = true
	elif organica_beat_art:
		snapshot["organica_beat_art"] = true
	return snapshot


func apply_net_state(snapshot: Dictionary) -> void:
	var visual: Variant = snapshot.get("block_visible_scars", false)
	block_visible_scars = visual is bool and visual
	organica_beat_art = snapshot.get("organica_beat_art", false) == true
	var received := StringName(str(snapshot.get("heart_kind", kind)))
	if FACTS.has(received):
		kind = received
		traits.clear()
		for raw: Variant in snapshot.get("heart_traits", []):
			var mutation := StringName(str(raw))
			if MUTANT_POOL.has(mutation) and not traits.has(mutation):
				traits.append(mutation)
	super(snapshot)


func net_type() -> StringName:
	return &"organica_heart"
