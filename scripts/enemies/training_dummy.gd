class_name TrainingDummy
extends StaticBody2D
## Mannequin d'entraînement (J1-a) : encaisse les coups sans riposter, affiche les dégâts
## et le total glissant sur 3 s pour comparer les enchaînements. PV « infinis ».

## Variante fiche Refuge ; le mannequin historique et le pantin guidé ne changent pas.
@export var refuge_impact_feedback: bool = false
signal refuge_impact_presented(serial: int)
const REFUGE_IMPACT_CAP: int = 8
const REFUGE_IMPACT_TIME: float = 0.14
const REFUGE_RATE: int = 22050
var _refuge_serial: int = 0
var _refuge_seen: int = -1
var _refuge_events: Array[Dictionary] = []
var _refuge_visual: Dictionary = {}
var _refuge_audio: Array[AudioStreamPlayer2D] = []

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
	if refuge_impact_feedback and multiplayer.is_server():
		_refuge_hit(info, _source)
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
		var offset := Vector2.ZERO
		if refuge_impact_feedback and not _refuge_visual.is_empty() and GameSettings.effects_scale() > 0.0:
			var age: float = maxf(0.0, _clock - float(_refuge_visual["clock"]))
			var stop: float = (4.0 if _refuge_visual["kind"] == 2 else 2.0) / 60.0
			var settle: float = 1.0 - clampf((age - stop) / REFUGE_IMPACT_TIME, 0.0, 1.0)
			offset = Vector2(float(_refuge_visual["dir"]) * (6.0 if _refuge_visual["kind"] == 2 else 3.0), -1.0) \
				* settle * GameSettings.effects_scale()
			frame = 1 if age < stop else (2 if settle > 0.0 else 0)
		draw_texture_rect_region(_sheet, Rect2(Vector2(-16, -44) + offset.round(), size),
			Rect2(Vector2(frame * 32, 0), size))
	if refuge_impact_feedback:
		_draw_refuge_contact()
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
	if refuge_impact_feedback:
		_prepare_refuge_audio()


func _exit_tree() -> void:
	for player: AudioStreamPlayer2D in _refuge_audio:
		player.stop()
		player.stream = null
	_refuge_audio.clear()


func net_type() -> StringName:
	return &"dummy"


func net_state() -> Dictionary:
	var s: Dictionary = {"p": global_position, "t": total_damage, "c": _clock, "dps": dps(),
		"pp": _popups.duplicate(true), "fl": _flash, "sh": _shake, "hp": health.hp}
	if guide_pantin:
		s["g"] = {"hs": hits_by_slot.duplicate(), "zs": zone_hits_by_slot.duplicate(),
			"bag": guide_bag.net_state() if guide_bag != null else {}}
	if refuge_impact_feedback:
		s["ri"] = {"seq": _refuge_serial, "hits": _refuge_events.duplicate(true)}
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
	_apply_refuge_impacts(s.get("ri", null))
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


func _refuge_hit(info: DamageInfo, source: Node) -> void:
	var direction: int = int(signf(info.knockback.x))
	if direction == 0 and is_instance_valid(source) and source is Node2D:
		direction = int(signf(global_position.x - (source as Node2D).global_position.x))
	_refuge_serial += 1
	var kind := 2 if info.tag == &"finisher" else (1 if info.amount >= 9 else 0)
	var impact := {"seq": _refuge_serial, "clock": _clock, "dir": direction, "kind": kind}
	_refuge_events.append(impact)
	if _refuge_events.size() > REFUGE_IMPACT_CAP:
		_refuge_events.pop_front()
	_show_refuge_impact(impact, true)


func _apply_refuge_impacts(raw: Variant) -> void:
	if not raw is Dictionary or not raw.get("seq") is int or not raw.get("hits") is Array:
		return
	refuge_impact_feedback = true
	var latest: int = raw["seq"]
	if latest < _refuge_seen:
		return
	var initial: bool = _refuge_seen < 0
	var events: Array = raw["hits"]
	# Le premier snapshot ne rejoue pas le passé à la connexion. Les paquets répétés sont idempotents.
	for item: Variant in events.slice(maxi(0, events.size() - REFUGE_IMPACT_CAP)):
		if not item is Dictionary or not item.get("seq") is int or not item.get("clock") is float:
			continue
		var serial: int = item["seq"]
		var age: float = _clock - float(item["clock"])
		if serial <= _refuge_seen or serial > latest or not is_finite(age) or age < -0.02 or age > 0.20:
			continue
		_show_refuge_impact({"seq": serial, "clock": float(item["clock"]),
			"dir": clampi(int(item.get("dir", 0)), -1, 1), "kind": clampi(int(item.get("kind", 0)), 0, 2)}, not initial)
		_refuge_seen = serial
	_refuge_seen = maxi(_refuge_seen, latest)


func _show_refuge_impact(impact: Dictionary, sound: bool) -> void:
	_refuge_visual = impact
	if not sound:
		return
	_prepare_refuge_audio()
	var kind: int = impact["kind"]
	_refuge_audio[kind].pitch_scale = 1.0 + 0.055 * posmod(int(impact["seq"]), 4)
	_refuge_audio[kind].play()
	refuge_impact_presented.emit(int(impact["seq"]))


func _prepare_refuge_audio() -> void:
	if not _refuge_audio.is_empty():
		return
	for k: int in range(3):
		var player := AudioStreamPlayer2D.new()
		player.max_polyphony = 4
		player.max_distance = 420.0
		player.stream = _refuge_sample(k)
		add_child(player)
		_refuge_audio.append(player)


## Percussions originales synthétisées. Adaptation de l'enveloppe du prototype, sans fichier tiers.
func _refuge_sample(kind: int) -> AudioStreamWAV:
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = REFUGE_RATE
	var n := roundi(float(REFUGE_RATE) * (0.18 if kind == 2 else 0.10))
	var pcm := PackedByteArray()
	pcm.resize(2 * n)
	var random := RandomNumberGenerator.new()
	random.seed = 413 + kind
	for i: int in range(n):
		var t: float = float(i) / float(REFUGE_RATE)
		var body: float = sin(t * TAU * [190.0, 220.0, 108.0][kind]) * exp(-t * (26.0 if kind == 2 else 47.0))
		var scrape: float = (random.randf_range(-1.0, 1.0) + 0.6 * sin(t * TAU * 970.0)) * exp(-t * 93.0)
		var value: float = (0.24 * body + 0.12 * scrape) * minf(1.0, t / 0.0012)
		pcm.encode_s16(i * 2, roundi(clampf(value, -0.9, 0.9) * 32767.0))
	stream.data = pcm
	return stream


func _draw_refuge_contact() -> void:
	if _refuge_visual.is_empty() or GameSettings.effects_scale() <= 0.0:
		return
	var age: float = maxf(0.0, _clock - float(_refuge_visual["clock"]))
	var fade: float = (1.0 - clampf(age / REFUGE_IMPACT_TIME, 0.0, 1.0)) * GameSettings.effects_scale()
	if fade <= 0.0:
		return
	var strong: bool = _refuge_visual["kind"] == 2
	var direction: float = float(_refuge_visual["dir"])
	var center := Vector2(-direction * 6.0, -23.0)
	var distance: float = 5.0 + 95.0 * age
	for i: int in range(7 if strong else 4):
		var axis := Vector2.from_angle(TAU * float(i) / (7.0 if strong else 4.0) + 0.25)
		draw_line(center + axis * distance, center + axis * (distance + (7.0 if strong else 4.0)),
			Color(1.0, 0.80 if strong else 0.68, 0.38, fade), 2.0 if strong else 1.0)
