class_name Beast
extends Enemy
## V2.4 — base commune des dix espèces du bestiaire : corps, santé et collisions créés par le script (pas de
## scène), patrouille → repérage → approche → attaque annoncée → récupération, variantes, dessin en formes.
## Chaque espèce ne décrit que ses attaques et ses déplacements propres. Valeurs [T] (à éprouver en jeu).

enum Variant { NORMAL, ELITE, FEU, GIVRE, FOUDRE, CORROMPU }
const VARIANT_NAMES: Array[StringName] = [&"normal", &"elite", &"feu", &"givre", &"foudre", &"corrompu"]
## Effet de chaque variante : PV, dégâts, vitesse, préparation (plus court = plus vif), élément des coups.
const VARIANT_STATS: Dictionary = {
	Variant.NORMAL: {"hp": 1.0, "dmg": 1.0, "speed": 1.0, "windup": 1.0, "element": &""},
	Variant.ELITE: {"hp": 2.0, "dmg": 1.3, "speed": 1.1, "windup": 1.0, "element": &""},
	Variant.FEU: {"hp": 1.15, "dmg": 1.0, "speed": 1.0, "windup": 1.0, "element": &"feu"},
	Variant.GIVRE: {"hp": 1.15, "dmg": 1.0, "speed": 1.0, "windup": 1.0, "element": &"glace"},
	Variant.FOUDRE: {"hp": 1.0, "dmg": 1.0, "speed": 1.3, "windup": 0.8, "element": &""},
	Variant.CORROMPU: {"hp": 1.4, "dmg": 1.15, "speed": 1.0, "windup": 1.0, "element": &""},
}
const VARIANT_COLORS: Array[Color] = [Color(0, 0, 0, 0), Color(1.0, 0.85, 0.3), Color(1.0, 0.45, 0.1),
	Color(0.55, 0.85, 1.0), Color(1.0, 1.0, 0.45), Color(0.6, 0.25, 0.8)]
## Corrompu : une seule régénération quand ses PV passent sous ce seuil (mutation).
const CORRUPT_MEND_AT: float = 0.3
const CORRUPT_MEND: float = 0.25
## V2.6 — monde vivant : proies de chaque espèce quand aucun héros n'est en vue (les créatures corrompues s'en prennent
## aussi aux combattants des communautés). Une mort sans coup d'un joueur ne rapporte rien (Hero.last_hit_by vide).
const PREY: Dictionary = {
	&"loup": [&"rat_geant"], &"araignee": [&"rat_geant", &"chauve_souris"], &"sanglier": [&"chevalier_dechu"],
	&"cerf_maudit": [&"loup", &"sanglier"], &"spectre_abyssal": [&"chevalier_dechu"],
}
const HUNT_REACH: float = 26.0
const HUNT_DAMAGE: int = 6
const HUNT_REST: float = 1.4
## V2.8 (mesure des bots) : la magie traverse en partie les carapaces et les gardes. Sans cela, le Mage ne pouvait
## presque rien contre un scarabée ou un chevalier qui lui fait face (0 à 12 % de victoires).
const MAGIC_ARMOR_MULT: float = 0.6


## Coefficient d'une protection de face : `armor` contre les coups de mêlée, MAGIC_ARMOR_MULT contre la magie du Mage.
static func armor_mult(info: DamageInfo, armor: float) -> float:
	return maxf(armor, MAGIC_ARMOR_MULT) if String(info.ability_id).begins_with("mage_") else armor
## V2.8 — cri de chaque espèce quand elle prépare une attaque (en plus du signal discret commun).
const CRIES: Dictionary = {
	&"loup": &"growl", &"rat_geant": &"squeak", &"sanglier": &"grunt", &"chauve_souris": &"screech",
	&"araignee": &"hiss", &"scarabee": &"clack", &"cerf_maudit": &"bellow", &"parasite": &"squelch",
	&"chevalier_dechu": &"clang", &"spectre_abyssal": &"wail", &"patriarche": &"growl",
	&"reine_profondeurs": &"hiss", &"roi_bois_maudits": &"bellow", &"chevalier_sans_ame": &"clang",
}
## Animation dessinée (V2.8) : transformation courante du corps (respiration, pas, ramassé avant le coup, détente).
var _anim_xf := Transform2D.IDENTITY
var _anim_last_x: float = NAN
var _anim_walk: float = 0.0

