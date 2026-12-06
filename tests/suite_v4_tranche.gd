extends RefCounted
## Refonte V4, lot J1 : première tranche du nouveau déroulé (essai, solo).
## Refuge → les Puits (route A) → antre du boss → fin du contenu disponible, sans aucune communauté.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	_check_menu()
	_check_no_elites()
	await _check_slice()
	await _check_old_menu_flow()


func _frames(n: int) -> void:
	await t._frames(n)


func _wipe(d: String) -> void:
	if DirAccess.dir_exists_absolute(d):
		for f: String in DirAccess.get_files_at(d):
			DirAccess.remove_absolute(d.path_join(f))


func _new_arena(save_dir: String, biomes: bool) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.save_dir = save_dir
	arena.quit_after_abandon = false
	arena.biome_mode = biomes
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await _frames(2)
	return arena


func _go(arena: TestArena, gate_id: StringName) -> void:
	arena._take_gate(arena.gate_by_id(gate_id))
	await _frames(2)


func _check_menu() -> void:
	var cfg: Dictionary = MainMenu.REFONTE_CONFIG
	t.check(cfg["biomes"] == true and cfg["mode"] == "solo" and String(cfg["save_dir"]) != MainMenu.SAVE_DIR
		and String(cfg["save_dir"]) != "" and cfg["guide"] == false,
		"V4 tranche : le bouton du menu lance le nouveau déroulé en solo, dans une sauvegarde à part")


func _check_slice() -> void:
	var dir := "user://test_v4_tranche/puits"
	_wipe(dir)
	var bestiary_was: bool = Bestiary.enabled
	Bestiary.enabled = true  # le lanceur le coupe pour les anciennes suites ; la refonte en a besoin
	var arena := await _new_arena(dir, true)
	var to_puits: SectorGate = arena.gate_by_id(&"exit_a")
	var to_cretes: SectorGate = arena.gate_by_id(&"exit_b")
	var to_foret: SectorGate = arena.gate_by_id(&"exit_c")
	t.check(to_foret != null and not to_foret.is_open and "Forêt" in String(to_foret.data["label"])
		and "à venir" in String(to_foret.data["label"]) and int(arena.run.get("corruption", -1)) == 0,
		"V4 tranche : trois sorties au refuge (Forêt fermée « à venir »), corruption de l'expédition à zéro")
	t.check(arena.biome_run and arena.conflict == null and to_puits.is_open and not to_cretes.is_open
		and "Puits" in String(to_puits.data["label"]) and "à venir" in String(to_cretes.data["label"]),
		"V4 tranche : au refuge, les Puits sont ouverts, les Crêtes fermées et annoncées « à venir »")
	t.check(SectorDefs.SECTORS[SectorDefs.START]["gates"][1]["label"] == "B : Basses terres →",
		"V4 tranche : la définition de l'ancien refuge n'est pas modifiée")
	await _go(arena, &"exit_a")
	var snap: Dictionary = SaveStore.read(SaveStore.recovery_path(dir), "reprise")
	t.check(arena.encounter == &"a1" and arena.conflict == null and arena.expedition_live()
		and String(snap.get("flow", "")) == "biomes" and String(arena.run.get("biome", "")) == "biome_puits",
		"V4 tranche : route des Puits, expédition en cours sans conflit, reprise du nouveau déroulé")
	_check_puits_fauna(arena)
	await _check_miniboss_soul(arena)
	_check_bonus_relics(arena)
	var exit: SectorGate = arena.gate_by_id(&"a1_exit")
	t.check(exit != null and exit.data["to"] == SectorDefs.LAIR, "V4 tranche : la route des Puits mène à l'antre du boss (pas au carrefour)")
	await _go(arena, &"a1_exit")
	t.check(arena.encounter == SectorDefs.LAIR and arena.conflict == null and arena.tier_boss is Geolier
		and arena.hud.encounter_name.begins_with("Antre") and not arena.tier_boss.show_banner
		and not arena.tier_boss.boss_title().begins_with("Chef"),
		"V4 tranche : l'antre accueille le boss des Puits, sans épisode de conflit")
	var back: SectorGate = arena.gate_by_id(&"lair_return")
	t.check(back != null and not back.is_open, "V4 tranche : le retour au refuge reste fermé avant la victoire")
	var chiefs_before: int = arena.world.tier_boss_defeats
	var boss := arena.tier_boss
	var n: int = 0
	while is_instance_valid(boss) and boss.is_alive() and n < 40:
		boss.receive_hit(DamageInfo.from_player(1, 400, &"test"), null)
		await _frames(6)
		n += 1
	await _frames(10)
	t.check(back.is_open and String(arena.run.get("biome_boss_defeated", "")) == "boss_geolier"
		and arena.world.tier_boss_defeats == chiefs_before and String(arena.run.get("chief_defeated", "")) == "",
		"V4 tranche : boss vaincu, retour ouvert, aucun palier ni chef de communauté enregistré")
	var boss_relic: bool = false
	for node: Node in arena.actors.get_children():
		var ped := node as RewardPedestal
		if ped != null and ped.offer_kind == &"bonus" and ped.offer_id == &"clef_du_geolier":
			boss_relic = true
	t.check(boss_relic, "V4 tranche : la victoire offre la relique du boss (Clef du Geôlier)")
	var hh: Hero = arena.get_node("Hero")
	hh.add_stat_relic(&"clef_du_geolier")
	t.check("Clef du Geôlier" in arena.hud._loadout_text(), "V4 tranche : les reliques simples s'affichent à l'écran")
	await _go(arena, &"lair_return")
	var last: Dictionary = arena.world.expedition_log[-1] if not arena.world.expedition_log.is_empty() else {}
	t.check(arena.encounter == SectorDefs.START and String(last.get("outcome", "")) == "fin_contenu"
		and "FIN DU CONTENU DISPONIBLE" in arena.hud.banner and "Le boss final est à venir" in arena.hud.banner
		and String((arena._clan_report.get("report", {}) as Dictionary).get("title", "")) == "FIN DU CONTENU DISPONIBLE"
		and arena.hud.report_panel != null,
		"V4 tranche : retour = fin du contenu disponible, jamais présentée comme une victoire finale")
	t.check(arena.biome_run and arena.conflict == null and hh.stat_relics.is_empty(),
		"V4 tranche : l'expédition suivante repart dans le nouveau déroulé, sans les reliques de la précédente")
	Bestiary.enabled = bestiary_was
	arena.queue_free()
	await _frames(2)


