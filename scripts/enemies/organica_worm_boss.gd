class_name OrganicaWormBoss
extends BossEsprit
## Ver originel en combat (lot 11, 2e tranche, récit H-12). Ses PV, ses blessures et ses
## retraites viennent de son état d'expédition (OrganicaWorm) : ce nœud ne fait que le combat.
## Trois attaques annoncées, avec le contrôle de refuge de l'Esprit :
## - morsure : courte, devant lui (la mâchoire détruite retire 30 % des dégâts) ;
## - balayage osseux : bande au sol autour de lui (la queue détruite retire 40 % de portée) ;
## - éruption dorsale : colonnes qui jaillissent du sol (les pointes détruites en retirent la moitié).
## La partie touchée dépend d'où vient le coup : dessus = pointes, devant en haut = yeux,
## devant en bas = mâchoire, derrière = queue, sinon carapace (cahier V4 §5).

const BITE_REACH: float = 48.0
const BITE_HEIGHT: float = 32.0
const BASE_BITE: int = 18
const BASE_SWEEP: int = 14
const BASE_ERUPTION: int = 11
const JAW_CUT: float = 0.7
const TAIL_CUT: float = 0.6
const SHELL_BONUS: float = 1.2
## [D] Yeux détruits : il vise où était sa cible 0,8 s plus tôt (choix de l'utilisateur du 08/12).
## Il suffit de bouger pour éviter ses éruptions. Sa traque (pas encore en jeu) passera à 50 %.
const EYES_LAG: float = 0.8
const EYES_TRACKING: float = 0.5
## [D] Pouvoirs pris au Cœur par le Ver primordial : armure plus faible que celle du Cœur blindé.
const STOLEN_ARMOR_PASS: float = 0.5
const STOLEN_SWEEP: float = 1.2

## Le combat s'arrête : &"retraite", &"fuite" ou &"mort".
signal fight_over(outcome: StringName)

var bite := AttackSpec.make(&"ver_morsure", &"melee", 0.8, 0.12, 0.7, BASE_BITE)
var worm: OrganicaWorm
var primordial_summoned: bool = false
var last_part: StringName = &""
## Vrai une fois devenu Ver primordial (il a absorbé le Cœur). C'est alors le combat final :
## ses PV ne suivent plus l'état d'expédition, et sa mort termine le combat.
var primordial: bool = false
## Pouvoirs du Cœur pris par le Ver primordial (ceux qui étaient actifs quand il l'a absorbé).
var stolen: Array[StringName] = []
## Positions récentes de la cible : [temps, x], pour la visée sans yeux.
var _seen: Array[Vector2] = []
## Vrai pendant qu'un coup est transmis à l'état d'expédition : une mort du nœud attend son verdict.
var _hit_pending: bool = false


func _init() -> void:
	super()
	# Corps plus long et plus bas que l'Esprit : on agrandit la forme déjà créée.
	body_size = Vector2(64, 40)
	var shape := get_node("CollisionShape2D") as CollisionShape2D
	var rect := shape.shape as RectangleShape2D
	rect.size = body_size - Vector2(4, 2)
	shape.position = Vector2(0, -rect.size.y / 2.0)
	body_color = Color("#504538")
	sweep.id = &"ver_balayage"
	shoots.id = &"ver_eruption"
	sweep.damage = BASE_SWEEP
	shoots.damage = BASE_ERUPTION
	# Son acide (pris à un cœur corrosif) ne le blesse pas.
	element_immunities.append(OrganicaHeart.ACID)


## À appeler avant l'ajout à la scène, avec un Ver éveillé et en combat.
func configure_worm(state: OrganicaWorm) -> bool:
	if state == null or state.state != OrganicaWorm.FIGHTING:
		return false
	worm = state
	max_hp = OrganicaWorm.MAX_HP
	return true


func _ready() -> void:
	super()
	if worm != null:
		health.hp = worm.hp
	_apply_wounds()


## [D] En coop, le Ver garde les PV de son état d'expédition (pas de bonus ×1,4) :
## ses PV doivent rester les mêmes d'un combat à l'autre.
func setup_team(hero_count: int) -> void:
	super(hero_count)
	if worm != null:
		health.max_hp = OrganicaWorm.MAX_HP
		health.hp = worm.hp


## Les blessures gardées d'un combat à l'autre réduisent ses attaques.
func _apply_wounds() -> void:
	var power: float = OrganicaShowdown.HYBRID_DAMAGE if primordial else 1.0
	bite.damage = int(round(BASE_BITE * power * (JAW_CUT if _broken(&"machoire") else 1.0)))


func _broken(part: StringName) -> bool:
	return worm != null and worm.part_broken(part)


func sweep_reach() -> float:
	return SWEEP_REACH * (TAIL_CUT if _broken(&"queue") else 1.0)