var species: StringName = &""
var variant: int = Variant.NORMAL
var corruption_target: bool = false
var detect_range: float = 200.0
var vertical_range: float = 60.0
var attack_rest: float = 0.6
## Ne vole pas, ne s'accroche pas : la gravité s'applique (Enemy). Les volants la retirent eux-mêmes.
var flying: bool = false
## Élément propre à l'espèce (araignée : poison) ; la variante élémentaire le remplace.
var own_element: StringName = &""
var _home: Vector2 = Vector2.ZERO
var _patrol_dir: int = -1
var _rest: float = 0.0
## P04 · B05 : temps (s) passé à attendre son tour avec un coup prêt ; remis à 0 dès qu'il attaque.
var pressure_wait_frames: int = 0
var pressure_queue_since: int = -1
var pressure_yield_until: int = -1
const PRESSURE_YIELD_FRAMES := 12
var pressure_wait: float:
	get:
		return float(pressure_wait_frames) / EnemyTactics.PRESSURE_TICKS_PER_SECOND
var _pressure_contact_ids: Dictionary = {}
var _pressure_attack_target: Hero
var _pressure_target: Node = null
## Temps passé immobile en file ; au-delà de PRESSURE_SHIFT, la bête recule de 24 px puis revient.
var _pressure_still: float = 0.0
var _pressure_back: bool = false
const PRESSURE_SHIFT: float = 1.5
var _pressure_frame: int = -1
## [D] 11/12 Conseil · P04 M06 : en file, tenaille + pas de menace. Repli : false = ancien recul de 24 px.
const PRESSURE_PINCER: bool = true
const PINCER_STEP: float = 12.0  # [T] pas de menace vers le héros
const PINCER_CLEAR: float = 60.0  # [T] mur, vide ou autre héros plus près : pas de tenaille
const PINCER_RECHECK: int = 20  # [T] images entre deux relectures du côté
const PINCER_REACH_TIME: float = 1.0  # [T] point non atteint après ce temps : on reste de son côté
## Relevé du 11/12 (run 48783091287) : un nouveau choix tardif faisait attendre la bête trop longtemps.
const PINCER_RECHOOSE_MAX: float = 0.75  # [T] on ne refait le choix de côté que dans les premières 0,75 s d'attente
const PINCER_ARRIVED: float = 8.0
## Côté du héros où la bête attend (+1 / -1 ; 0 = pas encore choisi). Choisi à l'entrée en file, gardé.
var _pinch_side: float = 0.0
var _pinch_ok: bool = true
var _pinch_check_frame: int = -1000
var _pinch_travel: float = 0.0
var _pinch_clock: float = 0.0
var _pinch_from: float = 0.0
## Vrai pendant qu'elle change de côté (elle n'annonce alors aucun coup).
var pinch_crossing: bool = false
var _engaged: bool = false
var _mended: bool = false
var _variant_view: int = -1
## Point visé par l'attaque en cours (bond, piqué, téléportation…) : sert au télégraphe, transmis à l'invité.
var aim_point: Vector2 = Vector2.ZERO
## Intangible : aucun coup ne passe (spectre pendant sa téléportation).
var intangible: bool = false


func _init() -> void:
	collision_layer = Combat.ENEMY_MASK
	collision_mask = Combat.WORLD_MASK | Combat.PLATFORM_MASK
	var shape := CollisionShape2D.new()
	shape.name = "CollisionShape2D"
	shape.shape = RectangleShape2D.new()
	add_child(shape)
	var hp := Health.new()
	hp.name = "Health"
	add_child(hp)
	_setup_species()


## Espèce : statistiques et attaques (appelé à la création, avant la variante).
func _setup_species() -> void:
	pass


## Variante choisie AVANT l'entrée dans l'arbre (hôte) ; chez l'invité, elle arrive par l'état réseau.
func set_variant(v: int) -> void:
	variant = clampi(v, 0, Variant.size() - 1)


func _ready() -> void:
	var st: Dictionary = VARIANT_STATS[variant]
	max_hp = roundi(max_hp * float(st["hp"]))
	move_speed *= float(st["speed"])
	damage_mult = float(st["dmg"])
	if variant == Variant.ELITE:
		body_size = (body_size * 1.2).round()
		poise = roundi(poise * 1.5)
	_apply_windup_scale(float(st["windup"]))
	var shape := $CollisionShape2D as CollisionShape2D
	(shape.shape as RectangleShape2D).size = Vector2(maxf(body_size.x - 2.0, 6.0), body_size.y)
	shape.position = Vector2(0, -body_size.y / 2.0)
	super()
	add_to_group(&"beasts")
	_home = global_position
	_variant_view = variant


func _apply_windup_scale(factor: float) -> void:
	if is_equal_approx(factor, 1.0):
		return
	for spec: AttackSpec in attacks():
		spec.windup *= factor


## Toutes les attaques de l'espèce (réseau, variantes, tests).
func attacks() -> Array[AttackSpec]:
	return []


