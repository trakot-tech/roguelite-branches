extends RefCounted
## Début guidé (docs/narration/DEBUT_GUIDE.md, demande [V] du 30/11) : étapes validées par le VRAI geste (événements
## d'entrée réels : actions, touches, boutons de manette), dans n'importe quel ordre, sans pause ni blocage ; passage
## du guide (pause, option), mémorisation [jeu] guide_termine dans reglages.cfg (pas dans le monde) ; refuge J7 et
## refuge creusé J8 ; invites clavier / Xbox / PlayStation (et remappage) ; coop (pantin et sac arbitrés par l'hôte,
## répliqués dans l'état du pantin) ; joueur expérimenté en moins de 30 s ; aucune plateforme flottante ajoutée.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const MENU_SCENE: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const DUMMY_SCENE: PackedScene = preload("res://scenes/enemies/training_dummy.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const CFG_PATH: String = "user://guide_test_reglages.cfg"

var t: Node
var _held: Dictionary = {}
var _path0: String = ""
var _done0: bool = false
var _pad0: bool = false
var _style0: int = 0


func run(runner: Node) -> void:
	t = runner
	_path0 = GameSettings.path_override
	_done0 = GameSettings.guide_done
	_pad0 = InputHints.using_pad
	_style0 = GameSettings.pad_style_mode
	GameSettings.path_override = CFG_PATH
	InputHints.using_pad = false
	GameSettings.pad_style_mode = 0
	test_hints()
	test_texts()
	await test_off_by_default()
	await test_settings_memory()
	await test_gestures(false)
	await test_gestures(true)
	await test_any_order()
	await test_bag_no_damage()
	await test_invites_devices()
	await test_cards()
	await test_controls_help()
	await test_fast_departure_normal_launch()
	await test_review_fixes()
	await test_skip()
	await test_exit_at_once()
	await test_coop()
	await test_no_floating(false)
	await test_no_floating(true)
	await test_e8()
	await test_expert(false)
	await test_expert(true)
	_release_all()
	DirAccess.remove_absolute(CFG_PATH)
	GameSettings.path_override = _path0
	GameSettings.load_settings()
	GameSettings.guide_done = _done0
	GameSettings.pad_style_mode = _style0
	InputHints.using_pad = _pad0


# --- Aides ----------------------------------------------------------------------------------------

func new_arena(generated: bool, cfg: Dictionary = {}, data: HeroData = SABREUR) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.generated_routes = generated
	var c: Dictionary = {"guide": true}
	c.merge(cfg, true)
	arena.net_config = c
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	t.add_child(arena)
	await t._frames(3)
	return arena


func free_arena(arena: Node) -> void:
	_release_all()
	arena.queue_free()
	await t._frames(2)


func fresh_player() -> void:
	GameSettings.guide_done = false


func place(h: Hero, p: Vector2) -> void:
	h.global_position = p
	h.velocity = Vector2.ZERO


## Événement d'action réel (comme une touche ou un bouton reconnu par l'InputMap).
func act(action: StringName, down: bool) -> void:
	if bool(_held.get(action, false)) == down:
		return
	_held[action] = down
	var ev := InputEventAction.new()
	ev.action = action
	ev.pressed = down
	ev.strength = 1.0 if down else 0.0
	Input.parse_input_event(ev)


func tap(action: StringName, frames: int = 2) -> void:
	act(action, true)
	await t._frames(frames)
	act(action, false)
	await t._frames(1)


func _release_all() -> void:
	for a: StringName in _held.keys():
		act(a, false)
	_held.clear()


func key_event(code: Key, down: bool) -> void:
	var ev := InputEventKey.new()
	ev.keycode = code
	ev.physical_keycode = code
	ev.pressed = down
	Input.parse_input_event(ev)


func pad_event(button: JoyButton, down: bool) -> void:
	var ev := InputEventJoypadButton.new()
	ev.device = 0
	ev.button_index = button
	ev.pressed = down
	Input.parse_input_event(ev)


## L'invite affichée est celle de `key` (fichier de textes), et contient les noms de commandes attendus.
func shows(g: DebutGuide, key: String, names: Array) -> bool:
	var txt: String = g.invite_shown()
	if txt == "" or txt != GuideTexts.shown(key):
		return false
	for n: String in names:
		if not txt.contains(n):
			return false
	return true


## Marche (touche réelle) jusqu'à la sortie B, s'y arrête et attend le passage ; nombre d'images ou -1.
func walk_out(arena: TestArena, h: Hero, max_frames: int) -> int:
	var gate: SectorGate = arena.gate_by_id(&"exit_b")
	for i: int in max_frames:
		if arena.encounter != &"refuge":
			act(&"move_right", false)
			return i
		act(&"move_right", not (gate != null and h.global_position.x >= gate.rect().position.x + 12.0))
		await t._frames(1)
	act(&"move_right", false)
	return -1


func wait_until(cond: Callable, max_frames: int) -> int:
	for i: int in max_frames:
		if cond.call():
			return i
		await t._frames(1)
	return -1


# --- Invites et textes ------------------------------------------------------------------------------

func test_hints() -> void:
	InputHints.using_pad = false
	t.check(InputHints.key(&"move") == "Flèches/ZQSD" and InputHints.key(&"down") == "Bas" and InputHints.key(&"jump") == "Espace",
		"Invites clavier : {move} Flèches/ZQSD, {down} Bas, {jump} Espace")
	t.check(InputHints.fill("{down} + {jump} : descendre") == "Bas + Espace : descendre" and InputHints.fill("{pause} : passer") == "Échap : passer",
		"Invites clavier : jetons remplacés (« Bas + Espace : descendre », « Échap : passer »)")
	InputHints.using_pad = true
	GameSettings.pad_style_mode = 1
	t.check(InputHints.fill("{move}|{jump}|{attack}|{zone}|{dodge}|{interact}|{pause}") == "Stick/croix|A|X|Y|B|LB|Start",
		"Invites manette Xbox : Stick/croix, A, X, Y, B, LB, Start")
	GameSettings.pad_style_mode = 2
	var ps: String = InputHints.fill("{move}|{down}|{jump}|{attack}|{zone}|{dodge}|{interact}|{pause}")
	t.check(ps == "Stick/flèches|Bas|Croix|Carré|Triangle|Rond|L1|Options",
		"Invites manette PS5 : %s (la croix directionnelle s'appelle « flèches », comme l'aide F1)" % ps)
	GameSettings.pad_style_mode = 0
	InputHints.using_pad = false
	# Remappage clavier : {move} et {down} suivent les touches réellement attribuées.
	var saved: Dictionary = InputRemap.custom.duplicate(true)
	InputRemap.rebind(&"move_down", KEY_S, false)
	InputRemap.rebind(&"jump", KEY_W, false)
	var remapped: String = InputHints.fill("{down} + {jump}")
	var mv: String = InputHints.key(&"move")
	t.check(InputRemap.is_custom() and remapped == "%s + %s" % [InputRemap.key_name(KEY_S), InputRemap.key_name(KEY_W)] and mv.contains("/"),
		"Invites après remappage : « %s », {move} = %s" % [remapped, mv])
	InputRemap.custom = saved
	InputRemap.apply()


