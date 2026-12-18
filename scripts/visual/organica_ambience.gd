class_name OrganicaAmbience
extends Node2D
## Habillage provisoire d'une salle d'Organica selon l'hostilité (cahier, palette V).
## Dormance : chair désaturée, battement lent. Irritation : artères lumineuses.
## Agression : rouge et os qui percent. Agonie : nécrose violette.
## Purement décoratif : aucune collision, rien ne change le jeu.

const FLESH := [Color("#30151e"), Color("#652532"), Color("#a13c49"), Color("#d26b70")]
const BONE := [Color("#504538"), Color("#89775d"), Color("#c4b398"), Color("#e6d9bd")]
const NERVE := [Color("#25203f"), Color("#59428a"), Color("#9272d1"), Color("#c3b5f5")]
const SHADOW := [Color("#0d0b12"), Color("#1d1622"), Color("#352331"), Color("#513344")]

var level: StringName = OrganicaHostility.DORMANCE
var room := Rect2(0, 0, 384, 320)
var clock: float = 0.0
var _veins: Array[PackedVector2Array] = []
var _spikes: Array[Vector2] = []
var _blotches: Array[Vector3] = []


func setup(area: Rect2, hostility: StringName, pattern_seed: int = 1) -> void:
	room = area
	level = hostility
	var rng := RandomNumberGenerator.new()
	rng.seed = pattern_seed
	_veins.clear()
	for _index: int in range(7):
		var line := PackedVector2Array()
		var point := Vector2(rng.randf_range(room.position.x, room.end.x), room.position.y + 8.0)
		while point.y < room.end.y - 8.0:
			line.append(point)
			point += Vector2(rng.randf_range(-18.0, 18.0), rng.randf_range(14.0, 30.0))
			point.x = clampf(point.x, room.position.x + 4.0, room.end.x - 4.0)
		_veins.append(line)
	_spikes.clear()
	for _index: int in range(9):
		_spikes.append(Vector2(rng.randf_range(room.position.x + 12.0, room.end.x - 12.0),
			room.position.y + rng.randf_range(0.0, 1.0) * room.size.y * 0.25))
	_blotches.clear()
	for _index: int in range(6):
		_blotches.append(Vector3(rng.randf_range(room.position.x, room.end.x),
			rng.randf_range(room.position.y, room.end.y), rng.randf_range(10.0, 26.0)))
	z_index = -5
	queue_redraw()


func _process(delta: float) -> void:
	clock += delta
	if _screen_camera != null:
		if not is_instance_valid(_screen_camera):
			return
		var frame := _screen_camera.get_screen_center_position().round()
		global_position = frame
		scale = Vector2.ONE / _screen_camera.zoom
		var wrapped := Vector2(roundf(frame.x * 0.15), roundf(frame.x * 0.45))
		var tick := floori(clock * 10.0)
		if _art_shift == wrapped and _art_tick == tick:
			return
		_art_shift = wrapped
		_art_tick = tick
	queue_redraw()


func rank() -> int:
	return maxi(OrganicaHostility.rank(level), 0)


func _draw() -> void:
	if _far_art != null:
		_draw_art()
		return
	var step: int = rank()
	var speed: float = [0.6, 1.0, 1.6, 2.4][step]
	var beat: float = 0.5 + 0.5 * sin(clock * TAU * speed)
	var effects: float = GameSettings.effects_scale()
	# Fond de chair : terne en Dormance, plus chaud ensuite, violacé en Agonie.
	var base: Color = SHADOW[1].lerp(FLESH[0], 0.35 + 0.15 * step)
	if step == 3:
		base = base.lerp(NERVE[0], 0.45)
	draw_rect(room, base)
	# Artères : sombres et fines au repos, lumineuses et épaisses quand la région s'irrite.
	var artery: Color = [FLESH[1].darkened(0.3), FLESH[2], FLESH[3], NERVE[2]][step]
	var glow: float = [0.0, 0.35, 0.55, 0.7][step] * beat * effects
	var width: float = [1.0, 2.0, 3.0, 3.0][step]
	if step == 3:
		width = agony_width(clock, 0, effects)
	for line: PackedVector2Array in _veins:
		if line.size() < 2:
			continue
		if glow > 0.0:
			draw_polyline(line, Color(artery, glow * 0.5), width + 4.0)
		draw_polyline(line, artery, width)
	# Os qui percent le plafond à partir de l'Agression.
	if step >= 2:
		for spike: Vector2 in _spikes:
			var tip := spike + Vector2(0, 18.0 + 6.0 * step)
			draw_colored_polygon(PackedVector2Array([spike + Vector2(-6, 0), spike + Vector2(6, 0), tip]), BONE[2])
			draw_line(spike + Vector2(-2, 0), tip, BONE[3], 1.0)
	# Nécrose violette en Agonie.
	if step == 3:
		for blotch: Vector3 in _blotches:
			var center := Vector2(blotch.x, blotch.y)
			draw_circle(center, blotch.z, Color(NERVE[1], 0.55))
			draw_circle(center, blotch.z * 0.5, Color(SHADOW[0], 0.6))


