class_name Enemy
extends CharacterBody2D
## Base des ennemis du prototype : gravité, cible, attaques en trois temps
## (préparation télégraphiée → coup → récupération), poise/étourdissement, mort.
## Pas de dégâts de contact : seules les attaques télégraphiées blessent [P].
## Origine du nœud = pieds.

signal defeated(enemy: Enemy)
## Coup reçu et appliqué (auteur, action d'origine, coup secondaire) : attribution vérifiable.
signal damaged(info: DamageInfo)

enum Phase { IDLE, WINDUP, ACTIVE, RECOVERY, STAGGER, DEAD }

const GRAVITY: float = 900.0
const MAX_FALL: float = 400.0
const DEATH_FADE: float = 0.5
const FLASH_TIME: float = 0.08
const WARN_COLOR := Color(1.0, 0.3, 0.25)
## Teinte du corps pendant la préparation : éclaircissement (jamais la couleur d'un héros).
const WINDUP_TINT := Color(1.0, 0.93, 0.65)

@export var max_hp: int = 60
@export var move_speed: float = 70.0
## Dégâts cumulés provoquant un étourdissement (0 = jamais).
@export var poise: int = 20
@export var stagger_time: float = 0.45
@export var body_size: Vector2 = Vector2(16, 24)
@export var body_color: Color = Color(0.58, 0.46, 0.34)

var phase: Phase = Phase.IDLE
var phase_time: float = 0.0
var current: AttackSpec
var facing: int = -1
var target: Hero
## Le banc Organica utilise deux espaces World2D dans un seul SceneTree.
## Les parties normales n'activent pas ce filtre supplémentaire.
var _isolated_target_world: bool = false

## Instant du dernier coup reçu de chaque joueur (slot → horloge interne).
## Fondation des futures synergies coop (marques, réactions croisées) — non exploitée en J2.
var last_hit_by: Dictionary = {}
var last_hero_hit_slot: int = 0
## V3.2 : joueur qui a porté le coup fatal (0 = mort sans joueur : décor, chute…). Les âmes vont à lui seul.
var killer_slot: int = 0
## Étiquette du coup fatal (« servant » = tué par un serviteur : la Faucheuse gagne moitié moins d'âmes).
var killer_tag: StringName = &""
## V3.4 : coup fatal porté au tranchant extérieur ; image physique d'apparition (défi « sans être touchée »).
var killer_edge: bool = false
var born_frame: int = 0
## Éléments qui ne blessent pas cette créature (propriété générique : sol brûlant, etc.) [P].
var element_immunities: Array[StringName] = []
## V2.4 : multiplicateur des dégâts infligés (variantes du bestiaire) ; 1 = valeurs d'origine.
var damage_mult: float = 1.0

## États (propriété générique, J5-b/c) : id -> {"t": durée restante, "src": joueur à l'origine}.
## brûlure (dégâts réguliers), givre (ralenti), marque / entaille (synergies entre héros).
const STATUS_BITS: Dictionary = {&"brulure": 1, &"givre": 2, &"marque": 4, &"entaille": 8, &"saignement": 16}
const STATUS_ELEMENT: Dictionary = {&"brulure": &"feu", &"givre": &"glace"}
const BURN_DAMAGE: int = 3
const BURN_PERIOD: float = 0.5
## Givre : déplacements et déroulé des attaques ralentis [T].
const FROST_SPEED: float = 0.5
const FROST_TIME: float = 0.7
var statuses: Dictionary = {}
## Résistances génériques aux états (propriété de la créature) : durée multipliée par état, et
## intensité du givre. Les chefs y résistent (ralentis, jamais neutralisés) [T].
var status_duration_mult: Dictionary = {}
var frost_time_factor: float = FROST_TIME
var frost_speed_factor: float = FROST_SPEED
var _status_bits_view: int = 0
var _net_applied: bool = false
var _burn_clock: float = 0.0
var _bleed_clock: float = 0.0
const BLEED_DAMAGE: int = 2

var _poise_damage: int = 0
var _hit_targets: Dictionary = {}
var _flash: float = 0.0
var _clock: float = 0.0
## Tremblement de la silhouette sous un gros coup (visuel seul, dérivé des PV chez l'invité) : fin en ms.
var _shudder_until: int = 0
const SHUDDER_MIN_DAMAGE: int = 12
const SHUDDER_MS: int = 120

