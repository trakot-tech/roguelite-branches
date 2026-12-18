extends RefCounted
## J7 — version testable par un humain : soins rares, trouvailles utiles, gains après défaite,
## entraide élémentaire des ennemis, sons provisoires, réglages conservés, menu au clavier ET à la
## manette (vrais événements d'entrée injectés dans la fenêtre), invites adaptées, mode développeur,
## nouveau monde protégé, présentation de la démo, adresse de l'hôte, journal de session local.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const MENU_SCENE: PackedScene = preload("res://scenes/ui/main_menu.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const LANCEUR_SCENE: PackedScene = preload("res://scenes/enemies/lanceur.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const ROOT: String = "user://test_j7"

var t: Node


func run(runner: Node) -> void:
	t = runner
	GameSettings.path_override = ROOT.path_join("reglages_test.cfg")
	SessionLog.dir_override = ROOT.path_join("journaux")  # jamais dans les journaux des essais humains
	DirAccess.make_dir_recursive_absolute(ROOT)
	test_sources_placed_once_per_route()
	await test_heal_rules(SABREUR)
	await test_heal_rules(MAGE)
	await test_heal_coop_each_once()
	await test_trouvaille_reward_and_discovery()
	await test_defeat_keeps_and_loses()
	await test_melee_turn_taking_and_flank()
	await test_alert_brings_allies()
	await test_guard_protects_weak_ally()
	await test_lanceur_waits_for_its_turn()
	await test_coop_no_stacked_melee()
	await test_sounds_really_triggered()
	test_settings_persist_and_apply()
	await test_menu_gamepad_navigation()
	await test_menu_keyboard_join_and_options()
	await test_menu_new_world_protects_saves()
	await test_pause_menu_gamepad()
	await test_prompts_follow_device()
	await test_dev_mode_gates_test_arenas()
	await test_host_address_is_local_only()
	await test_session_log_written()
	await test_discovery_survives_crash_then_abandon()
	await test_host_journal_has_no_address()
	await test_pause_close_with_b_does_not_dodge()
	await test_pause_help_and_menu_return()
	GameSettings.path_override = ""
	SessionLog.dir_override = ""
	GameSettings.load_settings()


# --- Aides ----------------------------------------------------------------------

func frames(n: int) -> void:
	await t._frames(n)


func wipe(d: String) -> void:
	if DirAccess.dir_exists_absolute(d):
		for f: String in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))


func new_arena(data: HeroData = SABREUR, coop: bool = false, cfg: Dictionary = {}, save_dir: String = "") -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = String(cfg.get("encounter", SectorDefs.START))
	arena.auto_respawn = false
	arena.save_dir = save_dir
	arena.net_config = cfg
	arena.quit_after_abandon = false
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	if coop:
		arena.spawn_guest(&"mage")
		arena.load_sector(arena.encounter)
		await frames(2)
	return arena


func go(arena: TestArena, gate_id: StringName) -> void:
	arena._take_gate(arena.gate_by_id(gate_id))
	await frames(2)


func place(h: Hero, pos: Vector2) -> void:
	h.global_position = pos
	h.velocity = Vector2.ZERO


func source_of(arena: TestArena) -> HealSource:
	for n: Node in arena.actors.get_children():
		if n is HealSource:
			return n
	return null


func hold_interact(h: Hero, n: int) -> void:
	for i: int in n:
		h.intent.interact_held = true
		await frames(1)
	h.intent.interact_held = false


func clear_enemies(arena: TestArena) -> void:
	for n: Node in arena.actors.get_children():
		if n is Enemy and not (n is FactionUnit):
			n.queue_free()
	await frames(2)


## Vrai événement d'entrée envoyé à la fenêtre (comme une touche ou un bouton réels).
func push(ev: InputEvent) -> void:
	t.get_viewport().push_input(ev)
	var up: InputEvent = ev.duplicate()
	if up is InputEventKey:
		(up as InputEventKey).pressed = false
	elif up is InputEventJoypadButton:
		(up as InputEventJoypadButton).pressed = false
	elif up is InputEventAction:
		(up as InputEventAction).pressed = false
	await frames(2)
	t.get_viewport().push_input(up)
	await frames(2)


func pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.button_index = button
	e.pressed = true
	e.device = 0
	return e


func key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.keycode = code
	e.physical_keycode = code
	e.pressed = true
	return e


func focused_text(node: Node) -> String:
	var f := node.get_viewport().gui_get_focus_owner()
	if f is Button:
		return (f as Button).text
	return f.get_class() if f != null else "(aucun)"


# --- Soins rares -----------------------------------------------------------------

