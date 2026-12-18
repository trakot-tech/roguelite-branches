extends RefCounted
## V4, lot 1 : commandes et priorités du combat avant la refonte.

const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FAUCHEUSE: HeroData = preload("res://data/heroes/faucheuse.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const PAD_ACTIONS: Array[StringName] = [
	&"jump", &"attack", &"heavy", &"guard", &"dodge", &"tech", &"zone", &"ultimate", &"voie", &"interact",
]

var runner: Node


func run(t: Node) -> void:
	runner = t
	await _check_held_light()
	await _check_heavy()
	await _check_ultimate()
	await _check_interact()
	_check_bindings()


func _check_held_light() -> void:
	var world: Node2D = runner._make_world()
	var mage: Hero = runner._spawn_hero(world, MAGE)
	var dummy: TrainingDummy = runner._spawn_dummy(world, 190.0)
	await runner._frames(5)
	mage.intent.attack_pressed = true
	mage.intent.attack_held = true
	await runner._frames(40)
	runner.check(not mage.intent.attack_pressed and dummy.total_damage >= 2 * MageKit.PROJ_DAMAGE,
		"Commandes : un seul appui léger maintenu produit plusieurs impacts du Mage")
	mage.intent.attack_held = false
	await runner._frames(70)  # laisse finir le tampon et les tirs déjà partis
	var damage: int = dummy.total_damage
	await runner._frames(30)
	runner.check(dummy.total_damage == damage and mage.primary_cd.is_ready(),
		"Commandes : après relâchement, les tirs légers cessent et leur recharge expire")
	await runner._cleanup(world)


func _check_heavy() -> void:
	for release_after: int in [2, 45, 0]:
		var label: String = "maintien jusqu'au tir automatique" if release_after == 0 else "relâchement après %d images" % release_after
		var world: Node2D = runner._make_world()
		var mage: Hero = runner._spawn_hero(world, MAGE)
		var dummy: TrainingDummy = runner._spawn_dummy(world, 190.0)
		await runner._frames(5)
		mage.intent.heavy_pressed = true
		mage.intent.heavy_held = true
		await runner._frames(release_after if release_after > 0 else 45)
		runner.check(mage.act == Hero.Act.CHARGE and dummy.total_damage == 0,
			"Commandes : le lourd reste en préparation (%s)" % label)
		if release_after > 0:
			mage.intent.heavy_held = false
		await runner._frames(120)
		var expected: int = 0 if release_after == 2 else MageKit.CHARGED_DAMAGE
		runner.check(dummy.total_damage == expected and mage.act == Hero.Act.NONE,
			"Commandes : relâchement bref annulé ou unique tir chargé, %d dégâts (%s)" % [expected, label])
		await runner._cleanup(world)

	var cancel_world: Node2D = runner._make_world()
	var caster: Hero = runner._spawn_hero(cancel_world, MAGE)
	var target: TrainingDummy = runner._spawn_dummy(cancel_world, 190.0)
	await runner._frames(5)
	caster.intent.heavy_pressed = true
	caster.intent.heavy_held = true
	await runner._frames(12)
	runner.check(caster.act == Hero.Act.CHARGE, "Commandes : charge effective avant l'esquive")
	caster.intent.heavy_held = false
	caster.intent.move = -1.0
	caster.intent.dodge_pressed = true
	await runner._frames(2)
	runner.check(caster.is_dodging() and caster.act == Hero.Act.NONE,
		"Commandes : l'esquive passe avant le tir lourd au relâchement")
	caster.intent.move = 0.0
	await runner._frames(60)
	runner.check(target.total_damage == 0 and caster.state == Hero.State.NORMAL,
		"Commandes : la charge annulée ne touche pas et le Mage récupère le contrôle")
	await runner._cleanup(cancel_world)


