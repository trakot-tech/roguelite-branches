class_name OrganicaPrimordial
extends OrganicaHeart
## Cœur primordial (lot 10, 1re tranche) : le dernier cœur d'Organica se réveille.
## Il hérite des pouvoirs de tous les cœurs détruits, et le pouvoir du dernier cœur
## (le « dominant ») est renforcé. Le combat a 3 phases, chacune annoncée par une pause :
## phase 1, le pouvoir dominant seul ; phase 2 (sous 70 % des PV, comme le cahier), la moitié des pouvoirs
## hérités ; phase 3 (sous 35 %), tous. Les attaques restent celles des cœurs : annoncées,
## avec un refuge (le contrôle de fuite de l'Esprit refuse une attaque sans refuge).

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

signal tier_changed(tier: int)

## Pouvoirs du dernier cœur (1, ou 2 si c'était le cœur mutant).
var dominant: Array[StringName] = []
## Pouvoirs des cœurs détruits, dans l'ordre de destruction, sans doublon ni dominant.
var inherited: Array[StringName] = []
var tier: int = 1
## Vrai une fois devenu Cœur parasitaire (il a absorbé le Ver). Une seule fois.
var parasite: bool = false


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


func _think(delta: float) -> void:
	check_tier()
	super(delta)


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
func become_parasite() -> bool:
	if parasite or health == null or health.is_dead():
		return false
	parasite = true
	OrganicaShowdown.empower(self, [sweep, shoots])
	return true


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


func _draw_simple_body() -> float:
	var top: float = super()
	# Une couronne de veines par phase : on lit la phase d'un coup d'œil.
	var center := Vector2(0, -body_size.y / 2.0)
	for ring: int in range(tier):
		draw_arc(center, 26.0 + ring * 5.0, 0.0, TAU, 24, Color("#9272d1", 0.8 - ring * 0.2), 1.5)
	return top