@onready var health: Health = $Health


func _ready() -> void:
	_isolated_target_world = get_viewport().get_meta(&"organica_bench_target_world", false) == true
	process_physics_priority = Combat.PRIORITY_ENEMY
	born_frame = Engine.get_physics_frames()
	health.auto_tick = false
	health.max_hp = max_hp
	health.reset()
	add_to_group(Combat.THREAT_GROUP)
	add_to_group(&"enemies")
	add_to_group(Combat.NET_ENTITY_GROUP)


func is_alive() -> bool:
	return phase != Phase.DEAD


func _physics_process(delta: float) -> void:
	step(delta)


func step(delta: float) -> void:
	_clock += delta
	_flash = maxf(_flash - delta, 0.0)
	health.tick(delta)
	_tick_statuses(delta)
	if phase == Phase.DEAD:
		_step_inner(delta, false, delta)
		return
	# Givre : le déroulé des attaques et le déplacement sont ralentis (intention de l'IA conservée).
	var frozen: bool = statuses.has(&"givre")
	_step_inner(delta * (frost_time_factor if frozen else 1.0), frozen, delta)


func _step_inner(delta: float, frozen: bool, real_delta: float) -> void:
	velocity.y = minf(velocity.y + GRAVITY * real_delta, MAX_FALL)  # la gravité ne gèle pas
	if phase == Phase.DEAD:
		phase_time -= delta
		velocity.x = 0.0
		modulate.a = clampf(phase_time / DEATH_FADE, 0.0, 1.0)
		if phase_time <= 0.0:
			queue_free()
		move_and_slide()
		return
	target = _find_target()
	phase_time -= delta
	match phase:
		Phase.IDLE:
			_think(delta)
		Phase.WINDUP:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			_windup_process(delta)
			if phase_time <= 0.0:
				_enter_active()
		Phase.ACTIVE:
			_active_process(delta)
			if phase_time <= 0.0:
				_enter_recovery()
		Phase.RECOVERY:
			velocity.x = move_toward(velocity.x, 0.0, 900.0 * delta)
			if phase_time <= 0.0:
				phase = Phase.IDLE
				_on_attack_finished()
		Phase.STAGGER:
			velocity.x = move_toward(velocity.x, 0.0, 600.0 * delta)
			if phase_time <= 0.0:
				phase = Phase.IDLE
	if frozen:
		var vx: float = velocity.x
		velocity.x *= frost_speed_factor
		move_and_slide()
		velocity.x = vx
	else:
		move_and_slide()
	queue_redraw()


# --- États (propriété générique) ---------------------------------------------

## Applique un état ; refusé si la créature est immunisée contre son élément. Durée prolongée.
## `extra` (V3.4) : champs ajoutés à l'état, p. ex. {"dmg": dégâts par battement (fraction cumulée), "spread": déjà propagé}.
func apply_status(id: StringName, duration: float, src_slot: int, extra: Dictionary = {}) -> bool:
	if phase == Phase.DEAD or not STATUS_BITS.has(id):
		return false
	var el: StringName = STATUS_ELEMENT.get(id, &"")
	if el != &"" and element_immunities.has(el):
		return false
	var prev: Dictionary = statuses.get(id, {"t": 0.0, "src": src_slot})
	var dur: float = duration * float(status_duration_mult.get(id, 1.0))
	statuses[id] = {"t": maxf(float(prev["t"]), dur), "src": src_slot}
	if prev.has("acc"):
		statuses[id]["acc"] = prev["acc"]  # renouvellement : le reliquat de dégâts n'est pas perdu
	if not extra.is_empty():
		statuses[id].merge(extra, true)
	return true


func has_status(id: StringName) -> bool:
	return statuses.has(id)


## Retire l'état et rend le joueur qui l'avait posé (0 si absent).
func consume_status(id: StringName) -> int:
	if not statuses.has(id):
		return 0
	var src: int = int(statuses[id]["src"])
	statuses.erase(id)
	return src


func status_bits() -> int:
	var bits: int = 0
	for id: StringName in statuses:
		bits |= int(STATUS_BITS[id])
	return bits


