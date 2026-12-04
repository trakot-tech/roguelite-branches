class_name FactionUnit
extends Enemy
## Combattant d'une des deux communautés (visuels placeholder, noms de rôles [P]).
## Agit SANS les joueurs : défend la réserve, attaque, ou transporte l'eau et fuit.
## N'attaque les héros que si sa communauté leur est hostile (ConflictState.hostile_to_team).
## Ses coups ne touchent que des cibles hostiles (pas de dégâts accidentels sur les héros neutres).
## Construit en code (pas de .tscn) : fabriqué tel quel par le registre réseau chez l'invité.

signal struck_by_player(unit: FactionUnit, slot: int, witnesses: Dictionary)
signal carried_out(unit: FactionUnit)

enum Role { DEFENDER, RAIDER, CARRIER }

## Valeurs [T] par rôle : PV, vitesse, dégâts, préparation, poise, taille.
const ROLE_STATS: Dictionary = {
	Role.DEFENDER: {"hp": 65, "speed": 60.0, "damage": 9, "windup": 0.5, "poise": 25, "size": Vector2(18, 26)},
	Role.RAIDER: {"hp": 55, "speed": 92.0, "damage": 10, "windup": 0.38, "poise": 15, "size": Vector2(15, 22)},
	Role.CARRIER: {"hp": 30, "speed": 82.0, "damage": 0, "windup": 0.0, "poise": 0, "size": Vector2(14, 20)},
}
const ATTACK_RANGE: float = 28.0
const HIT_SIZE := Vector2(30, 22)
const ATTACK_COOLDOWN: float = 0.55
const GUARD_RADIUS: float = 120.0
const RAIDER_DETECT: float = 700.0
const DEFENDER_DETECT: float = 170.0
const LOAD_TIME: float = 1.0
const CARRIER_DELAY: float = 2.5
const MAX_VERTICAL_REACH: float = 40.0
## Dégâts entre communautés (les héros subissent les dégâts pleins) : laisse aux joueurs le temps
## de découvrir la bataille et d'y peser [T].
const UNIT_VS_UNIT_DAMAGE: float = 0.4
## Un héros hostile n'est poursuivi que s'il est proche, ou s'il vient de frapper l'unité [T].
const HERO_ENGAGE_RANGE: float = 90.0
const GRUDGE_MEMORY: float = 4.0
## Assaillant mobile : saute sur les plateformes pour atteindre un héros perché (identité : mobilité).
const RAIDER_CLIMB_REACH: float = 130.0
const RAIDER_JUMP_SPEED: float = 360.0
const RAIDER_JUMP_COOLDOWN: float = 0.8
## Défenseur : lance une pierre en cloche (télégraphiée, marque au sol) sur un héros hostile
## perché hors de portée de sa masse (identité : défense de position). Pas de tir à plat [T].
const STONE_RANGE: float = 200.0
const STONE_MIN_HEIGHT: float = 30.0
const STONE_FLIGHT: float = 0.9
const STONE_GRAVITY: float = 520.0
const STONE_SIZE := Vector2(9, 9)
const STONE_MARK := Vector2(24, 32)
const STONE_COOLDOWN: float = 2.4
const STONE_DAMAGE: int = 9

var faction: StringName = &""
var role: Role = Role.RAIDER
## Hôte seulement : directeur du conflit (hostilités, réserve).
var director: ConflictDirector
var post_x: float = 0.0
var escape_x: float = 0.0
var carrying: bool = false
## Fin d'épisode : repli vers le bord (assaillants).
var retreating: bool = false
## OUTIL DE TEST (jamais activé en jeu) : unité immobile qui n'attaque pas, pour isoler une mécanique.
var passive: bool = false
## Guetteur des défenseurs (stabilisation J6) : posté à l'écart (passerelle est, au-dessus de la
## sortie des porteurs), il observe et ne se bat qu'en légitime défense. Il n'influence pas l'issue
## naturelle de la bataille, mais le frapper est un acte hostile envers les défenseurs : depuis
## chaque route, les deux camps sont ainsi atteignables sans traverser l'autre.
var lookout: bool = false
## Attitude affichée envers l'équipe : 1 = alliée, -1 = hostile, 0 = indifférente.
var mark: int = 0
var foe: Node2D

