class_name OrganicaPrimordial
extends OrganicaHeart
## Cœur primordial (lot 10, 1re tranche) : le dernier cœur d'Organica se réveille.
## Il hérite des pouvoirs de tous les cœurs détruits, et le pouvoir du dernier cœur
## (le « dominant ») est renforcé. Le combat a 3 phases, chacune annoncée par une pause.
## Les pouvoirs s'ajoutent et le comportement change (cahier §6, choix de l'utilisateur du 08/12) :
## - phase 1, « Instinct de survie » : le pouvoir dominant seul ; le cœur reste sur place ;
## - phase 2 (sous 70 % des PV), « Incarnation » : la moitié des pouvoirs hérités ; le cœur
##   marche lentement vers sa cible ;
## - phase 3 (sous 35 %), « Agonie du monde » : tous les pouvoirs ; le cœur s'arrête et l'arène
##   attaque : une veine sort du sol sous la cible toutes les 3 s, annoncée 0,9 s avant.
## Les attaques restent annoncées, avec un refuge (contrôle de fuite de l'Esprit).

const HP_FACTOR: float = 1.5
const TIER_AT: Array[float] = [0.70, 0.35]
const TIER_CUES: Array[String] = [
	"Le dernier cœur se gonfle de tout ce que tu as détruit.",
	"Les pouvoirs des cœurs morts reviennent dans ses battements.",
	"Le Cœur primordial bat avec toute la région.",
]
## Pouvoir dominant renforcé.
const DOMINANT_ARMOR_PASS: float = 0.15
const DOMINANT_EXTRA_CAP: int = 3
const DOMINANT_MEND: float = 0.15
const DOMINANT_ACID_LIFE: float = 4.5
const DOMINANT_SWEEP: float = 1.2
## [D] Phase 2 : vitesse de marche, et distance où il s'arrête près de sa cible.
const CHASE_SPEED: float = 40.0
const CHASE_STOP: float = 56.0
## [D] Phase 3 : une veine toutes les 3 s, large comme une colonne. Elle blesse après 0,9 s
## (le temps d'en sortir) et disparaît 0,7 s plus tard.
const VEIN: StringName = &"veine"
const VEIN_EVERY: float = 3.0
const VEIN_WIDTH: float = 32.0
const VEIN_HEIGHT: float = 10.0
const VEIN_ARM: float = 0.9
const VEIN_LIFE: float = 1.6
## Cœur parasitaire : la morsure prise au Ver (mêmes dégâts de base et même portée).
const STOLEN_BITE_REACH: float = 48.0
const STOLEN_BITE_HEIGHT: float = 32.0

signal tier_changed(tier: int)

## Pouvoirs du dernier cœur (1, ou 2 si c'était le cœur mutant).
var dominant: Array[StringName] = []
## Pouvoirs des cœurs détruits, dans l'ordre de destruction, sans doublon ni dominant.
var inherited: Array[StringName] = []
var tier: int = 1
## Vrai une fois devenu Cœur parasitaire (il a absorbé le Ver). Une seule fois.
var parasite: bool = false
## Morsure prise au Ver par le Cœur parasitaire (null sinon). Plus faible si sa mâchoire était cassée.
var stolen_bite: AttackSpec
## Pointes du Ver intactes au moment de l'absorption : une décharge de plus.
var stolen_spikes: bool = false
var _vein_wait: float = VEIN_EVERY


func _init() -> void:
	super()
	# Ses propres veines ne le blessent pas.
	element_immunities.append(VEIN)


## À appeler avant l'ajout à la scène. Tous les pouvoirs viennent de MUTANT_POOL.
func configure_primordial(dominant_powers: Array[StringName], inherited_powers: Array[StringName],
		level: StringName) -> bool:
	if dominant_powers.is_empty() or dominant_powers.size() > 2 or OrganicaHostility.rank(level) < 0:
		return false
	var seen: Array[StringName] = []
	for power: StringName in dominant_powers + inherited_powers:
		if not MUTANT_POOL.has(power) or seen.has(power):
			return false
		seen.append(power)
	dominant.assign(dominant_powers)
	inherited.assign(inherited_powers)
	kind = &"primordial"
	hostility = level
	var factors: Vector2 = OrganicaHostility.heart_scale(level)
	max_hp = int(round(BASE_HP * HP_FACTOR * factors.x))
	var sweep_boost: float = DOMINANT_SWEEP if dominant.has(&"musculaire") else 1.0
	sweep.damage = int(round(BASE_CONTRACTION * factors.y * sweep_boost))
	shoots.damage = int(round(BASE_WAVE * factors.y))
	tier = 1
	_refresh_traits()
	return true