func test_texts() -> void:
	var missing: Array[String] = []
	for k: String in GuideTexts.KEYS:
		if not GuideTexts.has(k):
			missing.append(k)
	t.check(missing.is_empty() and GuideTexts.vernelle_parler().size() >= 1 and ResourceLoader.exists(GuideTexts.PATH),
		"Textes du guide : data/narration/guide.json (ressource exportable) fournit toutes les clés %s" % str(missing))
	var ok: bool = true
	var bad: Array[String] = []
	var all: Array[String] = []
	for k: String in GuideTexts.all():
		all.append(GuideTexts.text(k))
	all.append_array(GuideTexts.vernelle_parler())
	for txt: String in all:
		var ls: PackedStringArray = txt.split("\n")
		if ls.size() > 3:
			ok = false
		for l: String in ls:
			if l.length() > 60:
				ok = false
				bad.append(l)
	t.check(ok, "Textes du guide : 3 lignes × 60 caractères au plus %s" % str(bad))
	var lower: String = "\n".join(all).to_lower()
	var none: bool = true
	# Mots entiers seulement (« bosses » n'est pas « boss ») ; pluriels et dérivés courants inclus.
	var re := RegEx.new()
	re.compile("(?<![a-zà-ÿ])(repaires?|chefs?|vannes?|boss|pâleurs?|empreintes?|contours?)(?![a-zà-ÿ])")
	none = re.search(lower) == null
	t.check(none, "Textes du guide : aucun repaire, chef ni surnaturel nommé (aucune flèche de quête, 1re expédition sans surnaturel)")
	t.check(not lower.contains("puits t") and not lower.contains("rejoins") and not lower.contains("choisis ton camp"),
		"Textes du guide : aucun choix de camp par dialogue")


func test_off_by_default() -> void:
	fresh_player()
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.auto_respawn = false
	arena.start_encounter = SectorDefs.START
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await t._frames(5)
	var dummies: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is TrainingDummy).size()
	t.check(arena.guide == null and dummies == 0 and arena.get_tree().get_nodes_in_group(GuideBag.PANTIN_GROUP).is_empty(),
		"Désactivé par défaut (tests, bots, scénarios) : aucun guide, ni pantin ni sac au Refuge")
	await free_arena(arena)
	var src: String = FileAccess.get_file_as_string("res://scripts/ui/main_menu.gd")
	t.check(src.contains("cfg[\"guide\"] = not cfg.has(\"net_test\")") and src.contains("--no-guide"),
		"Menu : guide posé seulement en jeu réel (jamais dans un scénario --net-test ; --no-guide)")


func test_settings_memory() -> void:
	fresh_player()
	GameSettings.save_settings()
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	t.check(cfg.has_section_key("jeu", "guide_termine") and cfg.get_value("jeu", "guide_termine") == false,
		"Réglages : [jeu] guide_termine écrit dans reglages.cfg (faux pour un nouveau joueur)")
	GameSettings.guide_done = true
	GameSettings.save_settings()
	GameSettings.guide_done = false
	GameSettings.load_settings()
	t.check(GameSettings.guide_done, "Réglages : guide terminé conservé entre deux sessions")
	var w := WorldState.new()
	t.check(not var_to_str(w.to_dict()).contains("guide"), "Le guide n'est pas dans la sauvegarde du monde (réglage par appareil)")
	fresh_player()
	GameSettings.save_settings()


# --- Gestes réels, J7 et J8 ---------------------------------------------------------------------------

func test_gestures(j8: bool) -> void:
	fresh_player()
	var tag: String = "J8 creusé" if j8 else "J7"
	var arena := await new_arena(j8)
	var g: DebutGuide = arena.guide
	var h: Hero = arena.hero
	t.check(g != null and g.active and g.started and arena.encounter == &"refuge", "%s : le guide démarre au Refuge (nouvel appareil)" % tag)
	t.check(g.dug_refuge() == j8, "%s : refuge %s" % [tag, "sans planche traversable (gradins)" if j8 else "avec ses planches d'origine"])
	var gates_open: bool = true
	for gate: SectorGate in arena.gates:
		gates_open = gates_open and gate.is_open
	t.check(gates_open and arena.gates.size() == 2 and not arena.get_tree().paused, "%s : les deux sorties ouvertes dès la 1re seconde, jeu non mis en pause" % tag)
	await t._frames(2)
	t.check(shows(g, "guide.invite.bouger", ["Flèches/ZQSD"]) and g.bubble_key() == "guide.bulle.bouger",
		"%s : invite « %s » au-dessus du héros, bulle de Vernelle « %s »" % [tag, g.invite_shown(), g.bubble_text().replace("\n", " ")])
	t.check(arena.hud._reward.text == "", "%s : rappel central du HUD au Refuge masqué pendant le guide (pas de texte superposé aux invites)" % tag)
	var inv: Label = g._invite
	t.check(int(inv.get_theme_font_size(&"font_size")) >= 12 and inv.position.y < h.global_position.y - 40.0,
		"%s : invite en police ≥ 12 px, au-dessus du héros" % tag)
	h.use_device_input = true
	# E1 bouger : touche réelle.
	act(&"move_left", true)
	await t._frames(32)
	act(&"move_left", false)
	await t._frames(4)
	t.check(g.is_done(&"bouger") and shows(g, "guide.invite.sauter", ["Espace"]), "%s : E1 « bouger » validée par la touche (invite suivante « %s »)" % [tag, g.invite_shown()])
	# E2 sauter : sur une planche (J7) ou un gradin rattaché au sol (J8).
	place(h, Vector2(370.0 if not j8 else 430.0, 320))
	await t._frames(3)
	if j8:
		act(&"move_left", true)
	act(&"jump", true)
	var landed: int = await wait_until(func() -> bool: return g.is_done(&"sauter"), 90)
	act(&"jump", false)
	act(&"move_left", false)
	await t._frames(10)
	t.check(landed >= 0 and h.is_on_floor() and h.global_position.y <= 266.0, "%s : E2 « sauter » validée en se posant sur %s (y %.0f)" % [tag, "un gradin" if j8 else "une planche", h.global_position.y])
	var inv3: String = g.invite_shown()
	t.check(shows(g, "guide.invite.descendre_j8", ["Flèches/ZQSD"]) if j8 else shows(g, "guide.invite.descendre", ["Bas", "Espace"]), "%s : invite de descente « %s »" % [tag, inv3])
	# E3 descendre : bas + saut à travers la planche (J7) ; un pas dans le vide depuis le gradin (J8).
	if j8:
		act(&"move_right", true)
	else:
		act(&"move_down", true)
		await t._frames(2)
		act(&"jump", true)
	var down: int = await wait_until(func() -> bool: return g.is_done(&"descendre"), 120)
	_release_all()
	await t._frames(30)
	t.check(down >= 0 and h.global_position.y >= 316.0, "%s : E3 « descendre » validée par le vrai geste (au sol, y %.0f)" % [tag, h.global_position.y])
	# Pantin : invite à l'approche seulement.
	var p: TrainingDummy = g._pantin()
	t.check(p != null and p.guide_bag != null and is_equal_approx(p.global_position.x, DebutGuide.PANTIN_X) and absf(p.global_position.y - 320.0) < 0.5,
		"%s : pantin (mannequin existant) et sac lesté sur potence posés au sol du Refuge" % tag)
	place(h, Vector2(480, 320))
	await t._frames(3)
	t.check(g.invite_shown() == "", "%s : loin du pantin, aucune invite d'attaque (bulle seulement)" % tag)
	place(h, Vector2(p.global_position.x - 22.0, 320))
	act(&"move_right", true)
	await t._frames(2)
	act(&"move_right", false)
	await t._frames(3)
	t.check(shows(g, "guide.invite.attaquer", ["J"]), "%s : près du pantin, invite « %s »" % [tag, g.invite_shown()])
	for i: int in 6:
		if g.is_done(&"attaquer"):
			break
		await tap(&"attack")
		await t._frames(22)
	t.check(g.is_done(&"attaquer") and int(p.hits_by_slot.get(1, 0)) >= 3, "%s : E5 « attaquer » validée par 3 coups réels sur le pantin (%d)" % [tag, int(p.hits_by_slot.get(1, 0))])
	t.check(shows(g, "guide.invite.zone", ["K"]), "%s : invite suivante « %s »" % [tag, g.invite_shown()])
	await tap(&"zone")
	await t._frames(40)
	t.check(g.is_done(&"zone"), "%s : E6 « zone » validée (attaque de zone lancée près du pantin, %d touche(s))" % [tag, int(p.zone_hits_by_slot.get(1, 0))])
	# Parler à Vernelle (facultatif) : vrai appui court sur interagir.
	var v: NpcActor = g._vernelle()
	place(h, v.global_position + Vector2(-16, 0))
	await t._frames(4)
	arena.npc_talk.read_device = true
	act(&"interact", true)
	await t._frames(2)
	act(&"interact", false)
	await t._frames(3)
	var talk: NpcTalk = arena.npc_talk
	t.check(talk.is_open() and talk.line_id == "guide.vernelle.parler" and g.is_done(&"parler") and "\n".join(talk.box.current_lines()) == GuideTexts.vernelle_parler()[0],
		"%s : E4 « parler » (facultative) : dialogue du guide de Vernelle (pantin, sac, vasque)" % tag)
	g._say("guide.bulle.zone", true, true)
	await t._frames(2)
	t.check(not g._bubble.visible, "%s : aucune bulle visible à travers la boîte de dialogue" % tag)
	talk.close()
	await t._frames(4)
	act(&"interact", true)
	await t._frames(1)
	act(&"interact", false)
	await t._frames(4)
	t.check(talk.is_open() and talk.line_id.begins_with("vernelle."), "%s : la conversation suivante reprend les répliques ordinaires (%s)" % [tag, talk.line_id])
	talk.close()
	await t._frames(20)
	# E7 esquiver : entrer dans la zone du sac, puis esquiver au bon moment.
	var bag: GuideBag = p.guide_bag
	place(h, Vector2(bag.global_position.x - 60.0, 320))
	await t._frames(3)
	t.check(shows(g, "guide.invite.esquiver", ["L"]), "%s : près du sac, invite « %s »" % [tag, g.invite_shown()])
	act(&"move_right", true)
	var trig: int = await wait_until(func() -> bool: return bag.phase == GuideBag.Phase.WINDUP, 60)
	act(&"move_right", false)
	var threats: Array = bag.get_threats()
	t.check(trig >= 0 and threats.size() == 1 and float(threats[0]["time_to_hit"]) >= 0.6 and g.bubble_key() == "guide.bulle.esquiver",
		"%s : le sac annonce son balancement (télégraphe standard, %.2f s ≥ 0,6 s), bulle « Attention, ça part ! »" % [tag, float(threats[0]["time_to_hit"]) if not threats.is_empty() else 0.0])
	var hp0: int = h.health.hp
	await wait_until(func() -> bool: return bag.phase_time < 0.12 or bag.phase != GuideBag.Phase.WINDUP, 60)
	await tap(&"dodge", 1)
	await wait_until(func() -> bool: return bag.phase == GuideBag.Phase.REST, 60)
	await t._frames(2)
	t.check(g.is_done(&"esquiver") and bag.dodges_of(1) == 1 and bag.fails_of(1) == 0 and h.health.hp == hp0,
		"%s : E7 « esquiver » validée par une esquive réelle (aucun dégât)" % tag)
	t.check(g.all_required_done() and g.invite_shown() == "" and g._said.has("guide.bulle.depart"), "%s : E1–E7 faites : plus d'invite, bulle du départ" % tag)
	# E9 : franchir une sortie (B, au sol) termine le guide, mémorisé.
	h.use_device_input = true
	place(h, Vector2(880, 320))
	var left: int = await walk_out(arena, h, 240)
	await t._frames(3)
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	t.check(left >= 0 and not g.active and g.finish_reason == "sortie" and GameSettings.guide_done and cfg.get_value("jeu", "guide_termine", false) == true,
		"%s : E9 franchir la sortie B termine le guide, [jeu] guide_termine = true" % tag)
	h.use_device_input = false
	await free_arena(arena)