## Refonte : la route des Puits place exactement les monstres tirés par le bestiaire des Puits.
func _check_puits_fauna(arena: TestArena) -> void:
	var drawn: Array = arena.last_fauna.get("beasts", [])
	var placed: Array[StringName] = []
	var wrong: bool = false
	for c: Node in arena.actors.get_children():
		var bst := c as Beast
		if bst == null or bst == arena.biome_miniboss:
			continue
		placed.append(bst.species)
		wrong = wrong or not (BiomeFauna.BIOMES[&"biome_puits"]["species"] as Dictionary).has(bst.species) \
			or bst.variant == Beast.Variant.ELITE
	var expected: Array[StringName] = []
	for b: Dictionary in drawn:
		expected.append(b["kind"])
	placed.sort()
	expected.sort()
	t.check(Bestiary.active() and placed == expected and not wrong,
		"V4 tranche : la route des Puits place les %d monstres tirés dans le bestiaire des Puits, sans élite" % placed.size())
	var spots: Array = []
	for i: int in 6:
		spots.append(Vector2(100 + 80 * i, 320))
	var some: int = 0
	for s: int in 50:
		some += (BiomeFauna.compose(&"biome_puits", spots, 1, s)["beasts"] as Array).size()
	t.check(some > 0, "V4 tranche : le bestiaire des Puits produit bien des monstres au premier secteur")


## Refonte : le mini-boss facultatif des Puits garde une âme de la quête ; il ne bloque pas la sortie.
func _check_miniboss_soul(arena: TestArena) -> void:
	var mb: Beast = arena.biome_miniboss
	t.check(mb is MiniBossPuits and arena.profile.souls_count() == 0
		and not arena.profile.to_dict().has("reaper_quest"),
		"V4 tranche : le mini-boss des Puits est dans la route ; profil sans âme écrit comme avant")
	# Facultatif : tous les autres ennemis vaincus, la sortie s'ouvre alors que le mini-boss vit encore.
	for i: int in 60:
		var left: Array[Enemy] = []
		for c: Node in arena.actors.get_children():
			var e := c as Enemy
			if e != null and e != mb and e.is_alive() and e.is_in_group(&"enemies"):
				left.append(e)
		if left.is_empty():
			break
		for e: Enemy in left:
			e.receive_hit(DamageInfo.from_player(1, 400, &"test"), null)
		await _frames(2)
	await _frames(4)
	t.check(arena.gate_by_id(&"a1_exit").is_open and is_instance_valid(mb) and mb.is_alive(),
		"V4 tranche : la sortie s'ouvre sans vaincre le mini-boss (il est facultatif)")
	var n: int = 0
	while is_instance_valid(mb) and mb.is_alive() and n < 40:
		mb.receive_hit(DamageInfo.from_player(1, 400, &"test"), null)
		await _frames(2)
		n += 1
	var saved: Dictionary = SaveStore.read(arena.profile_path, PlayerProfile.KIND)
	t.check(arena.profile.souls_count() == 1 and arena.biome_miniboss == null and "1/3" in arena.hud.banner
		and PlayerProfile.from_dict(saved).souls_count() == 1 and not arena.profile.faucheuse_unlocked(),
		"V4 tranche : mini-boss vaincu = 1 âme sur 3, enregistrée dans le profil ; Faucheuse toujours verrouillée")
	arena._on_biome_miniboss_defeated(null, &"biome_puits", &"mini_boss_puits")
	t.check(arena.profile.souls_count() == 1 and "déjà" in arena.hud.banner,
		"V4 tranche : battre à nouveau le mini-boss ne donne pas une 2e âme")


