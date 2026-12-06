class_name SectorGate
extends Node2D
## Sortie physique d'un secteur. Le passage se fait en S'Y TENANT (pas de menu de destination).
## Règle de groupe [P] : tous les héros présents doivent être debout et dans la sortie pendant
## HOLD_TIME ; l'hôte arbitre. Une sortie « requires_clear » reste fermée tant que la rencontre
## n'est pas gagnée (retour provisoire du repaire).

const HOLD_TIME: float = 0.6
const OPEN_COLOR := Color(0.55, 0.85, 0.75)
const CLOSED_COLOR := Color(0.4, 0.4, 0.45)

var data: Dictionary
var is_open: bool = true
## Progression du passage (0..1) : remplie quand toute l'équipe est dans la sortie.
var hold: float = 0.0
var _sheet: Texture2D  # référence gardée (sinon texture libérée = blanc)


func setup(p_data: Dictionary) -> void:
	data = p_data
	is_open = not bool(data["requires_clear"])


func id() -> StringName:
	return data["id"]


func rect() -> Rect2:
	return data["rect"]


## Le héros a-t-il les pieds dans la sortie ?
func contains(h: Hero) -> bool:
	var r: Rect2 = rect().grow_individual(2.0, 0.0, 2.0, 2.0)
	return r.has_point(h.global_position + Vector2(0, -2))


## Confirmation du même seuil par les deux places de l’essai coop.
func contains_standing_pair(host: Hero, guest: Hero) -> bool:
	return is_instance_valid(host) and is_instance_valid(guest) \
		and not host.is_dead() and not guest.is_dead() and contains(host) and contains(guest)


func _ready() -> void:
	z_index = -1
	if id() == &"to_lair":
		add_child(DecorDresser.build_vanne_marker(rect()))
	queue_redraw()


func _draw() -> void:
	var r: Rect2 = rect()
	var col: Color = OPEN_COLOR if is_open else CLOSED_COLOR
	_sheet = SectorDecor.prop("sector_gate")
	if _sheet != null:
		# Neuf-patch (marges fixes de 6 px) : cadre fermé / ouvert ; libellé et jauge restent dessinés par le jeu.
		var sb := StyleBoxTexture.new()
		sb.texture = _sheet
		sb.region_rect = Rect2(24 if is_open else 0, 0, 24, 24)
		sb.set_texture_margin_all(6)
		draw_style_box(sb, Rect2(r.position - Vector2(3, 4), r.size + Vector2(6, 4)))
	else:
		draw_rect(r, Color(col, 0.12 if is_open else 0.25))
		draw_rect(Rect2(r.position.x - 3, r.position.y - 3, 3, r.size.y + 3), col)
		draw_rect(Rect2(r.end.x, r.position.y - 3, 3, r.size.y + 3), col)
		draw_rect(Rect2(r.position.x - 3, r.position.y - 4, r.size.x + 6, 3), col)
	var label: String = data["label"] if is_open else String(data.get("closed_label", "fermé"))
	if not label.is_empty():
		var font: Font = GameSettings.TITLE_FONT
		var font_size: int = GameSettings.FONT_NATIVE
		var w: float = font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
		var pos := Vector2(roundf(r.get_center().x - w / 2.0), roundf(r.position.y - 8.0))
		draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color.BLACK)
		draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
	if hold > 0.0:
		draw_rect(Rect2(r.position.x, r.end.y + 2.0, r.size.x * clampf(hold, 0.0, 1.0), 3.0), OPEN_COLOR)