## Ordre libre : zone, attaque et esquive avant de bouger ; l'invite reste celle de la 1re étape non faite.
func test_any_order() -> void:
	fresh_player()
	var arena := await new_arena(false)
	var g: DebutGuide = arena.guide
	var h: Hero = arena.hero
	await t._frames(2)
	var p: TrainingDummy = g._pantin()
	place(h, Vector2(p.global_position.x - 20.0, 320))  # replacement : ce n'est pas un déplacement
	await t._frames(4)
	h.use_device_input = true
	await tap(&"zone")
	await t._frames(30)
	t.check(g.is_done(&"zone") and not g.is_done(&"bouger") and g.current_step() == &"bouger",
		"Ordre libre : zone faite avant tout, l'étape affichée reste « bouger »")
	h.zone_cd.reset()
	for i: int in 3:
		await tap(&"attack")
		await t._frames(22)
	t.check(g.is_done(&"attaquer") and not g.is_done(&"bouger"), "Ordre libre : attaque cochée même avant que son invite apparaisse")
	t.check(shows(g, "guide.invite.bouger", ["Flèches/ZQSD"]), "Ordre libre : invite de la 1re étape non faite (« %s »)" % g.invite_shown())
	act(&"move_left", true)
	await t._frames(25)
	act(&"move_left", false)
	await t._frames(3)
	t.check(g.is_done(&"bouger") and g.current_step() == &"sauter", "Ordre libre : bouger ensuite, l'invite passe à « sauter »")
	h.use_device_input = false
	await free_arena(arena)


## Sac en toile : rester dessous = poussée seulement ; après 3 ratés l'étape est cochée quand même.
func test_bag_no_damage() -> void:
	fresh_player()
	var arena := await new_arena(false)
	var g: DebutGuide = arena.guide
	var h: Hero = arena.hero
	await t._frames(2)
	var bag: GuideBag = g._bag()
	var hp0: int = h.health.hp
	var pushed: bool = false
	var bubbles: Array[String] = []
	for attempt: int in 3:
		place(h, bag.global_position + Vector2(-6, 0))
		await wait_until(func() -> bool: return bag.phase == GuideBag.Phase.WINDUP, 30)
		for i: int in 120:
			if bag.phase == GuideBag.Phase.WINDUP:
				place(h, Vector2(bag.global_position.x - 6.0, h.global_position.y))
			await t._frames(1)
			if not bubbles.has(g.bubble_key()) and g.bubble_key() != "":
				bubbles.append(g.bubble_key())
			if bag.phase == GuideBag.Phase.ACTIVE and absf(h.velocity.x) > 50.0:
				pushed = true
			if bag.phase == GuideBag.Phase.REST:
				break
		await t._frames(5)
		if bag.phase == GuideBag.Phase.REST:
			await wait_until(func() -> bool: return bag.phase == GuideBag.Phase.IDLE, 150)
	t.check(bag.fails_of(1) == 3 and h.health.hp == hp0 and pushed, "Sac : touché 3 fois sans esquive, aucun dégât, petite poussée")
	t.check(bubbles.has("guide.bulle.esquiver.rate") and bubbles.has("guide.bulle.esquiver.assez"),
		"Sac : bulles « Encore. Regarde le sol… » puis « Bon. Tu comprendras là-haut… » %s" % str(bubbles))
	t.check(g.is_done(&"esquiver") and bag.needy_slots.is_empty(), "Sac : après 3 essais ratés l'étape est cochée, le sac ne vise plus ce joueur")
	place(h, bag.global_position)
	await t._frames(30)
	t.check(bag.phase == GuideBag.Phase.IDLE, "Sac : plus de balancement pour un joueur qui a fini l'étape")
	await free_arena(arena)