## Éruptions : 2 colonnes, 1 si les pointes sont cassées, +1 s'il a pris un cœur nerveux ou immunitaire.
func eruption_columns() -> int:
	var columns: int = 1 if _broken(&"pointes") else 2
	if stolen.has(&"nerveux") or stolen.has(&"immunitaire"):
		columns += 1
	return columns


## Part de sa traque qui lui reste (1, ou 0,5 sans yeux). Servira quand la traque sera en jeu.
func tracking() -> float:
	return EYES_TRACKING if _broken(&"yeux") else 1.0


## Où il vise : sur sa cible, ou là où elle était 0,8 s plus tôt s'il n'a plus d'yeux.
func aim_x() -> float:
	if not is_instance_valid(target):
		return global_position.x
	if not _broken(&"yeux"):
		return target.global_position.x
	for sample: Vector2 in _seen:
		if sample.x >= _clock - EYES_LAG:
			return sample.y
	return target.global_position.x


func _think(delta: float) -> void:
	if is_instance_valid(target):
		_seen.append(Vector2(_clock, target.global_position.x))
		while _seen.size() > 1 and _seen[1].x <= _clock - EYES_LAG:
			_seen.pop_front()
	super(delta)


## Partie touchée selon la position de celui qui frappe.
func part_hit_from(point: Vector2) -> StringName:
	var body: Rect2 = body_rect()
	if point.y < body.position.y:
		return &"pointes"
	var ahead: bool = signf(point.x - global_position.x) == float(facing)
	if ahead:
		return &"yeux" if point.y < body.get_center().y else &"machoire"
	if absf(point.x - global_position.x) > body.size.x / 4.0:
		return &"queue"
	return &"carapace"


func choose_attack() -> AttackSpec:
	if not is_instance_valid(target):
		return null
	var gap: float = absf(target.global_position.x - global_position.x)
	if gap <= BITE_REACH and not target_elevated():
		return bite
	if gap <= sweep_reach() and not target_elevated():
		return sweep
	return shoots


func _zones_for(spec: AttackSpec) -> Array[Rect2]:
	var zones: Array[Rect2] = []
	if spec == bite:
		var front: float = global_position.x + facing * BITE_REACH
		_append_ground_band(zones, minf(global_position.x, front), maxf(global_position.x, front), BITE_HEIGHT)
		return zones
	if spec == sweep:
		var left: float = maxf(EDGE_MARGIN, global_position.x - sweep_reach())
		var right: float = minf(room_width - EDGE_MARGIN, global_position.x + sweep_reach())
		_append_ground_band(zones, left, right, SWEEP_HEIGHT)
		return zones
	if spec != shoots:
		return super(spec)
	return _eruption_zones()


## Colonnes d'éruption : la première là où il vise, les autres espacées de chaque côté.
func _eruption_zones() -> Array[Rect2]:
	var zones: Array[Rect2] = []
	var min_x: float = EDGE_MARGIN + SHOOT_WIDTH / 2.0
	var max_x: float = room_width - min_x
	var first: float = clampf(aim_x(), min_x, max_x)
	# Comme l'Esprit : la deuxième colonne vers le Ver, puis on alterne de part et d'autre.
	var toward: float = 1.0 if first < global_position.x else -1.0
	var centers: Array[float] = [first]
	var step: int = 1
	while centers.size() < eruption_columns() and step <= 6:
		var side: float = toward if step % 2 == 1 else -toward
		var center: float = first + side * SHOOT_SPACING * ceili(step / 2.0)
		if center >= min_x and center <= max_x:
			centers.append(center)
		step += 1
	for center: float in centers:
		var left: float = center - SHOOT_WIDTH / 2.0
		_append_ground_band(zones, left, left + SHOOT_WIDTH, SHOOT_HEIGHT)
	return zones


## Le Ver absorbe le Cœur : il devient Ver primordial. Renvoie faux s'il l'est déjà ou n'est pas en combat.
## Il prend les pouvoirs actifs du Cœur (choix de l'utilisateur du 08/12) :
## blindé = armure (la moitié des dégâts passe, sauf quand il récupère après une attaque) ;
## corrosif = acide après ses éruptions ; nerveux ou immunitaire = une colonne de plus ;
## musculaire = balayage +20 % ; symbiotique = soigne les monstres proches après chaque attaque.
func become_primordial(heart_powers: Array[StringName] = []) -> bool:
	if primordial or worm == null or worm.state != OrganicaWorm.FIGHTING or health.is_dead():
		return false
	primordial = true
	primordial_summoned = true
	for power: StringName in heart_powers:
		if OrganicaHeart.MUTANT_POOL.has(power) and not stolen.has(power):
			stolen.append(power)
	if stolen.has(&"musculaire"):
		sweep.damage = int(round(sweep.damage * STOLEN_SWEEP))
	OrganicaShowdown.empower(self, [bite, sweep, shoots])
	return true