func _tick_statuses(delta: float) -> void:
	if statuses.is_empty():
		_burn_clock = 0.0
		return
	for id: StringName in statuses.keys():
		statuses[id]["t"] = float(statuses[id]["t"]) - delta
		if float(statuses[id]["t"]) <= 0.0:
			statuses.erase(id)
	if statuses.has(&"saignement") and phase != Phase.DEAD:
		_bleed_clock += delta
		if _bleed_clock >= BURN_PERIOD:
			_bleed_clock -= BURN_PERIOD
			var st: Dictionary = statuses[&"saignement"]
			var amount: int = BLEED_DAMAGE
			if st.has("dmg"):  # V3.4 : saignement dosé (Lame sanguinaire) ; les fractions s'additionnent d'un battement à l'autre
				st["acc"] = float(st.get("acc", 0.0)) + float(st["dmg"])
				amount = floori(float(st["acc"]))
				st["acc"] = float(st["acc"]) - amount
			var bleed := DamageInfo.from_player(int(st["src"]), amount, &"saignement")
			bleed.derived = true
			bleed.origin = &"saignement"
			if amount > 0:
				receive_hit(bleed, self)
	else:
		_bleed_clock = 0.0
	if statuses.has(&"brulure") and phase != Phase.DEAD:
		_burn_clock += delta
		if _burn_clock >= BURN_PERIOD:
			_burn_clock -= BURN_PERIOD
			var burn := DamageInfo.from_player(int(statuses[&"brulure"]["src"]), BURN_DAMAGE, &"brulure")
			burn.derived = true
			burn.element = &"feu"
			burn.origin = &"brulure"
			receive_hit(burn, self)
	else:
		_burn_clock = 0.0


func _draw_statuses() -> void:
	var bits: int = status_bits() if not statuses.is_empty() else _status_bits_view
	if bits == 0:
		return
	var colors: Array[Color] = [Color(1, 0.55, 0.15), Color(0.6, 0.9, 1.0), Color(0.75, 0.45, 1.0), Color(0.95, 0.95, 0.95), Color(0.85, 0.1, 0.15)]
	var x: float = -10.0
	for i: int in 5:
		if bits & (1 << i):
			draw_circle(Vector2(x, -body_size.y - 10.0), 2.5, colors[i])
			x += 7.0


# --- Attaques ------------------------------------------------------------

func start_attack(spec: AttackSpec) -> void:
	current = spec
	phase = Phase.WINDUP
	phase_time = spec.windup
	if target != null:
		facing = 1 if target.global_position.x >= global_position.x else -1
	_on_windup_start(spec)
	Sfx.play(&"warn")  # discret et court : souligne le télégraphe visuel, ne le remplace pas


func _enter_active() -> void:
	phase = Phase.ACTIVE
	phase_time = current.active
	_hit_targets.clear()
	_on_active_start(current)


func _enter_recovery() -> void:
	# Arrêt net : pas d'élan qui emporterait l'ennemi au-delà de la zone annoncée.
	velocity.x = 0.0
	phase = Phase.RECOVERY
	phase_time = recovery_time(current)


## Durée de récupération (surchargée par le boss en phase 2).
func recovery_time(spec: AttackSpec) -> float:
	return spec.recovery