## Pouvoirs hérités actifs à une phase : aucun, puis la moitié (arrondie au-dessus), puis tous.
func active_inherited(at_tier: int) -> int:
	if at_tier <= 1:
		return 0
	if at_tier == 2:
		return ceili(inherited.size() / 2.0)
	return inherited.size()


func _refresh_traits() -> void:
	var active: Array[StringName] = []
	active.assign(dominant)
	for index: int in range(active_inherited(tier)):
		active.append(inherited[index])
	traits.assign(active)


func has_trait(property_id: StringName) -> bool:
	return traits.has(property_id)


## Passe à la phase méritée par les PV, une phase à la fois. Renvoie vrai si la phase a changé.
func check_tier() -> bool:
	if health == null or health.is_dead() or tier >= 3:
		return false
	var wanted: int = 1
	for index: int in range(TIER_AT.size()):
		if health.hp <= health.max_hp * TIER_AT[index]:
			wanted = index + 2
	if wanted <= tier:
		return false
	tier += 1
	_refresh_traits()
	# Pause annoncée : l'attaque en cours s'arrête, le joueur voit le changement.
	current = null
	phase_time = 0.0
	_zones.clear()
	_phase_pose_until = _clock + PHASE_PAUSE
	tier_changed.emit(tier)
	return true


## Comportement de la phase : &"suspendu", &"mobile" ou &"arene".
func behavior() -> StringName:
	if tier >= 3:
		return &"arene"
	return &"mobile" if tier == 2 else &"suspendu"


func _think(delta: float) -> void:
	check_tier()
	if behavior() == &"arene" and _clock >= _phase_pose_until:
		_pulse_arena(delta)
	super(delta)


## Phase 2 : il marche vers sa cible quand il n'attaque pas. Sinon, il reste sur place.
func _move_idle(delta: float) -> void:
	if behavior() != &"mobile" or not is_instance_valid(target) or current != null:
		super(delta)
		return
	var gap: float = target.global_position.x - global_position.x
	var wanted: float = signf(gap) * CHASE_SPEED if absf(gap) > CHASE_STOP else 0.0
	# Jamais contre les bords de l'arène.
	if (wanted < 0.0 and global_position.x <= EDGE_MARGIN + body_size.x) \
			or (wanted > 0.0 and global_position.x >= room_width - EDGE_MARGIN - body_size.x):
		wanted = 0.0
	velocity.x = move_toward(velocity.x, wanted, 300.0 * delta)


## Phase 3 : l'arène frappe là où se tient la cible, à intervalle régulier.
func _pulse_arena(delta: float) -> void:
	_vein_wait -= delta
	if _vein_wait > 0.0 or not is_instance_valid(target) or health.is_dead():
		return
	_vein_wait = VEIN_EVERY
	raise_vein(target.global_position.x)


## Fait sortir une veine du sol, centrée sur `x`. Renvoie le premier morceau créé, ou null.
func raise_vein(x: float) -> Hazard:
	var parent := get_parent()
	if parent == null:
		return null
	var zones: Array[Rect2] = []
	var left: float = clampf(x - VEIN_WIDTH / 2.0, EDGE_MARGIN, room_width - EDGE_MARGIN - VEIN_WIDTH)
	_append_ground_band(zones, left, left + VEIN_WIDTH, VEIN_HEIGHT)
	var first: Hazard = null
	for zone: Rect2 in zones:
		var vein := Hazard.new()
		vein.setup(zone, true, VEIN, VEIN_LIFE, VEIN_ARM)
		parent.add_child(vein)
		if first == null:
			first = vein
	return first


func _on_attack_finished() -> void:
	super()
	check_tier()


## Texte du bandeau de vie (hud.gd) : la phase sur 3.
func phase_label() -> String:
	return "phase %d/3" % tier