func attack_by_id(id: StringName) -> AttackSpec:
	for spec: AttackSpec in attacks():
		if spec.id == id:
			return spec
	return null


func attack_element() -> StringName:
	var el: StringName = VARIANT_STATS[variant]["element"]
	return el if el != &"" else own_element


func variant_name() -> StringName:
	return VARIANT_NAMES[variant]


# --- Comportement commun ----------------------------------------------------

func _think(delta: float) -> void:
	_rest = maxf(_rest - delta, 0.0)
	if target != null and _sees(target):
		if not _engaged:
			_engaged = true
			_on_engage()
		var d: Vector2 = target.global_position - global_position
		if absf(d.x) > 2.0:
			facing = 1 if d.x > 0.0 else -1
		_combat(delta, d)
		return
	_engaged = false
	if EnemyTactics.is_pilot(self) and (pressure_queue_since >= 0 or pressure_yield_until >= 0):
		_reset_pressure_wait()
		pressure_yield_until = -1
		_reset_pressure_formation()
	var prey: Enemy = _find_prey()
	if prey != null:
		_hunt(delta, prey)
		return
	_patrol(delta)


func _find_prey() -> Enemy:
	var kinds: Array = PREY.get(species, [])
	var corrupt: bool = variant == Variant.CORROMPU
	if kinds.is_empty() and not corrupt:
		return null
	var best: Enemy = null
	var best_d: float = detect_range
	var world := Combat.world_of(self) if _isolated_target_world else null
	for node: Node in get_tree().get_nodes_in_group(&"enemies") + get_tree().get_nodes_in_group(&"faction_units"):
		var e := node as Enemy
		if e == null or e == self or not e.is_alive():
			continue
		var b := e as Beast
		var wanted: bool = (b != null and kinds.has(b.species)) or (corrupt and e is FactionUnit)
		if not wanted or (_isolated_target_world and not Combat.in_world(world, e)):
			continue
		var d: float = absf(e.global_position.x - global_position.x)
		if d < best_d and absf(e.global_position.y - global_position.y) <= vertical_range:
			best_d = d
			best = e
	return best


## Chasse : s'approcher de la proie et la mordre (coup sans auteur joueur : aucune récompense).
func _hunt(delta: float, prey: Enemy) -> void:
	var d: Vector2 = prey.global_position - global_position
	if absf(d.x) > 2.0:
		facing = 1 if d.x > 0.0 else -1
	if absf(d.x) <= HUNT_REACH and _rest <= 0.0:
		_rest = HUNT_REST
		velocity.x = facing * 60.0
		var info := DamageInfo.make(roundi(HUNT_DAMAGE * damage_mult), &"chasse", Vector2(facing * 80.0, -40.0), attack_element())
		prey.receive_hit(info, self)
		return
	_approach(delta, d, HUNT_REACH * 0.6)


func _sees(h: Hero) -> bool:
	var d: Vector2 = h.global_position - global_position
	return absf(d.x) <= detect_range and absf(d.y) <= vertical_range


func _on_engage() -> void:
	Sfx.play(&"alert")


## Combat : par défaut, s'approcher à portée puis frapper (espèces simples).
func _combat(delta: float, d: Vector2) -> void:
	# Le choix n'est fait que lorsqu'une attaque peut vraiment partir (les choix qui comptent — feinte, alternance —
	# ne doivent pas avancer à chaque image d'attente).
	var spec: AttackSpec = _pick_attack(d) if _rest <= 0.0 and (flying or is_on_floor()) else null
	if EnemyTactics.is_pilot(self):
		_pressure_count(delta)
		var now := Engine.get_physics_frames()
		if now < pressure_yield_until:
			_approach(delta, d, _pinch_distance() + 24.0)
			return
		var turn := EnemyTactics.turn_free(self)
		var may_start := spec != null and turn and EnemyTactics.pressure_spec_safe(self, spec)
		if pressure_queue_since >= 0 and now - pressure_queue_since >= EnemyTactics.PRESSURE_MAX_WAIT_FRAMES:
			if not may_start or (PRESSURE_PINCER and pinch_crossing):
				# Fin du tour de file, même si le héros est encore menacé ou hors d'atteinte.
				# Le retrait est jouable : pas de réservation, de frappe ni de réinscription immédiate.
				_reset_pressure_wait()
				pressure_yield_until = now + PRESSURE_YIELD_FRAMES
				_reset_pressure_formation()
				_approach(delta, d, _pinch_distance() + 24.0)
				return
		if not turn and (pressure_wait_frames > 0 or spec != null):
			_advance_pressure_wait()
			_hold_queue(delta, d)
			return
		# La fenêtre B2 retarde l'annonce, pas le placement du prochain attaquant.
		if spec != null and EnemyTactics.pressure_riposte_pending(target, self):
			if pressure_queue_since >= 0:
				_advance_pressure_wait()
			_approach(delta, d, _preferred_distance())
			return
		if spec != null and not may_start:
			_advance_pressure_wait()
			_hold_queue(delta, d)
			return
		if spec == null and pressure_queue_since >= 0:
			# Encore en placement, sans pouvoir bloquer un autre candidat valide.
			_advance_pressure_wait()
		if PRESSURE_PINCER and pinch_crossing:
			# Relevé du 11/12 (runs 48783091287, 48799509869) : attendre la fin de la traversée gardait
			# le tour et allongeait l'attente des autres. Son tour venu, elle renonce à traverser ; une image
			# sans traversée avant d'annoncer, pour qu'aucune annonce ne parte pendant un changement de côté.
			_pinch_ok = false
			_pinch_side = 0.0
			pinch_crossing = false
			return
		_pressure_still = 0.0
		_pinch_side = 0.0
		pinch_crossing = false
	if spec != null:
		_reset_pressure_wait()
		velocity.x = 0.0
		start_attack(spec)
		return
	_approach(delta, d, _preferred_distance())


