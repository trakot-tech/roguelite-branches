class_name TierBoss
extends Enemy
## Base des chefs de faction du palier 1 (J5-a, formes provisoires).
## Commun : attention partagée en coop (le héros le moins visé), deux phases (50 % PV), délais
## entre attaques avec plancher, PV ×1,4 seulement en coop, défaite NON canonique (le chef met
## un genou à terre puis se retire : il pourra revenir lors d'une autre expédition).
## Chaque chef définit ses attaques (choose_attack) et son déplacement entre attaques (_move_idle).
## Construit en code (pas de .tscn) : recréé tel quel par le registre réseau chez l'invité.

signal phase_changed(new_phase: int)

const COOP_HP_MULT: float = 1.4
## J6 (mesure : en coop, les coups cumulés des deux héros étourdissaient le chef toutes les ~1,7 s,
## 27 % du temps, attaques presque toutes interrompues) : en coop SEULEMENT, l'équilibre suit le
## nombre de joueurs et un court répit suit chaque étourdissement. Solo inchangé [T].
const COOP_POISE_MULT: float = 1.6
const COOP_STAGGER_GUARD: float = 1.5
const COOP_GAP_MULT: float = 0.85
const PHASE2_GAP_MULT: float = 0.8
## Aucun délai entre deux attaques sous ce plancher, quels que soient la phase et le mode [T].
const GAP_FLOOR: float = 0.5
## Le télégraphe suivant attend la disparition des dangers lancés (ondes, pierres) + ce délai.
const AFTER_PROJECTILES: float = 0.4
const ELEVATED_TARGET: float = 20.0
## Défaite : genou à terre puis retrait (fondu à la fin).
const RETREAT_TIME: float = 1.6
const BOSS_FROST_DURATION: float = 0.4
const BOSS_FROST_TIME: float = 0.85
const BOSS_FROST_SPEED: float = 0.75

@export var rng_seed: int = 1

var faction: StringName = &""
## Refonte V4 : boss de biome (pas de communauté) — titre propre et pas d'étendard de camp.
var title_override: String = ""
var show_banner: bool = true
var boss_phase: int = 1
var phase_two_enabled: bool = true
var coop: bool = false
var rng := RandomNumberGenerator.new()
## Attaques reçues par joueur (répartition de l'attention en coop).
var attacks_on: Dictionary = {}
var gap_min: float = 0.8
var gap_max: float = 1.2
## Temps minimal pour se retourner (0 = immédiat). Un chef lourd se retourne lentement :
## frapper dans son dos est une vraie option.
var turn_time: float = 0.0

var _gap: float = 1.2
var _last_ids: Array[StringName] = []
var _focus_slot: int = 0
var _behind_time: float = 0.0
## Dégâts reçus multipliés (fenêtre de punition : chef sonné contre un mur).
var _vulnerable_mult: float = 1.0


func _init_body(size: Vector2) -> void:
	collision_layer = Combat.ENEMY_MASK
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = size - Vector2(4, 2)
	shape.shape = rect
	shape.position = Vector2(0, -rect.size.y / 2.0)
	add_child(shape)
	var hp := Health.new()
	hp.name = "Health"
	add_child(hp)
	body_size = size


func _ready() -> void:
	super()
	phase_changed.connect(_phase_fx)
	add_to_group(&"boss")
	add_to_group(&"tier_bosses")
	# Résistance au gel (générique) : 40 % de la durée, ralenti atténué. Un chef gelé reste
	# capable de réagir (pas de verrouillage par la Prison de givre) [T].
	status_duration_mult = {&"givre": BOSS_FROST_DURATION}
	frost_time_factor = BOSS_FROST_TIME
	frost_speed_factor = BOSS_FROST_SPEED
	rng.seed = rng_seed
	_gap = 1.4  # laisse le temps d'entrer et de lire l'arène


## Nom affiché (HUD) ; surchargé par chaque chef.
func boss_title() -> String:
	return title_override if title_override != "" else "Chef"


## Coop : PV modérément augmentés (×1,4), cadence légèrement accrue, attention partagée.
func setup_team(hero_count: int) -> void:
	coop = hero_count > 1
	if coop:
		health.max_hp = int(round(max_hp * COOP_HP_MULT))
		health.hp = health.max_hp


func next_gap() -> float:
	var g: float = rng.randf_range(gap_min, gap_max)
	if boss_phase == 2:
		g *= PHASE2_GAP_MULT
	if coop:
		g *= COOP_GAP_MULT
	return maxf(g, GAP_FLOOR)


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if _vulnerable_mult != 1.0 and info.source_slot > 0:
		# Copie : le même DamageInfo peut servir à d'autres cibles du même coup.
		var boosted := info.copy()  # tous les drapeaux conservés (coup secondaire, étiquette, origine)
		boosted.amount = int(round(info.amount * _vulnerable_mult))
		info = boosted
	_apply_coop_poise()  # équilibre à jour au moment même du coup (répit, mode coop)
	var applied: bool = super(info, source)
	if applied and phase_two_enabled and boss_phase == 1 and health.hp * 2 <= health.max_hp and not health.is_dead():
		boss_phase = 2
		_on_phase_two()
		phase_changed.emit(2)
	return applied


