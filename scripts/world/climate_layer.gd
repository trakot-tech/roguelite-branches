class_name ClimateLayer
extends Node2D
## P04 · G07 (essai, interrupteur TestArena.p04_climate, coupé par défaut) : météo de décor d'une région.
## Purement visuel : aucune collision, aucun effet de jeu, rien d'envoyé sur le réseau (hôte et invité la
## posent chacun de leur côté, avec la même graine). Une seule condition par visite, stable pendant la visite.
## Données : production02/donnees/environnement.json (dossier P04), conditions non expérimentales seulement
## (la pulsation d'Organica reste de côté). Plafonds du dossier : 48 particules, opacité 0,12 au plus.
## Effets réduits : 40 % des particules, immobiles. Effets désactivés : rien n'est dessiné.

const MAX_PARTICLES: int = 48
const MAX_ALPHA: float = 0.12
const COLOR := Color(0.86, 0.88, 0.90)
## Région -> conditions possibles : [id, genre de dessin].
const CONDITIONS: Dictionary = {
	&"biome_puits": [[&"rb2_env_01", &"gouttes"], [&"rb2_env_02", &"brume"], [&"rb2_env_03", &"traces"]],
	&"biome_cretes": [[&"rb2_env_04", &"vent"], [&"rb2_env_05", &"brume"], [&"rb2_env_06", &"lumiere"]],
	&"biome_foret": [[&"rb2_env_07", &"gouttes"], [&"rb2_env_08", &"spores"], [&"rb2_env_09", &"traces"]],
	&"boss_final": [[&"rb2_env_10", &"brume"]],
	&"refuge": [[&"rb2_env_11", &"lumiere"]],
}

var area: Rect2 = Rect2(0, 0, 640, 360)
var condition: StringName = &""
var kind: StringName = &""
## Vent : sens fixe pendant toute la visite (-1 ou 1).
var wind: int = 1
var _points: Array[Vector2] = []
var _clock: float = 0.0
var _moving: bool = true


func _init() -> void:
	z_index = -3


## Choisit la condition de la visite (même graine = même météo, chez l'hôte comme chez l'invité).
## Renvoie false si la région n'a pas de météo : le calque ne doit alors pas être posé.
func setup(region: StringName, seed_value: int, rect: Rect2) -> bool:
	var options: Array = CONDITIONS.get(region, [])
	if options.is_empty():
		return false
	area = rect
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([region, seed_value])
	var pick: Array = options[rng.randi_range(0, options.size() - 1)]
	condition = pick[0]
	kind = pick[1]
	wind = 1 if rng.randi_range(0, 1) == 1 else -1
	var strength: float = GameSettings.effects_scale()
	_moving = GameSettings.effects_mode == 0
	_points.clear()
	for i: int in particle_budget(strength):
		_points.append(Vector2(rng.randf_range(area.position.x, area.end.x), rng.randf_range(area.position.y, area.end.y)))
	return true


## Nombre de particules pour ce niveau d'effets : 48 en normal, 19 en réduit, 0 désactivé.
static func particle_budget(scale: float) -> int:
	return clampi(int(floor(MAX_PARTICLES * scale)), 0, MAX_PARTICLES)


func particle_count() -> int:
	return _points.size()


func _process(delta: float) -> void:
	if not _moving or _points.is_empty():
		return
	_clock += delta
	queue_redraw()


func _draw() -> void:
	if GameSettings.effects_mode == 2:
		return
	var col := Color(COLOR, MAX_ALPHA)
	match kind:
		&"brume":
			draw_rect(Rect2(area.position.x, area.end.y - 48.0, area.size.x, 48.0), Color(COLOR, MAX_ALPHA * 0.6))
		&"lumiere":
			draw_rect(Rect2(area.get_center() - Vector2(60, 40), Vector2(120, 80)), Color(1.0, 0.92, 0.75, MAX_ALPHA * 0.5))
	for p: Vector2 in _points:
		var at: Vector2 = _moved(p)
		match kind:
			&"gouttes":
				draw_line(at, at + Vector2(0, 4), col, 1.0)
			&"vent":
				draw_line(at, at + Vector2(6 * wind, 1), col, 1.0)
			&"spores":
				draw_rect(Rect2(at, Vector2(1, 1)), col)
			&"traces":
				draw_line(at, at + Vector2(0, 2), col, 1.0)


## Position animée d'une particule (aucun mouvement en effets réduits), toujours dans la zone.
func _moved(p: Vector2) -> Vector2:
	if not _moving:
		return p
	var v: Vector2 = Vector2.ZERO
	match kind:
		&"gouttes":
			v = Vector2(0, 90)
		&"vent":
			v = Vector2(40 * wind, 4)
		&"spores":
			v = Vector2(3, -2)
	var moved: Vector2 = p + v * _clock - area.position
	return area.position + Vector2(fposmod(moved.x, area.size.x), fposmod(moved.y, area.size.y))