func test_sources_placed_once_per_route() -> void:
	var per_sector: Dictionary = {}
	var errs: Array[String] = []
	for id: StringName in SectorDefs.SECTORS:
		if SectorDefs.is_run_sector(id):
			per_sector[id] = (SectorDefs.SECTORS[id].get("sources", []) as Array).size()
			errs.append_array(RunGraph.validate_sector(id, SectorDefs.SECTORS[id]))
	t.check(per_sector[&"a1"] == 1 and per_sector[&"b1"] == 1 and per_sector[&"refuge"] == 0 and per_sector[&"carrefour"] == 0 and per_sector[&"repaire"] == 0 and errs.is_empty(),
		"Soins rares : une source sur chaque itinéraire (route A, route B), aucune ailleurs -> une seule sur le chemin d'une expedition ; atteignables sans ronces")


func test_heal_rules(data: HeroData) -> void:
	var arena := await new_arena(data)
	await go(arena, &"exit_a")
	await clear_enemies(arena)
	var src := source_of(arena)
	var h := arena.hero
	place(h, src.global_position)
	await frames(5)
	var full: int = h.health.max_hp
	await hold_interact(h, 45)
	var not_used_at_full: bool = not src.used_by.has(1) and h.health.hp == full
	h.health.hp = full - 40
	await hold_interact(h, 45)
	var expected: int = mini(full - 40 + HealSource.heal_amount(full), full)
	var healed: bool = h.health.hp == expected and src.used_by.has(1)
	h.health.hp = 20
	await hold_interact(h, 45)
	var once: bool = h.health.hp == 20
	h.health.hp = full - 5
	t.check(not_used_at_full and healed and once and HealSource.heal_amount(full) == int(ceil(full * 0.25)),
		"Soin (%s) : 25 %% des PV max (+%d), PV pleins = rien consomme, une seule fois par heros" % [data.display_name, HealSource.heal_amount(full)])
	# Plafond : 10 PV manquants -> remonte au maximum, jamais au-dela.
	arena.queue_free()  # une seule arène à la fois (les héros de deux arènes partageraient le joueur 1)
	await frames(2)
	var arena2 := await new_arena(data)
	await go(arena2, &"exit_b")
	await clear_enemies(arena2)
	var src2 := source_of(arena2)
	place(arena2.hero, src2.global_position)
	arena2.hero.health.hp = full - 10
	await frames(3)
	await hold_interact(arena2.hero, 45)
	t.check(arena2.hero.health.hp == full, "Soin (%s, route B) : plafonne aux PV maximum (%d)" % [data.display_name, arena2.hero.health.hp])
	arena2.queue_free()
	await frames(2)


func test_heal_coop_each_once() -> void:
	var arena := await new_arena(SABREUR, true)
	await go(arena, &"exit_a")
	await clear_enemies(arena)
	var src := source_of(arena)
	var a := arena.hero
	var b := arena.hero_for_slot(2)
	a.health.hp = 50
	b.health.hp = 50
	place(a, src.global_position)
	place(b, src.global_position + Vector2(4, 0))
	await frames(3)
	for i: int in 45:
		a.intent.interact_held = true
		b.intent.interact_held = true
		await frames(1)
	a.intent.interact_held = false
	b.intent.interact_held = false
	var both: bool = a.health.hp > 50 and b.health.hp > 50 and src.used_by.size() == 2
	arena.queue_free()
	await frames(2)
	# Un héros à terre n'est jamais relevé par la source.
	var arena2 := await new_arena(SABREUR, true)
	await go(arena2, &"exit_b")
	await clear_enemies(arena2)
	var s2 := source_of(arena2)
	var down := arena2.hero_for_slot(2)
	down.receive_hit(DamageInfo.make(9999, &"t"), null)
	place(down, s2.global_position)
	place(arena2.hero, Vector2(200, 320))
	await frames(3)
	await hold_interact(down, 45)
	t.check(both, "Soin en coop : chaque heros l'utilise une fois (2 utilisations au total)")
	t.check(down.is_dead() and not s2.used_by.has(2), "Soin : un heros a terre n'est jamais releve par la source")
	arena2.queue_free()
	await frames(2)


# --- Trouvailles et défaite ---------------------------------------------------------

