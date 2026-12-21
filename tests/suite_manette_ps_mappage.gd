extends RefCounted
## Manette PS5 : mappage des ACTIONS (InputMap réel du projet) pour chaque bouton PlayStation, avec les événements que
## Godot/SDL émet pour une DualSense (Croix = JOY_BUTTON_A, Rond = B, Carré = X, Triangle = Y, Create = BACK, Options = START…).
## Preuve automatique SANS manette : elle vérifie le câblage des boutons, pas la sensation (une vraie DualSense reste non testée).

var t: Node

## Bouton PS5 (nom affiché) -> [indice SDL de Godot, actions de jeu attendues].
const PS5: Array = [
	["Croix", JOY_BUTTON_A, [&"jump"]],
	["Rond", JOY_BUTTON_B, [&"zone"]],  # 21/12 : Rond = zone, esquive sur R1
	["Carré", JOY_BUTTON_X, [&"attack"]],
	["Triangle", JOY_BUTTON_Y, [&"heavy"]],  # 21/12 : Triangle = lourde (T des combos)
	["R1", JOY_BUTTON_RIGHT_SHOULDER, [&"dodge"]],
	["L1", JOY_BUTTON_LEFT_SHOULDER, [&"interact"]],
	["L3", JOY_BUTTON_LEFT_STICK, [&"tech"]],
	["R3", JOY_BUTTON_RIGHT_STICK, [&"ultimate"]],
	["Create", JOY_BUTTON_BACK, [&"voie"]],  # V3.4b : compétence de voie (Faucheuse)
	["Options", JOY_BUTTON_START, [&"pause"]],
	["Flèche haut", JOY_BUTTON_DPAD_UP, [&"move_up"]],
	["Flèche bas", JOY_BUTTON_DPAD_DOWN, [&"move_down"]],
	["Flèche gauche", JOY_BUTTON_DPAD_LEFT, [&"move_left"]],
	["Flèche droite", JOY_BUTTON_DPAD_RIGHT, [&"move_right"]],
]
const GAME_ACTIONS: Array[StringName] = [&"move_left", &"move_right", &"move_up", &"move_down", &"jump", &"attack", &"zone",
	&"dodge", &"heavy", &"guard", &"tech", &"ultimate", &"voie", &"interact", &"swap_hero", &"pause"]


func run(runner: Node) -> void:
	t = runner
	var mode0: int = GameSettings.pad_style_mode
	var pad0: bool = InputHints.using_pad
	GameSettings.pad_style_mode = 2
	InputHints.using_pad = true
	for row: Array in PS5:
		var ev := InputEventJoypadButton.new()
		ev.button_index = row[1]
		ev.pressed = true
		var expected: Array[String] = []
		for e: StringName in row[2]:
			expected.append(String(e))
		expected.sort()
		var actual: Array[String] = []
		for a: StringName in GAME_ACTIONS:
			if InputMap.has_action(a) and InputMap.event_is_action(ev, a):
				actual.append(String(a))
		actual.sort()
		t.check(actual == expected, "Manette PS5 : %s -> actions %s (attendu %s)" % [row[0], actual, expected])
		t.check(InputRemap.pad_name(row[1]) == row[0], "Manette PS5 : le bouton %d s'affiche « %s » (nom PlayStation)" % [row[1], InputRemap.pad_name(row[1])])
	# Stick gauche : mêmes actions de déplacement que la croix directionnelle.
	for dir: Array in [[JOY_AXIS_LEFT_X, -1.0, &"move_left"], [JOY_AXIS_LEFT_X, 1.0, &"move_right"],
			[JOY_AXIS_LEFT_Y, -1.0, &"move_up"], [JOY_AXIS_LEFT_Y, 1.0, &"move_down"]]:
		var mv := InputEventJoypadMotion.new()
		mv.axis = dir[0]
		mv.axis_value = dir[1]
		t.check(InputMap.event_is_action(mv, dir[2]), "Manette PS5 : stick gauche %s -> %s" % [dir[1], dir[2]])
	# Aucun bouton PS5 n'ouvre deux actions de JEU différentes, et aucun bouton câblé n'a de nom de repli « Bouton N ».
	var seen: Dictionary = {}
	var unnamed: Array[int] = []
	for a: StringName in GAME_ACTIONS:
		for e: InputEvent in InputMap.action_get_events(a):
			if e is InputEventJoypadButton:
				var b: int = (e as InputEventJoypadButton).button_index
				seen[b] = (seen.get(b, []) as Array) + [a]
				if InputRemap.pad_name(b).begins_with("Bouton "):
					unnamed.append(b)
	var conflicts: Array = []
	for b: Variant in seen.keys():
		if (seen[b] as Array).size() > 1:
			conflicts.append("%s -> %s" % [InputRemap.pad_name(int(b)), seen[b]])
	t.check(conflicts.is_empty(), "Manette PS5 : aucun bouton ne déclenche deux actions de jeu (%s)" % [conflicts])
	t.check(unnamed.is_empty(), "Manette PS5 : tous les boutons câblés ont un nom PlayStation (sans nom : %s)" % [unnamed])
	# Les invites en jeu suivent le même câblage.
	t.check(InputHints.key(&"jump") == "Croix" and InputHints.key(&"attack") == "Carré" and InputHints.key(&"zone") == "Rond"
		and InputHints.key(&"heavy") == "Triangle" and InputHints.key(&"dodge") == "R1" and InputHints.key(&"interact") == "L1" and InputHints.key(&"pause") == "Options",
		"Manette PS5 : invites en jeu = câblage (saut %s, attaque %s, zone %s, esquive %s, interagir %s, pause %s)" % [InputHints.key(&"jump"),
		InputHints.key(&"attack"), InputHints.key(&"zone"), InputHints.key(&"dodge"), InputHints.key(&"interact"), InputHints.key(&"pause")])
	GameSettings.pad_style_mode = mode0
	InputHints.using_pad = pad0
