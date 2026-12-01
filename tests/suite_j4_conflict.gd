extends RefCounted
## Tests J4 : conflit des communautés (hors réseau ; la réplication est testée à deux instances).
## Règles [V] vérifiées : découverte naturelle, assaillants vainqueurs sans intervention, camp fixé
## par le premier engagement hostile volontaire (arbitrage déterministe), fuite sans effet sur le
## camp, trois données distinctes (issue / camp / hostilité), récurrence avec conséquences
## persistantes, boss = camp opposé (pour J5), aucun surnaturel à la première expédition.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const WATCH_POS := Vector2(60, 96)

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_world_and_expedition_data_are_separate()
	test_arbitration_rules()
	await test_discovery_and_no_intervention()
	await test_neutral_heroes_untouched()
	await test_involuntary_damage_does_not_engage()
	await test_support_defenders_by_combat(SABREUR)
	await test_support_attackers_by_combat(MAGE)
	await test_retreat_keeps_alignment()
	await test_allied_friendly_fire()
	await test_inaction_does_not_make_enemies()
	await test_reserve_reflects_world()
	test_water_economy_never_runs_dry()
	await test_detached_episode_not_persisted()
	await test_simultaneous_engagement_coop()
	await test_guest_engagement_binds_team()
	await test_hero_deaths_during_conflict()
	await test_recurrence_and_persistence()
	await test_supernatural_schedule()


func frames(n: int) -> void:
	await t._frames(n)


func new_arena(coop: bool = false, data: HeroData = SABREUR) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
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


## Entre dans le carrefour comme une vraie expédition (via la route A), équipe à l'observatoire.
func enter_conflict(arena: TestArena) -> ConflictState:
	arena.load_sector(&"a1")
	arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	await frames(2)
	for h: Hero in arena.present_heroes():
		h.global_position = WATCH_POS + Vector2(20 * (h.player_slot - 1), 0)
		h.velocity = Vector2.ZERO
	return arena.conflict


func units_of(arena: TestArena, f: StringName, role: int = -1) -> Array[FactionUnit]:
	var out: Array[FactionUnit] = []
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u) and u.is_alive() and u.faction == f and (role < 0 or u.role == role):
			out.append(u)
	return out


func player_hit(unit: FactionUnit, slot: int, amount: int = 4) -> bool:
	return unit.receive_hit(DamageInfo.from_player(slot, amount, &"test"), null)


func wait_resolved(arena: TestArena, seconds: float) -> bool:
	var n: int = 0
	while not arena.conflict.resolved and n < int(seconds * 60.0):
		await frames(1)
		n += 1
	return arena.conflict.resolved


# --- Données ------------------------------------------------------------------

func test_world_and_expedition_data_are_separate() -> void:
	var w := WorldState.new()
	var start: Dictionary = w.begin_expedition()
	var plan: Dictionary = start["conflict"]
	t.check(plan["attacker"] == WorldState.CRETES and plan["defender"] == WorldState.PUITS and not start["supernatural_intro"],
		"Monde : premiere expedition -> les Cretes (assoiffees) pillent la reserve du Puits, aucun surnaturel")
	t.check(int(plan["raiders"]) > int(plan["garrison"]), "Monde : les assaillants n'attaquent qu'en superiorite numerique (%d contre %d)" % [plan["raiders"], plan["garrison"]])
	var c := ConflictState.new()
	c.setup(plan)
	c.alignment = WorldState.PUITS
	c.alignment_cause = "engagement"
	c.team_hits[WorldState.CRETES] = 2
	c.loads = 2
	c.attacker_losses = 1
	c.resolve(WorldState.CRETES, "offscreen")
	var before_p: int = w.water(WorldState.PUITS)
	w.apply_conflict(c.result())
	t.check(w.water(WorldState.PUITS) == before_p - 2 * WorldState.WATER_PER_LOAD and w.water(WorldState.CRETES) > 18,
		"Monde : l'eau volee passe d'une communaute a l'autre (Puits %d -> %d)" % [before_p, w.water(WorldState.PUITS)])
	t.check(w.attitude(WorldState.CRETES) < 0 and w.attitude(WorldState.PUITS) > 0 and w.tension == 1,
		"Monde : rapports memorises (rancune des Cretes frappees, reconnaissance du Puits, tension entre communautes)")
	var copy := WorldState.from_dict(w.to_dict())
	t.check(copy.to_dict() == w.to_dict(), "Monde : donnees persistantes serialisables a l'identique (pret pour la sauvegarde J6)")
	t.check(not w.to_dict().has("alignment") and not w.to_dict().has("winner"),
		"Separation : camp soutenu et issue de bataille restent des donnees d'expedition (absentes du monde, sauf historique)")