## Applique les dégâts du coup courant aux héros dans le rectangle (une fois par attaque).
func hit_heroes_in(rect: Rect2, parryable: bool = true) -> int:
	var damage: int = roundi(current.damage * damage_mult)
	var shape := RectangleShape2D.new()
	shape.size = rect.size
	var query := PhysicsShapeQueryParameters2D.new()
	query.shape = shape
	query.transform = Transform2D(0.0, rect.get_center())
	query.collision_mask = Combat.HERO_MASK
	var hits: int = 0
	for result: Dictionary in get_world_2d().direct_space_state.intersect_shape(query, 8):
		var hero: Variant = result.get("collider", null)
		if is_instance_valid(hero) and hero is Hero and not _hit_targets.has(hero):
			if not _allows_hero_contact(hero):
				continue
			var kb := Vector2(current.knockback.x * (1 if hero.global_position.x >= global_position.x else -1), current.knockback.y)
			# La cible n'est marquée « touchée » que si le coup passe : une frame d'i-frames
			# ne doit pas immuniser contre toute la durée de l'attaque.
			var info := DamageInfo.make(damage, current.id, kb, attack_element())
			info.parryable = parryable
			if hero.receive_hit(info, self):
				_hit_targets[hero] = true
				_accepted_hero_contact(hero)
				hits += 1
	# V3.3 : les serviteurs de la Faucheuse pris dans le coup sont touchés aussi (les ennemis ne les visent pas exprès).
	for node: Node in get_tree().get_nodes_in_group(&"servants"):
		var sv := node as Enemy
		if sv != null and sv.is_alive() and not _hit_targets.has(sv) and sv.body_rect().intersects(rect) and (not _isolated_target_world or _same_target_world(sv)):
			var skb := Vector2(current.knockback.x * (1 if sv.global_position.x >= global_position.x else -1), current.knockback.y)
			if sv.receive_hit(DamageInfo.make(damage, current.id, skb, attack_element()), self):
				_hit_targets[sv] = true
	# Une sortie réelle reste éligible tant que le coup n'a pas déjà été refusé.
	if damage > 0:
		for node: Node in get_tree().get_nodes_in_group(&"heroes"):
			var hero := node as Hero
			if hero != null and hero.get_world_2d() == get_world_2d() and not _hit_targets.has(hero) \
					and _allows_hero_melee_evade(hero):
				hero.check_melee_evade(rect)
	return hits


## Les autres ennemis gardent exactement leur chemin de dégâts.
func _allows_hero_contact(_hero: Hero) -> bool:
	return true


func _allows_hero_melee_evade(_hero: Hero) -> bool:
	return true


func _accepted_hero_contact(_hero: Hero) -> void:
	pass


func body_rect() -> Rect2:
	return Rect2(global_position + Vector2(-body_size.x / 2.0, -body_size.y), body_size)


## Zones dangereuses actuelles en coordonnées globales. time_to_hit = 0 si le coup est actif.
func get_threats() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	if current == null or not (phase == Phase.WINDUP or phase == Phase.ACTIVE):
		return out
	var ttk: float = phase_time if phase == Phase.WINDUP else 0.0
	for rect: Rect2 in telegraph_rects():
		out.append({"rect": rect, "time_to_hit": ttk, "kind": current.kind, "source": global_position,
			"velocity": Vector2.ZERO, "speed": 0.0, "id": get_instance_id()})
	return out


# --- Dégâts reçus --------------------------------------------------------

func receive_hit(info: DamageInfo, _source: Node) -> bool:
	if phase == Phase.DEAD:
		return false
	info = ProgressEffects.scale_hit(self, info, _source)  # V2.5 : talents, voie, arme, améliorations
	var hp_before: int = health.hp
	if not health.apply_damage(info):
		return false
	# Le passage vivant → mort n'est accepté qu'une fois par Health.
	if is_inside_tree() and multiplayer.is_server() and info.charges_ultimate():
		var hero := ProgressEffects.hero_of(self, info.source_slot)
		if is_instance_valid(hero):
			hero.credit_ultimate_charge(hp_before - health.hp, health.is_dead())
	_flash = FLASH_TIME
	_hit_fx(hp_before - health.hp)
	if info.source_slot > 0:
		last_hit_by[info.source_slot] = _clock
		last_hero_hit_slot = info.source_slot
	damaged.emit(info)
	Sfx.play(hit_sound(hp_before - health.hp), 0.9 if info.derived else 1.0)
	# Mort AVANT les effets secondaires : un effet imbriqué (détonation, réaction) ne peut plus faire
	# mourir deux fois la cible (une seule émission de « defeated »).
	var killed: bool = health.is_dead()
	if killed:
		killer_slot = info.source_slot
		killer_tag = info.tag
		killer_edge = info.edge
	if is_instance_valid(_source) and _source is Hero and info.source_slot > 0:
		(_source as Hero).kit.on_hit_landed(_source as Hero, self, info)  # touche acceptée (V3.2 : +1 âme sur un chef)
	if killed:
		_die()
	if info.source_slot > 0 and not info.derived:
		RelicEffects.on_enemy_hit(self, info)
		ProgressEffects.after_hit(self, info, killed)  # reliques, réactions, synergies (hôte ; profondeur 1)
	if killed or phase == Phase.DEAD:
		return true
	_poise_damage += info.amount
	if poise > 0 and _poise_damage >= poise and phase != Phase.ACTIVE:
		_poise_damage = 0
		phase = Phase.STAGGER
		phase_time = stagger_time
		current = null
		velocity.x = signf(info.knockback.x) * minf(absf(info.knockback.x), 140.0)
		_on_staggered()
	return true