var _rest: float = 0.0
var _jump_cd: float = 0.0
var _stone_cd: float = 0.0
var _landing: Vector2 = Vector2.ZERO
var stone := AttackSpec.make(&"faction_stone", &"volley", 0.65, 0.1, 0.5, STONE_DAMAGE)
var _load: float = 0.0
var _delay: float = 0.0
var strike := AttackSpec.make(&"faction_strike", &"melee", 0.45, 0.12, 0.5, 9)


func _init() -> void:
	collision_layer = Combat.ENEMY_MASK
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	var rect := RectangleShape2D.new()
	rect.size = Vector2(14, 22)
	shape.shape = rect
	shape.position = Vector2(0, -11)
	add_child(shape)
	var hp := Health.new()
	hp.name = "Health"
	add_child(hp)


func configure(p_faction: StringName, p_role: Role) -> void:
	faction = p_faction
	role = p_role
	var st: Dictionary = ROLE_STATS[role]
	max_hp = st["hp"]
	move_speed = st["speed"]
	poise = st["poise"]
	body_size = st["size"]
	body_color = WorldState.COLORS.get(faction, Color.GRAY)
	strike = AttackSpec.make(&"faction_strike", &"melee", st["windup"], 0.12, 0.5, st["damage"])
	strike.knockback = Vector2(140, -90)
	if is_node_ready():
		health.max_hp = max_hp
		health.reset()


func _ready() -> void:
	super()
	remove_from_group(&"enemies")  # pas des « ennemis » de rencontre : HUD, bots et décompte les ignorent
	add_to_group(&"faction_units")
	_delay = CARRIER_DELAY if role == Role.CARRIER else 0.0


## Pas de cible-héros par défaut (Enemy.target) : la cible est choisie dans _think.
func _find_target() -> Hero:
	return null


func is_hostile_to_heroes() -> bool:
	return director != null and director.state.hostile_to_team(faction)


## Dégâts INDIRECTS d'un héros (écho, lame, réaction, éclats, détonation, brûlure) : acceptés
## seulement contre une communauté que l'équipe a déjà engagée par un coup VOLONTAIRE direct.
## Un effet indirect ne peut donc ni choisir le camp à la place des joueurs, ni blesser
## gratuitement un camp neutre ou allié (le premier engagement reste un acte direct).
func accepts_indirect_damage() -> bool:
	if director == null:
		return false
	var st: ConflictState = director.state
	return st.is_engaged() and st.alignment_cause == "engagement" and faction == WorldState.opposing(st.alignment)


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if info.derived and info.source_slot > 0 and not accepts_indirect_damage():
		return false
	# Entre communautés : pas d'étourdissement en chaîne (les mêlées durent, pertes des deux côtés).
	var saved_poise: int = poise
	if source is FactionUnit:
		poise = 0
	var direct := info.source_slot > 0 and not info.derived
	var witnesses: Dictionary = director.witnesses_to(self) if direct and director != null else {}
	var landed: bool = super(info, source)
	poise = saved_poise
	if landed and direct:  # brûlure, réactions : pas une nouvelle agression
		struck_by_player.emit(self, info.source_slot, witnesses)
	return landed