## Invites selon l'appareil réellement utilisé, mises à jour à la volée.
func test_invites_devices() -> void:
	fresh_player()
	var arena := await new_arena(false)
	var g: DebutGuide = arena.guide
	await t._frames(2)
	pad_event(JOY_BUTTON_LEFT_STICK, true)
	pad_event(JOY_BUTTON_LEFT_STICK, false)
	GameSettings.pad_style_mode = 1
	await t._frames(2)
	t.check(InputHints.using_pad and shows(g, "guide.invite.bouger", ["Stick/croix"]), "Manette Xbox (vrai bouton) : « %s »" % g.invite_shown())
	GameSettings.pad_style_mode = 2
	await t._frames(2)
	var ps: Array[String] = [g.invite_shown()]
	g.done[&"bouger"] = true
	await t._frames(2)
	ps.append(g.invite_shown())
	g.done[&"sauter"] = true
	await t._frames(2)
	ps.append(g.invite_shown())
	g.done[&"descendre"] = true
	var p: TrainingDummy = g._pantin()
	place(arena.hero, Vector2(p.global_position.x - 30.0, 320))
	await t._frames(3)
	ps.append(g.invite_shown())
	g.done[&"attaquer"] = true
	await t._frames(2)
	ps.append(g.invite_shown())
	g.done[&"zone"] = true
	place(arena.hero, Vector2(g._bag().global_position.x - 70.0, 320))
	await t._frames(3)
	ps.append(g.invite_shown())
	var want: Array = [["guide.invite.bouger", "Stick/flèches"], ["guide.invite.sauter", "Croix"], ["guide.invite.descendre", "Croix"],
		["guide.invite.attaquer", "Carré"], ["guide.invite.zone", "Triangle"], ["guide.invite.esquiver", "Rond"]]
	var ps_ok: bool = ps.size() == want.size()
	for n: int in mini(ps.size(), want.size()):
		ps_ok = ps_ok and ps[n] == GuideTexts.shown(String(want[n][0])) and ps[n].contains(String(want[n][1]))
	t.check(ps_ok, "Manette PS5 : invites %s" % str(ps))
	key_event(KEY_F2, true)
	key_event(KEY_F2, false)
	await t._frames(2)
	t.check(not InputHints.using_pad and shows(g, "guide.invite.esquiver", ["L"]), "Retour au clavier (vraie touche) : « %s »" % g.invite_shown())
	GameSettings.pad_style_mode = 0
	await free_arena(arena)
	var arena2 := await new_arena(false, {}, MAGE)
	var g2: DebutGuide = arena2.guide
	for s: StringName in [&"bouger", &"sauter", &"descendre"]:
		g2.done[s] = true
	place(arena2.hero, Vector2(g2._pantin().global_position.x - 40.0, 320))
	await t._frames(3)
	t.check(shows(g2, "guide.invite.attaquer.mage", ["J"]), "Mage : « %s »" % g2.invite_shown())
	await free_arena(arena2)


## E0 : cartons joués par le menu AVANT l'arrivée au Refuge (aucune arène dessous) ; avance seule (4 s) ou au saut,
## Échap / Start passent tout ; toutes les entrées sont retenues ; l'entrée qui ferme est neutralisée jusqu'au
## relâchement ; la fermeture de la fenêtre reste au système.
func new_menu(after_cards_dry: bool = true) -> MainMenu:
	var m: MainMenu = MENU_SCENE.instantiate()
	m.dry_run_after_cards = after_cards_dry
	m.save_dir = "user://guide_test_save"
	t.add_child(m)
	await t._frames(3)
	return m


func test_cards() -> void:
	fresh_player()
	GameSettings.intro_seen = true
	var m := await new_menu()
	var launched: Array = []
	m.launch_requested.connect(func(cfg: Dictionary) -> void: launched.append(cfg))
	m._launch({"mode": "solo", "biomes": false})
	await t._frames(2)
	var c: GuideCards = m.guide_cards
	t.check(c != null and not c.is_done() and launched.is_empty() and m.get_tree().root.get_node_or_null("TestArena") == null
		and c.current_text() == GuideTexts.text("guide.carton.1") and c.skip_text() == GuideTexts.shown("guide.carton.passer") and c.skip_text().contains("Échap"),
		"E0 : cartons joués entre « Jouer » et l'arrivée au Refuge (aucune arène dessous), mention « %s »" % (c.skip_text() if c else ""))
	t.check(m.get_tree().auto_accept_quit, "E0 : la fermeture de la fenêtre reste prioritaire (système, sans confirmation détournée)")
	t.check(c.continue_text().contains("Entrée"), "E0 : la touche réellement liée de suite est affichée au clavier")
	var screen0: StringName = m.current_screen()
	var focus0: Control = m.get_viewport().gui_get_focus_owner()
	key_event(KEY_TAB, true)
	key_event(KEY_TAB, false)
	pad_event(JOY_BUTTON_DPAD_DOWN, true)
	pad_event(JOY_BUTTON_DPAD_DOWN, false)
	await t._frames(2)
	t.check(m.current_screen() == screen0 and m.get_viewport().gui_get_focus_owner() == focus0 and launched.is_empty(),
		"E0 : Tab et les flèches n'atteignent ni le menu ni le jeu pendant les cartons")
	await t._frames(13 * 60)
	t.check(is_instance_valid(c) and c.index == 0 and launched.is_empty(), "E0 : après 13 s sans commande, aucun carton ne s'avance")
	key_event(KEY_SPACE, true)
	await t._frames(1)
	var echo := InputEventKey.new()
	echo.keycode = KEY_SPACE
	echo.physical_keycode = KEY_SPACE
	echo.pressed = true
	echo.echo = true
	Input.parse_input_event(echo)
	key_event(KEY_SPACE, true)
	await t._frames(2)
	t.check(c.index == 1 and c.current_text() == GuideTexts.text("guide.carton.2"),
		"E0 : Espace avance une fois ; écho et deuxième pression sans relâcher ne font rien")
	key_event(KEY_SPACE, false)
	await t._frames(1)
	var saved_style := GameSettings.pad_style_mode
	GameSettings.pad_style_mode = 2
	pad_event(JOY_BUTTON_A, true)
	await t._frames(1)
	pad_event(JOY_BUTTON_A, true)
	await t._frames(1)
	t.check(c.index == 2 and c.current_text() == GuideTexts.text("guide.carton.3")
		and c.continue_text().contains("Croix") and c.continue_text().contains("jouer") and c.skip_text().contains("Options"),
		"E0 : bouton physique simulé (Croix/Options réels), nouvel appui seulement, indication du dernier carton")
	pad_event(JOY_BUTTON_A, false)
	GameSettings.pad_style_mode = saved_style
	await t._frames(2)
	# Fermer le dernier carton avec l'attaque MAINTENUE : rien ne part tant qu'elle n'est pas relâchée.
	act(&"attack", true)
	await t._frames(20)
	t.check((not is_instance_valid(c) or c.is_done()) and launched.is_empty(), "E0 : attaque maintenue pour fermer -> l'arrivée attend son relâchement (pas de tir du Mage en arrivant)")
	act(&"attack", false)
	await t._frames(2)
	t.check(launched.size() == 1 and bool(launched[0].get("guide", false)), "E0 : relâchée -> arrivée immédiate au Refuge (aucun délai fixe qui avalerait un nouvel appui)")
	m.queue_free()
	await t._frames(2)
	var m2 := await new_menu()
	var l2: Array = []
	m2.launch_requested.connect(func(cfg: Dictionary) -> void: l2.append(cfg))
	m2._launch({"mode": "client", "address": "127.0.0.1"})
	await t._frames(2)
	t.check(l2.is_empty() and m2.guide_cards != null, "E0 coop : l'invité voit les cartons AVANT de rejoindre (l'hôte n'attend jamais derrière eux)")
	pad_event(JOY_BUTTON_START, true)
	await t._frames(1)
	pad_event(JOY_BUTTON_START, false)
	await t._frames(3)
	t.check(l2.size() == 1, "E0 : Start / Options (pause) passe les trois cartons d'un coup, puis l'invité rejoint")
	InputHints.using_pad = false
	m2.queue_free()
	await t._frames(2)
	GameSettings.guide_done = true
	var m3 := await new_menu()
	var l3: Array = []
	m3.launch_requested.connect(func(cfg: Dictionary) -> void: l3.append(cfg))
	m3._launch({"mode": "solo"})
	await t._frames(2)
	t.check(l3.size() == 1 and m3.guide_cards == null, "E0 : appareil qui a fini le guide -> aucun carton")
	m3.queue_free()
	await t._frames(2)
	fresh_player()