## Attaque parée parfaitement (appelée après le pas de physique) : elle est interrompue et l'ennemi étourdi. Un chef ou
## un combattant non engagé garde son attaque ; la riposte reste possible.
func parried(time: float) -> void:
	if not is_alive() or self is TierBoss or self is BossDraft:
		return
	if self is FactionUnit and not (self as FactionUnit).accepts_indirect_damage():
		return
	phase = Phase.STAGGER
	phase_time = time
	current = null
	velocity.x = 0.0
	_on_staggered()


func _die() -> void:
	if phase == Phase.DEAD:
		return  # garde-fou : jamais deux morts (ni deux « defeated »)
	phase = Phase.DEAD
	phase_time = DEATH_FADE
	current = null
	remove_from_group(Combat.THREAT_GROUP)
	collision_layer = 0
	_death_fx()
	defeated.emit(self)


func _same_target_world(other: Node2D) -> bool:
	return other.get_world_2d() == get_world_2d()


func _find_target() -> Hero:
	var best: Hero = null
	var best_dist: float = INF
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var hero := node as Hero
		if hero == null or hero.is_dead() or (_isolated_target_world and not _same_target_world(hero)):
			continue
		var d: float = hero.global_position.distance_to(global_position)
		if d < best_dist:
			best_dist = d
			best = hero
	return best


# --- État réseau (affichage chez l'invité) -------------------------------

func net_type() -> StringName:
	return &"enemy"


## Attaque correspondant à un identifiant (pour reconstruire le télégraphe chez l'invité).
func attack_by_id(_id: StringName) -> AttackSpec:
	return null


func net_state() -> Dictionary:
	return {"p": global_position, "v": velocity, "f": facing, "ph": phase, "pt": phase_time,
		"a": current.id if current != null else &"", "hp": health.hp, "mhp": health.max_hp,
		"fl": _flash, "bs": body_size, "ma": modulate.a, "st": status_bits()}


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	velocity = s["v"]
	facing = s["f"]
	var old_phase: Phase = phase
	var old_hp: int = health.hp
	phase = int(s["ph"]) as Phase
	phase_time = s["pt"]
	current = attack_by_id(s["a"]) if s["a"] != &"" else null
	health.hp = s["hp"]
	health.max_hp = s["mhp"]
	_flash = s["fl"]
	body_size = s["bs"]
	modulate.a = s["ma"]
	_status_bits_view = int(s.get("st", 0))
	# Invité : mêmes retours sonores que chez l'hôte, déduits de l'état reçu.
	if _net_applied and health.hp < old_hp:
		Sfx.play(hit_sound(old_hp - health.hp))
		_hit_fx(old_hp - health.hp)
	if _net_applied and phase == Phase.DEAD and old_phase != Phase.DEAD:
		_death_fx()
	if _net_applied and phase == Phase.WINDUP and old_phase != Phase.WINDUP:
		Sfx.play(&"warn")
	_net_applied = true
	queue_redraw()


# --- Points d'extension --------------------------------------------------

func _think(_delta: float) -> void:
	pass


func _windup_process(_delta: float) -> void:
	pass


func _on_windup_start(_spec: AttackSpec) -> void:
	pass


func _on_active_start(_spec: AttackSpec) -> void:
	pass


func _active_process(_delta: float) -> void:
	pass


func _on_attack_finished() -> void:
	pass


func _on_staggered() -> void:
	pass


## Rectangles télégraphiés (globaux) de l'attaque en cours ; doivent couvrir la zone de coup réelle.
func telegraph_rects() -> Array[Rect2]:
	return []


## Élément porté par les coups de la créature (V2.4 : poison, feu, glace…) ; vide = aucun effet.
func attack_element() -> StringName:
	return &""


