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
	queue_redraw()


func rank() -> int:
	return maxi(OrganicaHostility.rank(level), 0)


func _draw() -> void:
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