func test_arbitration_rules() -> void:
	var plan := WorldState.new().plan_conflict()
	var a := ConflictState.new()
	a.setup(plan)
	a.arbitrate([{"slot": 2, "target": a.defender}, {"slot": 1, "target": a.attacker}] as Array[Dictionary], 10)
	t.check(a.alignment == a.defender and a.first_engagement["slot"] == 1 and a.overruled.size() == 1,
		"Arbitrage T-06 : meme image, J1 frappe les assaillants et J2 les defenseurs -> J1 prioritaire, camp unique (defenseurs), J2 journalise")
	var b := ConflictState.new()
	b.setup(plan)
	b.arbitrate([{"slot": 1, "target": b.defender}, {"slot": 2, "target": b.attacker}] as Array[Dictionary], 10)
	t.check(b.alignment == b.attacker, "Arbitrage T-06 : roles inverses -> toujours J1 prioritaire (camp assaillants)")
	var c := ConflictState.new()
	c.setup(plan)
	c.arbitrate([{"slot": 1, "target": c.defender}, {"slot": 1, "target": c.defender}, {"slot": 1, "target": c.attacker}] as Array[Dictionary], 3)
	t.check(c.alignment == c.attacker, "Arbitrage : un coup de zone touchant les deux camps -> camp le plus frappe (2 defenseurs contre 1 assaillant)")
	var d := ConflictState.new()
	d.setup(plan)
	d.arbitrate([{"slot": 1, "target": d.defender}, {"slot": 1, "target": d.attacker}] as Array[Dictionary], 3)
	t.check(d.alignment == d.defender, "Arbitrage : egalite stricte -> regle fixe (cible assaillants -> soutien des defenseurs)")
	d.arbitrate([{"slot": 1, "target": d.defender}] as Array[Dictionary], 9)
	t.check(d.alignment == d.defender and int(d.first_engagement["tick"]) == 3, "Arbitrage : un engagement plus tardif ne reecrit jamais le camp")


# --- Bataille réelle --------------------------------------------------------------

func test_discovery_and_no_intervention() -> void:
	var arena := await new_arena()
	t.check(not bool(arena.run["supernatural_intro"]), "Premiere expedition : aucune manifestation surnaturelle programmee")
	var st := await enter_conflict(arena)
	t.check(st != null and not st.resolved and units_of(arena, st.attacker).size() > 0 and units_of(arena, st.defender).size() > 0 and not st.is_engaged(),
		"Decouverte : a l'arrivee dans le carrefour, l'attaque est deja en cours, equipe indecise, aucun choix propose")
	await frames(120)
	var fighting: bool = arena.conflict_director.units.any(func(u: FactionUnit) -> bool: return is_instance_valid(u) and u.health.hp < u.health.max_hp)
	t.check(fighting, "Decouverte : les deux communautes combattent sans les joueurs (degats deja echanges en 2 s)")
	var done := await wait_resolved(arena, 90.0)
	t.check(done and st.winner == st.attacker and st.resolved_where == "battle", "Sans intervention : les assaillants l'emportent sur place (%s)" % st.winner)
	t.check(st.alignment == st.attacker and st.alignment_cause == "inaction" and st.boss_faction() == st.defender,
		"Sans intervention : soutien de fait aux assaillants -> futur boss = chef des defenseurs")
	t.check(arena.hud.banner.contains("emportent"), "Sans intervention : issue annoncee par un fait du monde (%s)" % arena.hud.banner)
	t.check(arena.world.conflicts_resolved == 1 and arena.world.water(st.defender) < 70, "Sans intervention : consequences persistantes appliquees au monde")
	arena.queue_free()
	await frames(2)