# --- Dessin placeholder --------------------------------------------------

func windup_progress() -> float:
	if phase != Phase.WINDUP or current == null or current.windup <= 0.0:
		return 0.0
	return 1.0 - clampf(phase_time / current.windup, 0.0, 1.0)


func _draw() -> void:
	if not draw_body_art():  # repli : formes géométriques d'origine
		var r := Rect2(Vector2(-body_size.x / 2.0, -body_size.y), body_size)
		var col := body_color
		if _flash > 0.0 and GameSettings.effects_scale() > 0.0:
			col = GameSettings.flash_color(body_color)
		elif phase == Phase.STAGGER:
			col = body_color.lightened(0.35 * GameSettings.effects_scale())
		elif phase == Phase.WINDUP:
			col = body_color.lerp(WINDUP_TINT, 0.35 + 0.3 * GameSettings.effects_scale() * sin(_clock * 30.0))
		draw_rect(r, col)
		draw_rect(r, body_color.darkened(0.6), false, 1.0)
		var eye_x: float = r.position.x + (body_size.x - 6.0 if facing > 0 else 2.0)
		draw_rect(Rect2(eye_x, r.position.y + 5.0, 4.0, 3.0), Color(1, 0.9, 0.4))
	_draw_telegraphs()
	if phase == Phase.WINDUP:
		_draw_exclamation(Vector2(0, -body_size.y - 22.0))
	elif phase == Phase.STAGGER:
		draw_string(GameSettings.BODY_FONT, Vector2(-6, -body_size.y - 6.0), "~", HORIZONTAL_ALIGNMENT_LEFT, -1, GameSettings.FONT_NATIVE, Color.WHITE)
	_draw_health_bar()
	_draw_statuses()


# --- Planche pixel art (unité 9, visuel seulement) ------------------------

var _art := SpriteAnimator.new()


## Identifiant de planche (SpriteCatalog) ; vide = formes géométriques (unités de faction, mannequin…).
func art_id() -> StringName:
	return &""


## Animation d'après la phase répliquée (préparation, coup, récupération, déséquilibre, marche).
func art_anim() -> StringName:
	match phase:
		Phase.WINDUP:
			return &"windup"
		Phase.ACTIVE:
			return &"active"
		Phase.RECOVERY:
			return &"recovery"
		Phase.STAGGER:
			return &"stagger"
		Phase.DEAD:
			return &"dead"
	return &"walk" if absf(velocity.x) > 5.0 else &"idle"


func art_time(anim: StringName) -> float:
	return _art.time_in(anim, SpriteArt.now())


## Dessine le corps depuis la planche ; faux si aucune (l'appelant garde son dessin d'origine).
## Mêmes retours que les formes : éclair d'impact, éclaircissement en déséquilibre, pulsation
## de préparation (couleur WINDUP_TINT inchangée), appliqués en surimpression de la silhouette.
func draw_body_art() -> bool:
	var id: StringName = art_id()
	if not SpriteArt.has_sheet(id):
		return false
	var a: StringName = art_anim()
	if not SpriteArt.has_anim(id, a):
		a = &"stagger" if a == &"dead" and SpriteArt.has_anim(id, &"stagger") else &"idle"
	var overlay := Color(1, 1, 1, 0)
	if _flash > 0.0 and GameSettings.effects_scale() > 0.0:
		match GameSettings.effects_mode:
			0:
				overlay = Color(1, 1, 1, 0.85)
			1:
				overlay = Color(1, 1, 1, 0.4)
	elif phase == Phase.STAGGER:
		overlay = Color(1, 1, 1, 0.3 * GameSettings.effects_scale())
	elif phase == Phase.WINDUP:
		overlay = Color(WINDUP_TINT, clampf(0.35 + 0.3 * GameSettings.effects_scale() * sin(_clock * 30.0), 0.0, 1.0) * 0.6)
	var shake: float = shudder_offset()
	if shake != 0.0:
		draw_set_transform(Vector2(shake, 0.0))
	var drawn: bool = SpriteArt.draw(self, id, a, art_time(a), facing < 0, Color.WHITE, overlay)
	if shake != 0.0:
		draw_set_transform(Vector2.ZERO)
	return drawn