func _think(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	_delay = maxf(_delay - delta, 0.0)
	if director == null:
		return
	# Attitude affichée = faits constatés, jamais le camp de fait : hostile si la communauté s'en prend
	# aux héros ; alliée seulement si elle les a VUS frapper ses ennemis (pas pour une simple inaction).
	var aided: bool = director.state.knows_help(faction)
	mark = -1 if is_hostile_to_heroes() else (1 if aided else 0)
	if passive:
		velocity.x = 0.0  # outil de test : immobile et sans attaque, mais états et PV vivent normalement
		return
	if retreating:
		_walk_to(escape_x, delta, 1.0)
		if absf(global_position.x - escape_x) < 8.0:
			carried_out.emit(self)
		return
	match role:
		Role.CARRIER:
			_think_carrier(delta)
		Role.DEFENDER when lookout:
			# Légitime défense seulement : un ennemi au contact, à sa hauteur ; sinon il reste au poste.
			foe = _nearest_foe(ATTACK_RANGE * 1.6, false, false)
			if foe != null and absf(foe.global_position.y - global_position.y) <= 12.0:
				_fight_or_go(delta, post_x)
			else:
				foe = null
				_walk_to(post_x, delta, 0.5)
				if absf(global_position.x - post_x) < 6.0:
					facing = -1  # regarde vers la réserve, à l'ouest
		Role.DEFENDER:
			# Défense collective : faire face aux combattants avant de courir après les porteurs
			# (c'est ce qui laisse aux porteurs leur chance quand personne n'aide les défenseurs).
			foe = _nearest_foe(DEFENDER_DETECT, true, false)
			if foe == null:
				foe = _nearest_foe(DEFENDER_DETECT, true, true)
			_stone_cd = maxf(_stone_cd - delta, 0.0)
			if (foe == null or absf(foe.global_position.x - global_position.x) > ATTACK_RANGE * 2.0) and _try_stone():
				return
			_fight_or_go(delta, post_x)
		Role.RAIDER:
			foe = _nearest_foe(RAIDER_DETECT, false, true)
			_fight_or_go(delta, director.reserve.global_position.x + 30.0)


func _fight_or_go(delta: float, home_x: float) -> void:
	if foe == null:
		_walk_to(home_x, delta, 0.6)
		return
	var dx: float = foe.global_position.x - global_position.x
	facing = 1 if dx >= 0.0 else -1
	if absf(dx) <= ATTACK_RANGE and _rest <= 0.0 and is_on_floor():
		velocity.x = 0.0
		start_attack(strike)
		return
	var dy: float = foe.global_position.y - global_position.y
	_jump_cd = maxf(_jump_cd - delta, 0.0)
	# Assaillant face à un héros perché : il saute vers sa plateforme quand il est dessous.
	if role == Role.RAIDER and foe is Hero and dy < -24.0 and absf(dx) < 70.0 and is_on_floor() and _jump_cd <= 0.0:
		velocity.y = -RAIDER_JUMP_SPEED
		_jump_cd = RAIDER_JUMP_COOLDOWN
	if absf(dx) <= ATTACK_RANGE * 0.7 and absf(dy) <= MAX_VERTICAL_REACH:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
	else:
		# Cible plus bas : il peut se laisser tomber de sa plateforme pour la rejoindre.
		_walk_to(foe.global_position.x, delta, 1.0, dy > 24.0)


func _think_carrier(delta: float) -> void:
	var reserve: WaterReserve = director.reserve
	if _delay > 0.0:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		return
	if carrying:
		_walk_to(escape_x, delta, 1.0)
		if absf(global_position.x - escape_x) < 8.0:
			carried_out.emit(self)
		return
	if reserve.water <= 0:
		_walk_to(escape_x, delta, 1.0)  # plus rien à prendre : repli
		return
	if absf(global_position.x - reserve.global_position.x) > 12.0:
		_load = 0.0
		_walk_to(reserve.global_position.x, delta, 1.0)
		return
	velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
	_load += delta
	if _load >= LOAD_TIME and reserve.take():
		carrying = true
		_load = 0.0


func _walk_to(x: float, delta: float, speed_factor: float, allow_drop: bool = false) -> void:
	var dx: float = x - global_position.x
	if absf(dx) < 4.0:
		velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
		return
	var dir: int = 1 if dx > 0.0 else -1
	facing = dir
	var desired: float = dir * move_speed * speed_factor
	if is_on_floor() and not allow_drop and not _floor_ahead(dir):
		desired = 0.0
	velocity.x = move_toward(velocity.x, desired, 600.0 * delta)


func _floor_ahead(dir: int) -> bool:
	var from := global_position + Vector2(dir * (body_size.x / 2.0 + 4.0), -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 16), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


## Cible la plus proche : combattants de l'autre communauté (porteurs compris si demandé), et
## héros hostiles seulement s'ils sont tout près ou viennent de frapper CETTE unité : un seul coup
## d'un héros ne détourne pas toute une troupe de la bataille. Défenseurs : zone de garde seulement.
func _nearest_foe(detect: float, guard_only: bool, include_carriers: bool) -> Node2D:
	var best: Node2D = null
	var best_d: float = INF
	var candidates: Array[Node] = get_tree().get_nodes_in_group(&"faction_units")
	if is_hostile_to_heroes():
		candidates.append_array(get_tree().get_nodes_in_group(&"heroes"))
	for n: Node in candidates:
		if not _is_valid_foe(n):
			continue
		if not include_carriers and n is FactionUnit and (n as FactionUnit).role == Role.CARRIER:
			continue
		var p: Vector2 = (n as Node2D).global_position
		var d: float = absf(p.x - global_position.x)
		var reach: float = MAX_VERTICAL_REACH
		if n is Hero:
			if d > HERO_ENGAGE_RANGE and not _recently_struck_by(n as Hero):
				continue
			if role == Role.RAIDER:
				reach = RAIDER_CLIMB_REACH  # assaillant mobile : grimpe vers un héros perché
		if absf(p.y - global_position.y) > reach:
			continue
		if guard_only and absf(p.x - post_x) > GUARD_RADIUS:
			continue
		if d <= detect and d < best_d:
			best_d = d
			best = n as Node2D
	return best


func _recently_struck_by(h: Hero) -> bool:
	return last_hit_by.has(h.player_slot) and _clock - float(last_hit_by[h.player_slot]) <= GRUDGE_MEMORY


func _is_valid_foe(n: Node) -> bool:
	if n is FactionUnit:
		var u := n as FactionUnit
		return u.faction != faction and u.is_alive()
	if n is Hero:
		var h := n as Hero
		return not h.is_dead() and not h.absent and is_hostile_to_heroes()
	return false


func telegraph_rects() -> Array[Rect2]:
	if current == stone:
		return []  # pierre : marque au sol dessinée à part (comme le lanceur)
	var x: float = global_position.x + (4.0 if facing > 0 else -4.0 - HIT_SIZE.x)
	return [Rect2(Vector2(x, global_position.y - HIT_SIZE.y), HIT_SIZE)]


## Un seul coup par attaque, sur UNE cible hostile de la zone annoncée (sa cible si elle y est,
## sinon la plus proche) : les mêlées font des victimes au lieu de répartir les dégâts.
func _active_process(_delta: float) -> void:
	if current == stone:
		return
	if not _hit_targets.is_empty():
		return
	var rect: Rect2 = telegraph_rects()[0]
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, rect.get_center())
	query.collision_mask = Combat.ENEMY_MASK | Combat.HERO_MASK
	var chosen: Node2D = null
	var best_d: float = INF
	for result: Dictionary in get_world_2d().direct_space_state.intersect_shape(query, 16):
		var target_node := result.get("collider") as Node2D
		if target_node == null or not _is_valid_foe(target_node):
			continue
		var d: float = -1.0 if target_node == foe else absf(target_node.global_position.x - global_position.x)
		if d < best_d:
			best_d = d
			chosen = target_node
	if chosen == null:
		return
	var kb := Vector2(current.knockback.x * (1 if chosen.global_position.x >= global_position.x else -1), current.knockback.y)
	var dmg: int = current.damage if chosen is Hero else maxi(int(round(current.damage * UNIT_VS_UNIT_DAMAGE)), 1)
	if chosen.receive_hit(DamageInfo.make(dmg, current.id, kb), self):
		_hit_targets[chosen] = true


