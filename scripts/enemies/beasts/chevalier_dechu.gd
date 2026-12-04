class_name ChevalierDechu
extends Beast
## Chevalier déchu (palier corruption) : garde levée de face entre ses attaques (dégâts très réduits, sauf coup qui
## brise la garde) ; un coup encaissé en garde déclenche une riposte rapide. Enchaîne trois coups, le dernier est
## lourd et suivi d'une longue récupération ; feinte parfois la première préparation.
## Contre-jeu : duel technique — attendre la fin de l'enchaînement, briser la garde, frapper de dos.

const GUARD_MULT: float = 0.15
const FEINT_EVERY: int = 3

var strike1 := AttackSpec.make(&"chevalier_taille", &"melee", 0.5, 0.12, 0.15, 10)
var strike2 := AttackSpec.make(&"chevalier_revers", &"melee", 0.3, 0.12, 0.15, 10)
var strike3 := AttackSpec.make(&"chevalier_fendoir", &"melee", 0.55, 0.16, 0.95, 16)
var feint := AttackSpec.make(&"chevalier_feinte", &"melee", 0.45, 0.01, 0.01, 0)
var riposte := AttackSpec.make(&"chevalier_riposte", &"melee", 0.22, 0.12, 0.5, 9)
var _combo: int = 0
var _openings: int = 0


func _setup_species() -> void:
	species = &"chevalier_dechu"
	max_hp = 150
	move_speed = 55.0
	poise = 60
	body_size = Vector2(16, 30)
	body_color = Color(0.35, 0.37, 0.42)
	detect_range = 200.0
	attack_rest = 0.4
	strike3.knockback = Vector2(220, -150)


func attacks() -> Array[AttackSpec]:
	return [strike1, strike2, strike3, feint, riposte]


func is_guarding() -> bool:
	return is_alive() and _engaged and (phase == Phase.IDLE or phase == Phase.RECOVERY and current == feint)


func _pick_attack(d: Vector2) -> AttackSpec:
	if absf(d.x) > 34.0 or absf(d.y) > 24.0:
		return null
	if _combo == 1:
		return strike2
	if _combo == 2:
		return strike3
	_openings += 1
	return feint if _openings % FEINT_EVERY == 0 else strike1


func _combat(delta: float, d: Vector2) -> void:
	if _combo > 0 and _rest <= 0.0 and is_on_floor() and absf(d.x) <= 40.0:
		_rest = 0.0
	super(delta, d)


func _preferred_distance() -> float:
	return 26.0


func _on_attack_finished() -> void:
	if current == feint or current == null:
		_rest = 0.0
		return
	if current == strike1:
		_combo = 1
		_rest = 0.0
	elif current == strike2:
		_combo = 2
		_rest = 0.0
	else:
		_combo = 0
		_rest = attack_rest


## La feinte : préparation annoncée… puis rien ; le vrai coup suit aussitôt (préparation courte).
func _enter_active() -> void:
	if current == feint:
		start_attack(strike2)
		_combo = 1
		return
	super()


func _on_staggered() -> void:
	_combo = 0
	_rest = attack_rest


func receive_hit(info: DamageInfo, source: Node) -> bool:
	if info.source_slot > 0 and source is Node2D and is_guarding():
		var front: bool = signf((source as Node2D).global_position.x - global_position.x) == float(facing)
		if front and info.tag != SabreurKit.GUARD_BREAK:
			var reduced := info.copy()
			reduced.amount = maxi(1, roundi(info.amount * armor_mult(info, GUARD_MULT)))
			var ok: bool = super(reduced, source)
			if ok and is_alive() and phase == Phase.IDLE and source is Hero:
				start_attack(riposte)  # parade et riposte
			return ok
	return super(info, source)


func _active_process(_delta: float) -> void:
	if current != feint:
		hit_heroes_in(front_rect(Vector2(34 if current == strike3 else 28, 26)))


func telegraph_rects() -> Array[Rect2]:
	if current == null:
		return []
	return [front_rect(Vector2(34 if current == strike3 else 28, 26))]


func _draw_species(col: Color) -> void:
	var f: float = float(facing)
	draw_rect(Rect2(-6, -24, 12, 16), col)  # armure
	draw_rect(Rect2(-5, -31, 10, 8), col.lightened(0.15))  # heaume
	draw_rect(Rect2(f * 1 - 1.0, -28, 4 * f, 1), Color(0.6, 0.2, 0.9))  # fente
	draw_line(Vector2(-3, -8), Vector2(-4, 0), col.darkened(0.3), 3.0)
	draw_line(Vector2(3, -8), Vector2(4, 0), col.darkened(0.3), 3.0)
	if is_guarding():
		draw_rect(Rect2(f * 7 - (0.0 if f > 0 else 5.0), -26, 5, 18), Color(0.5, 0.5, 0.6))  # bouclier
		draw_rect(Rect2(f * 7 - (0.0 if f > 0 else 5.0), -26, 5, 18), Color(0.8, 0.8, 0.9), false, 1.0)
	else:
		draw_line(Vector2(f * 6, -18), Vector2(f * 20, -30 if phase == Phase.WINDUP else -14), Color(0.75, 0.75, 0.8), 2.0)  # épée
