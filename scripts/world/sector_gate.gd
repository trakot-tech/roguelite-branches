class_name SectorGate
extends Node2D
## Sortie physique d’un secteur. L’hôte arbitre le maintien selon le biome.

const HOLD_TIME: float = 0.6
const OPEN_COLOR := Color(0.55, 0.85, 0.75)
const CLOSED_COLOR := Color(0.4, 0.4, 0.45)

# Opt-in local natif. Aucun changement de logique des seuils ni de protocole.
static var _dirty_redraw := not OS.has_feature("web") and OS.get_cmdline_user_args().has("--gate-visual-dirty")
static var _measure_visual := OS.get_cmdline_user_args().has("--bench-gate-visual")
static var bench_draws: int = 0
static var bench_styles: int = 0
static var bench_label_widths: int = 0
static var _shared_styles: Array[StyleBoxTexture] = []

var data: Dictionary
var is_open: bool = true:
	set(value):
		var changed := is_open != value
		is_open = value
		if _dirty_redraw and changed:
			_redraw_changed_visual()
var _action_seconds: Dictionary = {}
## Progression du passage (0..1).
var hold: float = 0.0:
	set(value):
		var changed := hold != value
		hold = value
		if value <= 0.0:
			_action_seconds.clear()
		if _dirty_redraw and changed:
			_redraw_changed_visual()
var _sheet: Texture2D  # référence gardée (sinon texture libérée = blanc)
var _label_widths: Dictionary = {}


static func visual_dirty_enabled() -> bool:
	return _dirty_redraw


## Les anciennes demandes explicites restent actives hors de l’essai.
func request_visual_redraw() -> void:
	if not _dirty_redraw:
		queue_redraw()


func _redraw_changed_visual() -> void:
	if is_inside_tree() and is_visible_in_tree():
		queue_redraw()


func _on_visual_visibility_changed() -> void:
	# La porte a pu changer d’état ou de maintien pendant qu’elle était cachée.
	_redraw_changed_visual()


static func _make_style(sheet: Texture2D, open: bool) -> StyleBoxTexture:
	if _measure_visual:
		bench_styles += 1
	var style := StyleBoxTexture.new()
	style.texture = sheet
	style.region_rect = Rect2(24 if open else 0, 0, 24, 24)
	style.set_texture_margin_all(6)
	return style


static func _cached_style(open: bool) -> StyleBoxTexture:
	if _shared_styles.is_empty():
		var sheet := SectorDecor.prop("sector_gate")
		if sheet == null:
			return null
		_shared_styles = [_make_style(sheet, false), _make_style(sheet, true)]
	return _shared_styles[1 if open else 0]


func _label_width(font: Font, label: String, font_size: int) -> float:
	if _dirty_redraw and _label_widths.has(label):
		return _label_widths[label]
	if _measure_visual:
		bench_label_widths += 1
	var width := font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size).x
	if _dirty_redraw:
		_label_widths[label] = width
	return width


func setup(p_data: Dictionary) -> void:
	data = p_data
	is_open = not bool(data["requires_clear"])
	if _dirty_redraw:
		_label_widths.clear()
		_redraw_changed_visual()


func id() -> StringName:
	return data["id"]


func rect() -> Rect2:
	return data["rect"]


## Le héros a-t-il les pieds dans la sortie ?
func contains(h: Hero) -> bool:
	var r: Rect2 = rect().grow_individual(2.0, 0.0, 2.0, 2.0)
	return r.has_point(h.global_position + Vector2(0, -2))


## Chaque place cumule son propre maintien continu.
func step_action_hold(holding: Array[Hero], delta: float) -> int:
	var next := {}
	var longest := 0.0
	var confirmed := 0
	for h: Hero in holding:
		var slot := h.player_slot
		var elapsed := float(_action_seconds.get(slot, 0.0)) + delta
		next[slot] = elapsed
		longest = maxf(longest, elapsed)
		if confirmed == 0 and elapsed >= HOLD_TIME - 0.000001:
			confirmed = slot
	_action_seconds = next
	hold = 1.0 if confirmed != 0 else longest / HOLD_TIME
	request_visual_redraw()
	return confirmed


## Confirmation du même seuil par les deux places de l’essai coop.
func contains_standing_pair(host: Hero, guest: Hero) -> bool:
	return is_instance_valid(host) and is_instance_valid(guest) \
		and not host.is_dead() and not guest.is_dead() and contains(host) and contains(guest)


func _ready() -> void:
	z_index = -1
	var role: StringName = data.get("block_portal", &"")
	var kind: String = {&"valve":"bowel_valve", &"shortcut":"bowel_shortcut", &"exit":"bowel_exit"}.get(role, "")
	if not kind.is_empty():
		var tex := SectorDecor.texture(&"organica", kind)
		var fits := tex != null and (tex.get_size() == Vector2(48,64) or
			(role == &"valve" and tex.get_size() == Vector2(48,60)))
		if fits:
			var cartilage := Sprite2D.new()
			cartilage.name = "ValveBowelArt" if role == &"valve" else "PortalBowelArt"
			cartilage.texture = tex
			var r := rect()
			cartilage.position = Vector2(r.get_center().x, r.end.y + (1.0 if tex.get_height() == 64 else 0.0) - tex.get_height() * 0.5)
			cartilage.flip_h = data.get("block_art_mirror", false) == true
			cartilage.z_index = -10
			cartilage.texture_filter = CanvasItem.TEXTURE_FILTER_NEAREST
			add_child(cartilage)
	if id() == &"to_lair":
		add_child(DecorDresser.build_vanne_marker(rect()))
	if _dirty_redraw:
		visibility_changed.connect(_on_visual_visibility_changed)
	queue_redraw()


func _draw() -> void:
	if _measure_visual:
		bench_draws += 1
	var r: Rect2 = rect()
	var col: Color = OPEN_COLOR if is_open else CLOSED_COLOR
	var sb: StyleBoxTexture
	if _dirty_redraw:
		sb = _cached_style(is_open)
	else:
		_sheet = SectorDecor.prop("sector_gate")
		if _sheet != null:
			sb = _make_style(_sheet, is_open)
	if data.get("painted", false) == true:
		pass  # porte dessinée par le décor (Refuge) : pas de cadre par-dessus, seul le libellé reste
	elif sb != null:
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
		if has_node("ValveBowelArt"):
			label = "Valve" if is_open else "Valve · interdit"
			font_size = 17 if GameSettings.text_scale() > 1.0 else 9
		var w: float = _label_width(font, label, font_size)
		var pos := Vector2(roundf(r.get_center().x - w / 2.0), roundf(r.position.y - 8.0))
		if data.get("painted", false) == true:
			pos.x = maxf(pos.x, r.position.x + 2.0)  # sortie au bord de l'écran (Refuge) : libellé entier à l'écran
		draw_string_outline(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, 3, Color.BLACK)
		draw_string(font, pos, label, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size, col)
	if hold > 0.0:
		draw_rect(Rect2(r.position.x, r.end.y + 2.0, r.size.x * clampf(hold, 0.0, 1.0), 3.0), OPEN_COLOR)