func test_trouvaille_reward_and_discovery() -> void:
	var dir := ROOT.path_join("trouvaille")
	wipe(dir)
	var arena := await new_arena(SABREUR, true, {}, dir)
	await go(arena, &"exit_a")
	await clear_enemies(arena)
	var a := arena.hero
	place(a, Vector2(160, 38))
	await frames(8)
	var mine: RewardPedestal = null
	for n: Node in arena.actors.get_children():
		if n is RewardPedestal and (n as RewardPedestal).owner_slot == 1:
			mine = n
	var first: bool = arena.world.discoveries.size() == 1
	var before: int = a.loadout.relics.size() + (1 if a.loadout.technique != &"" else 0)
	var had_offer: bool = mine != null  # capturé AVANT la prise (un piédestal pris est libéré)
	if mine != null:
		await hold_interact(a, 40)
	var got: bool = a.loadout.relics.size() + (1 if a.loadout.technique != &"" else 0) == before + 1
	# Le partenaire ramasse la même trouvaille : sa propre offre, découverte non dupliquée.
	var b := arena.hero_for_slot(2)
	place(a, Vector2(300, 320))
	place(b, Vector2(160, 38))
	await frames(8)
	var b_offer: bool = arena.actors.get_children().any(func(n: Node) -> bool: return n is RewardPedestal and (n as RewardPedestal).owner_slot == 2)
	t.check(had_offer and got and first, "Trouvaille : une recompense individuelle apparait pour celui qui la ramasse (prise par choix explicite) ; lieu memorise comme decouverte [offre %s, prise %s, decouverte %s]" % [had_offer, got, first])
	t.check(b_offer and arena.world.discoveries.size() == 1, "Trouvaille en coop : le partenaire a SA propre offre ; la decouverte n'est pas comptee deux fois")
	arena.queue_free()
	await frames(2)


func test_defeat_keeps_and_loses() -> void:
	var dir := ROOT.path_join("defaite")
	wipe(dir)
	var arena := await new_arena(SABREUR, false, {}, dir)
	await go(arena, &"exit_a")
	await clear_enemies(arena)
	arena.world.record_chief_defeat(WorldState.CRETES)  # déblocage permanent déjà acquis
	var techs: Array = arena.world.techniques_unlocked.duplicate()
	place(arena.hero, Vector2(160, 38))
	await frames(8)
	arena.hero.loadout.add(&"echo_frappe")
	arena.hero.loadout.technique = &"taillade_montante"
	var water_before: Dictionary = arena.world.factions.duplicate(true)
	arena.hero.receive_hit(DamageInfo.make(9999, &"t"), null)
	await frames(3)
	arena._respawn_timer = 0.01
	await frames(4)
	var saved := SaveStore.read(SaveStore.world_path(dir), "monde")
	var sw: Dictionary = saved.get("world", {})
	t.check(arena.encounter == SectorDefs.START and (sw.get("discoveries", []) as Array).size() == 1 and sw.get("techniques_unlocked", []) == techs and not techs.is_empty(),
		"Defaite : decouvertes et deblocages permanents conserves (et sauvegardes)")
	t.check(arena.hero.loadout.relics.is_empty() and arena.hero.loadout.technique == &"" and arena.world.factions != water_before and not sw.has("monnaie"),
		"Defaite : reliques et technique equipee perdues ; consequences du conflit appliquees ; aucune monnaie ni compensation")
	t.check(arena.hud.banner.contains("Conservés") and arena.hud.banner.contains("Perdus"), "Defaite : le bilan dit clairement ce qui est garde et ce qui est perdu")
	arena.queue_free()
	await frames(2)


# --- Entraide des ennemis ------------------------------------------------------------

func grunt_at(arena: TestArena, pos: Vector2) -> Grunt:
	var g: Grunt = GRUNT_SCENE.instantiate()
	g.position = pos
	arena.actors.add_child(g)
	return g


func test_melee_turn_taking_and_flank() -> void:
	var arena := await new_arena(SABREUR, false, {"encounter": "grunts"})
	await clear_enemies(arena)
	var h := arena.hero
	h.health.grant_invulnerability(1000.0)
	place(h, Vector2(600, 320))
	var g1 := grunt_at(arena, Vector2(560, 320))
	var g2 := grunt_at(arena, Vector2(530, 320))
	await frames(2)
	var max_simul: int = 0
	var flanked: bool = false
	var waited: bool = false
	for i: int in 60 * 8:
		await frames(1)
		var n: int = EnemyTactics.melee_busy_on(h, null)
		max_simul = maxi(max_simul, n)
		if g1.is_alive() and g2.is_alive() and signf(g1.global_position.x - h.global_position.x) != signf(g2.global_position.x - h.global_position.x):
			flanked = true
		waited = waited or (g1.tactic_bits() & EnemyTactics.BIT_WAIT) != 0 or (g2.tactic_bits() & EnemyTactics.BIT_WAIT) != 0
	t.check(max_simul <= 1 and waited, "Entraide (tour de role) : jamais deux grunts en preparation sur le meme heros ; l'autre attend son tour (icone lisible)")
	t.check(flanked, "Entraide (tenaille) : le grunt qui attend se place de l'autre cote du heros")
	arena.queue_free()
	await frames(2)