func _check_ultimate() -> void:
	var world: Node2D = runner._make_world()
	var mage: Hero = runner._spawn_hero(world, MAGE)
	var dummy: TrainingDummy = runner._spawn_dummy(world, 100.0 + MageKit.MUZZLE.x + MageKit.STAR_REACH)
	var gestures: Array[StringName] = []
	mage.gesture.connect(func(id: StringName) -> void: gestures.append(id))
	await runner._frames(5)
	mage.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	mage.ultimate_cd.start(0.25)
	mage.intent.ultimate_pressed = true
	await runner._frames(2)
	runner.check(not mage.ultimate_cd.is_ready() and not gestures.has(&"ultimate"),
		"Commandes : l'appui pendant la recharge ne lance pas l'ultime")
	await runner._frames(20)
	runner.check(mage.ultimate_cd.is_ready() and gestures.count(&"ultimate_ready") == 1
		and not gestures.has(&"ultimate") and dummy.total_damage == 0,
		"Commandes : l'ultime signale une fois qu'il est prêt et attend un nouvel appui")
	mage.intent.ultimate_pressed = true
	mage.intent.heavy_pressed = true
	mage.intent.heavy_held = true
	await runner._frames(2)
	runner.check(gestures.count(&"ultimate") == 1 and not mage.ultimate_cd.is_ready()
		and mage.act == Hero.Act.NONE,
		"Commandes : l'ultime prêt est prioritaire sur le lourd et démarre sa recharge")
	mage.intent.heavy_held = false
	await runner._frames(80)
	runner.check(dummy.total_damage == MageKit.STAR_DAMAGE * MageKit.STAR_OFFSETS.size()
		and gestures.count(&"ultimate_ready") == 1 and mage.state == Hero.State.NORMAL,
		"Commandes : la Pluie d'étoiles touche seule et le Mage reprend le contrôle")
	await runner._cleanup(world)


func _check_interact() -> void:
	var world: Node2D = runner._make_world()
	var hero: Hero = runner._spawn_hero(world, FAUCHEUSE)
	var ally: Hero = runner._spawn_hero(world, MAGE, 80.0)
	ally.player_slot = 2
	var foe: Grunt = GRUNT.instantiate()
	foe.position = Vector2(130.0, runner.FLOOR_Y)
	foe.max_hp = 100
	world.add_child(foe)
	foe.set_physics_process(false)
	await runner._frames(5)
	var kit := hero.kit as FaucheuseKit
	hero.intent.interact_held = true
	await runner._frames(2)
	foe.health.hp = 10
	await runner._frames(2)
	runner.check(kit.execution_target(hero) == foe and foe.health.hp == 10,
		"Commandes : un maintien déjà engagé n'exécute pas une cible devenue éligible")
	hero.intent.interact_held = false
	ally.receive_hit(DamageInfo.make(ally.health.max_hp, &"test_commandes"), null)
	await runner._frames(30)
	runner.check(kit.execution_target(hero) == foe and hero.find_downed_ally() == ally,
		"Commandes : une cible exécutable et un allié à terre sont tous deux à portée")
	hero.intent.interact_held = true
	await runner._frames(1)
	hero.intent.interact_held = false
	runner.check(foe.health.hp == 0 and not hero.is_reviving() and ally.revive_progress == 0.0,
		"Commandes : l'appui bref exécute la cible en priorité sur la relève")
	await runner._frames(30)

	hero.intent.interact_held = true
	await runner._frames(12)
	runner.check(hero.is_reviving() and ally.is_dead() and ally.revive_progress > 0.0,
		"Commandes : maintenir interagir sans cible à exécuter fait progresser la relève")
	hero.intent.interact_held = false
	await runner._frames(2)
	runner.check(not hero.is_reviving() and ally.is_dead() and ally.revive_progress == 0.0,
		"Commandes : relâcher interagir interrompt la relève et remet la jauge à zéro")
	hero.intent.interact_held = true
	await runner._frames(130)
	runner.check(not ally.is_dead() and ally.health.hp == ceili(ally.health.max_hp * Hero.REVIVE_HP_RATIO)
		and not hero.is_reviving() and ally.revive_progress == 0.0,
		"Commandes : le maintien complet relève l'allié avec les PV prévus et libère le releveur")
	await runner._cleanup(world)