func test_neutral_heroes_untouched() -> void:
	var arena := await new_arena()
	var st := await enter_conflict(arena)
	# Héros indécis planté au milieu de la mêlée : aucune communauté ne s'en prend à lui.
	arena.hero.global_position = Vector2(400, 320)
	await frames(360)
	t.check(arena.hero.health.hp == arena.hero.health.max_hp and not st.is_engaged(),
		"Indecis : un heros au milieu de la bataille n'est jamais vise (PV intacts apres 6 s)")
	arena.queue_free()
	await frames(2)


func test_involuntary_damage_does_not_engage() -> void:
	var arena := await new_arena()
	var st := await enter_conflict(arena)
	var u: FactionUnit = units_of(arena, st.defender)[0]
	u.receive_hit(DamageInfo.make(5, &"ronces"), null)  # environnement / autre unité : slot 0
	await frames(2)
	t.check(not st.is_engaged() and int(st.team_hits[st.defender]) == 0, "Engagement : degats de l'environnement ou d'une autre unite -> aucun camp attribue")
	arena.queue_free()
	await frames(2)


func test_support_defenders_by_combat(data: HeroData) -> void:
	var arena := await new_arena(false, data)
	var st := await enter_conflict(arena)
	arena.hero.global_position = Vector2(560, 320)
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.engage_faction = st.attacker
	arena.add_child(bot)
	var n: int = 0
	while not st.is_engaged() and n < 600:
		await frames(1)
		n += 1
	t.check(st.alignment == st.defender and st.alignment_cause == "engagement" and int(st.first_engagement.get("slot", 0)) == 1,
		"Intervention (%s) : premier coup sur un assaillant -> l'equipe soutient les defenseurs" % data.display_name)
	await frames(2)
	var att: FactionUnit = units_of(arena, st.attacker)[0] if not units_of(arena, st.attacker).is_empty() else null
	var dfd: FactionUnit = units_of(arena, st.defender)[0] if not units_of(arena, st.defender).is_empty() else null
	# Règle des factions (01/12) : les défenseurs ne s'affichent alliés que s'ils ont VU l'aide (témoin à portée).
	var dfd_ok: bool = dfd == null or dfd.mark == (1 if st.knows_help(st.defender) else 0)
	t.check(att != null and att.mark == -1 and dfd_ok and st.boss_faction() == st.attacker,
		"Intervention : bascule observable (assaillants hostiles, defenseurs allies), futur boss = chef des assaillants")
	t.check(arena.hud.banner.contains("prennent pour cible"), "Intervention : bascule annoncee par un fait, sans dialogue (%s)" % arena.hud.banner)
	var done := await wait_resolved(arena, 90.0)
	t.check(done and st.alignment == st.defender, "Intervention (%s) : bataille terminee (%s l'emporte), camp inchange" % [data.display_name, st.winner])
	arena.queue_free()
	await frames(2)


func test_support_attackers_by_combat(data: HeroData) -> void:
	var arena := await new_arena(false, data)
	var st := await enter_conflict(arena)
	arena.hero.global_position = Vector2(200, 320)
	var bot := HeroBot.new()
	bot.hero = arena.hero
	bot.engage_faction = st.defender
	arena.add_child(bot)
	var done := await wait_resolved(arena, 90.0)
	t.check(st.alignment == st.attacker and st.alignment_cause == "engagement" and st.boss_faction() == st.defender,
		"Intervention (%s) : attaquer les defenseurs -> soutien des assaillants, futur boss = chef des defenseurs" % data.display_name)
	t.check(done and st.winner == st.attacker, "Intervention (%s) : avec l'aide de l'equipe, les assaillants l'emportent (%.0f s)" % [data.display_name, arena.conflict_director.elapsed])
	arena.queue_free()
	await frames(2)