func test_controls_help() -> void:
	var settings := [GameSettings.help_at_start, GameSettings.large_text]
	GameSettings.help_at_start = true
	GameSettings.large_text = false
	InputHints.using_pad = false
	var arena := await new_arena(false, {"guide": false})
	var hud := arena.hud
	var hero := arena.local_hero()
	await t._frames(13 * 60)
	var view := arena.get_viewport().get_visible_rect()
	t.check(hud.is_help_visible() and hud._intro_help and hud._help_label.get_theme_font_size("font_size") == 12
		and view.size.x > view.size.y and view.encloses(hud._help_panel.get_rect()),
		"D3 : aide initiale visible dans le paysage au-delà de 12 s, taille 12",
		{"viewport": str(view), "panel": str(hud._help_panel.get_rect())})
	hero.set_physics_process(false)
	hero.intent.move = 1.0
	await t._frames(5)
	t.check(hud.is_help_visible() and hud._intro_help, "D3 : l'intention bloquée sans déplacement n'efface pas l'aide")
	hero.set_physics_process(true)
	var old_x := hero.position.x
	await t._frames(22)
	t.check(hero.position.x - old_x >= 8.0 and not hud.is_help_visible() and not hud._intro_help,
		"D3 : une vraie marche confirmée replie la consigne initiale")
	GameSettings.large_text = true
	key_event(KEY_ESCAPE, true)
	await t._frames(1)
	key_event(KEY_ESCAPE, false)
	t.check(arena.pause_menu.visible, "D3 : vraie commande Échap ouvre la pause")
	arena.pause_menu._btn_help.pressed.emit()
	await t._frames(1)
	t.check(arena.pause_menu._title.text == "Comment jouer" and arena.pause_menu._btn_hud_help.is_visible_in_tree()
		and arena.pause_menu._text.get_theme_font_size("font_size") == 24,
		"D3 : chemin Comment jouer en pause, texte agrandi effectif et relance proposée")
	arena.pause_menu._btn_hud_help.pressed.emit()
	hero.intent.move = 0.0
	await t._frames(5)
	t.check(not arena.pause_menu.visible and not arena.get_tree().paused and hud.is_help_visible()
		and hud._help_label.get_theme_font_size("font_size") == 24
		and view.encloses(hud._help_panel.get_rect()),
		"D3 : réouverture visible en jeu dans le paysage, taille 24 réelle",
		{"viewport": str(view), "panel": str(hud._help_panel.get_rect())})
	GameSettings.help_at_start = settings[0]
	GameSettings.large_text = settings[1]
	await free_arena(arena)


## Départ rapide par le parcours de lancement NORMAL (menu -> cartons -> Refuge), solo puis hôte : sorti en < 5 s.
func test_fast_departure_normal_launch() -> void:
	for mode: String in ["solo", "host"]:
		fresh_player()
		var m := await new_menu(false)
		var runner_scene: Node = t.get_tree().current_scene
		var dir := "user://guide_fast_%s_%d" % [mode, Time.get_ticks_usec()]
		m._launch({"mode": mode, "biomes": false, "no_journal": true,
			"save_dir": dir, "port": 0, "bind": "127.0.0.1"})
		await t._frames(2)
		key_event(KEY_ESCAPE, true)
		await t._frames(1)
		key_event(KEY_ESCAPE, false)
		var arena: TestArena = null
		for i: int in 30:
			await t._frames(1)
			arena = t.get_tree().root.get_node_or_null("TestArena") as TestArena
			if arena != null:
				break
		await t._frames(3)
		var hosting := mode == "host"
		var ready: bool = is_instance_valid(arena) and arena.encounter == SectorDefs.START \
			and is_instance_valid(arena.guide) and arena.guide.active
		var h: Hero = arena.hero if ready else null
		var free_move: bool = is_instance_valid(h) and h.use_device_input and not arena.pause_menu.visible
		if ready and hosting:
			var gate := arena.gate_by_id(&"exit_b")
			ready = arena.net.is_host() and arena.coop_biomes_active and is_instance_valid(gate) and gate.is_open
			if ready:
				# L’invité est déjà au seuil et a confirmé le Refuge. La recette ENet couvre sa connexion.
				var guest := arena.spawn_guest(&"mage")
				place(guest, RunGraph.gate_foot(gate.data))
				arena.net.reserve_for("guide-depart-rapide")
				for child: Node in arena.net.get_children():
					if is_instance_valid(child) and child is NetSnapshotPump:
						child.set_physics_process(false)
				arena.net._guest_peer = 2
				arena.net._guest_ready_visit = arena.sector_version
		var frames: int = -1
		if ready and free_move:
			frames = await walk_out(arena, h, 300)
			arena.net._guest_peer = 0
			await t._frames(1)
		var destination: StringName = BiomeLayout.CRETES_ENTRY if hosting else &"b1"
		var elapsed := "%.1f s" % (frames / 60.0) if frames >= 0 else "sortie non atteinte"
		t.check(ready and free_move and frames >= 0 and frames < 300
			and arena.encounter == destination and arena.guide.finish_reason == "sortie",
			"Départ rapide (%s, cartons passés d’un appui) : commandes libres et sortie en moins de 5 s (%s)" % [mode, elapsed])
		if is_instance_valid(arena):
			arena.queue_free()
		if is_instance_valid(m):
			m.queue_free()
		t.get_tree().current_scene = runner_scene
		t.get_tree().auto_accept_quit = true
		await t._frames(4)
		for file: String in DirAccess.get_files_at(dir):
			DirAccess.remove_absolute(dir.path_join(file))
		DirAccess.remove_absolute(dir)
	fresh_player()


