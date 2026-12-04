class_name ReineProfondeurs
extends Araignee
## Mini-chef (V2.7) — la Reine des profondeurs, araignée géante : tisse peu à peu des toiles au sol (pièges annoncés
## qui ralentissent), crache, mord (poison). L'arène se piège avec le temps : finir vite ou détruire les toiles en sautant.

const WEB_EVERY: float = 6.0
const MAX_WEBS: int = 4

var _web_clock: float = 0.0
var _webs: Array[EnemyProjectile] = []


func _setup_species() -> void:
	super()
	species = &"reine_profondeurs"
	max_hp = 300
	poise = 70
	body_size = Vector2(34, 18)
	body_color = Color(0.3, 0.12, 0.3)
	bite.damage = 11
	web.damage = 6


## Pas d'accroche au plafond : trop grosse.
func _try_hang() -> void:
	pass


func _think(delta: float) -> void:
	super(delta)
	if not _engaged:
		return
	_web_clock += delta
	_webs.assign(_webs.filter(func(w: EnemyProjectile) -> bool: return is_instance_valid(w)))
	if _web_clock >= WEB_EVERY and _webs.size() < MAX_WEBS and target != null:
		_web_clock = 0.0
		var trap := EnemyProjectile.new()
		trap.setup(&"volley", Vector2.ZERO, Vector2(26, 6), DamageInfo.make(3, &"reine_toile", Vector2.ZERO, &"glace"), 14.0, false)
		trap.threat_id = get_instance_id()
		get_parent().add_child(trap)
		trap.global_position = Vector2(target.global_position.x, target.global_position.y - 3.0)
		_webs.append(trap)


func _die() -> void:
	for w: EnemyProjectile in _webs:
		if is_instance_valid(w):
			w.queue_free()
	_webs.clear()
	super()


func _draw_species(col: Color) -> void:
	draw_set_transform(Vector2.ZERO, 0.0, Vector2(1.7, 1.5))
	super(col)
	draw_set_transform(Vector2.ZERO)
	draw_string(GameSettings.BODY_FONT, Vector2(-30, -body_size.y - 18.0), "Reine des profondeurs", HORIZONTAL_ALIGNMENT_LEFT, -1, 10, Color(1, 0.85, 0.5))