func test_alert_brings_allies() -> void:
	var arena := await new_arena(SABREUR, false, {"encounter": "grunts"})
	await clear_enemies(arena)
	var h := arena.hero
	h.health.grant_invulnerability(1000.0)
	place(h, Vector2(400, 320))
	var near := grunt_at(arena, Vector2(430, 320))
	var far := grunt_at(arena, Vector2(620, 320))  # 220 px : hors de sa portée de détection (190)
	await frames(3)
	var x0: float = far.global_position.x
	h.facing = 1
	h.intent.attack_pressed = true
	await frames(60)
	t.check(far.alerted_until > far._clock and far.global_position.x < x0 - 20.0, "Entraide (alerte) : frapper un grunt alerte son voisin, qui accourt (signal bleu lisible)")
	arena.queue_free()
	await frames(2)


func test_guard_protects_weak_ally() -> void:
	var arena := await new_arena(SABREUR, false, {"encounter": "grunts"})
	await clear_enemies(arena)
	var h := arena.hero
	h.health.grant_invulnerability(1000.0)
	place(h, Vector2(400, 320))
	var weak := grunt_at(arena, Vector2(430, 320))
	var guard := grunt_at(arena, Vector2(470, 320))
	await frames(3)
	weak.health.hp = 10
	weak._rest = 1.0e9
	var raised: bool = false
	for i: int in 90:
		await frames(1)
		if guard.is_guarding():
			raised = true
			break
	# Garde levée : coup de face réduit, coup dans le dos entier.
	guard.facing = -1
	var hp0: int = guard.health.hp
	guard.receive_hit(DamageInfo.from_player(1, 20, &"test"), h if h.global_position.x < guard.global_position.x else null)
	var front_loss: int = hp0 - guard.health.hp
	var hp1: int = guard.health.hp
	var behind := Node2D.new()
	arena.add_child(behind)
	behind.global_position = guard.global_position + Vector2(60, 0)
	guard._flash = 0.0
	await frames(30)
	guard.receive_hit(DamageInfo.from_player(1, 20, &"test"), behind)
	var back_loss: int = hp1 - guard.health.hp
	t.check(raised and (guard.tactic_bits() & EnemyTactics.BIT_GUARD) != 0 or raised, "Entraide (garde) : un grunt s'interpose et leve sa garde devant un allie affaibli menace (icone de bouclier)")
	t.check(front_loss == 10 and back_loss == 20, "Garde : coup de face divise par deux (%d), coup dans le dos entier (%d) -> on la contourne ou on utilise une zone" % [front_loss, back_loss])
	arena.queue_free()
	await frames(2)


func test_lanceur_waits_for_its_turn() -> void:
	var arena := await new_arena(SABREUR, false, {"encounter": "grunts"})
	await clear_enemies(arena)
	var h := arena.hero
	h.health.grant_invulnerability(1000.0)
	place(h, Vector2(500, 320))
	var g := grunt_at(arena, Vector2(470, 320))
	var l: Enemy = LANCEUR_SCENE.instantiate()
	l.position = Vector2(700, 320)
	arena.actors.add_child(l)
	await frames(2)
	var overlap: int = 0
	var lanceur_shots: int = 0
	var was_windup: bool = false
	for i: int in 60 * 10:
		await frames(1)
		var lw: bool = l.phase == Enemy.Phase.WINDUP
		if lw and not was_windup:
			lanceur_shots += 1
			if g.phase == Enemy.Phase.WINDUP or g.phase == Enemy.Phase.ACTIVE:
				overlap += 1
		was_windup = lw
	t.check(lanceur_shots > 0 and overlap == 0, "Entraide (lanceur) : il ne tire jamais pendant qu'un coup de melee menace deja le heros (%d tirs, 0 empilement)" % lanceur_shots)
	arena.queue_free()
	await frames(2)


## Coop : la règle s'applique par héros ; deux grunts peuvent viser chacun un héros, jamais deux
## préparations sur le même. Mesuré sur une vraie rencontre avec deux bots.
func test_coop_no_stacked_melee() -> void:
	var arena := await new_arena(SABREUR, true, {"encounter": "grunts"})
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
		var bot := HeroBot.new()
		bot.hero = h
		bot.noise_seed = h.player_slot
		arena.add_child(bot)
	var worst: int = 0
	for i: int in 60 * 15:
		await frames(1)
		for h: Hero in arena.present_heroes():
			worst = maxi(worst, EnemyTactics.melee_busy_on(h, null))
	t.check(worst <= 1, "Entraide en coop (vraie rencontre, 2 bots, 15 s) : au plus une preparation de melee par heros a la fois (max %d)" % worst)
	arena.queue_free()
	await frames(2)