func _advance_pressure_wait() -> void:
	if pressure_wait_frames == 0:
		pressure_queue_since = Engine.get_physics_frames()
	pressure_wait_frames = mini(pressure_wait_frames + 1, EnemyTactics.PRESSURE_MAX_WAIT_FRAMES)


## Éligibilité instantanée sans choisir ni avancer le prochain coup de la bête.
func pressure_ready_spec() -> AttackSpec:
	if not is_alive() or phase != Phase.IDLE or pressure_queue_since < 0 \
			or Engine.get_physics_frames() < pressure_yield_until or target == null or not _sees(target) \
			or _rest > 0.000001 or (not flying and not is_on_floor()) or pinch_crossing:
		return null
	return _pressure_spec_at(target.global_position - global_position)


## Prédicat de portée pur des trois espèces pilotes.
func _pressure_spec_at(_d: Vector2) -> AttackSpec:
	return null


func _reset_pressure_formation() -> void:
	_pressure_still = 0.0
	_pressure_back = false
	_pinch_side = 0.0
	_pinch_ok = false
	pinch_crossing = false


func _reset_pressure_wait() -> void:
	pressure_wait_frames = 0
	pressure_queue_since = -1


## P04 · B05 : le temps d'attente ne compte que les images où la bête est bloquée par le tour de rôle
## (pas celles où elle se place seule). Il repart de 0 si elle change de héros ou sort du combat.
func _pressure_count(_delta: float) -> void:
	var now: int = Engine.get_physics_frames()
	if target != _pressure_target or now - _pressure_frame > 1:
		_reset_pressure_wait()
		pressure_yield_until = -1
		_reset_pressure_formation()
	_pressure_target = target
	_pressure_frame = now


## [D] 11/12 Conseil : en file, la bête ne reste pas plantée. Après 90 images sans bouger, elle recule
## de 24 px (ou revient) : elle bouge, mais sa préparation n'est jamais raccourcie ni annulée.
func _waiting_distance(delta: float) -> float:
	_pressure_still = _pressure_still + delta if absf(velocity.x) < 5.0 else 0.0
	if _pressure_still >= PRESSURE_SHIFT:
		_pressure_still = 0.0
		_pressure_back = not _pressure_back
	return maxf(EnemyTactics.WAIT_DISTANCE, _preferred_distance()) + (24.0 if _pressure_back else 0.0)