## Refonte : le butin propose des reliques à bonus simples (jamais les anciennes), qui changent les
## statistiques, survivent à la reprise et ne sont jamais en double.
func _check_bonus_relics(arena: TestArena) -> void:
	var h: Hero = arena.get_node("Hero")
	var kinds: Dictionary = {}
	var old_relic: bool = false
	for i: int in 40:
		var o: Dictionary = arena.roll_offer(h)
		kinds[o.get("kind", &"")] = true
		if o.get("kind", &"") == &"bonus":
			var d: Dictionary = RelicStats.definition(o["id"])
			old_relic = old_relic or d.is_empty() or d.has("boss_id")
		old_relic = old_relic or o.get("kind", &"") == &"relic"
	t.check(kinds.has(&"bonus") and not old_relic,
		"V4 tranche : le butin de la refonte propose des reliques à bonus simples (ni anciennes, ni de boss)")
	var power_before: float = float(h.stats[&"power"])
	var added: bool = h.add_stat_relic(&"eclat_de_silex")
	var twice: bool = h.add_stat_relic(&"eclat_de_silex")
	var wrong_hero: bool = h.add_stat_relic(&"verre_de_voile")  # réservée au Mage
	t.check(added and not twice and not wrong_hero and is_equal_approx(float(h.stats[&"power"]), power_before + 0.04),
		"V4 tranche : relique « Éclat de silex » = +4 % de dégâts, pas de doublon, réservée respectée")
	var snap: Dictionary = arena.hero_snapshot(h)
	h.stat_relics.clear()
	h.refresh_stats()
	arena.apply_hero_snapshot(h, snap)
	t.check(h.stat_relics == [&"eclat_de_silex"] and is_equal_approx(float(h.stats[&"power"]), power_before + 0.04),
		"V4 tranche : les reliques simples survivent à une reprise après panne")
	var p := RewardPedestal.new()
	p.setup(h.player_slot, &"bonus", &"sablier_de_poche")
	t.check(p.offer_name() == "Sablier de poche" and "recharge" in p.offer_desc(),
		"V4 tranche : le socle de récompense affiche le nom et l'effet de la relique simple")
	p.free()
	h.stat_relics.clear()
	h.refresh_stats()


## Refonte : aucun élite (Q72) ; l'ancien jeu garde exactement ses tirages.
func _check_no_elites() -> void:
	var spots: Array = []
	for i: int in 6:
		spots.append(Vector2(100 + 80 * i, 320))
	var elites_old: int = 0
	var elites_new: int = 0
	var same_default: bool = true
	for s: int in 200:
		var old: Dictionary = Bestiary.compose(spots, 2, s, 40)
		var neu: Dictionary = Bestiary.compose(spots, 2, s, 40, false)
		same_default = same_default and old == Bestiary.compose(spots, 2, s, 40, true)
		for b: Dictionary in old["beasts"]:
			elites_old += 1 if int(b["variant"]) == 1 else 0
		for b: Dictionary in neu["beasts"]:
			elites_new += 1 if int(b["variant"]) == 1 else 0
	t.check(elites_new == 0 and elites_old > 0 and same_default,
		"V4 tranche : aucun élite dans la refonte (ancien jeu : %d élites sur 200 tirages, inchangé)" % elites_old)


## Sans le bouton de la refonte, rien ne change : carrefour au bout de la route A, conflit en place.
func _check_old_menu_flow() -> void:
	var dir := "user://test_v4_tranche/ancien"
	_wipe(dir)
	var arena := await _new_arena(dir, false)
	t.check(not arena.biome_run and arena.conflict != null and arena.gate_by_id(&"exit_b").is_open
		and arena.gate_by_id(&"exit_c") == null,
		"V4 tranche : sans la refonte, le refuge garde ses deux routes ouvertes et le conflit")
	await _go(arena, &"exit_a")
	t.check(arena.gate_by_id(&"a1_exit").data["to"] == SectorDefs.CONVERGENCE,
		"V4 tranche : sans la refonte, la route A mène toujours au carrefour")
	arena.queue_free()
	await _frames(2)
