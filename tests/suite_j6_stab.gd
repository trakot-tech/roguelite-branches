extends RefCounted
## Stabilisation J6 (arbitrages du joueur) :
## 1. fermeture volontaire en expédition = abandon (avertissement, annulable) ; pause ≠ abandon ;
##    panne brutale toujours éligible à la reprise (couverte par suite_j6) ;
## 2. depuis CHAQUE route, les trois comportements au carrefour sont naturellement possibles :
##    soutenir les défenseurs (frapper un assaillant), soutenir les assaillants (frapper un
##    défenseur), ne pas intervenir — en solo et en coop, par de VRAIS coups de bots.
## Le camp vient du premier engagement hostile ; l'issue de la bataille reste une donnée distincte.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node
var _summary: Array[String] = []


func run(runner: Node) -> void:
	t = runner
	for route: String in ["A", "B"]:
		for coop: bool in [false, true]:
			for behavior: String in ["defenseurs", "assaillants", "aucun"]:
				await test_camp_from_route(route, coop, behavior)
	print("  MESURE camps : " + " | ".join(_summary))
	await test_lookout_is_neutral()
	await test_pause_is_not_abandon()
	await test_quit_cancel_then_confirm()
	await test_window_close_asks_confirmation()
	await test_quit_outside_expedition()


func frames(n: int) -> void:
	await t._frames(n)


func new_arena(save_dir: String, coop: bool, data: HeroData = SABREUR) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = save_dir
	arena.quit_after_abandon = false
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	if coop:
		arena.spawn_guest(&"mage")
		arena.load_sector(SectorDefs.START)
		await frames(2)
	return arena


func wipe(d: String) -> void:
	if DirAccess.dir_exists_absolute(d):
		for f: String in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))


func go(arena: TestArena, gate_id: StringName) -> void:
	arena._take_gate(arena.gate_by_id(gate_id))
	await frames(2)


## Où se rend le joueur qui veut frapper tel camp, selon sa route d'arrivée (intention du joueur ;
## la cible réelle est choisie par le bot parmi les combattants de ce camp, à sa portée).
func _approach(route: String, target_is_defender: bool) -> Array[Vector2]:
	var out: Array[Vector2] = []
	if route == "A":
		out.append(Vector2(380, 320) if target_is_defender else Vector2(560, 320))
	else:
		# Route B (au sol, à l'est) : le guetteur des défenseurs est sur la passerelle est.
		out.append(Vector2(870, 264) if target_is_defender else Vector2(800, 320))
	return out


func test_camp_from_route(route: String, coop: bool, behavior: String) -> void:
	var arena := await new_arena("", coop, MAGE if (behavior == "assaillants" and not coop) else SABREUR)
	await go(arena, &"exit_a" if route == "A" else &"exit_b")
	await go(arena, &"a1_exit" if route == "A" else &"b1_exit")
	var st := arena.conflict
	var target: StringName = &""
	if behavior == "defenseurs":
		target = st.attacker
	elif behavior == "assaillants":
		target = st.defender
	var bots: Array[HeroBot] = []
	for h: Hero in arena.present_heroes():
		h.health.grant_invulnerability(1000.0)
		var bot := HeroBot.new()
		bot.hero = h
		bot.nav_arena = arena
		bot.noise_seed = h.player_slot
		bot.engage_faction = target
		arena.add_child(bot)
		var pts: Array[Vector2] = []
		if target != &"":
			pts = _approach(route, target == st.defender)
		else:
			bot.offense_enabled = false  # ne pas intervenir = ne frapper personne
		bot.set_plan(pts, &"")
		bots.append(bot)
	var n: int = 0
	while not st.resolved and n < 60 * 90:
		await frames(1)
		n += 1
	var label: String = "route %s %s, %s" % [route, "coop" if coop else "solo", behavior]
	var contexte := {"mode": "coop hors ligne" if coop else "solo",
		"seed": str(arena.world.world_seed), "heros": ", ".join(arena.present_heroes().map(func(h: Hero) -> String: return String(h.data.hero_id))),
		"route": route, "camp": String(st.alignment), "cible": "aucune" if target == &"" else ("assaillants" if target == st.attacker else "défenseurs")}
	_summary.append("%s -> camp %s (%s), vainqueur %s" % [label, st.alignment, st.alignment_cause, st.winner])
	if target == &"":
		t.check(st.resolved and st.alignment_cause == "inaction" and st.alignment == st.attacker and st.winner == st.attacker,
			"Carrefour (%s) : sans intervention, les assaillants l'emportent ; soutien de fait aux assaillants, chef = celui des defenseurs" % label, contexte)
	else:
		var first: StringName = st.first_engagement.get("target", &"")
		t.check(st.alignment_cause == "engagement" and first == target and st.alignment == WorldState.opposing(target) and st.boss_faction() == target,
			"Carrefour (%s) : premier coup volontaire sur les %s -> camp %s, chef adverse = %s (vainqueur de la bataille, donnee distincte : %s)" % [label, target, st.alignment, st.boss_faction(), st.winner], contexte)
	for b: HeroBot in bots:
		b.queue_free()
	arena.queue_free()
	await frames(2)