## Les télégraphes ne menacent les héros que si la communauté leur est hostile (bots, tests).
func get_threats() -> Array[Dictionary]:
	if mark != -1:
		return []
	if current == stone and phase == Phase.WINDUP:
		var m := Rect2(_landing.x - STONE_MARK.x / 2.0, _landing.y + STONE_SIZE.y / 2.0 - STONE_MARK.y, STONE_MARK.x, STONE_MARK.y)
		return [{"rect": m, "time_to_hit": phase_time + STONE_FLIGHT, "kind": &"volley", "source": global_position,
			"velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()}]
	return super()


## Défenseur : pierre en cloche sur un héros hostile perché à portée (marque posée à l'endroit
## où il se tient au début du télégraphe : il suffit de bouger pour l'éviter).
func _try_stone() -> bool:
	if _stone_cd > 0.0 or _rest > 0.0 or not is_on_floor() or not is_hostile_to_heroes():
		return false
	var best: Hero = null
	for n: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := n as Hero
		if h == null or not _is_valid_foe(h):
			continue
		var d := h.global_position - global_position
		if absf(d.x) <= STONE_RANGE and -d.y >= STONE_MIN_HEIGHT and (best == null or absf(d.x) < absf(best.global_position.x - global_position.x)):
			best = h
	if best == null:
		return false
	facing = 1 if best.global_position.x >= global_position.x else -1
	var aim := best.global_position
	var query := PhysicsRayQueryParameters2D.create(aim + Vector2(0, -6), aim + Vector2(0, 600), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	var ground_y: float = float(hit["position"].y) if not hit.is_empty() else aim.y
	_landing = Vector2(aim.x, ground_y - STONE_SIZE.y / 2.0)
	velocity.x = 0.0
	_stone_cd = STONE_COOLDOWN
	start_attack(stone)
	return true


func _stone_origin() -> Vector2:
	return global_position + Vector2(facing * 6, -body_size.y - 4.0)


func _on_active_start(spec: AttackSpec) -> void:
	if spec != stone:
		return
	var origin := _stone_origin()
	var v0: Vector2 = (_landing - origin) / STONE_FLIGHT - Vector2(0, 0.5 * STONE_GRAVITY * STONE_FLIGHT)
	var p := EnemyProjectile.new()
	p.setup(&"volley", v0, STONE_SIZE, DamageInfo.make(stone.damage, stone.id, Vector2(signf(v0.x) * 90.0, -80)), 3.0, true)
	p.gravity = STONE_GRAVITY
	p.lands_on_platforms = true
	p.threat_id = get_instance_id()
	get_parent().add_child(p)
	p.global_position = origin


func _draw_telegraphs() -> void:
	if current != stone:
		super()
		return
	if phase != Phase.WINDUP:
		return
	var p: float = windup_progress()
	var warn: Color = GameSettings.warn_color() if GameSettings.colorblind_on() else Color(1, 0.55, 0.45)
	var land := to_local(_landing)
	var ground_y: float = land.y + STONE_SIZE.y / 2.0
	draw_rect(Rect2(land.x - STONE_MARK.x / 2.0, ground_y - 3.0, STONE_MARK.x, 3.0), Color(warn, 0.3 + 0.6 * p))
	draw_arc(Vector2(land.x, ground_y - 2.0), 12.0 - 7.0 * p, PI, TAU, 10, warn, 1.0)
	draw_line(to_local(_stone_origin()), Vector2(land.x, ground_y - 8.0), Color(warn, 0.25 + 0.4 * p), 1.0)


func attack_by_id(id: StringName) -> AttackSpec:
	if id == stone.id:
		return stone
	return strike if id == strike.id else null


func _on_attack_finished() -> void:
	_rest = ATTACK_COOLDOWN


func _on_staggered() -> void:
	_rest = ATTACK_COOLDOWN
	_load = 0.0


func net_type() -> StringName:
	return &"faction_unit"


## État compact (une bataille = une dizaine de combattants à 60 Hz) : communauté, rôle, outre et
## attitude tiennent dans un entier ; taille, PV max et attaque se déduisent du rôle.
func net_state() -> Dictionary:
	var flags: int = WorldState.FACTIONS.find(faction) + 1
	flags |= int(role) << 2
	flags |= (1 << 4) if carrying else 0
	flags |= (mark + 1) << 5
	flags |= (1 << 7) if current != null else 0
	flags |= (1 << 8) if current == stone else 0
	flags |= (1 << 9) if lookout else 0
	var s := {"p": global_position, "v": velocity, "f": facing, "ph": phase, "pt": snappedf(phase_time, 0.01),
		"hp": health.hp, "fl": snappedf(_flash, 0.01), "ma": snappedf(modulate.a, 0.01), "k": flags, "st": status_bits()}
	if current == stone:
		s["ld"] = _landing
	return s


func apply_net_state(s: Dictionary) -> void:
	var flags: int = s["k"]
	var f: StringName = WorldState.FACTIONS[(flags & 3) - 1] if (flags & 3) > 0 else &""
	var r: Role = ((flags >> 2) & 3) as Role
	if f != faction or r != role:
		configure(f, r)
	carrying = (flags & (1 << 4)) != 0
	lookout = (flags & (1 << 9)) != 0
	mark = ((flags >> 5) & 3) - 1
	global_position = s["p"]
	velocity = s["v"]
	facing = s["f"]
	phase = int(s["ph"]) as Phase
	phase_time = s["pt"]
	current = (stone if (flags & (1 << 8)) != 0 else strike) if (flags & (1 << 7)) != 0 else null
	_landing = s.get("ld", _landing)
	health.max_hp = max_hp
	health.hp = s["hp"]
	_flash = s["fl"]
	modulate.a = s["ma"]
	_status_bits_view = int(s.get("st", 0))
	queue_redraw()


const ROLE_NAMES: Dictionary = {Role.DEFENDER: "defender", Role.RAIDER: "raider", Role.CARRIER: "carrier"}
## Liseré clair d'1 px par camp (les silhouettes sont sombres) : distingue aussi les camps entre eux.
const OUTLINE: Dictionary = {&"puits": Color(0.6, 0.95, 0.95, 0.8), &"cretes": Color(0.9, 0.7, 1.0, 0.8)}

var _sprite_drawn: bool = false
var _sheet: Texture2D  # référence gardée (sinon texture libérée = blanc)
var _sheet_key: String = "?"  # clé chargée (faction_rôle) : recherche une seule fois, absence mémorisée


## Planche 4 cases 32×32 (repos, marche A, marche B, attaque ; porteur : 4e case = eau transportée), profil vers
## la droite, ancre (16, 32) = pieds. Visuel seul : télégraphes, barres et statuts restent dessinés par Enemy._draw.
func draw_body_art() -> bool:
	_sprite_drawn = false
	var key: String = "%s_%s" % [faction, ROLE_NAMES.get(role, "")]
	if key != _sheet_key:
		_sheet_key = key
		_sheet = SectorDecor.prop(key)
	var tex: Texture2D = _sheet
	if tex == null:
		return false
	var frame: int = 0
	# Horloge de RENDU (l'invité ne simule pas : _clock y reste à zéro).
	var walk: int = 1 + int(Time.get_ticks_msec() / 160) % 2
	if role == Role.CARRIER:
		if carrying:
			frame = 3
		elif absf(velocity.x) > 5.0:
			frame = walk
	elif current != null and (phase == Phase.ACTIVE or phase == Phase.RECOVERY):
		frame = 3
	elif absf(velocity.x) > 5.0:
		frame = walk
	var tint := _body_tint()
	var src := Rect2(32 * frame, 0, 32, 32)
	var dst := Rect2(-16, -32, 32, 32)
	if facing < 0:
		dst = Rect2(16, -32, -32, 32)  # retournement autour de l'ancre
	var edge: Color = OUTLINE.get(faction, Color(1, 1, 1, 0.7))
	for off: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, -1)]:
		draw_texture_rect_region(tex, Rect2(dst.position + off, dst.size), src, Color(edge, edge.a * tint.a), false)
	draw_texture_rect_region(tex, dst, src, tint)
	_sprite_drawn = true
	return true


func _body_tint() -> Color:
	var intensity := GameSettings.effects_scale()
	if _flash > 0.0 and intensity > 0.0:
		return Color.WHITE.lerp(Color(2, 2, 2), intensity)
	if phase == Phase.STAGGER:
		return Color.WHITE.lerp(Color(1.4, 1.4, 1.4), intensity)
	if phase == Phase.WINDUP:
		return Color.WHITE.lerp(WINDUP_TINT, 0.35 + 0.3 * intensity * sin(_clock * 30.0))
	return Color.WHITE


func _draw() -> void:
	super()
	var top: float = -body_size.y
	if _sprite_drawn and role == Role.DEFENDER and lookout:  # guetteur : longue-vue levée, information de jeu
		draw_line(Vector2(0, top + 6.0), Vector2(-9.0 * facing, top - 2.0), Color(0.8, 0.75, 0.55), 2.0)
	match (role if not _sprite_drawn else Role.size()):
		Role.DEFENDER:  # bouclier devant
			var sx: float = body_size.x / 2.0 - 1.0 if facing > 0 else -body_size.x / 2.0 - 4.0
			draw_rect(Rect2(sx, top + 6.0, 5.0, 14.0), body_color.darkened(0.45))
			if lookout:  # guetteur : longue-vue levée, lisible sans texte
				draw_line(Vector2(0, top + 6.0), Vector2(-9.0 * facing, top - 2.0), Color(0.8, 0.75, 0.55), 2.0)
		Role.RAIDER:  # pointe de lance
			var px: float = body_size.x / 2.0 if facing > 0 else -body_size.x / 2.0
			draw_line(Vector2(px, top + 10.0), Vector2(px + 8.0 * facing, top + 8.0), Color(0.85, 0.85, 0.8), 2.0)
		Role.CARRIER:  # outre (pleine si chargée)
			var c := Vector2(-facing * (body_size.x / 2.0 + 3.0), top + 12.0)
			draw_circle(c, 5.0, Color(0.35, 0.6, 0.95) if carrying else Color(0.4, 0.35, 0.3))
	# Attitude envers l'équipe, lisible sans texte : fanion vert = allié, chevron rouge = hostile.
	if mark == 1:
		draw_rect(Rect2(-1.0, top - 14.0, 2.0, 9.0), Color(0.9, 0.9, 0.9))
		draw_colored_polygon(PackedVector2Array([Vector2(1, top - 14.0), Vector2(8, top - 11.0), Vector2(1, top - 8.0)]), Color(0.45, 0.95, 0.5))
	elif mark == -1 and phase != Phase.WINDUP:
		draw_colored_polygon(PackedVector2Array([Vector2(-4, top - 12.0), Vector2(4, top - 12.0), Vector2(0, top - 6.0)]), GameSettings.warn_color())


## Geler (ou tout état hostile posé par un joueur) une unité est un acte hostile volontaire :
## il compte comme un coup pour l'engagement de l'équipe (pas de soutien « sans prendre parti »).
func apply_status(id: StringName, duration: float, src_slot: int, extra: Dictionary = {}) -> bool:
	var applied: bool = super(id, duration, src_slot, extra)
	if applied and src_slot > 0 and id == &"givre":
		struck_by_player.emit(self, src_slot, director.witnesses_to(self) if director != null else {})
	return applied
