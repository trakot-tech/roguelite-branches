extends Hud
## Variante opt-in solo, à monter AVANT _ready en conservant la référence hero.
## Le HUD stock reste le propriétaire des dialogues, actions, récompenses et résultats.

const PLACE_SECONDS := 3.0
const IVORY := Color("#f0dfc2")
const MUTED := Color("#7d8999")
const PLATE := Color("#141a25")
var _place_last := ""
var _place_time := 0.0
var _icons: Control
var _area_plate: Panel
var _bell_objective: Label
var bell_objective_alpha := 0.0
var _hp_trail := -1.0
var _last_hero: Hero

func _ready() -> void:
	super._ready()
	# Les invites de proximité restent actives ; le mémo complet reste à la demande.
	_help_confirm_movement()
	_area_plate = Panel.new()
	_area_plate.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var plate := StyleBoxFlat.new()
	plate.bg_color = Color("#171d28ee")
	plate.border_color = Color("#69614e")
	plate.border_width_bottom = 1
	_area_plate.add_theme_stylebox_override("panel", plate)
	add_child(_area_plate)
	_area_plate.z_index = -1
	_icons = Control.new()
	_icons.position = Vector2(8, 9)
	_icons.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_icons.draw.connect(_draw_icons)
	add_child(_icons)
	_bell_objective = _make_label(12)
	_bell_objective.text = "Sonner la cloche"
	_bell_objective.position = Vector2(188, 12)
	_bell_objective.size.x = 264
	_bell_objective.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_bell_objective.add_theme_color_override("font_color", IVORY)
	_bell_objective.hide()

func _process(delta: float) -> void:
	if _place_last != encounter_name:
		if not _place_last.is_empty() and _intro_help:
			_help_confirm_movement()
		_place_last = encounter_name
		_place_time = PLACE_SECONDS
	else:
		_place_time = maxf(0.0, _place_time - delta)
	if is_instance_valid(hero) and hero.health != null:
		var ratio := float(hero.health.hp) / maxf(1, hero.health.max_hp)
		if _last_hero != hero or _hp_trail < ratio:
			_hp_trail = ratio
		else:
			_hp_trail = move_toward(_hp_trail, ratio, delta * 0.6)
		_last_hero = hero
	super._process(delta)
	_bell_objective.visible = bell_objective_alpha > 0.0 and not dialogue_open
	_bell_objective.modulate.a = bell_objective_alpha

func _layout_right() -> float:
	_encounter.visible = _place_time > 0.0 and not _encounter.text.is_empty() and not dialogue_open and not _boss_label.visible
	_encounter.modulate.a = minf(1.0, _place_time * 2.5)
	_run.text = corruption_text
	_run.visible = not corruption_text.is_empty()
	_set_icon_text(_loadout, "")
	var bottom := super._layout_right()
	_area_plate.visible = _encounter.visible
	_area_plate.modulate.a = _encounter.modulate.a
	var size := _encounter.get_minimum_size()
	_area_plate.position = Vector2(_encounter.position.x + _encounter.size.x - size.x - 6, _encounter.position.y - 2)
	_area_plate.size = size + Vector2(10, 4)
	return bottom

func _update_team(right_bottom: float) -> float:
	if is_instance_valid(partner):
		_icons.hide()
		return super._update_team(right_bottom)
	var active := is_instance_valid(hero) and hero.data != null
	_coop.hide()
	_partner_hp.hide()
	_revive.hide()
	# _status.visible doit rester vrai pour conserver les invites contextuelles de _reward_text.
	_status.visible = active
	_status.text = ""
	_hero_hp.hide()
	_icons.visible = active and not dialogue_open
	if not active:
		return right_bottom
	_icons.queue_redraw()
	return maxf(right_bottom, 44.0)

