class_name MistVeil
extends Node2D
## Rendu de la brume des filets (MistDefs) : bandes pâles qui dérivent lentement devant le décor.
## Purement visuel (aucune collision, aucun effet de jeu) ; hôte et invité le posent chacun de leur côté.
## Superposition : dans la zone d'une empreinte qui affleure, la brume se déchire (bandes interrompues).
## Placeholder À DESSINER (texture de brume en couches) ; « effets réduits » : bandes fixes, sans dérive.

const COLOR := Color(0.80, 0.84, 0.86)
const BANDS: int = 7

var area: Rect2 = Rect2(0, 0, 960, 360)
## Empreinte du même secteur (facultative) : la brume s'y déchire pendant un affleurement.
var imprint: Imprint
var _clock: float = 0.0


func _init() -> void:
	z_index = 5


func _process(delta: float) -> void:
	_clock += delta
	queue_redraw()


func torn_zone() -> Rect2:
	if (imprint == null or not is_instance_valid(imprint)) and is_inside_tree():
		# Invité : l'empreinte est une entité réseau, retrouvée par son groupe.
		imprint = get_tree().get_first_node_in_group(&"imprints") as Imprint
	if imprint == null or not is_instance_valid(imprint) or imprint.layout.is_empty():
		return Rect2()
	if imprint.phase == Imprint.Phase.SURFACED or imprint.phase == Imprint.Phase.SINKING:
		return imprint.layout["zone"]
	return Rect2()


func _draw() -> void:
	var drift: bool = GameSettings.effects_mode == 0
	var torn := torn_zone()
	var h: float = area.size.y / float(BANDS)
	for i: int in BANDS:
		var y: float = area.position.y + h * (i + 0.5) + (sin(_clock * 0.4 + i * 1.3) * 6.0 if drift else 0.0)
		var alpha: float = 0.10 + 0.05 * float(i % 3)
		var seg: float = 120.0
		var x: float = area.position.x - seg + (fmod(_clock * (8.0 + i * 2.0), seg) if drift else 0.0)
		while x < area.end.x:
			var r := Rect2(x, y - 5.0, seg * 0.8, 10.0 + float(i % 2) * 6.0)
			if not torn.has_area() or not torn.intersects(r):
				draw_rect(r, Color(COLOR, alpha))
			x += seg