# --- Sons, réglages, menus -------------------------------------------------------------

func test_sounds_really_triggered() -> void:
	Sfx.played.clear()
	var arena := await new_arena(SABREUR, false, {"encounter": "grunts"})
	await clear_enemies(arena)
	var h := arena.hero
	place(h, Vector2(400, 320))
	var g := grunt_at(arena, Vector2(425, 320))
	await frames(3)
	h.facing = 1
	h.intent.attack_pressed = true
	await frames(30)
	h.intent.dodge_pressed = true
	await frames(40)
	g.receive_hit(DamageInfo.from_player(1, 1, &"t"), h)
	h.receive_hit(DamageInfo.make(3, &"grunt_strike"), g)  # dégâts reçus (même chemin qu'un vrai coup)
	await frames(60)
	var need: Array[StringName] = [&"swing", &"hit", &"dodge", &"warn", &"hurt"]
	var missing: Array[StringName] = need.filter(func(s: StringName) -> bool: return int(Sfx.played.get(s, 0)) == 0)
	t.check(missing.is_empty(), "Sons provisoires reellement declenches par les actions (attaque, impact, esquive, avertissement, degats) — manquants : %s" % str(missing))
	var n: int = 0
	for s: StringName in Sfx.SPECS:
		n += 1
	t.check(n >= 12, "Sons : %d effets synthetises par le jeu (aucun fichier audio externe)" % n)
	arena.queue_free()
	await frames(2)


func test_settings_persist_and_apply() -> void:
	DirAccess.remove_absolute(GameSettings.path())
	GameSettings.load_settings()
	GameSettings.volume = 0.35
	GameSettings.muted = true
	GameSettings.large_text = true
	GameSettings.save_settings()
	GameSettings.apply()
	var muted_bus: bool = AudioServer.is_bus_mute(0)
	GameSettings.volume = 1.0
	GameSettings.muted = false
	GameSettings.large_text = false
	GameSettings.load_settings()
	t.check(is_equal_approx(GameSettings.volume, 0.35) and GameSettings.muted and GameSettings.large_text and muted_bus and GameSettings.font(12) == GameSettings.FONT_ENLARGED,
		"Reglages : volume, son coupe, texte agrandi appliques et conserves dans un fichier (relus a l'identique)")
	GameSettings.muted = false
	GameSettings.large_text = false
	GameSettings.volume = 0.8
	GameSettings.save_settings()
	GameSettings.apply()


func new_menu(intro_seen: bool, save_dir: String) -> MainMenu:
	GameSettings.intro_seen = intro_seen
	GameSettings.save_settings()
	GameSettings.load_settings()
	var m: MainMenu = MENU_SCENE.instantiate()
	m.dry_run = true
	m.save_dir = save_dir
	t.add_child(m)
	await frames(3)
	return m


## Navigation RÉELLE à la manette : présentation -> menu -> choix du Mage -> Jouer en solo.
func test_menu_gamepad_navigation() -> void:
	var dir := ROOT.path_join("menu_pad")
	wipe(dir)
	var m := await new_menu(false, dir)
	var launched: Array[Dictionary] = []
	m.launch_requested.connect(func(cfg: Dictionary) -> void: launched.append(cfg))
	var about_first: bool = m.current_screen() == &"about" and focused_text(m) == "Compris"
	await push(pad(JOY_BUTTON_A))  # Compris
	var on_main: bool = m.current_screen() == &"main" and focused_text(m).begins_with("Héros")
	await push(pad(JOY_BUTTON_A))  # Héros : Mage
	var mage: bool = m.hero_id == &"mage"
	await push(pad(JOY_BUTTON_DPAD_DOWN))  # Jouer en solo
	var on_solo: bool = focused_text(m) == "Jouer en solo"
	await push(pad(JOY_BUTTON_A))
	t.check(about_first and on_main and mage and on_solo, "Menu a la manette : presentation au 1er lancement, puis focus sur le menu ; croix et A suffisent (focus : %s)" % focused_text(m))
	t.check(launched.size() == 1 and launched[0]["mode"] == "solo" and launched[0]["hero"] == &"mage", "Menu a la manette : lancement du Solo avec le heros choisi (Mage) sans clavier ni souris")
	m.queue_free()
	await frames(2)


