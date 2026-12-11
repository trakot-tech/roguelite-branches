extends RefCounted
## P04 · G07, lot 1 (essai TestArena.p04_landmarks, coupé par défaut) : repères et carnet personnel.
## Recette : le carnet ne recule jamais ; il reste dans le profil de ce joueur (après relecture du profil) ;
## un repère n'est observé que par un appui réel du héros sur place ; l'invite n'apparaît qu'une fois par
## profil, sans ennemi proche, avec la touche de l'appareil ; interrupteur coupé : rien ne change.

const ARENA_SCENE := preload("res://scenes/arena/test_arena.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	_carnet()
	_profil()
	await _arene()


func _carnet() -> void:
	var book: Dictionary = {}
	t.check(Carnet.state(book, &"rb2_poi_07") == Carnet.UNKNOWN, "G07 · repère jamais vu : inconnu")
	var first: bool = Carnet.observe(book, &"rb2_poi_07")
	var again: bool = Carnet.observe(book, &"rb2_poi_07")
	t.check(first and not again and Carnet.state(book, &"rb2_poi_07") == Carnet.OBSERVED,
		"G07 · observer un repère le note une seule fois (%s, %s)" % [first, again])
	book["rb2_poi_11"] = "confirmed"
	t.check(not Carnet.observe(book, &"rb2_poi_11") and Carnet.state(book, &"rb2_poi_11") == &"confirmed",
		"G07 · un repère confirmé ne redescend jamais à « observé »")
	t.check(not Carnet.observe(book, &"rb2_poi_01") and not book.has("rb2_poi_01"),
		"G07 · un repère sans objet dans le jeu (lot 1) ne s'inscrit pas")
	var dirty := Carnet.sanitize({"rb2_poi_07": "observed", "rb2_poi_11": "magique", "inconnu": "observed", 3: "observed"})
	t.check(dirty == {"rb2_poi_07": "observed"}, "G07 · carnet relu : états et repères inconnus ignorés %s" % [dirty])


func _profil() -> void:
	var p := PlayerProfile.new()
	var empty_key: bool = p.mark_hint("")
	var first: bool = p.mark_hint(Carnet.HINT_FIRST_POI)
	var second: bool = p.mark_hint(Carnet.HINT_FIRST_POI)
	t.check(not empty_key and first and not second and p.hints_seen == [Carnet.HINT_FIRST_POI],
		"G07 · invite : une fois par profil, jamais de clé vide %s" % [p.hints_seen])
	Carnet.observe(p.carnet, &"rb2_poi_11")
	var back := PlayerProfile.from_dict(p.to_dict())
	t.check(back.carnet == {"rb2_poi_11": "observed"} and back.hints_seen == [Carnet.HINT_FIRST_POI],
		"G07 · carnet et invites gardés après relecture du profil (%s, %s)" % [back.carnet, back.hints_seen])
	t.check(not PlayerProfile.new().to_dict().has("carnet") and not PlayerProfile.new().to_dict().has("hints_seen"),
		"G07 · profil sans carnet : rien d'ajouté au fichier (jeu actuel)")


func _arene() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = false
	arena.dug_sites_enabled = false
	var hero := arena.get_node("Hero") as Hero
	hero.use_device_input = false
	t.add_child(arena)
	await t._frames(2)
	if arena.profile == null:
		arena.profile = PlayerProfile.new()
	arena.profile_path = ""  # le test n'écrit jamais de profil
	arena.profile.carnet.clear()
	arena.profile.hints_seen.clear()
	var spot: Vector2 = hero.global_position
	# Vasque de la Forêt à l'endroit du héros ; ailleurs, ou dans une autre région, rien.
	var near: Array[StringName] = arena.landmarks_near(hero, &"biome_foret", [spot])
	var far: Array[StringName] = arena.landmarks_near(hero, &"biome_foret", [spot + Vector2(80, 0)])
	var other: Array[StringName] = arena.landmarks_near(hero, &"biome_puits", [spot])
	t.check(near == [&"rb2_poi_11"] and far.is_empty() and other.is_empty(),
		"G07 · la vasque de la Forêt est un repère quand le héros est dessus, pas à 80 px ni hors Forêt (%s, %s, %s)" % [near, far, other])
	# Interrupteur coupé : le pas de jeu ne touche pas au carnet.
	arena.p04_landmarks = false
	hero.intent.interact_held = true
	arena._step_landmarks()
	t.check(arena.profile.carnet.is_empty() and arena.profile.hints_seen.is_empty() and arena.hud.local_notice == "",
		"G07 · interrupteur coupé : carnet, invites et messages intacts (jeu actuel)")
	arena.p04_landmarks = true
	# Un maintien commencé hors de portée ne compte pas : il faut un nouvel appui sur place.
	arena.landmark_step(hero, [] as Array[StringName], true)
	arena.landmark_step(hero, near, true)
	t.check(Carnet.state(arena.profile.carnet, &"rb2_poi_11") == Carnet.UNKNOWN,
		"G07 · touche déjà tenue en arrivant sur le repère : rien n'est noté")
	var safe_before: bool = arena._landmark_safe(hero)  # aucun ennemi au Refuge
	# Relâché, sans ennemi : l'invite apparaît une fois, en message local (jamais dans la bannière partagée).
	arena.hud.banner = ""
	arena.landmark_step(hero, near, false)
	var notice: String = arena.hud.local_notice
	arena.hud.local_notice = ""
	arena.landmark_step(hero, near, false)
	t.check(notice == InputHints.fill(Carnet.HINT_FIRST_POI_TEXT) and not notice.contains("{") and arena.hud.local_notice == ""
		and arena.hud.banner == "" and Carnet.state(arena.profile.carnet, &"rb2_poi_11") == Carnet.UNKNOWN and safe_before,
		"G07 · près du repère sans appuyer : invite une seule fois, avec la vraie touche, hors bannière partagée (« %s »)" % notice)
	# Nouvel appui sur place : observé, une seule fois, message local.
	arena.landmark_step(hero, near, true)
	var noted: String = arena.hud.local_notice
	arena.hud.local_notice = ""
	arena.landmark_step(hero, near, false)
	arena.landmark_step(hero, near, true)
	t.check(Carnet.state(arena.profile.carnet, &"rb2_poi_11") == Carnet.OBSERVED and noted.contains("Vasque couverte")
		and arena.hud.local_notice == "" and arena.hud.banner == "",
		"G07 · appui sur le repère : noté « observé », annoncé une seule fois, seulement à ce joueur (« %s »)" % noted)
	hero.intent.interact_held = false
	# Lot 2 : page « Carnet » de la pause, seulement avec l'essai ; elle ne montre que ce que ce joueur a vu.
	var menu := arena.pause_menu
	arena.p04_landmarks = false
	menu._show_pause()
	var hidden_off: bool = menu._btn_carnet == null or not menu._btn_carnet.visible
	arena.p04_landmarks = true
	menu._show_pause()
	var shown_on: bool = menu._btn_carnet != null and menu._btn_carnet.visible
	menu._show_carnet()
	var page_title: String = menu._title.text
	var page_text: String = menu._text.text
	menu._on_a()
	t.check(hidden_off and shown_on and page_title == "Carnet" and page_text.contains("Vasque couverte : observé")
		and not page_text.contains("Poulie") and menu._title.text == "Pause",
		"G07 · page Carnet : absente sans l'essai ; avec, elle montre la vasque observée, pas la poulie jamais vue, et « Retour » ramène à la pause")
	t.check(Carnet.page({}).begins_with("Aucun repère observé"), "G07 · carnet vide : « Aucun repère observé pour l'instant. »")
	menu.close()
	arena.queue_free()
	await t.get_tree().process_frame