func test_retreat_keeps_alignment() -> void:
	var arena := await new_arena()
	var st := await enter_conflict(arena)
	var raider: FactionUnit = units_of(arena, st.attacker, FactionUnit.Role.RAIDER)[0]
	player_hit(raider, 1)
	await frames(2)
	t.check(st.alignment == st.defender, "Retraite : un seul coup sur un assaillant suffit a engager l'equipe (defenseurs)")
	# L'équipe s'enfuit immédiatement vers le repaire : la bataille se termine sans elle.
	var foot := RunGraph.gate_foot(arena.gate_by_id(&"to_lair").data)
	arena.hero.global_position = foot
	arena.hero.velocity = Vector2.ZERO
	await frames(int(SectorGate.HOLD_TIME * 60.0) + 10)
	t.check(arena.encounter == SectorDefs.LAIR and st.resolved and st.resolved_where == "offscreen",
		"Retraite : en quittant le carrefour, l'episode se resout hors presence")
	t.check(st.winner == st.attacker and st.alignment == st.defender and int(st.team_hits[st.attacker]) == 1,
		"Retraite : trois donnees distinctes -> assaillants vainqueurs, equipe toujours alliee des defenseurs, rancune des assaillants")
	t.check(st.boss_faction() == st.attacker and arena.hud.encounter_name.contains(WorldState.chief_label(st.attacker)),
		"Retraite : repaire = chef du camp oppose (%s), pas celui qui tient le territoire" % arena.hud.encounter_name)
	arena.queue_free()
	await frames(2)


func test_allied_friendly_fire() -> void:
	var arena := await new_arena()
	var st := await enter_conflict(arena)
	player_hit(units_of(arena, st.attacker)[0], 1)
	await frames(2)
	var ally: FactionUnit = units_of(arena, st.defender)[0]
	# Un combo de 3 coups dans la même demi-seconde = UNE seule agression constatée.
	player_hit(ally, 1, 1)
	player_hit(ally, 1, 1)
	player_hit(ally, 1, 1)
	await frames(2)
	t.check(not st.hostile_to_team(st.defender) and int(st.offenses.get(st.defender, 0)) == 1,
		"Allies : un combo accidentel (3 coups en 0,5 s) = une seule agression, toleree")
	await frames(40)
	player_hit(ally, 1, 1)
	await frames(40)
	player_hit(ally, 1, 1)
	await frames(2)
	t.check(st.hostile_to_team(st.defender) and st.alignment == st.defender,
		"Allies : trois agressions distinctes -> les defenseurs deviennent hostiles, mais le camp soutenu ne change pas")
	arena.queue_free()
	await frames(2)


func test_simultaneous_engagement_coop() -> void:
	var arena := await new_arena(true)
	var st := await enter_conflict(arena)
	# J2 frappe un défenseur, J1 un assaillant, dans la MÊME image (avant l'arbitrage de l'hôte).
	player_hit(units_of(arena, st.defender)[0], 2)
	player_hit(units_of(arena, st.attacker)[0], 1)
	await frames(2)
	t.check(st.alignment == st.defender and int(st.first_engagement["slot"]) == 1 and st.overruled.size() == 1,
		"T-06 coop : attaques quasi simultanees de camps differents -> arbitrage deterministe (J1), un seul camp, J2 journalise")
	t.check(int(st.team_hits[st.defender]) == 1 and st.boss_faction() == st.attacker,
		"T-06 coop : le coup de J2 reste une agression constatee (hostilite), un seul boss prevu")
	arena.queue_free()
	await frames(2)