## Revue croisée : arbitrage pour J2 avec guide local désactivé, repli « non disponible », sac un seul héros,
## réattribution de J2, E8 par l'attribution, relève, option resynchronisée, bulle du départ prioritaire.
func test_review_fixes() -> void:
	# (3) Hôte --no-guide : pas de guide local, mais pantin et sac pour l'invité débutant.
	fresh_player()
	var a := await new_arena(false, {"guide": false})
	var g: DebutGuide = a.guide
	await t._frames(3)
	t.check(g != null and not g.local_enabled and not g.active and g._pantin() == null, "Hôte --no-guide : aucun guide local, aucun accessoire tant que personne n'est guidé")
	var guest := a.spawn_guest(&"mage")
	g.test_guided_slots = [NetSync.GUEST_SLOT]
	await t._frames(3)
	var p: TrainingDummy = g._pantin()
	t.check(p != null and p.guide_bag != null, "Hôte --no-guide : il arbitre quand même pantin et sac pour J2 débutant")
	# (5) Réattribution de la place J2 : compteurs effacés ; reconnexion du même invité : conservés.
	p.hits_by_slot[2] = 2
	p.guide_bag.dodged[2] = 1
	a.set_guest_absent(true)
	a.set_guest_absent(false)
	await t._frames(1)
	var kept: bool = int(p.hits_by_slot.get(2, 0)) == 2 and p.guide_bag.dodges_of(2) == 1
	a.remove_guest()
	await t._frames(1)
	var purged: bool = not p.hits_by_slot.has(2) and p.guide_bag.dodges_of(2) == 0
	p.hits_by_slot[2] = 1
	guest = a.spawn_guest(&"sabreur")
	await t._frames(1)
	t.check(kept and purged and not p.hits_by_slot.has(2), "J2 : reconnexion du même invité -> gestes conservés ; place libérée ou réattribuée -> remis à zéro")
	# (4) Deux héros guidés dans la zone : seul le plus proche est armé.
	fresh_player()
	await free_arena(a)
	a = await new_arena(false)
	g = a.guide
	guest = a.spawn_guest(&"mage")
	g.test_guided_slots = [NetSync.GUEST_SLOT]
	await t._frames(3)
	var bag: GuideBag = g._bag()
	place(a.hero, bag.global_position + Vector2(-4, 0))
	place(guest, bag.global_position + Vector2(-20, 0))
	await t._frames(2)
	t.check(bag.phase == GuideBag.Phase.WINDUP and bag._armed_slots == [1], "Sac : deux héros guidés dans la zone -> seul le plus proche (J1) est armé")
	await wait_until(func() -> bool: return bag.phase == GuideBag.Phase.REST, 90)
	t.check(bag.fails_of(2) == 0 and bag.dodges_of(2) == 0 and bag.fails_of(1) + bag.dodges_of(1) == 1, "Sac : un seul résultat par balayage (J2 ni poussé ni validé)")
	await wait_until(func() -> bool: return bag.phase == GuideBag.Phase.IDLE, 150)
	# Passer le guide pendant l'annonce (J2 encore guidé, accessoires gardés) : ni poussée ni résultat à l'impact.
	place(guest, Vector2(480, 320))
	place(a.hero, bag.global_position + Vector2(-4, 0))
	await wait_until(func() -> bool: return bag.phase == GuideBag.Phase.WINDUP, 30)
	var f1: int = bag.fails_of(1) + bag.dodges_of(1)
	g.skip()
	var pushed: bool = false
	for i: int in 70:
		await t._frames(1)
		pushed = pushed or absf(a.hero.velocity.x) > 50.0
	t.check(is_instance_valid(bag) and bag.fails_of(1) + bag.dodges_of(1) == f1 and not pushed, "Sac : « Passer le guide » pendant l'annonce -> aucun impact compté ni poussée")
	g.test_guided_slots = []
	await t._frames(3)
	t.check(g._pantin() == null and not is_instance_valid(bag), "Accessoires retirés dès que plus personne n'est guidé")
	await free_arena(a)
	# (3 bis) Hôte sans accessoires (version ancienne) : E5–E7 « non disponibles ici », sans invite ni attente.
	fresh_player()
	a = await new_arena(false)
	g = a.guide
	await t._frames(2)
	var old_p := g._pantin()
	if old_p != null:
		old_p.queue_free()
	g.pantin = null
	g.test_no_props = true
	for s: StringName in [&"bouger", &"sauter", &"descendre"]:
		g.done[s] = true
	await t._frames(int(DebutGuide.PROPS_WAIT * 60.0) + 10)
	t.check(g.unavailable.has(&"attaquer") and g.unavailable.has(&"esquiver") and g.current_step() == &"" and g.invite_shown() == "" and g._said.has("guide.bulle.depart"),
		"Hôte sans pantin ni sac : E5–E7 non disponibles ici, aucune invite, bulle du départ")
	await free_arena(a)
	# (8) Près d'une porte : la bulle du départ passe la première.
	fresh_player()
	a = await new_arena(false)
	g = a.guide
	await t._frames(2)
	place(a.hero, Vector2(860, 320))
	await t._frames(3)
	t.check(g.bubble_key() == "guide.bulle.depart" and g._queue.has("guide.bulle.vasque"), "Près d'une porte : bulle du départ affichée en premier, la vasque ensuite")
	# (6) E8 : un REMPLACEMENT de technique valide la prise ; première relève coop renforcée.
	var h: Hero = a.hero
	h.loadout.technique = &"t_test_a"
	g._finish("sortie")
	t.check(g.e8_take_pending and g.e8_revive_pending, "E8 : prise et relève en attente après la sortie")
	h.loadout.technique = &"t_test_b"
	await t._frames(2)
	t.check(not g.e8_take_pending, "E8 : remplacer une technique (même nombre d'objets) valide la prise")
	g.e8_take_pending = true
	g.note_reward_taken(h.player_slot)
	t.check(not g.e8_take_pending, "E8 : l'événement d'attribution (RewardPedestal.taken) valide la prise")
	h.loadout.technique = &""
	var g2 := a.spawn_guest(&"mage")
	await t._frames(2)
	place(g2, h.global_position + Vector2(20, 0))
	await t._frames(5)
	g2.receive_hit(DamageInfo.make(5000, &"t"), null)
	await t._frames(3)
	t.check(g.invite_shown() == GuideTexts.shown("guide.invite.relever") and g.invite_shown().contains("E"), "E8 coop : première relève renforcée (« %s »)" % g.invite_shown())
	h.intent.interact_held = true
	await wait_until(func() -> bool: return not g2.is_dead(), int(Hero.REVIVE_TIME * 60.0) + 30)
	h.intent.interact_held = false
	await t._frames(3)
	t.check(not g2.is_dead() and not g.e8_revive_pending and g.invite_shown() == "", "E8 coop : relève réussie -> renfort terminé")
	await free_arena(a)
	# (7) Options : case « Début guidé » resynchronisée à l'ouverture.
	fresh_player()
	var op := OptionsPanel.new()
	t.add_child(op)
	await t._frames(1)
	var was: bool = op._guide.button_pressed
	op.visible = false
	GameSettings.guide_done = true
	op.visible = true
	await t._frames(1)
	t.check(was and not op._guide.button_pressed and GameSettings.guide_done, "Options : case « Début guidé » resynchronisée à l'ouverture, sans déclencher son action")
	op.queue_free()
	fresh_player()