## Guetteur : n'attaque pas une équipe indécise à son contact ; ne garde pas la réserve (la
## garnison tombée = réserve pillée, guetteur vivant ou non).
func test_lookout_is_neutral() -> void:
	var arena := await new_arena("", false)
	await go(arena, &"exit_b")
	await go(arena, &"b1_exit")
	var st := arena.conflict
	var lk: FactionUnit = null
	for u: FactionUnit in arena.conflict_director.units:
		if u.lookout:
			lk = u
	var h := arena.hero
	h.global_position = lk.global_position + Vector2(-20, 0)
	h.velocity = Vector2.ZERO
	var hp0: int = h.health.hp
	await frames(120)
	var calm: bool = h.health.hp == hp0 and lk.current == null and absf(lk.global_position.x - TestArena.ENCOUNTERS[SectorDefs.CONVERGENCE]["platforms"][9].get_center().x) < 80.0
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u) and u.faction == st.defender and not u.lookout and u.is_alive():
			u.receive_hit(DamageInfo.make(9999, &"t"), null)
	await frames(5)
	t.check(lk != null and calm, "Guetteur des defenseurs : sur la passerelle est, il ne frappe pas une equipe indecise a son contact")
	t.check(st.resolved and st.sacked and st.winner == st.attacker and lk.is_alive(), "Guetteur : il ne garde pas la reserve (garnison tombee -> reserve pillee, guetteur vivant)")
	arena.queue_free()
	await frames(2)


## Pause : le monde s'arrête (solo), rien n'est écrit ni abandonné ; reprendre continue l'expédition.
func test_pause_is_not_abandon() -> void:
	var dir := "user://test_j6_stab/pause"
	wipe(dir)
	var arena := await new_arena(dir, false)
	await go(arena, &"exit_a")
	var before := FileAccess.get_file_as_string(SaveStore.recovery_path(dir))
	var pos0: Vector2 = arena.hero.global_position
	arena.hero.global_position += Vector2(0, -60)  # en l'air : il tomberait si le monde tournait
	var y0: float = arena.hero.global_position.y
	arena.toggle_pause()
	await frames(30)
	var frozen: bool = arena.get_tree().paused and absf(arena.hero.global_position.y - y0) < 0.5 and arena.pause_menu.visible and not arena.pause_menu.confirming
	arena.toggle_pause()
	await frames(30)
	var resumed: bool = not arena.get_tree().paused and arena.hero.global_position.y > y0 + 10.0
	var after := FileAccess.get_file_as_string(SaveStore.recovery_path(dir))
	t.check(frozen and resumed and arena.encounter == &"a1" and before == after and arena.world.expedition_log.is_empty(),
		"Pause (solo) : le monde s'arrete, aucune ecriture, aucun abandon ; reprendre continue l'expedition au meme endroit")
	arena.hero.global_position = pos0
	arena.queue_free()
	await frames(2)


## Quitter : avertissement ; annuler = rien ne change ; confirmer = abandon (échec), monde sauvegardé,
## point de reprise effacé, aucun PV ni objet rendu.
func test_quit_cancel_then_confirm() -> void:
	var dir := "user://test_j6_stab/quit"
	wipe(dir)
	var arena := await new_arena(dir, false)
	await go(arena, &"exit_a")
	arena.hero.loadout.add(&"echo_frappe")
	arena.toggle_pause()
	await frames(2)
	arena.pause_menu._on_b()  # « Quitter le jeu… » -> confirmation
	await frames(2)
	var warned: bool = arena.pause_menu.confirming and arena.pause_menu._text.text.contains("ABANDONNE") and arena.quit_is_abandon()
	arena.pause_menu._on_a()  # Annuler
	await frames(5)
	var cancelled: bool = not arena.pause_menu.visible and arena.encounter == &"a1" and FileAccess.file_exists(SaveStore.recovery_path(dir)) and arena.world.expedition_log.is_empty()
	var resolved0: int = arena.world.conflicts_resolved
	arena.toggle_pause()
	arena.pause_menu._on_b()
	arena.pause_menu._on_b()  # « Quitter et abandonner l'expédition »
	await frames(3)
	var last: Dictionary = arena.world.expedition_log.back() if not arena.world.expedition_log.is_empty() else {}
	var saved := SaveStore.read(SaveStore.world_path(dir), "monde")
	t.check(warned and cancelled, "Quitter en expedition : avertissement clair (« abandonne », compte comme un echec) ; Annuler -> rien ne change")
	t.check(last.get("outcome", "") == "abandon" and bool(last.get("volontaire", false)) and arena.world.conflicts_resolved == resolved0 + 1 \
			and not FileAccess.file_exists(SaveStore.recovery_path(dir)) and int((saved.get("world", {}) as Dictionary).get("expeditions_started", 0)) >= 1 \
			and arena.hero.loadout.relics.is_empty(),
		"Fermeture volontaire confirmee : abandon compte comme un echec, consequences appliquees une fois, monde sauvegarde, point de reprise efface (rien a « reprendre »), reliques perdues")
	arena.queue_free()
	await frames(2)


func test_window_close_asks_confirmation() -> void:
	var dir := "user://test_j6_stab/close"
	wipe(dir)
	var arena := await new_arena(dir, false)
	await go(arena, &"exit_b")
	arena._notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	await frames(2)
	var asked: bool = arena.pause_menu.visible and arena.pause_menu.confirming and arena.pause_menu._btn_a.has_focus()
	arena.pause_menu._on_a()
	await frames(2)
	t.check(asked and arena.encounter == &"b1" and FileAccess.file_exists(SaveStore.recovery_path(dir)),
		"Fermeture de la fenetre (croix, Alt+F4) : confirmation demandee, « Annuler » selectionne par defaut ; annuler garde l'expedition")
	arena.queue_free()
	await frames(2)


func test_quit_outside_expedition() -> void:
	var arena := await new_arena("", false)
	t.check(not arena.quit_is_abandon() and not arena.quit_warning().contains("ABANDONNE"), "Quitter au refuge : pas un abandon (monde deja sauvegarde)")
	arena.queue_free()
	await frames(2)
