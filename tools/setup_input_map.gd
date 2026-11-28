extends SceneTree
## Outil : (ré)écrit l'InputMap du prototype dans project.godot.
## Usage : godot --headless --path . -s res://tools/setup_input_map.gd
## Touches en keycode PHYSIQUE : WASD = ZQSD sur AZERTY. Mapping [P], à revoir après audit ergonomique.


func _init() -> void:
	var actions := {
		"move_left": [_key(KEY_A), _key(KEY_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0), _btn(JOY_BUTTON_DPAD_LEFT)],
		"move_right": [_key(KEY_D), _key(KEY_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0), _btn(JOY_BUTTON_DPAD_RIGHT)],
		"move_up": [_key(KEY_W), _key(KEY_UP), _axis(JOY_AXIS_LEFT_Y, -1.0), _btn(JOY_BUTTON_DPAD_UP)],
		"move_down": [_key(KEY_S), _key(KEY_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0), _btn(JOY_BUTTON_DPAD_DOWN)],
		"jump": [_key(KEY_SPACE), _btn(JOY_BUTTON_A)],
		"attack": [_key(KEY_J), _key(KEY_X), _btn(JOY_BUTTON_X)],
		"zone": [_key(KEY_K), _key(KEY_C), _btn(JOY_BUTTON_Y)],
		"dodge": [_key(KEY_L), _key(KEY_V), _key(KEY_SHIFT), _btn(JOY_BUTTON_B), _btn(JOY_BUTTON_RIGHT_SHOULDER)],
		"interact": [_key(KEY_E), _btn(JOY_BUTTON_LEFT_SHOULDER)],
		"swap_hero": [_key(KEY_TAB), _btn(JOY_BUTTON_BACK)],
		"toggle_fullscreen": [_key(KEY_F11)],
		"toggle_help": [_key(KEY_F1)],
		"encounter_1": [_key(KEY_1)],
		"encounter_2": [_key(KEY_2)],
		"encounter_3": [_key(KEY_3)],
		"encounter_next": [_key(KEY_4)],
		# Stabilisation J6 : pause (jamais un abandon) ; quitter pendant une expédition = abandon confirmé.
		"pause": [_key(KEY_ESCAPE), _btn(JOY_BUTTON_START)],
		# J7 : actions d'interface complètes au clavier ET à la manette (menus 100 % jouables à la manette).
		"ui_accept": [_key(KEY_ENTER), _key(KEY_KP_ENTER), _key(KEY_SPACE), _btn(JOY_BUTTON_A)],
		"ui_cancel": [_key(KEY_ESCAPE), _btn(JOY_BUTTON_B)],
		"ui_up": [_key(KEY_UP), _btn(JOY_BUTTON_DPAD_UP), _axis(JOY_AXIS_LEFT_Y, -1.0)],
		"ui_down": [_key(KEY_DOWN), _btn(JOY_BUTTON_DPAD_DOWN), _axis(JOY_AXIS_LEFT_Y, 1.0)],
		"ui_left": [_key(KEY_LEFT), _btn(JOY_BUTTON_DPAD_LEFT), _axis(JOY_AXIS_LEFT_X, -1.0)],
		"ui_right": [_key(KEY_RIGHT), _btn(JOY_BUTTON_DPAD_RIGHT), _axis(JOY_AXIS_LEFT_X, 1.0)],
	}
	for action_name: String in actions:
		ProjectSettings.set_setting("input/" + action_name, {"deadzone": 0.2, "events": actions[action_name]})
	var err := ProjectSettings.save()
	print("InputMap enregistrée, code=", err)
	quit(err)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.device = -1
	e.physical_keycode = code
	return e


func _btn(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = button
	return e


func _axis(axis: JoyAxis, value: float) -> InputEventJoypadMotion:
	var e := InputEventJoypadMotion.new()
	e.device = -1
	e.axis = axis
	e.axis_value = value
	return e