## Habillage peint du jeu : un seul panorama par caméra, jamais un Sprite par cellule.
## Les aplats historiques ci-dessus restent utilisables par les scènes de référence.
const ORGANICA_PLACE: StringName = &"organica"
const ART_VIEW := Vector2(640.0, 360.0)
const ART_FAR_MOD: Array[Color] = [
	Color("#dfd9e8"), Color("#f1dce4"), Color("#f8c7d7"), Color("#dcc2f6")]
const ART_MID_MOD: Array[Color] = [
	Color("#ddd0de"), Color("#f1d5e0"), Color("#f8c5d0"), Color("#d5b5f6")]
const ART_ARTERY: Array[Color] = [
	Color("#402638"), Color("#714252"), Color("#85505e"), Color("#785577")]
const ART_BONE := Color("#856c78")
const ART_BONE_SHADE := Color("#584354")
# Nervures discrètes du haut du champ : aucune forme ne prétend être un appui.
const ART_VEINS: Array = [
	[Vector2(12, 12), Vector2(55, 17), Vector2(80, 31), Vector2(125, 35), Vector2(155, 57), Vector2(199, 61)],
	[Vector2(80, 31), Vector2(85, 49), Vector2(108, 57), Vector2(119, 72)],
	[Vector2(245, 2), Vector2(277, 14), Vector2(306, 13), Vector2(335, 30), Vector2(365, 34), Vector2(387, 52)],
	[Vector2(336, 30), Vector2(341, 50), Vector2(359, 66), Vector2(381, 71)],
	[Vector2(464, 7), Vector2(490, 23), Vector2(520, 27), Vector2(561, 51), Vector2(609, 52), Vector2(638, 67)],
	[Vector2(521, 27), Vector2(525, 49), Vector2(533, 58), Vector2(552, 68)]
]
const ART_RIBS: Array[Vector2] = [Vector2(61, 8), Vector2(185, 13), Vector2(320, 3), Vector2(446, 11), Vector2(560, 7)]
var _screen_camera: Camera2D
var _far_art: Texture2D
var _mid_art: Texture2D
var _art_tick := -1
var _bowel_pilot := false
var _art_shift := Vector2.ZERO


static func mount_art(where: Node, camera: Camera2D) -> OrganicaAmbience:
	var far := SectorDecor.texture(ORGANICA_PLACE, "far")
	var mid := SectorDecor.texture(ORGANICA_PLACE, "mid")
	var blood_far := SectorDecor.texture(ORGANICA_PLACE, "bowel_far")
	var blood_mid := SectorDecor.texture(ORGANICA_PLACE, "bowel_mid")
	var bowel := blood_far != null and blood_mid != null and blood_far.get_size() == ART_VIEW and blood_mid.get_size() == ART_VIEW
	if bowel:
		far = blood_far
		mid = blood_mid
	if far == null or mid == null or far.get_size() != ART_VIEW or mid.get_size() != ART_VIEW:
		return null
	var visual := OrganicaAmbience.new()
	visual.name = "OrganicaHabillage"
	visual._far_art = far
	visual._bowel_pilot = bowel
	visual._mid_art = mid
	visual._screen_camera = camera
	visual.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
	visual.z_index = -19 # devant les vieux aplats/couches de cave, derrière tous les appuis
	visual.process_priority = 10
	where.add_child(visual)
	return visual


func show_rank(value: Variant) -> void:
	if not value is int or value < 0 or value >= OrganicaHostility.LEVELS.size():
		return
	var next: StringName = OrganicaHostility.LEVELS[value]
	if next != level:
		level = next
		queue_redraw()


static func pulse_width(step: int, elapsed: float, effects: float) -> float:
	var period: float = [3.7, 3.0, 2.5, 2.1][step]
	return float([1, 2, 3, 5][step]) + (0.5 - 0.5 * cos(elapsed * TAU / period)) * effects