## En file : ancien recul (repli) ou tenaille M06.
func _hold_queue(delta: float, d: Vector2) -> void:
	if not PRESSURE_PINCER or target == null:
		_approach(delta, d, _waiting_distance(delta))
		return
	var hero := target as Node2D
	var own_side: float = signf(global_position.x - hero.global_position.x) if global_position.x != hero.global_position.x else 1.0
	if _pinch_side == 0.0:
		_pinch_side = _pinch_choice(own_side)
		_pinch_from = own_side
		_pinch_travel = 0.0
		_pinch_check_frame = -1000
	var now: int = Engine.get_physics_frames()
	if now - _pinch_check_frame >= PINCER_RECHECK:
		_pinch_check_frame = now
		# Relevé du 11/12 : un allié qui commence à frapper APRÈS notre choix, du même côté, nous laissait
		# de son côté. On refait le choix : le côté opposé à celui qui frappe maintenant.
		if pressure_wait < PINCER_RECHOOSE_MAX and _active_ally() != null:
			var wanted: float = _pinch_choice(own_side)
			if wanted != _pinch_side:
				_pinch_side = wanted
				_pinch_from = own_side
				_pinch_travel = 0.0
		_pinch_ok = _pinch_side == own_side or _pinch_side_clear(hero, _pinch_side)
	if _pinch_travel >= PINCER_REACH_TIME:
		_pinch_ok = false  # point jamais atteint (chemin bloqué) : on reste de son côté
	var side: float = _pinch_side if _pinch_ok else own_side
	var dist: float = _pinch_distance()
	# Jamais d'attente près de l'autre héros (son coup pourrait le toucher pendant qu'un allié le frappe) :
	# l'autre côté, sinon l'ancien recul.
	if _near_other_hero(hero, side, dist):
		if not _near_other_hero(hero, -side, dist):
			side = -side
		else:
			pinch_crossing = false
			_approach(delta, d, _waiting_distance(delta))
			return
	_pinch_clock += delta
	var period: float = 0.6 + fposmod(_home.x * 0.37, 0.2)  # [T] décalé par bête, sans hasard (calculé chez l'hôte)
	var step: float = 0.0
	if fposmod(_pinch_clock + fposmod(_home.x, 0.2), period) < 0.2 and not _ally_winding_up():
		step = clampf(dist - _pinch_reach() - 6.0, 0.0, PINCER_STEP)
	var spot: float = hero.global_position.x + side * (dist - step)
	var gap: float = spot - global_position.x
	# Elle change de côté tant qu'elle n'est pas arrivée à PINCER_ARRIVED px de son nouveau point.
	pinch_crossing = _pinch_ok and _pinch_side != _pinch_from and absf(gap) > PINCER_ARRIVED
	# Relevé du 11/12 (run 48806519156) : une traversée abandonnée fait demi-tour au contact du héros.
	# Tant qu'elle n'est pas ressortie de sa portée pour rejoindre son point, c'est encore un passage :
	# aucune annonce n'en part.
	if absf(gap) > PINCER_ARRIVED and absf(global_position.x - hero.global_position.x) < _pinch_reach():
		pinch_crossing = true
	if _pinch_ok and absf(gap) <= PINCER_ARRIVED:
		_pinch_from = _pinch_side
	if absf(gap) > PINCER_ARRIVED:
		_pinch_travel += delta
	else:
		_pinch_travel = 0.0
		facing = 1 if hero.global_position.x >= global_position.x else -1
	var want: float = clampf(gap * 3.0, -move_speed, move_speed)
	if want != 0.0 and not flying and is_on_floor() and not _floor_ahead(1 if want > 0.0 else -1):
		want = 0.0
	velocity.x = move_toward(velocity.x, want, 700.0 * delta)


## Côté opposé à la bête qui frappe déjà ce héros ; sinon son propre côté.
func _pinch_choice(own_side: float) -> float:
	var active := _active_ally()
	if active == null:
		return own_side
	var hero := target as Node2D
	return -signf(active.global_position.x - hero.global_position.x) if active.global_position.x != hero.global_position.x else -own_side


## Autre bête pilote qui prépare ou porte un coup sur le même héros.
func _active_ally() -> Enemy:
	var world := Combat.world_of(self) if _isolated_target_world else null
	for node: Node in get_tree().get_nodes_in_group(&"enemies"):
		var e := node as Enemy
		if e != null and e != self and e.is_alive() and e.target == target and (e.phase == Phase.WINDUP or e.phase == Phase.ACTIVE) and (not _isolated_target_world or Combat.in_world(world, e)):
			return e
	return null


func _ally_winding_up() -> bool:
	var e := _active_ally()
	return e != null and e.phase == Phase.WINDUP