## Seuils de phase dessinés sur la barre de vie.
func phase_marks() -> Array[float]:
	return TIER_AT.duplicate()


func tier_cue() -> String:
	return TIER_CUES[clampi(tier, 1, 3) - 1]


func armor_pass() -> float:
	return DOMINANT_ARMOR_PASS if dominant.has(&"blinde") else ARMOR_PASS


func extra_cap() -> int:
	return DOMINANT_EXTRA_CAP if dominant.has(&"nerveux") or dominant.has(&"immunitaire") else IMMUNE_MAX_EXTRA


func mend_share() -> float:
	return DOMINANT_MEND if dominant.has(&"symbiotique") else LINK_MEND


func acid_life() -> float:
	return DOMINANT_ACID_LIFE if dominant.has(&"corrosif") else ACID_LIFE


## Conséquences : aucune, c'est le combat final (les sorties viennent au lot 10, tranches suivantes).
func consequences() -> Array[StringName]:
	var none: Array[StringName] = []
	return none


func consequence() -> StringName:
	return &""


## Le Cœur absorbe le Ver : il devient Cœur parasitaire. Renvoie faux s'il l'est déjà ou s'il est mort.
## Il prend les attaques du Ver avec ses blessures (choix de l'utilisateur du 08/12) :
## sa morsure (à 70 % si la mâchoire du Ver était cassée), et une décharge de plus si
## les pointes du Ver étaient intactes.
func become_parasite(eaten: OrganicaWorm = null) -> bool:
	if parasite or health == null or health.is_dead():
		return false
	parasite = true
	var jaw: float = OrganicaWormBoss.JAW_CUT if eaten != null and eaten.part_broken(&"machoire") else 1.0
	stolen_bite = AttackSpec.make(&"parasite_morsure", &"melee", 0.8, 0.12, 0.7,
		int(round(OrganicaWormBoss.BASE_BITE * jaw)))
	stolen_spikes = eaten == null or not eaten.part_broken(&"pointes")
	OrganicaShowdown.empower(self, [sweep, shoots, stolen_bite])
	return true


func extra_columns() -> int:
	return super() + (1 if parasite and stolen_spikes else 0)


func choose_attack() -> AttackSpec:
	if stolen_bite != null and is_instance_valid(target) and not target_elevated() \
			and absf(target.global_position.x - global_position.x) <= STOLEN_BITE_REACH:
		return stolen_bite
	return super()


func _zones_for(spec: AttackSpec) -> Array[Rect2]:
	if spec != null and spec == stolen_bite:
		var zones: Array[Rect2] = []
		var front: float = global_position.x + facing * STOLEN_BITE_REACH
		_append_ground_band(zones, minf(global_position.x, front), maxf(global_position.x, front), STOLEN_BITE_HEIGHT)
		return zones
	return super(spec)


func attack_by_id(id: StringName) -> AttackSpec:
	if stolen_bite != null and id == stolen_bite.id:
		return stolen_bite
	return super(id)


func boss_title() -> String:
	return "Cœur parasitaire" if parasite else "Cœur primordial"


func net_type() -> StringName:
	return &"organica_primordial"


func net_state() -> Dictionary:
	var state := super()
	state["tr"] = tier
	if parasite:
		state["px"] = true
	return state


func apply_net_state(state: Dictionary) -> void:
	super(state)
	var received: Variant = state.get("tr", tier)
	if received is int and received >= 1 and received <= 3 and received != tier:
		tier = received
		_refresh_traits()
	# L'invité voit la forme parasitaire ; les dégâts restent calculés chez l'hôte.
	parasite = state.get("px", false) == true
	if parasite and stolen_bite == null:
		# Chez l'invité, seulement pour reconnaître et dessiner l'attaque annoncée.
		stolen_bite = AttackSpec.make(&"parasite_morsure", &"melee", 0.8, 0.12, 0.7, OrganicaWormBoss.BASE_BITE)


func _draw_simple_body() -> float:
	var top: float = super()
	# Une couronne de veines par phase : on lit la phase d'un coup d'œil.
	var center := Vector2(0, -body_size.y / 2.0)
	for ring: int in range(tier):
		draw_arc(center, 26.0 + ring * 5.0, 0.0, TAU, 24, Color("#9272d1", 0.8 - ring * 0.2), 1.5)
	return top
