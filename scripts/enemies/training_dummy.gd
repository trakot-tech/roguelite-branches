class_name TrainingDummy
extends StaticBody2D
## Mannequin d'entraînement (J1-a) : encaisse les coups sans riposter, affiche les dégâts
## et un DPS glissant sur 3 s pour comparer Sabreur et Mage. PV « infinis ».

const DPS_WINDOW: float = 3.0
const POPUP_TIME: float = 0.6
const FONT_SIZE: int = 12
const POPUP_SLOTS: int = 4

var total_damage: int = 0

var _clock: float = 0.0
var _hits: Array[Vector2] = []  # x = instant, y = dégâts
var _popups: Array[Dictionary] = []
var _flash: float = 0.0
var _shake: float = 0.0
## Chez l'invité : DPS reçu de l'hôte (-1 = calcul local).
var _net_dps: float = -1.0

@onready var health: Health = $Health


func receive_hit(info: DamageInfo, _source: Node) -> bool:
	if not health.apply_damage(info):
		return false
	total_damage += info.amount
	_hits.append(Vector2(_clock, info.amount))
	# Chaque nouveau chiffre prend une « case » libre (décalage vertical + alternance gauche/droite)
	# pour ne pas recouvrir les précédents.
	var slot: int = _free_popup_slot()
	_popups.append({"text": str(info.amount), "slot": slot, "x": -10.0 if slot % 2 == 0 else 4.0, "dy": -float(slot) * 11.0, "t": POPUP_TIME})
	_flash = 0.08
	_shake = 0.12
	if health.hp * 2 < health.max_hp:
		health.reset()
	return true


## Plus petite case libre ; si toutes sont prises, réutilise celle du chiffre le plus ancien.
func _free_popup_slot() -> int:
	var used: Dictionary = {}
	for p: Dictionary in _popups:
		used[int(p["slot"])] = true
	for slot: int in POPUP_SLOTS:
		if not used.has(slot):
			return slot
	var oldest: Dictionary = _popups.pop_front()
	return int(oldest["slot"])


## Positions d'affichage actives (utilisé par les tests de non-chevauchement).
func popup_positions() -> Array[Vector2]:
	var out: Array[Vector2] = []
	for p: Dictionary in _popups:
		out.append(Vector2(float(p["x"]), float(p["dy"])))
	return out


func dps() -> float:
	if _net_dps >= 0.0:
		return _net_dps
	var sum: float = 0.0
	for hit: Vector2 in _hits:
		sum += hit.y
	return sum / DPS_WINDOW


func _physics_process(delta: float) -> void:
	_clock += delta
	_flash = maxf(_flash - delta, 0.0)
	_shake = maxf(_shake - delta, 0.0)
	_hits = _hits.filter(func(h: Vector2) -> bool: return _clock - h.x <= DPS_WINDOW)
	for p: Dictionary in _popups:
		p["t"] = float(p["t"]) - delta
	_popups = _popups.filter(func(p: Dictionary) -> bool: return float(p["t"]) > 0.0)
	queue_redraw()


func _draw() -> void:
	var off := Vector2(roundf(sin(_clock * 90.0) * 2.0 * GameSettings.effects_scale()) if _shake > 0.0 else 0.0, 0.0)
	draw_rect(Rect2(Vector2(-2, -12) + off, Vector2(4, 12)), Color(0.42, 0.3, 0.2))
	var body_col: Color = GameSettings.flash_color(Color(0.85, 0.75, 0.55)) if _flash > 0.0 else Color(0.85, 0.75, 0.55)
	draw_rect(Rect2(Vector2(-8, -36) + off, Vector2(16, 26)), body_col)
	draw_rect(Rect2(Vector2(-8, -36) + off, Vector2(16, 26)), Color(0.35, 0.28, 0.2), false, 1.0)
	var font: Font = ThemeDB.fallback_font
	if dps() > 0.0:
		var label := "DPS %d" % roundi(dps())
		draw_string_outline(font, Vector2(-22, -44), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3, Color.BLACK)
		draw_string(font, Vector2(-22, -44), label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color(1, 0.95, 0.6))
	for p: Dictionary in _popups:
		var rise: float = (1.0 - float(p["t"]) / POPUP_TIME) * 18.0
		var pos := Vector2(float(p["x"]), -58.0 + float(p["dy"]) - rise)
		draw_string_outline(font, pos, p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3, Color.BLACK)
		draw_string(font, pos, p["text"], HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, Color.WHITE)


func _ready() -> void:
	add_to_group(Combat.NET_ENTITY_GROUP)


func net_type() -> StringName:
	return &"dummy"


func net_state() -> Dictionary:
	return {"p": global_position, "t": total_damage, "c": _clock, "dps": dps(),
		"pp": _popups.duplicate(true), "fl": _flash, "sh": _shake, "hp": health.hp}


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	total_damage = s["t"]
	_clock = s["c"]
	_net_dps = s["dps"]
	_popups.assign(s["pp"])
	_flash = s["fl"]
	_shake = s["sh"]
	health.hp = s["hp"]
	queue_redraw()