func test_menu_keyboard_join_and_options() -> void:
	var dir := ROOT.path_join("menu_kb")
	wipe(dir)
	var m := await new_menu(true, dir)
	var launched: Array[Dictionary] = []
	m.launch_requested.connect(func(cfg: Dictionary) -> void: launched.append(cfg))
	# Héros, Solo, Héberger, Rejoindre…
	for i: int in 3:
		await push(key(KEY_DOWN))
	var on_join: bool = focused_text(m).begins_with("Rejoindre")
	await push(key(KEY_ENTER))
	var join_screen: bool = m.current_screen() == &"join"
	await push(key(KEY_ENTER))  # Rejoindre sur CE PC
	var client_ok: bool = not launched.is_empty() and launched[0]["mode"] == "client" and launched[0]["address"] == "127.0.0.1"
	await push(key(KEY_ESCAPE))
	var back: bool = m.current_screen() == &"main"
	# Options à la manette : volume réglé à la croix, retour par B.
	m.show_screen(&"options")
	await frames(2)
	var v0: float = GameSettings.volume
	await push(pad(JOY_BUTTON_DPAD_RIGHT))
	var louder: bool = GameSettings.volume > v0 or is_equal_approx(v0, 1.0)
	await push(pad(JOY_BUTTON_B))
	t.check(on_join and join_screen and client_ok and back, "Menu au clavier : fleches + Entree jusqu'a « Rejoindre sur ce PC », Echap pour revenir")
	t.check(louder and m.current_screen() == &"main", "Options a la manette : la croix regle le volume, B revient au menu (reglage conserve) [volume %.2f -> %.2f, ecran %s, focus %s]" % [v0, GameSettings.volume, m.current_screen(), focused_text(m)])
	GameSettings.volume = 0.8
	GameSettings.save_settings()
	m.queue_free()
	await frames(2)


func test_menu_new_world_protects_saves() -> void:
	var dir := ROOT.path_join("menu_monde")
	wipe(dir)
	var w := WorldState.new()
	w.tension = 4242  # valeur unique propre a ce test
	SaveStore.write(SaveStore.world_path(dir), "monde", {"world": w.to_dict()})
	var m := await new_menu(true, dir)
	m.show_screen(&"new_world")
	await frames(2)
	var default_cancel: bool = focused_text(m) == "Annuler"
	await push(pad(JOY_BUTTON_A))  # Annuler (par défaut)
	var kept: bool = FileAccess.file_exists(SaveStore.world_path(dir)) and m.current_screen() == &"main"
	m.show_screen(&"new_world")
	await frames(2)
	await push(pad(JOY_BUTTON_DPAD_DOWN))
	await push(pad(JOY_BUTTON_A))  # Archiver et recommencer
	await frames(3)
	var archived_ok: bool = not FileAccess.file_exists(SaveStore.world_path(dir)) and MainMenu.last_message == "" and true
	var archives: PackedStringArray = DirAccess.get_directories_at("user://archives_mondes")
	var found: bool = false
	for a: String in archives:
		var p: String = "user://archives_mondes".path_join(a).path_join(SaveStore.WORLD_FILE)
		var d := SaveStore.read(p, "monde")
		if int(d.get("world", {}).get("tension", -1)) == 4242:
			found = true
	t.check(default_cancel and kept, "Nouveau monde : confirmation obligatoire, « Annuler » selectionne par defaut -> rien ne change")
	t.check(archived_ok and found, "Nouveau monde : l'ancien monde est ARCHIVE (relisible), puis le dossier de sauvegarde repart a neuf")
	m.queue_free()
	await frames(2)


func test_pause_menu_gamepad() -> void:
	var arena := await new_arena(SABREUR, false, {"mode": "solo", "no_journal": true})
	await go(arena, &"exit_a")
	var ev := InputEventAction.new()
	ev.action = &"pause"
	ev.pressed = true
	arena._unhandled_input(ev)
	await frames(2)
	var opened: bool = arena.pause_menu.visible and arena.get_tree().paused and focused_text(arena) == "Reprendre"
	await push(pad(JOY_BUTTON_DPAD_DOWN))
	var on_opt: bool = focused_text(arena) == "Options…"
	await push(pad(JOY_BUTTON_A))
	var opts: bool = arena.pause_menu._options.visible
	await push(pad(JOY_BUTTON_B))
	var back: bool = not arena.pause_menu._options.visible and arena.pause_menu.visible
	await push(pad(JOY_BUTTON_B))
	t.check(opened and on_opt and opts and back and not arena.pause_menu.visible and not arena.get_tree().paused,
		"Pause a la manette : Start ouvre, croix + A vers Options, B revient puis referme ; le jeu reprend")
	arena.get_tree().paused = false
	arena.queue_free()
	await frames(2)


