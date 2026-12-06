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
}
## Cœur blindé : part des dégâts qui traverse l'armure hors des ouvertures.
const ARMOR_PASS: float = 0.25

var kind: StringName = &"musculaire"
var hostility: StringName = OrganicaHostility.DORMANCE


## À appeler avant l'ajout à la scène : les PV sont fixés au premier _ready.
func configure(heart_kind: StringName, level: StringName) -> bool:
	if not FACTS.has(heart_kind) or OrganicaHostility.rank(level) < 0:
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


## Cœur blindé : l'armure s'ouvre seulement pendant la récupération qui suit un coup.
func armor_open() -> bool:
	return kind != &"blinde" or phase == Phase.RECOVERY or phase == Phase.STAGGER or phase == Phase.DEAD


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if armor_open() or info == null:
		return super(info, source)
	var reduced: DamageInfo = info.copy()
	reduced.amount = maxi(1, int(floor(info.amount * ARMOR_PASS)))
	return super(reduced, source)


## Cœur nerveux : une troisième décharge, de l'autre côté de la première.
## Le contrôle de fuite de l'Esprit refuse l'attaque si aucun refuge ne reste.
func _zones_for(spec: AttackSpec) -> Array[Rect2]:
	var zones: Array[Rect2] = super(spec)
	if kind != &"nerveux" or spec != shoots or zones.is_empty() or not is_instance_valid(target):
		return zones
	var min_x: float = EDGE_MARGIN + SHOOT_WIDTH / 2.0
	var first: float = clampf(target.global_position.x, min_x, room_width - min_x)
	var third: float = first + (-SHOOT_SPACING if first < global_position.x else SHOOT_SPACING)
	if third >= min_x and third <= room_width - min_x:
		var left: float = third - SHOOT_WIDTH / 2.0
		_append_ground_band(zones, left, left + SHOOT_WIDTH, SHOOT_HEIGHT)
	return zones


func boss_title() -> String:
	return String(FACTS[kind]["title"])


func consequence() -> StringName:
	return FACTS[kind]["consequence"]


## Pas encore de planche dédiée : le corps est dessiné à la main.
func art_id() -> StringName:
	return &""


func _draw_simple_body() -> float:
	var beat: float = 1.0 + 0.06 * sin(_clock * TAU * 1.2)
	var radius: float = 22.0 * beat
	var center := Vector2(0, -body_size.y / 2.0)
	if phase == Phase.DEAD:
		radius *= clampf(phase_time / RETREAT_TIME, 0.3, 1.0)
	elif phase == Phase.WINDUP:
		radius *= 0.9
	elif phase == Phase.ACTIVE:
		radius *= 1.15
	var flesh: Color = body_color
	if _flash > 0.0 and phase != Phase.DEAD and GameSettings.effects_scale() > 0.0:
		flesh = GameSettings.flash_color(body_color)
	draw_circle(center, radius + 3.0, Color("#30151e"))
	draw_circle(center, radius, flesh)
	draw_circle(center + Vector2(-6, -6), radius * 0.3, Color("#d26b70"))
	if boss_phase == 2 and phase == Phase.RECOVERY:
		draw_circle(center, radius * 0.45, Color("#e6d9bd"))
	return center.y - radius


func attack_by_id(id: StringName) -> AttackSpec:
	if id == sweep.id:
		return sweep
	if id == shoots.id:
		return shoots
	return null


func net_type() -> StringName:
	return &"organica_heart"