## Pas de tenaille si un mur ou du vide est à moins de PINCER_CLEAR derrière le héros, ou si l'autre héros
## est près du point d'attente.
func _pinch_side_clear(hero: Node2D, side: float) -> bool:
	var space := get_world_2d().direct_space_state
	var from := hero.global_position + Vector2(0, -8)
	var wall := PhysicsRayQueryParameters2D.create(from, from + Vector2(side * PINCER_CLEAR, 0), Combat.WORLD_MASK)
	if not space.intersect_ray(wall).is_empty():
		return false
	if not flying:
		var foot := hero.global_position + Vector2(side * PINCER_CLEAR, -4)
		var floor_q := PhysicsRayQueryParameters2D.create(foot, foot + Vector2(0, 24), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
		if space.intersect_ray(floor_q).is_empty():
			return false
	return not _near_other_hero(hero, side, _pinch_distance())


## Vrai si un autre héros est à moins de PINCER_CLEAR px du point d'attente de ce côté.
func _near_other_hero(hero: Node2D, side: float, dist: float) -> bool:
	var spot: float = hero.global_position.x + side * dist
	var world := Combat.world_of(self) if _isolated_target_world else null
	for node: Node in get_tree().get_nodes_in_group(&"heroes"):
		var h := node as Node2D
		if h != null and h != hero and (not _isolated_target_world or Combat.in_world(world, h)) \
				and absf(h.global_position.x - spot) < PINCER_CLEAR:
			return true
	return false


## Distance d'attente d'où le geste de l'espèce part aussitôt [T] (surchargée par espèce).
func _pinch_distance() -> float:
	return maxf(EnemyTactics.WAIT_DISTANCE, _preferred_distance())


## Portée du coup au contact de l'espèce : la bête en file n'y entre jamais.
func _pinch_reach() -> float:
	return 20.0


## M06 : distance que ce coup peut parcourir au-delà de sa cible (0 = il s'arrête à la cible). Surchargée par espèce.
func lane_reach(_spec: AttackSpec) -> float:
	return 0.0


func _pick_attack(_d: Vector2) -> AttackSpec:
	return null


func _preferred_distance() -> float:
	return 20.0


## Se rapprocher jusqu'à `keep` px (ou s'écarter si trop près), sans se jeter dans le vide.
func _approach(delta: float, d: Vector2, keep: float) -> void:
	var want: float = 0.0
	if absf(d.x) > keep + 6.0:
		want = signf(d.x) * move_speed
	elif absf(d.x) < keep - 10.0:
		want = -signf(d.x) * move_speed * 0.6
	if want != 0.0 and not flying and is_on_floor() and not _floor_ahead(1 if want > 0.0 else -1):
		want = 0.0
	velocity.x = move_toward(velocity.x, want, 700.0 * delta)


func _patrol(delta: float) -> void:
	if absf(global_position.x - _home.x) > 50.0:
		_patrol_dir = 1 if global_position.x < _home.x else -1
	if is_on_wall() or (not flying and is_on_floor() and not _floor_ahead(_patrol_dir)):
		_patrol_dir = -_patrol_dir
	facing = _patrol_dir
	velocity.x = move_toward(velocity.x, _patrol_dir * move_speed * 0.4, 400.0 * delta)


func _floor_ahead(dir: int) -> bool:
	var from := global_position + Vector2(dir * (body_size.x / 2.0 + 4.0), -4.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(0, 16), Combat.WORLD_MASK | Combat.PLATFORM_MASK)
	return not get_world_2d().direct_space_state.intersect_ray(query).is_empty()


func _on_attack_finished() -> void:
	_rest = attack_rest


func _on_staggered() -> void:
	_rest = attack_rest
	if EnemyTactics.is_pilot(self):
		_reset_pressure_wait()
		pressure_yield_until = -1
		_reset_pressure_formation()


## Rectangle de coup devant la créature (coordonnées globales).
func front_rect(size: Vector2, gap: float = 2.0, lift: float = 0.0) -> Rect2:
	var x: float = global_position.x + (gap if facing > 0 else -gap - size.x)
	return Rect2(Vector2(x, global_position.y - size.y - lift), size)


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if intangible:
		return false
	var applied: bool = super(info, source)
	if applied and variant == Variant.CORROMPU and not _mended and is_alive() \
			and health.hp < health.max_hp * CORRUPT_MEND_AT:
		_mended = true
		health.hp = mini(health.max_hp, health.hp + roundi(health.max_hp * CORRUPT_MEND))
	if applied and is_alive() and not _engaged and source != null:
		_engaged = true  # touché de loin : il cherche son agresseur
		detect_range = maxf(detect_range, 320.0)
	return applied


## Volants : la gravité d'Enemy est annulée (ils se déplacent eux-mêmes en hauteur).
func _step_inner(delta: float, frozen: bool, real_delta: float) -> void:
	if flying and phase != Phase.DEAD:
		velocity.y -= GRAVITY * real_delta
	super(delta, frozen, real_delta)


## Coups portés par le corps lui-même pendant l'attaque (bond, charge, piqué).
func body_hit_rect(grow: float = 2.0) -> Rect2:
	return body_rect().grow(grow)


## Distance libre devant (mur) jusqu'à `max_len`, au niveau du corps.
func free_run(dir: int, max_len: float) -> float:
	var from := global_position + Vector2(dir * body_size.x / 2.0, -body_size.y / 2.0)
	var query := PhysicsRayQueryParameters2D.create(from, from + Vector2(dir * max_len, 0), Combat.WORLD_MASK)
	var hit := get_world_2d().direct_space_state.intersect_ray(query)
	return max_len if hit.is_empty() else absf(float(hit["position"].x) - from.x)


# --- Réseau -------------------------------------------------------------------

func net_type() -> StringName:
	return species


func net_state() -> Dictionary:
	var s := super()
	s["va"] = variant
	if corruption_target:
		s["ct"] = true
	s["ap"] = aim_point
	if intangible:
		s["in"] = true
	return s


func apply_net_state(s: Dictionary) -> void:
	var v: int = clampi(int(s.get("va", 0)), 0, Variant.size() - 1)
	var marked = s.get("ct", false)
	corruption_target = marked is bool and marked
	if v != _variant_view:
		_variant_view = v
		variant = v
		damage_mult = float(VARIANT_STATS[v]["dmg"])
	aim_point = s.get("ap", aim_point)
	intangible = bool(s.get("in", false))
	super(s)


# --- Dessin -------------------------------------------------------------------

## Couleur du corps avec les mêmes retours que les ennemis V1 : éclair d'impact, étourdi, préparation.
func body_tint(base: Color) -> Color:
	if _flash > 0.0 and GameSettings.effects_scale() > 0.0:
		return GameSettings.flash_color(base)
	if phase == Phase.STAGGER:
		return base.lightened(0.35 * GameSettings.effects_scale())
	if phase == Phase.WINDUP:
		return base.lerp(WINDUP_TINT, 0.35 + 0.3 * GameSettings.effects_scale() * sin(_clock * 30.0))
	return base


func draw_body_art() -> bool:
	var col: Color = body_tint(body_color)
	if variant == Variant.CORROMPU:
		col = col.lerp(Color(0.35, 0.15, 0.45), 0.35)
	if intangible:
		col.a = 0.35
	_anim_xf = _anim_transform()
	draw_set_transform_matrix(_anim_xf)
	_draw_species(col)
	_draw_variant()
	draw_set_transform_matrix(Transform2D.IDENTITY)
	_draw_corruption_sign()
	return true


func corruption_element_label() -> String:
	match variant:
		Variant.GIVRE: return "Givre"
		Variant.FOUDRE: return "Foudre"
	return ""


func _draw_corruption_sign() -> void:
	if not corruption_target or phase == Phase.DEAD:
		return
	var element := corruption_element_label()
	if element.is_empty():
		return
	# Repère typographique fixe, indépendant de l'animation et du réglage d'effets.
	var caption := "* " + element
	var font := GameSettings.BODY_FONT
	var font_size := GameSettings.FONT_NATIVE
	var pos := Vector2(-font.get_string_size(caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x / 2.0, -body_size.y - 32.0)
	draw_string_outline(font, pos, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 4, Color.BLACK)
	draw_string(font, pos, caption, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, VARIANT_COLORS[variant])


## Corps plus grand (mini-chefs) sans perdre l'animation ; draw_unscaled() revient à la taille normale.
func draw_scaled(s: Vector2) -> void:
	draw_set_transform_matrix(_anim_xf * Transform2D(0.0, s, 0.0, Vector2.ZERO))


func draw_unscaled() -> void:
	draw_set_transform_matrix(_anim_xf)


## Respiration au repos, petits bonds en marche, corps qui se ramasse pendant la préparation, détente pendant le coup,
## secousse quand il est étourdi, affaissement à la mort. Purement visuel (calculé aussi chez l'invité).
func _anim_transform() -> Transform2D:
	var fx: float = GameSettings.effects_scale()
	var now: float = SpriteArt.now()
	if is_nan(_anim_last_x):
		_anim_last_x = global_position.x
	_anim_walk = lerpf(_anim_walk, clampf(absf(global_position.x - _anim_last_x) * 0.6, 0.0, 1.0), 0.25)
	_anim_last_x = global_position.x
	var sx: float = 1.0
	var sy: float = 1.0
	var lean: float = 0.0
	var dy: float = 0.0
	match phase:
		Phase.WINDUP:
			var k: float = windup_progress()
			sx = 1.0 + 0.1 * k * fx
			sy = 1.0 - 0.1 * k * fx
			lean = -0.12 * k * facing * fx
		Phase.ACTIVE:
			sx = 1.0 + 0.08 * fx
			sy = 1.0 - 0.06 * fx
			lean = 0.1 * facing * fx
		Phase.STAGGER:
			lean = 0.15 * sin(now * 40.0) * fx
		Phase.DEAD:
			var d: float = 1.0 - clampf(phase_time / DEATH_FADE, 0.0, 1.0)
			sx = 1.0 + 0.2 * d
			sy = 1.0 - 0.5 * d
		_:
			sy = 1.0 + 0.03 * sin(now * 3.0 + float(get_instance_id() % 7)) * fx
			dy = -absf(sin(now * 14.0)) * 2.0 * _anim_walk * fx
	return Transform2D(lean, Vector2(sx, sy), 0.0, Vector2(0.0, dy))


func _find_target() -> Hero:
	if EnemyTactics.is_pilot(self) and (phase == Phase.WINDUP or phase == Phase.ACTIVE):
		# La trajectoire reste celle de l'annonce : le héros plus proche qui
		# passe dans le dos n'en devient pas arbitrairement la cible.
		# Un autre héros dans la zone ou réellement touché compte toujours.
		if is_instance_valid(_pressure_attack_target) and Combat.same_world(self, _pressure_attack_target) \
				and not _pressure_attack_target.is_dead():
			return _pressure_attack_target
		_pressure_attack_target = null
		return null
	_pressure_attack_target = null
	return super()


func _enter_active() -> void:
	if EnemyTactics.is_pilot(self):
		_pressure_contact_ids.clear()
		_pressure_contact_skipped.clear()
	super()
	EnemyTactics.note_pressure_strike(self)


func _enter_recovery() -> void:
	_pressure_attack_target = null
	super()


# Cette horloge ne doit pas être écrasée par une simple entrée en ACTIVE : le
# timestamp utilisé pour lancer les attaques inclut volontairement les coups évités.
const PRESSURE_CONTACT_META := &"p04_pressure_contact_accepted"
var _pressure_contact_skipped: Dictionary = {}


func _allows_hero_contact(hero: Hero) -> bool:
	if not EnemyTactics.is_pilot(self) or not multiplayer.is_server() or not Combat.same_world(self, hero):
		return true
	var id := hero.get_instance_id()
	if _pressure_contact_skipped.has(id):
		return false
	var stamp: Array = hero.get_meta(PRESSURE_CONTACT_META, [])
	if stamp.size() != 3 or stamp[0] != get_world_2d().get_instance_id() or stamp[1] == get_instance_id():
		return true
	var when: int = int(stamp[2])
	# Un nouvel acteur d'un autre secteur n'hérite pas du dernier contact de l'ancien.
	if born_frame > when or Engine.get_physics_frames() - when >= EnemyTactics.PRESSURE_RIPOSTE_FRAMES:
		return true
	# Ce coup est sauté pour ce héros, pas reporté en fin d'animation.
	_pressure_contact_skipped[id] = true
	return false


func _allows_hero_melee_evade(hero: Hero) -> bool:
	# Consulter seulement les refus déjà prononcés sur un chevauchement.
	return not (EnemyTactics.is_pilot(self) and multiplayer.is_server()
		and _pressure_contact_skipped.has(hero.get_instance_id()))


func _accepted_hero_contact(hero: Hero) -> void:
	if not EnemyTactics.is_pilot(self) or not multiplayer.is_server() or not Combat.same_world(self, hero):
		return
	hero.set_meta(PRESSURE_CONTACT_META, [get_world_2d().get_instance_id(), get_instance_id(), Engine.get_physics_frames()])
	var id := hero.get_instance_id()
	if not _pressure_contact_ids.has(id):
		_pressure_contact_ids[id] = true
		EnemyTactics.note_pressure_contact(self, hero)


func start_attack(spec: AttackSpec) -> void:
	if EnemyTactics.is_pilot(self):
		_pressure_attack_target = target
	super(spec)
	Sfx.play(CRIES.get(species, &"growl"), 1.0 / sqrt(maxf(body_size.x / 24.0, 0.5)))


func _die() -> void:
	_pressure_attack_target = null
	var was_alive: bool = phase != Phase.DEAD
	super()
	if was_alive:
		Sfx.play(&"beast_die", 1.2 if body_size.x < 22.0 else 0.85)


## Silhouette de l'espèce (origine = pieds, regard vers `facing`).
func _draw_species(col: Color) -> void:
	draw_rect(Rect2(Vector2(-body_size.x / 2.0, -body_size.y), body_size), col)


func _draw_variant() -> void:
	if variant == Variant.NORMAL:
		return
	var c: Color = VARIANT_COLORS[variant]
	var top: float = -body_size.y
	match variant:
		Variant.ELITE:
			for i: int in 3:  # couronne
				draw_rect(Rect2(-6.0 + i * 5.0, top - 8.0 - (2.0 if i == 1 else 0.0), 3.0, 4.0 + (2.0 if i == 1 else 0.0)), c)
		Variant.FEU, Variant.GIVRE, Variant.FOUDRE, Variant.CORROMPU:
			for i: int in 3:
				var t: float = _clock * 2.0 + i * 2.1
				var p := Vector2(sin(t) * body_size.x * 0.6, top + 4.0 - fposmod(t * 6.0, body_size.y * 0.8))
				draw_circle(p, 1.6, Color(c, 0.85))