## Passage volontaire (menu de pause) et option ; nouveau monde / nouvelle partie : pas de relance.
func test_skip() -> void:
	fresh_player()
	var arena := await new_arena(false)
	arena.toggle_pause()
	await t._frames(2)
	var pm: PauseMenu = arena.pause_menu
	t.check(pm.visible and pm._btn_guide.visible and pm._btn_guide.text == "Passer le guide", "Pause : entrée « Passer le guide » pendant le guide")
	pm._btn_guide.pressed.emit()
	await t._frames(3)
	var cfg := ConfigFile.new()
	cfg.load(CFG_PATH)
	t.check(not pm.visible and not arena.guide.active and arena.guide.finish_reason == "passe" and GameSettings.guide_done and cfg.get_value("jeu", "guide_termine", false) == true,
		"Pause : guide passé, partie reprise, mémorisé dans reglages.cfg")
	arena.toggle_pause()
	await t._frames(2)
	t.check(not pm._btn_guide.visible, "Pause : l'entrée disparaît une fois le guide terminé")
	arena.toggle_pause()
	await t._frames(2)
	await free_arena(arena)
	var arena2 := await new_arena(false)
	await t._frames(4)
	t.check(not arena2.guide.active and arena2.guide._pantin() == null, "Nouvelle partie sur cet appareil : le guide ne revient pas (ni pantin ni sac)")
	await free_arena(arena2)
	# Option « Début guidé » : réactivable pour un nouveau joueur, et la désactiver pendant le guide le termine.
	var op := OptionsPanel.new()
	t.add_child(op)
	await t._frames(1)
	t.check(op._guide != null and not op._guide.button_pressed, "Options : « Début guidé » affiché désactivé (déjà terminé)")
	op._guide.button_pressed = true
	await t._frames(1)
	t.check(not GameSettings.guide_done, "Options : guide réactivé pour un nouveau joueur")
	op.queue_free()
	var arena3 := await new_arena(true)
	t.check(arena3.guide.active, "Options : la partie suivante est guidée (refuge J8)")
	GameSettings.guide_done = true
	await t._frames(2)
	t.check(not arena3.guide.active and arena3.guide.finish_reason == "passe", "Options : désactivé pendant le guide -> terminé aussitôt")
	await free_arena(arena3)


## Un joueur qui sort tout de suite n'est jamais retenu ni rappelé.
func test_exit_at_once() -> void:
	fresh_player()
	var arena := await new_arena(false)
	var h: Hero = arena.hero
	h.use_device_input = true
	place(h, Vector2(860, 320))
	var f: int = await walk_out(arena, h, 300)
	await t._frames(3)
	t.check(f >= 0 and f < 300 and arena.guide.finish_reason == "sortie" and GameSettings.guide_done and arena.guide.invite_shown() == "",
		"Sortie immédiate (< 5 s) : jamais retenu, guide terminé en sortant, aucune invite sur la route")
	h.use_device_input = false
	await free_arena(arena)


## Coop : chaque joueur son guide ; l'hôte arbitre pantin et sac ; l'état est répliqué dans le pantin.
func test_coop() -> void:
	var i := HeroIntent.new()
	i.guided = true
	var j := HeroIntent.new()
	j.merge_packed(i.pack())
	var k := HeroIntent.new()
	k.merge_packed(PackedFloat32Array([0, 0, 0, float(HeroIntent.BIT_GUIDED)]))
	t.check(j.guided and not j.talking and not j.jump_held and k.guided,
		"Coop : l'invité signale son guide par un bit de ses intentions")
	# Hôte expérimenté, invité débutant : le pantin et le sac apparaissent quand même, pour l'invité seul.
	GameSettings.guide_done = true
	var arena := await new_arena(false)
	var g: DebutGuide = arena.guide
	t.check(not g.active and g._pantin() == null, "Coop : hôte expérimenté seul -> ni guide ni accessoires")
	var guest := arena.spawn_guest(&"mage")
	g.test_guided_slots = [NetSync.GUEST_SLOT]
	await t._frames(3)
	var p: TrainingDummy = g._pantin()
	t.check(p != null and g.invite_shown() == "", "Coop : invité guidé -> pantin et sac posés par l'hôte ; l'hôte expérimenté ne voit aucune invite")
	place(guest, Vector2(p.global_position.x - 20.0, 320))
	guest.facing = 1
	await t._frames(3)
	for n: int in 3:
		guest.intent.attack_pressed = true
		await t._frames(1)
		guest.intent.attack_pressed = false
		await t._frames(25)
	t.check(int(p.hits_by_slot.get(2, 0)) >= 3 and int(p.hits_by_slot.get(1, 0)) == 0, "Coop : coups de l'invité comptés pour J2 seulement (%s)" % str(p.hits_by_slot))
	var bag: GuideBag = p.guide_bag
	place(arena.hero, bag.global_position)
	await t._frames(10)
	t.check(bag.phase == GuideBag.Phase.IDLE, "Coop : le sac ne vise pas l'hôte qui n'est pas guidé")
	place(arena.hero, Vector2(480, 320))
	place(guest, bag.global_position + Vector2(-8, 0))
	await t._frames(3)
	t.check(bag.phase == GuideBag.Phase.WINDUP and bag.event_slot == 2, "Coop : le sac vise le héros guidé (J2)")
	# Réplication : un pantin d'affichage (invité) reçoit coups par joueur, sac et événement.
	var view: TrainingDummy = DUMMY_SCENE.instantiate()
	view.process_mode = Node.PROCESS_MODE_DISABLED
	arena.add_child(view)
	view.apply_net_state(p.net_state())
	await t._frames(1)
	t.check(view.guide_pantin and int(view.hits_by_slot.get(2, 0)) >= 3 and view.guide_bag != null and view.guide_bag.remote
		and view.guide_bag.phase == GuideBag.Phase.WINDUP and view.guide_bag.event_seq == bag.event_seq and view.is_in_group(GuideBag.PANTIN_GROUP),
		"Coop : l'état du pantin (entité « dummy » existante) porte les coups par joueur et le sac (affichage chez l'invité)")
	var plain: TrainingDummy = DUMMY_SCENE.instantiate()
	arena.add_child(plain)
	await t._frames(1)
	t.check(not plain.net_state().has("g"), "Coop : les autres mannequins (arènes de test) gardent exactement leur état réseau")
	view.queue_free()
	plain.queue_free()
	await free_arena(arena)
	# Deux débutants : l'hôte ne voit que SES invites, calculées sur SON héros.
	fresh_player()
	var arena2 := await new_arena(false)
	var g2: DebutGuide = arena2.guide
	var guest2 := arena2.spawn_guest(&"mage")
	g2.test_guided_slots = [NetSync.GUEST_SLOT]
	await t._frames(3)
	guest2.intent.move = 1.0
	await t._frames(30)
	guest2.intent.move = 0.0
	await t._frames(2)
	t.check(not g2.is_done(&"bouger") and shows(g2, "guide.invite.bouger", ["Flèches/ZQSD"]),
		"Coop : le déplacement de J2 ne coche pas l'étape de J1")
	await free_arena(arena2)
	var arena3 := await new_arena(false)
	arena3.spawn_guest(&"mage")
	arena3.guide._said.clear()
	arena3.guide._say(arena3.guide._coop_key("guide.bulle.bouger"), true)
	await t._frames(2)
	t.check(arena3.guide.bubble_key() == "guide.bulle.bouger.coop" and arena3.guide.bubble_text() == GuideTexts.text("guide.bulle.bouger.coop"), "Coop : bulle au pluriel (« %s »)" % arena3.guide.bubble_text().replace("\n", " "))
	await free_arena(arena3)