func _on_phase_two() -> void:
	pass


# --- Attention partagée (coop) ------------------------------------------------

func _find_target() -> Hero:
	var alive: Array[Hero] = []
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and not h.is_dead() and not h.absent:
			alive.append(h)
	if alive.is_empty():
		return null
	for h: Hero in alive:
		if h.player_slot == _focus_slot:
			return h
	var best: Hero = _least_attacked(alive)
	_focus_slot = best.player_slot
	return best


func _least_attacked(alive: Array[Hero]) -> Hero:
	var best: Hero = null
	for h: Hero in alive:
		if best == null:
			best = h
			continue
		var a: int = attacks_on.get(h.player_slot, 0)
		var b: int = attacks_on.get(best.player_slot, 0)
		if a < b or (a == b and h.global_position.distance_to(global_position) < best.global_position.distance_to(global_position)):
			best = h
	return best


func alive_heroes() -> Array[Hero]:
	var out: Array[Hero] = []
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and not h.is_dead() and not h.absent:
			out.append(h)
	return out


## Héros le plus éloigné (récompense le placement croisé en coop).
func farthest_hero() -> Hero:
	var best: Hero = null
	for h: Hero in alive_heroes():
		if best == null or h.global_position.distance_to(global_position) > best.global_position.distance_to(global_position):
			best = h
	return best


# --- Boucle ---------------------------------------------------------------

## L'équipe change en plein combat (invité parti / revenu) : le mode coop suit, et les PV sont
## remis à l'échelle en gardant la même proportion (pas de PV ×1,4 contre un héros seul).
func _update_team() -> void:
	var present: int = 0
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Hero
		if h != null and not h.absent:
			present += 1
	var want: bool = present > 1
	if want == coop:
		return
	var ratio: float = float(health.hp) / float(maxi(health.max_hp, 1))
	coop = want
	health.max_hp = int(round(max_hp * (COOP_HP_MULT if coop else 1.0)))
	health.hp = maxi(1, int(round(health.max_hp * ratio)))


func _think(delta: float) -> void:
	_update_team()
	_apply_coop_poise(delta)
	_vulnerable_mult = 1.0
	if target == null:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		return
	_update_facing(delta)
	_gap -= delta
	_move_idle(delta)
	if _gap > 0.0 or not is_on_floor() or _own_dangers_alive():
		return
	var spec: AttackSpec = choose_attack()
	if spec == null:
		return
	attacks_on[target.player_slot] = int(attacks_on.get(target.player_slot, 0)) + 1
	start_attack(spec)


## Retournement : immédiat, ou après `turn_time` passé avec la cible dans le dos.
func _update_facing(delta: float) -> void:
	var want: int = 1 if target.global_position.x >= global_position.x else -1
	if want == facing:
		_behind_time = 0.0
		return
	_behind_time += delta
	if _behind_time >= turn_time:
		facing = want
		_behind_time = 0.0


## Le chef ne relance pas tant que ses ondes/pierres sont en vol (+ AFTER_PROJECTILES) :
## pas de superposition onde + pierre impossible à lire.
func _own_dangers_alive() -> bool:
	for node: Node in get_tree().get_nodes_in_group(Combat.THREAT_GROUP):
		if node is EnemyProjectile and (node as EnemyProjectile).threat_id == get_instance_id():
			_gap = maxf(_gap, AFTER_PROJECTILES)
			return true
	return false


## Comme Enemy.start_attack, mais un chef à retournement lent garde son orientation actuelle
## AVANT que l'attaque ne calcule sa trajectoire (charge, coup) : pas de volte-face instantanée.
func start_attack(spec: AttackSpec) -> void:
	if turn_time <= 0.0:
		super(spec)
		return
	current = spec
	phase = Phase.WINDUP
	phase_time = spec.windup
	_on_windup_start(spec)


func _on_attack_finished() -> void:
	_focus_slot = 0
	_last_ids.append(current.id)
	if _last_ids.size() > 3:
		_last_ids.pop_front()
	_gap = next_gap()


var _base_poise: int = -1
var _guard_until: float = -1.0


## Équilibre effectif : base en solo ; ×1,6 en coop, et nul pendant le répit qui suit un étourdissement.
func _apply_coop_poise(_delta: float = 0.0) -> void:
	if _base_poise < 0:
		_base_poise = poise
	if not coop:
		poise = _base_poise
	elif _clock < _guard_until:
		poise = 0
	else:
		poise = int(round(_base_poise * COOP_POISE_MULT))


func _on_staggered() -> void:
	if coop:
		_guard_until = _clock + stagger_time + COOP_STAGGER_GUARD
		_apply_coop_poise()
	_gap = next_gap()
	_focus_slot = 0  # attaque interrompue : la cible suivante est à nouveau la moins visée