## Télégraphe standard : contour + remplissage qui progresse jusqu'au coup (lecture du timing
## indépendante de la couleur), puis zone pleine claire pendant le coup.
func _draw_telegraphs() -> void:
	for rect: Rect2 in telegraph_rects():
		var local := Rect2(to_local(rect.position), rect.size)
		if phase == Phase.WINDUP:
			var p: float = windup_progress()
			draw_rect(local, Color(GameSettings.warn_color(), 0.12 + 0.25 * p))
			var fill := Rect2(local.position, Vector2(local.size.x * p, local.size.y))
			if facing < 0:
				fill.position.x = local.end.x - fill.size.x
			draw_rect(fill, Color(GameSettings.warn_color(), 0.25))
			if GameSettings.colorblind_on():
				_draw_hatching(local)
			draw_rect(local, Color(GameSettings.warn_edge(), 0.95), false, 1.0)
		elif phase == Phase.ACTIVE:
			draw_rect(local, Color(1, 0.95, 0.85, 0.55))
			draw_rect(local, Color.WHITE, false, 1.0)


## Aide daltonisme : hachures diagonales dans la zone de danger (motif lisible sans la couleur).
func _draw_hatching(local: Rect2) -> void:
	var col := Color(GameSettings.warn_edge(), 0.8)
	var step: float = 6.0
	var x: float = 0.0
	while x < local.size.x + local.size.y:
		var a := Vector2(local.position.x + minf(x, local.size.x), local.position.y + maxf(x - local.size.x, 0.0))
		var b := Vector2(local.position.x + maxf(x - local.size.y, 0.0), local.position.y + minf(x, local.size.y))
		draw_line(a, b, col, 1.0)
		x += step


func _draw_exclamation(pos: Vector2) -> void:
	draw_rect(Rect2(pos + Vector2(-2, -8), Vector2(4, 7)), Color(1, 0.85, 0.2))
	draw_rect(Rect2(pos + Vector2(-2, 1), Vector2(4, 3)), Color(1, 0.85, 0.2))


func _draw_health_bar() -> void:
	if health.hp >= health.max_hp:
		return
	var w: float = maxf(body_size.x, 20.0)
	var pos := Vector2(-w / 2.0, -body_size.y - 5.0)
	draw_rect(Rect2(pos, Vector2(w, 3)), Color(0, 0, 0, 0.7))
	draw_rect(Rect2(pos, Vector2(w * float(health.hp) / float(health.max_hp), 3)), Color(0.9, 0.25, 0.25))


# --- Retours visuels (hôte et invité, aucun état de jeu) ---------------------

## Son d'impact : plus grave et plus long pour les finisseurs (seuil des grandes planches de contact).
static func hit_sound(amount: int) -> StringName:
	return &"hit_heavy" if amount >= ImpactSparks.HEAVY_CONTACT else &"hit"


## Gros coup reçu : la silhouette tremble brièvement (« Secousses et flashs » désactivé : rien).
func _hit_fx(amount: int) -> void:
	if amount >= SHUDDER_MIN_DAMAGE and GameSettings.effects_scale() > 0.0:
		_shudder_until = Time.get_ticks_msec() + SHUDDER_MS


## Décalage horizontal du tremblement, en px (alterne à chaque image affichée).
func shudder_offset() -> float:
	if Time.get_ticks_msec() >= _shudder_until:
		return 0.0
	return 1.0 if Engine.get_frames_drawn() % 2 == 0 else -1.0


## Mort : éclair blanc, bouffée de cendre (ou soleil noir pour un chef), petite secousse si le joueur local est proche.
func _death_fx() -> void:
	var boss: bool = is_in_group(&"boss")
	_flash = maxf(_flash, 0.12)
	Sfx.play(&"kill", 0.75 if boss else 1.0)
	var parent := get_parent()
	if parent != null:
		# Le soleil noir du chef est ancré au sol ; la bouffée de cendre part du milieu du corps.
		VfxBurst.play(parent, &"boss_mort" if boss else &"en_mort", global_position if boss else global_position + Vector2(0.0, -body_size.y * 0.5))
	Juice.nearby_shake(global_position, 3.0 if boss else 1.2, 0.3 if boss else 0.1)