## Aucune plateforme flottante ajoutée ; accessoires sans collision (ni sol, ni obstacle).
func test_no_floating(j8: bool) -> void:
	fresh_player()
	var tag: String = "J8 creusé" if j8 else "J7"
	var arena := await new_arena(j8)
	await t._frames(2)
	var def: Dictionary = arena.effective_def()
	var base: Array = (SiteDug.def(&"refuge") if j8 else SectorDefs.SECTORS[&"refuge"])["platforms"]
	t.check(str(def["platforms"]) == str(base), "%s : aucune planche ajoutée au Refuge (%d planches d'origine)" % [tag, base.size()])
	if j8:
		var rep: Dictionary = SectorValidator.audit_masses(def["terrain"])
		var zero: bool = true
		for key: String in rep:
			zero = zero and int(rep[key]) == 0
		t.check(zero, "J8 creusé : SectorValidator.audit_masses à zéro défaut avec le guide %s" % str(rep))
	var p: TrainingDummy = arena.guide._pantin()
	var bag: GuideBag = p.guide_bag
	var no_body: bool = not ((bag as Node) is CollisionObject2D) and (p.collision_layer & arena.hero.collision_mask) == 0
	for n: Node in bag.get_children():
		no_body = no_body and not (n is CollisionObject2D)
	t.check(no_body, "%s : pantin et sac sans collision avec les héros (ni sol, ni obstacle)" % tag)
	var h: Hero = arena.hero
	place(h, bag.global_position + Vector2(0, -80))
	await t._frames(60)
	t.check(h.is_on_floor() and absf(h.global_position.y - 320.0) < 1.0, "%s : un héros lâché sur la potence tombe jusqu'au sol (rien de praticable)" % tag)
	var npcs: Dictionary = {}
	for n: Node in arena.actors.get_children():
		if n is NpcActor:
			npcs[(n as NpcActor).npc_id] = (n as NpcActor).global_position
	var far: bool = true
	for id: StringName in npcs:
		var x: float = (npcs[id] as Vector2).x
		far = far and absf(x - p.global_position.x) > NpcTalk.RANGE_X + 20.0 and absf(x - bag.global_position.x) > GuideBag.ZONE_HALF_W + NpcTalk.RANGE_X
	var gx: bool = true
	for gate: SectorGate in arena.gates:
		gx = gx and not gate.rect().grow(40).has_point(p.global_position) and not gate.rect().grow(60).has_point(bag.global_position)
	t.check(npcs.has(&"vernelle") and npcs.has(&"cabre") and far and gx,
		"%s : PNJ à leur place, hors de portée des accessoires ; accessoires loin des deux sorties" % tag)
	await free_arena(arena)


## E8 : sur la 1re route, invites « boire » / « prendre » renforcées jusqu'au premier geste.
func test_e8() -> void:
	fresh_player()
	var arena := await new_arena(false)
	var g: DebutGuide = arena.guide
	var h: Hero = arena.hero
	h.use_device_input = true
	place(h, Vector2(50, 150))
	var f: int = await wait_until(func() -> bool: return arena.encounter == &"a1", 200)
	await t._frames(3)
	t.check(f >= 0 and g.finish_reason == "sortie" and g.e8_drink_pending and g.e8_take_pending and arena.hud.guide_drink_pending,
		"E8 : après la sortie A, renforts « prendre » et « boire » actifs pour la 1re expédition")
	var src: HealSource = null
	for n: Node in arena.get_tree().get_nodes_in_group(&"heal_sources"):
		src = n as HealSource
	place(h, src.global_position + Vector2(0, 0))
	await t._frames(4)
	var hud: Hud = arena.hud
	t.check(hud._reward.text.contains(GuideTexts.text("guide.invite.vasque.plein")) and int(hud._reward.get_theme_font_size(&"normal_font_size")) == GameSettings.font(Hud.GUIDE_EMPHASIS_FONT_SIZE) and Hud.GUIDE_EMPHASIS_FONT_SIZE > Hud.HELP_FONT_SIZE,
		"E8 : à la source, PV pleins : invite agrandie + « Une seule gorgée par route : garde-la pour plus tard. »")
	h.health.hp = h.health.max_hp / 2
	act(&"interact", true)
	var drank: int = await wait_until(func() -> bool: return not g.e8_drink_pending, 200)
	act(&"interact", false)
	await t._frames(3)
	t.check(drank >= 0 and int(hud._reward.get_theme_font_size(&"normal_font_size")) == GameSettings.font(Hud.HELP_FONT_SIZE),
		"E8 : première gorgée (maintien réel) -> renfort terminé")
	arena.load_sector(&"refuge")
	await t._frames(3)
	t.check(not g.e8_take_pending and not g.active and g.started, "E8 : retour au Refuge -> fin de la 1re expédition, le guide ne revient pas")
	h.use_device_input = false
	await free_arena(arena)


## Joueur expérimenté : toutes les étapes puis la sortie en moins de 30 s simulées (événements réels).
func test_expert(j8: bool) -> void:
	fresh_player()
	var tag: String = "J8 creusé" if j8 else "J7"
	var arena := await new_arena(j8)
	var g: DebutGuide = arena.guide
	var h: Hero = arena.hero
	h.use_device_input = true
	var p: TrainingDummy = g._pantin()
	var phase: int = 0
	var frames: int = 0
	var cool: int = 0
	var start_ms: int = Engine.get_physics_frames()
	while frames < 1800 and arena.encounter == &"refuge":
		var x: float = h.global_position.x
		cool -= 1
		match phase:
			0:  # vers la planche / le gradin, à gauche
				act(&"move_left", true)
				if x <= (394.0 if not j8 else 428.0):
					act(&"jump", true)
					phase = 1
			1:
				if not j8 and h.velocity.y > 0.0:
					act(&"move_left", false)  # retombe sur la planche sans la dépasser
				if h.is_on_floor() and h.global_position.y <= 266.0:
					_release_all()
					phase = 2
					cool = 2
			2:  # descendre
				if cool <= 0:
					if j8:
						act(&"move_right", true)
						phase = 3
					else:
						act(&"move_down", true)
						if cool <= -2:
							act(&"jump", true)
							phase = 3
			3:
				if g.is_done(&"descendre") and h.is_on_floor():
					_release_all()
					phase = 4
			4:  # au pantin
				act(&"move_right", true)
				if x >= p.global_position.x - 24.0:
					act(&"move_right", false)
					phase = 5
					cool = 0
			5:
				if g.is_done(&"attaquer"):
					act(&"attack", false)
					phase = 6
				elif cool <= 0:
					act(&"attack", not bool(_held.get(&"attack", false)))
					cool = 8
			6:
				act(&"zone", true)
				if g.is_done(&"zone"):
					act(&"zone", false)
					phase = 7
			7:  # à travers le sac, jusqu'à la sortie B (on s'arrête dans la sortie)
				act(&"move_right", x < 917.0)
		await t._frames(1)
		frames += 1
	_release_all()
	var secs: float = float(Engine.get_physics_frames() - start_ms) / 60.0
	t.check(arena.encounter == &"b1" and secs < 30.0, "%s : joueur expérimenté hors du Refuge en %.1f s (< 30 s simulées)" % [tag, secs])
	t.check(g.finish_reason == "sortie" and g.done.has(&"bouger") and g.done.has(&"sauter") and g.done.has(&"descendre") and g.done.has(&"attaquer") and g.done.has(&"zone") and g.done.has(&"esquiver"),
		"%s : E1, E2, E3, E5, E6, E7 cochées par les gestes réels, puis E9 (sortie) %s" % [tag, str(g.done.keys())])
	h.use_device_input = false
	await free_arena(arena)