func test_guest_engagement_binds_team() -> void:
	var arena := await new_arena(true)
	var st := await enter_conflict(arena)
	player_hit(units_of(arena, st.defender)[0], 2)
	await frames(2)
	t.check(st.alignment == st.attacker and int(st.first_engagement["slot"]) == 2,
		"Coop : l'engagement de J2 fixe le camp de TOUTE l'equipe (assaillants)")
	# Les défenseurs visent désormais les deux héros, y compris J1 qui n'a rien fait.
	var d: FactionUnit = units_of(arena, st.defender)[0]
	arena.hero.global_position = d.global_position + Vector2(40, 0)
	arena.hero_for_slot(2).global_position = WATCH_POS
	await frames(3)
	t.check(d.foe == arena.hero or units_of(arena, st.defender).any(func(u: FactionUnit) -> bool: return u.foe == arena.hero),
		"Coop : les defenseurs prennent aussi J1 pour cible (camp d'equipe, pas individuel)")
	arena.queue_free()
	await frames(2)


func test_hero_deaths_during_conflict() -> void:
	var arena := await new_arena()
	var st := await enter_conflict(arena)
	player_hit(units_of(arena, st.attacker)[0], 1)
	arena.hero.health.hp = 1
	arena.hero.global_position = units_of(arena, st.attacker)[0].global_position + Vector2(20, 0)
	var n: int = 0
	while arena.encounter != SectorDefs.START and n < 900:
		await frames(1)
		n += 1
	t.check(arena.encounter == SectorDefs.START and st.resolved and st.resolved_where == "offscreen",
		"Mort des heros : l'equipe tombe dans le carrefour -> refuge, la bataille se termine sans elle")
	t.check(st.alignment == st.defender and arena.world.conflicts_resolved == 1 and arena.conflict != st and arena.conflict != null,
		"Mort des heros : consequences conservees (camp, monde), nouvel episode pret pour l'expedition suivante")
	arena.queue_free()
	await frames(2)


func test_recurrence_and_persistence() -> void:
	var arena := await new_arena()
	var waters: Array[String] = []
	var attackers: Array[StringName] = []
	for i: int in 4:
		var st := await enter_conflict(arena)
		attackers.append(st.attacker)
		t.check(st != null and not st.resolved and arena.conflict_director != null,
			"Recurrence : expedition %d -> nouvel episode du conflit au carrefour" % (i + 1))
		if i % 2 == 1:
			player_hit(units_of(arena, st.attacker)[0], 1)  # une fois sur deux, l'équipe soutient les défenseurs
		await wait_resolved(arena, 90.0)
		arena.load_sector(SectorDefs.START)  # retour au refuge : fin d'expédition, nouvelle expédition
		await frames(2)
		waters.append("%d/%d" % [arena.world.water(WorldState.PUITS), arena.world.water(WorldState.CRETES)])
	t.check(arena.world.conflicts_resolved == 4 and arena.world.history.size() == 4 and waters[0] != waters[3],
		"Recurrence : 4 episodes, consequences cumulees (eau Puits/Cretes : %s)" % ", ".join(waters))
	t.check(attackers.has(WorldState.PUITS) and attackers.has(WorldState.CRETES),
		"Recurrence : les besoins changent les roles (assaillants successifs : %s)" % str(attackers))
	t.check(arena.world.attitude(WorldState.CRETES) != 0 or arena.world.attitude(WorldState.PUITS) != 0,
		"Recurrence : les rapports communautes/equipe persistent d'une expedition a l'autre")
	arena.queue_free()
	await frames(2)


func test_supernatural_schedule() -> void:
	var w := WorldState.new()
	var e1: Dictionary = w.begin_expedition()
	w.end_expedition()
	var e2: Dictionary = w.begin_expedition()
	w.record_tier_boss_victory()
	w.end_expedition()
	var e3: Dictionary = w.begin_expedition()
	# J6 : l'introduction n'est consommée que lorsqu'elle se produit réellement (ici, pendant e3).
	w.record_phenomenon_witnessed(&"a1", &"a1_intro", true)
	w.record_tier_boss_victory()
	w.end_expedition()
	var e4: Dictionary = w.begin_expedition()
	t.check(not e1["supernatural_intro"] and not e2["supernatural_intro"] and e3["supernatural_intro"] and not e4["supernatural_intro"],
		"Surnaturel : rien avant la premiere victoire de palier ; premiere manifestation programmee pour l'expedition SUIVANTE, une seule fois")
	w.record_expedition_end("fin_contenu")  # J6 : « fin du contenu » = retour provisoire après le chef (03 §A)
	t.check(w.prototype_content_end and w.expeditions_completed == 0 and w.tier_boss_defeats == 2,
		"Palier : fin de contenu provisoire marquee, jamais « expedition reussie »")