func _draw_icons() -> void:
	if not is_instance_valid(hero):
		return
	var hp := clampf(float(hero.health.hp) / maxf(1, hero.health.max_hp), 0.0, 1.0)
	_icons.draw_rect(Rect2(0, 0, 103, 11), Color("#746955"))
	_icons.draw_rect(Rect2(1, 1, 101, 9), PLATE)
	_icons.draw_rect(Rect2(13, 3, 87, 5), Color("#373d47"))
	_icons.draw_rect(Rect2(13, 3, floorf(87.0 * _hp_trail), 5), Color("#c58b65"))
	_icons.draw_rect(Rect2(13, 3, floorf(87.0 * hp), 5), Color("#dcb58d") if hp <= 0.25 else Color("#81c5a6"))
	_icons.draw_line(Vector2(35, 3), Vector2(35, 7), PLATE)
	_icons.draw_line(Vector2(57, 3), Vector2(57, 7), PLATE)
	_icons.draw_line(Vector2(79, 3), Vector2(79, 7), PLATE)
	_icons.draw_colored_polygon(PackedVector2Array([Vector2(3,3), Vector2(5,2), Vector2(7,4),
		Vector2(9,2), Vector2(11,3), Vector2(11,5), Vector2(7,9), Vector2(3,5)]), IVORY)
	var cds: Array[Cooldown] = [hero.dodge_cd, hero.zone_cd, hero.ultimate_cd]
	var ratios: Array[float] = [
		1.0 - hero.dodge_cd.remaining / maxf(hero.data.dodge_cooldown, 0.001),
		1.0 - hero.zone_cd.remaining / maxf(hero.data.zone_cooldown, 0.001),
		hero.ultimate_charge / Hero.ULTIMATE_CHARGE_MAX]
	for i: int in cds.size():
		var origin := Vector2(i * 24, 15)
		var ink := IVORY if cds[i].is_ready() and ratios[i] >= 0.999 else MUTED
		_icons.draw_rect(Rect2(origin, Vector2(19, 17)), ink, false)
		_icons.draw_rect(Rect2(origin + Vector2.ONE, Vector2(17, 15)), PLATE)
		_icons.draw_rect(Rect2(origin + Vector2(2, 14), Vector2(15, 2)), MUTED.darkened(0.5))
		_icons.draw_rect(Rect2(origin + Vector2(2, 14), Vector2(floorf(15.0 * clampf(ratios[i], 0.0, 1.0)), 2)), ink)
		if i == 0:
			_icons.draw_polyline(PackedVector2Array([origin + Vector2(6, 3), origin + Vector2(11, 7), origin + Vector2(6, 11)]), ink, 2)
			_icons.draw_polyline(PackedVector2Array([origin + Vector2(10, 3), origin + Vector2(15, 7), origin + Vector2(10, 11)]), ink, 2)
		elif i == 1:
			_icons.draw_arc(origin + Vector2(9, 7), 5, 0, TAU, 12, ink, 1)
			_icons.draw_line(origin + Vector2(5, 7), origin + Vector2(13, 7), ink)
			_icons.draw_line(origin + Vector2(9, 3), origin + Vector2(9, 11), ink)
		else:
			_icons.draw_polyline(PackedVector2Array([origin + Vector2(10, 2), origin + Vector2(5, 8), origin + Vector2(9, 8), origin + Vector2(7, 12), origin + Vector2(14, 5), origin + Vector2(10, 5)]), ink, 1)

func _commands_help_text() -> String:
	return "%s esquive  ·  %s zone  ·  %s ultime\n" % [
		InputHints.key(&"dodge"), InputHints.key(&"zone"), InputHints.key(&"ultimate")
	] + super._commands_help_text()

func _reward_text(compact: bool = false) -> String:
	var stock := super._reward_text(compact)
	# Pas de texte de commandes ni de « départ » en plein milieu du village.
	# Les vraies invites de proximité, notamment les PNJ, restent actives.
	if encounter_name == "Refuge" and stock.ends_with("\nLe départ : sautez dans le puits"):
		return ""
	return stock