func _on_attack_finished() -> void:
	super()
	if stolen.has(&"symbiotique"):
		OrganicaHeart.mend_around(self, OrganicaHeart.LINK_MEND)


## Acide (pouvoir corrosif pris au Cœur) : une flaque au pied de chaque colonne d'éruption.
func _enter_recovery() -> void:
	var drops: Array[Rect2] = []
	if stolen.has(&"corrosif") and current == shoots:
		for zone: Rect2 in _zones:
			drops.append(Rect2(zone.position.x, zone.end.y - OrganicaHeart.ACID_HEIGHT, zone.size.x, OrganicaHeart.ACID_HEIGHT))
	super()
	var parent := get_parent()
	for drop: Rect2 in drops:
		var safe: bool = parent != null
		for hero: Hero in alive_heroes():
			safe = safe and not hero._body_rect().intersects(drop)
		if safe:
			var puddle := Hazard.new()
			puddle.setup(drop, true, OrganicaHeart.ACID, OrganicaHeart.ACID_LIFE, OrganicaHeart.ACID_ARM)
			parent.add_child(puddle)


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if worm == null or info == null or worm.state != OrganicaWorm.FIGHTING:
		return false
	# Ses blessures comptent toujours, même sous sa forme primordiale (BUG-11).
	var hit := info
	if _broken(&"carapace"):
		hit = info.copy()
		hit.amount = int(round(info.amount * SHELL_BONUS))
	# Armure prise à un cœur blindé : ouverte seulement pendant sa récupération.
	if stolen.has(&"blinde") and phase != Phase.RECOVERY and phase != Phase.STAGGER:
		hit = hit.copy()
		hit.amount = maxi(1, int(floor(hit.amount * STOLEN_ARMOR_PASS)))
	var part: StringName = &"carapace"
	if source is Node2D:
		part = part_hit_from((source as Node2D).global_position)
	var before: int = health.hp
	# Avant le combat final, la barre s'arrête au seuil du combat : le nœud ne « meurt » pas
	# (aucun effet de mort ne se déclenche pour une simple retraite).
	health.floor_hp = 0 if primordial else worm.retreat_hp()
	_hit_pending = true
	var applied: bool = super(hit, source)
	_hit_pending = false
	var lost: int = before - health.hp
	if not applied or lost <= 0:
		return applied
	last_part = part
	if primordial:
		# Combat final : plus de retraite ; ses PV sont ceux du nœud, sa mort est définitive.
		worm.hurt_part(part, lost)
		_apply_wounds()
		if health.is_dead() and worm.die_as_primordial():
			_end_fight(&"mort")
		return applied
	var outcome: StringName = worm.take_damage(lost, part, primordial_summoned)
	# Le nœud suit l'état : ses PV ne remontent jamais, et ne tombent pas sous le seuil du combat.
	health.hp = worm.hp
	_apply_wounds()
	if outcome != &"":
		_end_fight(outcome)
	return applied


## Le nœud ne meurt que si l'état d'expédition le dit : un coup qui vide sa barre
## pendant un combat intermédiaire le fait seulement se retirer (BUG-10).
func _die() -> void:
	if _hit_pending:
		return
	super()


## Fin du combat : le Ver se retire, fuit ou meurt. Rien ne reste actif derrière lui.
func _end_fight(outcome: StringName) -> void:
	current = null
	_zones.clear()
	velocity = Vector2.ZERO
	fight_over.emit(outcome)
	if outcome == &"mort":
		super._die()
	else:
		set_physics_process(false)
		visible = false


func attack_by_id(id: StringName) -> AttackSpec:
	if id == bite.id:
		return bite
	return super(id)


func boss_title() -> String:
	return "Ver primordial" if primordial else "Ver originel"


func net_type() -> StringName:
	return &"organica_worm"


func _draw_simple_body() -> float:
	var body := Rect2(Vector2(-body_size.x / 2.0, -body_size.y), body_size)
	draw_rect(body.grow(2.0), Color("#30151e"))
	draw_rect(body, body_color)
	# Parties encore entières : pointes sur le dos, yeux à l'avant. Une partie détruite disparaît.
	if not _broken(&"pointes"):
		for index: int in range(4):
			var x: float = body.position.x + 10.0 + index * 12.0
			draw_colored_polygon(PackedVector2Array([Vector2(x, body.position.y), Vector2(x + 4, body.position.y - 8),
				Vector2(x + 8, body.position.y)]), Color("#c4b398"))
	if not _broken(&"yeux"):
		draw_circle(Vector2(facing * (body_size.x / 2.0 - 8.0), body.position.y + 10.0), 3.0, Color("#c4e66b"))
	return body.position.y