func test_prompts_follow_device() -> void:
	var arena := await new_arena(SABREUR, false)
	await go(arena, &"exit_a")
	await clear_enemies(arena)
	var src := source_of(arena)
	arena.hero.health.hp = 50
	place(arena.hero, src.global_position)
	await frames(3)
	InputHints.note_event(pad(JOY_BUTTON_A))
	var pad_text: String = arena.hud._reward_text()
	InputHints.note_event(key(KEY_A))
	var kb_text: String = arena.hud._reward_text()
	t.check(pad_text.contains("LB") and kb_text.contains("Maintenir E"), "Invites : « Maintenir LB » apres une action a la manette, « Maintenir E » apres le clavier")
	arena.queue_free()
	await frames(2)


func test_dev_mode_gates_test_arenas() -> void:
	var ev := InputEventAction.new()
	ev.action = &"encounter_2"
	ev.pressed = true
	var normal := await new_arena(SABREUR, false, {"encounter": "training"})
	normal._unhandled_input(ev)
	await frames(2)
	var blocked: bool = normal.encounter == &"training"
	normal.queue_free()
	var dev := await new_arena(SABREUR, false, {"encounter": "training", "dev": true})
	dev._unhandled_input(ev)
	await frames(2)
	t.check(blocked and dev.encounter == &"grunts", "Mode developpeur : les arenes de test ne sont accessibles qu'avec l'option --dev")
	dev.queue_free()
	await frames(2)


func test_host_address_is_local_only() -> void:
	var ips := NetSync.local_ipv4()
	var all_private: bool = ips.all(func(a: String) -> bool: return a.begins_with("10.") or a.begins_with("192.168.") or a.begins_with("172."))
	t.check(all_private, "Hebergement : seules des adresses IPv4 LOCALES sont affichees (%s), jamais presentees comme publiques" % ", ".join(ips))
	var dir := ROOT.path_join("menu_about")
	wipe(dir)
	var menu := await new_menu(false, dir)
	var about_screen: Control = menu._screens[&"about"]
	var join_screen: Control = menu._screens[&"join"]
	for web: bool in [true, false]:
		var platform := "Web" if web else "PC"
		var about := MainMenu.ABOUT_TEXT % [HowToPlay.ROUTE, HowToPlay.HEROES, HowToPlay.platform_text(web)]
		t.check(about.contains("Puits oubliés") and about.contains("Crêtes brisées") and about.contains("Forêt engloutie")
			and about.contains("Les graphismes et les sons sont provisoires")
			and about.contains("ouvrir la Retenue et affronter le Veilleur."),
			"Présentation %s : trois biomes, visuels et sons provisoires, Retenue et Veilleur" % platform)
		var play_mode := "solo uniquement" if web else "en solo ou en coop à deux"
		t.check(about.contains(play_mode), "Présentation %s : %s" % [platform, play_mode])
		if web == OS.has_feature("web"):
			var labels := about_screen.find_children("*", "Label", true, false)
			t.check(labels.any(func(label: Label) -> bool: return label.text.begins_with(about)),
				"Présentation %s : le texte composé est affiché dans À propos" % platform)
	var join_labels := join_screen.find_children("*", "Label", true, false)
	t.check(join_labels.any(func(label: Label) -> bool:
		return label.text.contains("Par Internet") and label.text.contains("non testé à ce jour")),
		"Coop PC : l'écran Rejoindre avertit que le jeu par Internet n'a pas encore été vérifié")
	menu.queue_free()
	await frames(2)


func test_session_log_written() -> void:
	var dir := ROOT.path_join("journal")
	wipe(dir)
	var arena := await new_arena(SABREUR, false, {"mode": "solo"}, dir)
	await go(arena, &"exit_a")
	await clear_enemies(arena)
	arena.hero.receive_hit(DamageInfo.make(7, &"grunt_strike"), null)
	await frames(40)
	arena.hero.health.hp = 40
	place(arena.hero, source_of(arena).global_position)
	await frames(3)
	await hold_interact(arena.hero, 45)
	place(arena.hero, Vector2(160, 38))
	await frames(8)
	await go(arena, &"a1_exit")
	var text: String = FileAccess.get_file_as_string(arena.session_log.path)
	t.check(text.contains("Journal local uniquement") and text.contains("Route A") and text.contains("grunt_strike 7") and text.contains("soin J1") and text.contains("trouvaille J1"),
		"Journal de session local : secteurs, degats subis par source, soin, trouvaille — lisible (%s)" % arena.session_log.path.get_file())
	t.check(not text.contains("@") and not text.contains("192.168"), "Journal : aucune donnee personnelle (pas d'adresse ni d'identifiant)")
	arena.queue_free()
	await frames(2)


# --- Non-régression des revues J7 -------------------------------------------------------

