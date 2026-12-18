extends RefCounted

const HERO_SCENE := preload("res://scenes/heroes/hero.tscn")
const HERO_F := preload("res://data/heroes/faucheuse.tres")
const HERO_M := preload("res://data/heroes/mage.tres")
const RELICS: Array[StringName] = [&"echo_frappe", &"fer_leste", &"braise_captive", &"sang_froid", &"pas_de_vent"]


func run(t: Node) -> void:
	var was_large := GameSettings.large_text
	var was_pad := InputHints.using_pad
	GameSettings.large_text = true
	var world := Node2D.new()
	t.add_child(world)
	var h := _hero(world, HERO_F, 1)
	var j := _hero(world, HERO_M, 2)
	h.ultimate_charge = 100.0
	for relic: StringName in RELICS:
		h.loadout.add(relic)
	var pedestal := RewardPedestal.new()
	pedestal.setup(h.player_slot, &"relic", &"sceau_cooperation")
	pedestal.active = false
	pedestal.selecting = true
	pedestal.selection = 0
	world.add_child(pedestal)
	var hud := Hud.new()
	hud.hero = h
	hud.partner = j
	world.add_child(hud)
	hud._process(0.0)
	var original := hud._reward.text
	var text_size := hud._reward.get_theme_font_size("normal_font_size")
	t.check("Relique à détruire" in original and RelicDefs.description(RELICS[0]) in original,
		"G10 OFF : offre historique avec la description")
	hud.p04_readability_trial = true
	hud._process(0.0)
	t.check(hud._reward.get_rect().end.y <= 350.0 and "confirmer" in hud._reward.text
		and "(définitif)" in hud._reward.text and RelicDefs.display_name(RELICS[0]) in hud._reward.text,
		"G10 ON : nom détruit et confirmation visibles dans le cadre")
	t.check(hud._reward.get_theme_font_size("normal_font_size") == text_size and h.loadout.relics == RELICS,
		"G10 ON : aucun texte réduit et aucune récompense consommée")
	pedestal.active = true
	var down := InputEventJoypadButton.new()
	down.button_index = JOY_BUTTON_DPAD_DOWN
	down.pressed = true
	down.pressure = 1.0
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	h.intent.read_device()
	pedestal._physics_process(0.0)
	hud._process(0.0)
	t.check(pedestal.selection == 1 and RelicDefs.display_name(RELICS[1]) in hud._reward.text
		and h.loadout.relics == RELICS, "G10 ON : croix bas actualise la sélection sans destruction")
	down = down.duplicate()
	down.pressed = false
	down.pressure = 0.0
	Input.parse_input_event(down)
	Input.flush_buffered_events()
	h.intent.read_device()
	pedestal._physics_process(0.0)
	pedestal.active = false
	hud.p04_readability_trial = false
	InputHints.using_pad = was_pad
	pedestal.selection = 0
	hud._process(0.0)
	t.check(hud._reward.text == original, "G10 OFF : même texte historique après l’essai")
	world.free()
	GameSettings.large_text = was_large


func _hero(parent: Node, data: HeroData, slot: int) -> Hero:
	var h: Hero = HERO_SCENE.instantiate()
	h.data = data
	h.player_slot = slot
	h.use_device_input = false
	h.process_mode = Node.PROCESS_MODE_DISABLED
	parent.add_child(h)
	return h
