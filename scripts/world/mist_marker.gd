class_name MistMarker
extends Node2D
## Décors de la piste du filet d'avant (MistMystery) : piquets de pierre (a1, b1) et filet du Refuge.
## Sans collision. L'hôte décide de la position et de l'état ; l'invité les reçoit par la méta (« piquet »).
## Les sprites sont ancrés au sol, comme le dessin de repli.

const ATLAS_PATH := "res://art/props/brume_decors.png"
const ATLAS_SIZE := Vector2(155, 40)
const PEG_SIZE := Vector2(37, 30)
const NET_REGION := Rect2(111, 0, 44, 40)

const RANGE := Vector2(28, 16)
## Écart minimal avec le décor d'ambre et les PNJ : les deux portées d'examen ne se recouvrent jamais.
const MIN_GAP: float = 96.0

var site: int
var examinable: bool
## Expérience faite : un brin tendu dans la rainure (piquets) ; filet visible au Refuge.
var done: bool
var prompt: String = ""
var _clock: float
var _atlas: Texture2D


## Point d'appui du décor, identique à chaque visite d'une même carte (J7 ou carte du réservoir J8).
static func placement(id: StringName, def: Dictionary) -> Vector2:
	var s := MistMystery.site(id)
	if s == 0:
		return Vector2(NAN, NAN)
	var others: Array = NpcPlacer.placements(id, def).values()
	others.append_array(NpcPlacer.placements(id, def, id).values())
	var amber := AmberMarker.placement(id, def)
	if NpcPlacer.valid(amber):
		others.append(amber)
	if id == SectorDefs.START:
		return _scan(def, 700.0, 320.0, 640.0, 760.0, others, 48.0)
	var entries: Dictionary = def.get("entries", {})
	if not entries.has("from_refuge"):
		return Vector2(NAN, NAN)
	var foot: Vector2 = entries["from_refuge"]
	var ox: float = 0.0
	var grid: TerrainGrid = def.get("terrain")
	if grid != null:
		ox = grid.origin.x
	var width: float = float(def.get("width", 960.0))
	var dir: float = 1.0 if foot.x < ox + width * 0.5 else -1.0
	# Plus loin dans le secteur que le décor d'ambre (entrée + 108) : au-delà des PNJ de route.
	var pref: float = foot.x + dir * 300.0
	var lo: float = minf(foot.x + dir * 200.0, foot.x + dir * 560.0)
	var hi: float = maxf(foot.x + dir * 200.0, foot.x + dir * 560.0)
	var p := _scan(def, pref, foot.y, lo, hi, others, 64.0)
	if not NpcPlacer.valid(p):
		p = _scan(def, pref, foot.y, ox, ox + width, others, INF)
	return p


## Premier appui autour de `pref` (pas de 8 px, alternativement des deux côtés) à MIN_GAP des autres décors ;
## d'abord hors de portée des ennemis, sinon au plus près (un examen peut se faire sous la menace).
static func _scan(def: Dictionary, pref: float, pref_y: float, lo: float, hi: float, others: Array, max_dy: float) -> Vector2:
	var n: int = int(ceil(maxf(pref - lo, hi - pref) / 8.0))
	for safe: bool in [true, false]:
		for i: int in range(0, n + 1):
			for sgn: int in ([1] if i == 0 else [1, -1]):
				var x: float = pref + sgn * i * 8.0
				if x < lo or x > hi:
					continue
				var p := NpcPlacer.find_spot(def, x, pref_y, x, x, others, max_dy, 28.0, safe)
				if _clear(p, others):
					return p
	return Vector2(NAN, NAN)


static func _clear(p: Vector2, others: Array) -> bool:
	if not NpcPlacer.valid(p):
		return false
	for o: Vector2 in others:
		if o.distance_to(p) < MIN_GAP:
			return false
	return true


func in_reach(h: Hero) -> bool:
	if h == null or h.absent or h.is_dead() or site == MistMystery.NET:
		return false
	var d := (global_position - h.global_position).abs()
	return d.x <= RANGE.x and d.y <= RANGE.y


func _ready() -> void:
	z_index = -1
	texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	if ResourceLoader.exists(ATLAS_PATH, "Texture2D"):
		var atlas := load(ATLAS_PATH) as Texture2D
		if atlas != null and atlas.get_size() == ATLAS_SIZE:
			_atlas = atlas


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func sprite_region() -> Rect2:
	if site == MistMystery.NET:
		return NET_REGION
	var cell := 2 if done else int(examinable)
	return Rect2(Vector2(cell * PEG_SIZE.x, 0), PEG_SIZE)


func _draw() -> void:
	var thread := Color(0.78, 0.80, 0.74)
	if _atlas != null:
		var region := sprite_region()
		var anchor_x := 22.0 if site == MistMystery.NET else 14.0
		draw_texture_rect_region(_atlas, Rect2(Vector2(-anchor_x, -region.size.y), region.size), region)
	else:
		_draw_fallback(thread)
	if site == MistMystery.NET:
		var bead: float = fmod(_clock * 0.8, 1.0)
		draw_rect(Rect2(-1, -15 + bead * 7.0, 2, 2), Color(0.70, 0.84, 0.90, 0.9))
	elif examinable:
		var glint := Color(0.86, 0.90, 0.92, 0.35 + 0.25 * sin(_clock * 2.2))
		draw_rect(Rect2(-3, -14, 4, 1), glint)
	if prompt != "":
		var font := GameSettings.BODY_FONT
		var width := font.get_string_size(prompt, HORIZONTAL_ALIGNMENT_LEFT, -1, GameSettings.FONT_NATIVE).x
		draw_string_outline(font, Vector2(-width * 0.5, -38), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1,
			GameSettings.FONT_NATIVE, 3, Color(0.12, 0.10, 0.09))
		draw_string(font, Vector2(-width * 0.5, -38), prompt, HORIZONTAL_ALIGNMENT_LEFT, -1,
			GameSettings.FONT_NATIVE, thread)



func _draw_fallback(thread: Color) -> void:
	var stone := Color(0.42, 0.40, 0.36)
	var groove := Color(0.24, 0.22, 0.20)
	if site == MistMystery.NET:
		draw_rect(Rect2(-22, -40, 3, 40), stone.darkened(0.2))
		draw_rect(Rect2(19, -40, 3, 40), stone.darkened(0.2))
		for i: int in 5:
			var x: float = -19.0 + i * 9.5
			draw_line(Vector2(x, -38), Vector2(x + 9.5, -16), Color(thread, 0.8), 1.0)
			draw_line(Vector2(x + 9.5, -38), Vector2(x, -16), Color(thread, 0.8), 1.0)
		draw_line(Vector2(-19, -38), Vector2(19, -38), thread, 1.0)
		draw_line(Vector2(-19, -16), Vector2(19, -16), thread, 1.0)
		draw_colored_polygon(PackedVector2Array([Vector2(-10, -8), Vector2(10, -8), Vector2(7, 0), Vector2(-7, 0)]), Color(0.55, 0.42, 0.30))
	else:
		draw_colored_polygon(PackedVector2Array([Vector2(-5, 0), Vector2(-4, -26), Vector2(0, -30), Vector2(4, -26), Vector2(5, 0)]), stone)
		draw_rect(Rect2(-5, -14, 10, 2), groove)
		if done:
			draw_line(Vector2(5, -13), Vector2(22, -10), thread, 1.0)
			draw_line(Vector2(-5, -13), Vector2(-14, -9), Color(thread, 0.6), 1.0)


func state() -> Dictionary:
	return {"p": position, "site": site, "ready": examinable, "done": done}