func _check_bindings() -> void:
	var custom_before: Dictionary = InputRemap.custom.duplicate(true)
	var saved_before: Dictionary = InputRemap.saved_pad.duplicate(true)
	var defaults_before: Dictionary = InputRemap._defaults.duplicate(true)
	var stick_before: bool = InputRemap.move_right_stick
	var events_before: Dictionary = {}
	var deadzones_before: Dictionary = {}
	for action: StringName in InputMap.get_actions():
		events_before[action] = InputMap.action_get_events(action)
		deadzones_before[action] = InputMap.action_get_deadzone(action)

	# Le format V1 ne connaît ni le lourd, ni la défense, ni les raccourcis suivants.
	var old := ConfigFile.new()
	old.set_value("commandes", "clavier_jump", [KEY_I])
	old.set_value("commandes", "manette_jump", [InputRemap.PAD_LT])
	old.set_value("commandes", "manette_dodge", [InputRemap.PAD_RT])
	InputRemap.from_cfg(old)
	InputRemap.apply()
	var key := InputEventKey.new()
	key.physical_keycode = KEY_I
	runner.check(InputMap.event_is_action(key, &"jump") and not InputMap.event_is_action(key, &"heavy")
		and _pad_codes(&"jump") == [InputRemap.PAD_LT] and _pad_codes(&"dodge") == [InputRemap.PAD_RT],
		"Commandes : la relecture V1 préserve les choix du joueur malgré les conflits avec les nouveaux raccourcis")
	_check_pad_actions("ancien fichier")
	for action: StringName in [&"heavy", &"guard", &"tech", &"ultimate", &"voie"]:
		runner.check(not InputRemap.keys_of(action).is_empty(),
			"Commandes : le clavier V1 reçoit un raccourci pour %s" % action)

	var presets: Array[StringName] = [&"classique", &"equilibree", &"action", &"souls", &"visee"]
	runner.check(PadPresets.ORDER == presets, "Commandes : les cinq préréglages manette restent accessibles")
	for preset: StringName in presets:
		InputRemap.use_preset(preset)
		runner.check(InputRemap.current_preset() == preset and _pad_codes(&"ultimate") == [JOY_BUTTON_RIGHT_STICK],
			"Commandes : %s est reconnu et possède son bouton d'ultime dédié" % preset)
		_check_pad_actions(str(preset))

	InputRemap.custom = custom_before
	InputRemap.saved_pad = saved_before
	InputRemap._defaults = defaults_before
	InputRemap.move_right_stick = stick_before
	for action: StringName in events_before:
		InputMap.action_erase_events(action)
		InputMap.action_set_deadzone(action, deadzones_before[action])
		for event: InputEvent in events_before[action]:
			InputMap.action_add_event(action, event)


func _check_pad_actions(label: String) -> void:
	var used: Array[int] = []
	for action: StringName in PAD_ACTIONS:
		var codes := _pad_codes(action)
		runner.check(not codes.is_empty() and not codes.any(func(code: int) -> bool: return code in used),
			"Commandes : %s possède un raccourci manette sans conflit pour %s" % [label, action])
		used.append_array(codes)


func _pad_codes(action: StringName) -> Array[int]:
	var codes: Array[int] = []
	for event: InputEvent in InputMap.action_get_events(action):
		if event is InputEventJoypadButton:
			codes.append((event as InputEventJoypadButton).button_index)
		elif event is InputEventJoypadMotion and (event as InputEventJoypadMotion).axis_value > 0.0:
			var code: int = InputRemap.trigger_code(event)
			if code != 0:
				codes.append(code)
	return codes
