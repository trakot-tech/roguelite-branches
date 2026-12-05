class_name TrainingDummy
extends StaticBody2D
## Mannequin d'entraînement (J1-a) : encaisse les coups sans riposter, affiche les dégâts
## et le total glissant sur 3 s pour comparer les enchaînements. PV « infinis ».

const DPS_WINDOW: float = 3.0
const POPUP_TIME: float = 0.6
const FONT_SIZE: int = 12
const POPUP_SLOTS: int = 4
const POPUP_RISE: float = 10.0
const POPUP_SPACING: float = 24.0

var total_damage: int = 0

var _clock: float = 0.0
var _hits: Array[Vector2] = []  # x = instant, y = dégâts
var _popups: Array[Dictionary] = []
var _flash: float = 0.0
var _shake: float = 0.0
var _sheet: Texture2D
## Chez l'invité : DPS reçu de l'hôte (-1 = calcul local).
var _net_dps: float = -1.0
## Début guidé (DEBUT_GUIDE.md E5/E6) : pantin du Refuge. Coups reçus PAR JOUEUR (attaque de base / zone), décomptés
## par l'hôte et répliqués avec l'état du mannequin (clés facultatives : rien ne change pour les autres mannequins).
var guide_pantin: bool = false
var hits_by_slot: Dictionary = {}
var zone_hits_by_slot: Dictionary = {}
## Sac lesté rattaché au pantin (même entité réseau « dummy » : aucun type d'entité ni protocole nouveau), ou null.
var guide_bag: GuideBag

@onready var health: Health = $Health


func receive_hit(info: DamageInfo, _source: Node) -> bool:
	if not health.apply_damage(info):
		return false
	total_damage += info.amount
	if guide_pantin and info.source_slot > 0:
		var tally: Dictionary = zone_hits_by_slot if GuideBag.is_zone_ability(info.ability_id) else hits_by_slot
		tally[info.source_slot] = int(tally.get(info.source_slot, 0)) + 1
	_hits.append(Vector2(_clock, info.amount))
	# Chaque nouveau chiffre prend une « case » libre (décalage vertical + alternance gauche/droite)
	# pour ne pas recouvrir les précédents.
	var slot: int = _free_popup_slot()
	_popups.append({"text": str(info.amount), "slot": slot, "x": -8.0 if slot % 2 == 0 else 8.0,
		"dy": -float(slot) * POPUP_SPACING, "t": POPUP_TIME})
	_flash = 0.08
	_shake = 0.12
	if health.hp * 2 < health.max_hp:
		health.reset()
	queue_redraw()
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
		out.append(_popup_position(p))
	return out


func _popup_position(p: Dictionary) -> Vector2:
	var elapsed: float = 1.0 - float(p["t"]) / POPUP_TIME
	var rise: float = elapsed * POPUP_RISE * GameSettings.effects_scale()
	return Vector2(float(p["x"]), -62.0 + float(p["dy"]) - rise)


func recent_damage() -> int:
	return roundi(dps() * DPS_WINDOW)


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
	# Cases et ancre au sol définies dans art/props/GUIDE_MANIFEST.json.
	if _sheet != null:
		var frame: int = 0
		if GameSettings.effects_scale() > 0.0:
			if _flash > 0.0:
				frame = 1
			elif _shake > 0.0:
				frame = 2 + posmod(floori(_shake * 60.0), 2)
		var size := Vector2(32, 44)
		draw_texture_rect_region(_sheet, Rect2(Vector2(-16, -44), size),
			Rect2(Vector2(frame * 32, 0), size))
	var recent: int = recent_damage()
	if recent > 0:
		_draw_damage_text(Vector2(0, -46), "%d dégâts / %d s" % [recent, int(DPS_WINDOW)], Color(1, 0.95, 0.6))
	for p: Dictionary in _popups:
		_draw_damage_text(_popup_position(p), p["text"], Color.WHITE)


func _draw_damage_text(center: Vector2, label: String, color: Color) -> void:
	var font: Font = GameSettings.BODY_FONT
	var width: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE).x
	var pos := Vector2(roundf(center.x - width * 0.5), roundf(center.y))
	draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, 3, Color.BLACK)
	draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, FONT_SIZE, color)


func _ready() -> void:
	_sheet = SectorDecor.prop("training_dummy")
	add_to_group(Combat.NET_ENTITY_GROUP)


func net_type() -> StringName:
	return &"dummy"


func net_state() -> Dictionary:
	var s: Dictionary = {"p": global_position, "t": total_damage, "c": _clock, "dps": dps(),
		"pp": _popups.duplicate(true), "fl": _flash, "sh": _shake, "hp": health.hp}
	if guide_pantin:
		s["g"] = {"hs": hits_by_slot.duplicate(), "zs": zone_hits_by_slot.duplicate(),
			"bag": guide_bag.net_state() if guide_bag != null else {}}
	return s


## Place réattribuée (nouvel invité) : coups de ce joueur et résultats du sac effacés.
func forget_slot(slot: int) -> void:
	hits_by_slot.erase(slot)
	zone_hits_by_slot.erase(slot)
	if guide_bag != null:
		guide_bag.forget_slot(slot)


## Hôte : fait de ce mannequin le pantin du début guidé, avec son sac lesté à `bag_offset` (pieds, même sol).
func make_guide_pantin(bag_offset: Vector2) -> GuideBag:
	guide_pantin = true
	add_to_group(GuideBag.PANTIN_GROUP)
	if guide_bag == null:
		guide_bag = GuideBag.new()
		guide_bag.position = bag_offset
		add_child(guide_bag)
	return guide_bag


func apply_net_state(s: Dictionary) -> void:
	global_position = s["p"]
	total_damage = s["t"]
	_clock = s["c"]
	_net_dps = s["dps"]
	_popups.assign(s["pp"])
	_flash = s["fl"]
	_shake = s["sh"]
	health.hp = s["hp"]
	var g: Dictionary = s.get("g", {})
	if not g.is_empty():
		if not guide_pantin:
			guide_pantin = true
			add_to_group(GuideBag.PANTIN_GROUP)
		hits_by_slot = (g.get("hs", {}) as Dictionary).duplicate()
		zone_hits_by_slot = (g.get("zs", {}) as Dictionary).duplicate()
		var b: Dictionary = g.get("bag", {})
		if not b.is_empty():
			if guide_bag == null:
				guide_bag = GuideBag.new()
				guide_bag.remote = true
				add_child(guide_bag)
			guide_bag.apply_net_state(b)
	queue_redraw()