## Revue factions : laisser faire n'est PAS une agression ; les défenseurs survivants ne se
## retournent pas contre des héros qui n'ont rien fait (le camp de fait sert au boss, pas à l'IA).
func test_inaction_does_not_make_enemies() -> void:
	var arena := await new_arena()
	var st := await enter_conflict(arena)
	await wait_resolved(arena, 90.0)
	await frames(5)
	var marks_ok: bool = true
	for u: Variant in arena.conflict_director.units:
		if is_instance_valid(u) and (u as FactionUnit).is_alive() and (u as FactionUnit).mark != 0:
			marks_ok = false
	t.check(st.alignment == st.attacker and st.alignment_cause == "inaction" and not st.hostile_to_team(st.defender) and not st.hostile_to_team(st.attacker) and marks_ok,
		"Inaction : camp de fait = assaillants (boss), mais aucune communaute hostile ni « alliee » envers l'equipe")
	arena.queue_free()
	await frames(2)


## Revue factions : les cuves montrent l'eau que les défenseurs possèdent vraiment.
func test_reserve_reflects_world() -> void:
	var arena := await new_arena()
	# Monde de première expédition (Crêtes contre Puits) mais Puits presque à sec.
	arena.world.factions[WorldState.PUITS]["water"] = 20
	arena.conflict = ConflictState.new()
	arena.conflict.setup(arena.world.plan_conflict())
	await frames(2)
	var st := await enter_conflict(arena)
	var r: WaterReserve = arena.conflict_director.reserve
	t.check(st.defender == WorldState.PUITS and r.water == 2 and int(st.plan["loads_to_win"]) == 2,
		"Reserve : eau du Puits faible (%d) -> cuves presque vides (%d charges sur %d)" % [arena.world.water(WorldState.PUITS), r.water, r.capacity])
	arena.queue_free()
	await frames(2)


## Revue factions : sur 25 expéditions sans intervention, l'eau ne s'épuise pas pour les deux
## communautés à la fois (purification) et le conflit garde un enjeu.
func test_water_economy_never_runs_dry() -> void:
	var w := WorldState.new()
	var levels: Array[String] = []
	var both_dry: bool = false
	for i: int in 25:
		var plan: Dictionary = w.begin_expedition()["conflict"]
		var c := ConflictState.new()
		c.setup(plan)
		ConflictDirector.resolve_unwitnessed(c)
		c.loads = int(plan["loads_to_win"])
		w.apply_conflict(c.result())
		w.end_expedition()
		both_dry = both_dry or (w.water(WorldState.PUITS) == 0 and w.water(WorldState.CRETES) == 0)
		if i % 6 == 0:
			levels.append("%d/%d" % [w.water(WorldState.PUITS), w.water(WorldState.CRETES)])
	t.check(not both_dry and w.water(WorldState.PUITS) + w.water(WorldState.CRETES) > 30,
		"Economie de l'eau : 25 pillages successifs, jamais les deux reserves a sec (Puits/Cretes : %s)" % ", ".join(levels))


## Revue factions : un carrefour chargé directement (outil, test) ne modifie pas le monde.
func test_detached_episode_not_persisted() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"training"
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	await frames(2)
	var before: Dictionary = arena.world.to_dict()
	arena.load_sector(SectorDefs.CONVERGENCE)
	await frames(2)
	arena.conflict_director.resolve_offscreen()
	arena.load_sector(SectorDefs.START)
	await frames(2)
	var after: Dictionary = arena.world.to_dict()
	after["expeditions_started"] = before["expeditions_started"]  # le refuge ouvre une vraie expédition
	t.check(after == before, "Hors expedition : episode charge directement -> monde intact")
	arena.queue_free()
	await frames(2)