func _draw_art() -> void:
	var step := rank()
	var left_far := -fposmod(_art_shift.x, ART_VIEW.x) - ART_VIEW.x * 0.5
	var left_mid := -fposmod(_art_shift.y, ART_VIEW.x) - ART_VIEW.x * 0.5
	for i: int in 2:
		var x := float(i) * ART_VIEW.x
		draw_texture(_far_art, Vector2(left_far + x, -ART_VIEW.y * 0.5), ART_FAR_MOD[step])
	for i: int in 2:
		var x := float(i) * ART_VIEW.x
		var anchor := Vector2(left_mid + x, -ART_VIEW.y * 0.5)
		draw_texture(_mid_art, anchor, ART_MID_MOD[step])
		# La voûte solide occulte les 70 premiers px en gros plan dans certaines
		# salles. Décaler les signes dans le tiers supérieur dégagé, sous le HUD.
		var cue_y := lerpf(108.0, 76.0, clampf(_screen_camera.zoom.y - 1.0, 0.0, 1.0))
		_draw_somatic_signs(anchor + Vector2(0, cue_y), step)


func _draw_somatic_signs(anchor: Vector2, step: int) -> void:
	var width := pulse_width(step, float(_art_tick) / 10.0, GameSettings.effects_scale())
	# Veinure large, et non simple changement de couleur. Aucun flash : le calibre pulse lentement.
	for i: int in ART_VEINS.size():
		if step == 0 and i % 2 == 1:
			continue # Les bifurcations de l’Irritation se lisent sans couleur ni animation.
		var route: Array = ART_VEINS[i]
		var points := PackedVector2Array()
		for p: Vector2 in route:
			points.append(anchor + p)
		var route_width := width
		var art_color := ART_ARTERY[step]
		if step == 3:
			route_width = agony_width(float(_art_tick) * 0.1, i, GameSettings.effects_scale())
		elif _bowel_pilot:
			var t := float(_art_tick) * 0.1
			var fx := GameSettings.effects_scale()
			route_width = bowel_width(step, t, i, fx)
			art_color = art_color.lerp(Color("#80424c"), 0.22 * fx *
				(0.5 - 0.5 * cos(t * 0.8 - float(i) * 0.63)))
		# La silhouette (pas la luminosité) porte la pulsation en Agonie.
		draw_polyline(points, Color("#301b2c"), route_width + 2.0)
		draw_polyline(points, art_color, route_width)
	if step < 2:
		return
	# Os mats, dans la voûte peinte uniquement (pas de collision ni zone d’attaque).
	for i: int in (ART_RIBS.size() if step == 3 else 3):
		var rib := anchor + ART_RIBS[i]
		var depth := 15.0 + float(posmod(i * 5, 9)) + (8.0 if step == 3 else 0.0)
		var points := PackedVector2Array([rib + Vector2(-7, 0), rib + Vector2(7, 0),
			rib + Vector2(4, depth - 7), rib + Vector2(-3, depth), rib + Vector2(-5, depth - 5)])
		draw_colored_polygon(points, ART_BONE_SHADE)
		draw_line(rib + Vector2(2, 1), rib + Vector2(-1, depth - 3), ART_BONE, 2.0)


## Battement double, puis repos. Une seconde onde lente et de petites pulsations
## déphasées changent la veine, jamais le terrain ou le télégraphe.
static func bowel_width(step: int, elapsed: float, branch: int, effects: float) -> float:
	var period := 3.8 - 0.37 * float(step)
	var t := fposmod(elapsed - float(branch) * 0.070, period)
	var first := exp(-pow((t - 0.28) / 0.13, 2.0))
	var second := 0.63 * exp(-pow((t - 0.66) / 0.18, 2.0))
	var travelling := 0.5 - 0.5 * cos(elapsed * 1.15 - float(branch) * 0.72)
	var local := 0.5 - 0.5 * cos(elapsed * (1.45 + float(branch) * 0.08) - float(branch) * 2.3)
	return float([1, 2, 3, 5][step]) + effects * (first + second + 0.60 * travelling + 0.28 * local)


## Agonie : deux poussées larges à l’œil, une pente douce, puis un vrai repos.
## Le rang reste identifiable par le calibre statique et les os si FX = 0.
static func agony_width(elapsed: float, branch: int, effects: float) -> float:
	var t := fposmod(elapsed - float(branch) * 0.077, 2.45)
	var first := _soft_beat(t, 0.39, 0.36)
	var second := _soft_beat(t, 1.05, 0.34)
	return 5.5 + clampf(effects, 0.0, 1.0) * (4.0 * first + 2.7 * second)


static func _soft_beat(t: float, peak: float, radius: float) -> float:
	var x := 1.0 - clampf(absf(t - peak) / radius, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)