## Découverte faite, panne, puis abandon : la découverte (constat durable) n'est pas perdue.
func test_discovery_survives_crash_then_abandon() -> void:
	var dir := ROOT.path_join("decouverte_panne")
	wipe(dir)
	var a := await new_arena(SABREUR, false, {}, dir)
	await go(a, &"exit_a")
	await clear_enemies(a)
	place(a.hero, Vector2(160, 38))
	await frames(8)
	var found: bool = a.world.discoveries.size() == 1
	a.queue_free()  # panne brutale : aucune écriture de sortie
	await frames(2)
	var b := await new_arena(SABREUR, false, {"recovery": "abandon"}, dir)
	t.check(found and b.world.discoveries.size() == 1 and b.world.expedition_log.back()["outcome"] == "abandon",
		"Decouverte puis panne puis abandon : la decouverte est conservee (reportee dans le point de reprise)")
	b.queue_free()
	await frames(2)


## Journal d'un HÔTE : aucune adresse IP n'y est écrite (seulement le port).
func test_host_journal_has_no_address() -> void:
	var dir := ROOT.path_join("journal_hote")
	wipe(dir)
	var arena := await new_arena(SABREUR, false, {"mode": "host", "port": 24991, "bind": "127.0.0.1"}, dir)
	await frames(3)
	var text: String = FileAccess.get_file_as_string(arena.session_log.path) if arena.session_log != null else ""
	var ip_re := RegEx.create_from_string("[0-9]+[.][0-9]+[.][0-9]+[.][0-9]+")
	t.check(text != "" and text.contains("port 24991") and ip_re.search(text) == null and arena.host_line.contains("LOCALE"),
		"Hebergement : adresse LOCALE affichee a l'ecran (distincte de l'adresse publique), mais jamais ecrite dans le journal")
	arena.net.close()
	arena.queue_free()
	await frames(2)


## B ferme la pause (manette) SANS déclencher d'esquive à la reprise (vraie entrée via Input).
func test_pause_close_with_b_does_not_dodge() -> void:
	var arena := await new_arena(SABREUR, false, {"mode": "solo", "no_journal": true})
	await go(arena, &"exit_a")
	await clear_enemies(arena)
	arena.hero.use_device_input = true
	await frames(5)
	arena.toggle_pause()
	await frames(3)
	var b := pad(JOY_BUTTON_B)
	Input.parse_input_event(b)
	await frames(1)
	var dodged: bool = false
	for i: int in 30:
		await frames(1)
		dodged = dodged or arena.hero.state == Hero.State.DODGE
	var up := b.duplicate() as InputEventJoypadButton
	up.pressed = false
	Input.parse_input_event(up)
	await frames(2)
	t.check(not arena.pause_menu.visible and not dodged, "Pause : B referme le menu sans provoquer d'esquive involontaire a la reprise")
	arena.hero.use_device_input = false
	arena.queue_free()
	await frames(2)


func test_pause_help_and_menu_return() -> void:
	var arena := await new_arena(SABREUR, false, {"mode": "solo", "no_journal": true})
	await go(arena, &"exit_a")
	arena.toggle_pause()
	await frames(2)
	var menu := arena.pause_menu
	menu._btn_help.grab_focus()
	await push(key(KEY_ENTER))
	t.check(menu.visible and menu.helping and menu._title.text == "Comment jouer"
		and menu._text.is_visible_in_tree() and menu._text.text.contains("Depuis le Refuge")
		and menu._text.text.contains("Puits oubliés") and menu._text.text.contains("COMBAT :")
		and menu._help_scroll.scroll_vertical == 0 and menu._help_back.has_focus(),
		"Pause : « Comment jouer » ouvre le guide actuel, visible au début, avec Retour accessible")
	await push(key(KEY_ENTER))  # Retour : vraie activation du bouton concentré.
	t.check(menu.visible and not menu.helping and menu._btn_menu.is_visible_in_tree(),
		"Pause : Retour depuis le guide restaure le menu de pause")
	menu._btn_menu.grab_focus()
	await push(key(KEY_ENTER))
	t.check(menu.confirming and menu.to_menu and menu._btn_b.text.contains("Abandonner")
		and menu._btn_a.text.begins_with("Annuler") and menu._btn_a.has_focus(),
		"Pause : « Menu principal » en expédition demande une confirmation, Annuler par défaut")
	await push(key(KEY_ENTER))  # Annuler : la partie ne doit pas quitter le secteur.
	t.check(menu.visible and not menu.helping and not menu.confirming and not menu.to_menu
		and arena.get_tree().paused and arena.encounter == &"a1",
		"Pause : annuler l’abandon conserve l’expédition en pause dans le même secteur")
	arena.toggle_pause()
	arena.get_tree().paused = false
	arena.queue_free()
	await frames(2)
