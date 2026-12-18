class_name BiomeAmbience
extends Node2D
## Ambiance légère d'un lieu de biome (décision du joueur, 18/12/2026) : gouttes qui tombent des voûtes (Puits),
## spores qui flottent (Forêt engloutie), poussière portée par le vent (Crêtes).
## Purement décoratif et local : aucune collision, aucun état réseau, dessiné derrière les personnages.
## Rien de PixelFX ne convenait (les gouttes et bulles de la bibliothèque dessinent leur propre décor) :
## voir docs/vfx/CATALOGUE_VFX.md. « Secousses et flashs » : réduit puis coupé.

const KINDS: Dictionary = {&"biome_puits": &"gouttes", &"biome_foret": &"spores", &"biome_cretes": &"vent"}
const COUNTS: Dictionary = {&"gouttes": 9, &"spores": 22, &"vent": 14}

var kind: StringName = &""
var room := Rect2(0, 0, 640, 360)
var clock: float = 0.0
## Une particule : x, phase (0..1), vitesse (cycles/s), graine.
var _parts: Array[Vector4] = []


## Pose l'ambiance du biome sous `parent` ; null si le biome n'en a pas ou si les effets sont coupés.
static func mount(parent: Node, biome: StringName, area: Rect2, pattern_seed: int = 1) -> BiomeAmbience:
	if not KINDS.has(biome) or GameSettings.effects_scale() <= 0.0 or area.size.x <= 0.0 or area.size.y <= 0.0:
		return null
	var node := BiomeAmbience.new()
	node.name = "BiomeAmbience"
	node.setup(KINDS[biome], area, pattern_seed)
	parent.add_child(node)
	return node


func setup(what: StringName, area: Rect2, pattern_seed: int) -> void:
	kind = what
	room = area
	var rng := RandomNumberGenerator.new()
	rng.seed = pattern_seed
	var count: int = roundi(float(COUNTS.get(kind, 0)) * (1.0 if GameSettings.effects_scale() >= 1.0 else 0.5))
	_parts.clear()
	for i: int in count:
		_parts.append(Vector4(rng.randf_range(room.position.x + 8.0, room.end.x - 8.0), rng.randf(),
			rng.randf_range(0.35, 0.7) if kind == &"gouttes" else rng.randf_range(0.04, 0.09) if kind == &"spores" else rng.randf_range(0.25, 0.45),
			rng.randf_range(0.0, 1000.0)))


func _process(delta: float) -> void:
	clock += delta
	queue_redraw()


func _draw() -> void:
	match kind:
		&"gouttes":
			_draw_drops()
		&"spores":
			_draw_spores()
		&"vent":
			_draw_wind()


## Une goutte se forme sous la voûte, tombe 70 à 130 px en s'étirant, puis s'efface (jamais jusqu'au sol caché).
func _draw_drops() -> void:
	for p: Vector4 in _parts:
		var k: float = fposmod(p.y + clock * p.z, 1.0)
		var top: float = room.position.y + 6.0 + fposmod(p.w, 40.0)
		if k < 0.35:
			var grow: float = k / 0.35
			draw_rect(Rect2(p.x, top, 1.0, 1.0), Color(0.62, 0.78, 0.9, 0.25 + 0.4 * grow))
			continue
		var f: float = (k - 0.35) / 0.65
		var fall: float = (70.0 + fposmod(p.w * 7.0, 60.0)) * f * f
		var alpha: float = 0.65 * (1.0 - f)
		draw_rect(Rect2(p.x, top + fall, 1.0, 2.0 + 3.0 * f), Color(0.62, 0.8, 0.95, alpha))


## Spores pâles qui montent lentement en ondulant, plus visibles au milieu de leur course.
func _draw_spores() -> void:
	for p: Vector4 in _parts:
		var k: float = fposmod(p.y + clock * p.z, 1.0)
		var y: float = room.end.y - 10.0 - k * (room.size.y - 20.0)
		var x: float = p.x + sin(clock * 0.9 + p.w) * 6.0
		var alpha: float = 0.5 * sin(k * PI)
		var col := Color(0.78, 0.92, 0.6, alpha) if int(p.w) % 3 else Color(0.95, 0.9, 0.62, alpha)
		draw_rect(Rect2(roundf(x), roundf(y), 1.0, 1.0), col)


## Traînées de poussière poussées par le vent, de gauche à droite, à hauteur variable.
func _draw_wind() -> void:
	for p: Vector4 in _parts:
		var k: float = fposmod(p.y + clock * p.z, 1.0)
		var x: float = room.position.x - 20.0 + k * (room.size.x + 40.0)
		var y: float = room.position.y + 20.0 + fposmod(p.w * 3.0, room.size.y - 60.0) + sin(clock * 2.0 + p.w) * 2.0
		var length: float = 3.0 + fposmod(p.w, 5.0)
		draw_rect(Rect2(roundf(x), roundf(y), length, 1.0), Color(0.9, 0.86, 0.78, 0.28 * sin(k * PI)))