## Pas trois fois de suite la même attaque (sauf exception passée par `allow_repeat`).
func weighted_pick(specs: Array[AttackSpec], weights: Array[float], allow_repeat: StringName = &"") -> AttackSpec:
	var original: Array[float] = weights.duplicate()
	if _last_ids.size() >= 2 and _last_ids[-1] == _last_ids[-2] and _last_ids[-1] != allow_repeat:
		for i: int in specs.size():
			if specs[i].id == _last_ids[-1]:
				weights[i] = 0.0
	var total: float = 0.0
	for w: float in weights:
		total += w
	if total <= 0.0:
		# Seule l'attaque répétée reste possible : la répéter plutôt que rester inerte (sinon un
		# héros placé au bon endroit ne serait plus jamais menacé).
		weights = original
		for w: float in weights:
			total += w
	if total <= 0.0:
		return null
	var roll: float = rng.randf() * total
	for i: int in specs.size():
		roll -= weights[i]
		if roll <= 0.0 and weights[i] > 0.0:
			return specs[i]
	return specs[-1]


func target_elevated() -> bool:
	return target != null and target.global_position.y < global_position.y - ELEVATED_TARGET


## Surface (y) sous un point : sol ou plateforme.
func surface_below(from: Vector2) -> float:
	var query := PhysicsRayQueryParameters2D.create(from + Vector2(0, -6), from + Vector2(0, 600), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return float(hit["position"].y) if not hit.is_empty() else from.y


func spawn_projectile(kind: StringName, vel: Vector2, size: Vector2, pos: Vector2, life: float, info: DamageInfo, gravity: float = 0.0) -> EnemyProjectile:
	var p := EnemyProjectile.new()
	p.setup(kind, vel, size, info, life, true)
	p.threat_id = get_instance_id()
	p.gravity = gravity
	p.lands_on_platforms = gravity > 0.0
	get_parent().add_child(p)
	p.global_position = pos
	return p


## Défaite non canonique : genou à terre, puis retrait (le nœud disparaît après le fondu).
func _die() -> void:
	super()
	phase_time = RETREAT_TIME
	queue_redraw()  # silhouette « genou à terre » (Enemy ne redessine plus pendant le retrait)
	velocity = Vector2.ZERO


# --- Points d'extension -------------------------------------------------------

func choose_attack() -> AttackSpec:
	return null


func _move_idle(delta: float) -> void:
	velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)


# --- Dessin commun ----------------------------------------------------------

func _draw() -> void:
	if phase == Phase.DEAD:
		# Genou à terre : silhouette abaissée, puis fondu (Enemy gère l'alpha en fin de retrait).
		var r := Rect2(Vector2(-body_size.x / 2.0, -body_size.y * 0.6), Vector2(body_size.x, body_size.y * 0.6))
		if not draw_body_art():
			draw_rect(r, body_color.darkened(0.25))
			draw_rect(r, body_color.darkened(0.6), false, 1.0)
		draw_string(GameSettings.BODY_FONT, Vector2(-14, -body_size.y * 0.6 - 6.0), "...", HORIZONTAL_ALIGNMENT_LEFT, -1, 12, Color(1, 1, 1, 0.8))
		return
	super()
	_draw_banner()


## Étendard de la communauté au-dessus du chef (lecture du camp sans texte).
func _draw_banner() -> void:
	if not show_banner:
		return
	var c: Color = WorldState.COLORS.get(faction, Color.GRAY)
	var top: float = -body_size.y - 4.0
	draw_line(Vector2(-facing * body_size.x / 2.0, -body_size.y * 0.4), Vector2(-facing * body_size.x / 2.0, top - 12.0), Color(0.85, 0.85, 0.8), 1.0)
	var bx: float = -facing * body_size.x / 2.0
	draw_colored_polygon(PackedVector2Array([Vector2(bx, top - 12.0), Vector2(bx - facing * 9.0, top - 9.0), Vector2(bx, top - 6.0)]), c.lightened(0.15))


func net_state() -> Dictionary:
	var s := super()
	s["bp"] = boss_phase
	s["fa"] = faction
	return s


func apply_net_state(s: Dictionary) -> void:
	if _net_applied and int(s["bp"]) > boss_phase:
		_phase_fx(int(s["bp"]))
	boss_phase = s["bp"]
	faction = s["fa"]
	super(s)


## Changement de phase (hôte : signal ; invité : phase reçue) : onde, éclair, secousse marquée.
func _phase_fx(_new_phase: int) -> void:
	_flash = maxf(_flash, 0.15)
	Sfx.play(&"phase")
	var parent := get_parent()
	if parent != null:
		VfxBurst.play(parent, &"boss_phase", global_position + Vector2(0.0, -body_size.y * 0.5))
	Juice.nearby_shake(global_position, 3.0, 0.35)
