extends RefCounted
## Tests J5-b : reliques (5 emplacements [T], remplacement confirmé), techniques (catalogue
## permanent, équipées pour l'expédition), butin individuel sans correction de malchance,
## effets réels déclenchés par de VRAIS coups des héros, garde-fous anti-chaînes.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_loadout_rules()
	await test_loot_eligibility_and_determinism()
	await test_pedestal_take_and_confirmed_replace()
	await test_rewards_are_individual_in_coop()
	await test_progression_is_temporary()
	await test_burn_relic_and_immunity()
	await test_echo_and_chain_guard()
	await test_blade_relic_on_finisher()
	await test_grimoire_reaction()
	await test_heavy_iron_breaks_more()
	await test_cold_blood_and_wind_step()
	await test_upcut_technique()
	await test_frost_technique()
	await test_technique_catalog_permanent()
	test_loadout_replication()


func frames(n: int) -> void:
	await t._frames(n)


func arena_at(sector: StringName, data: HeroData = SABREUR, coop: bool = false) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = sector
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = data
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	if coop:
		arena.spawn_guest(&"mage")
		arena.load_sector(sector)
		await frames(2)
	return arena


func free_arena(arena: Node) -> void:
	arena.queue_free()
	await frames(2)


## Ennemi passif (ne riposte pas) placé devant le héros, sur la flèche horizontale.
func grunt_at(arena: TestArena, pos: Vector2, hp: int = 400) -> Grunt:
	var g: Grunt = GRUNT_SCENE.instantiate()
	g.position = pos
	g.max_hp = hp
	g.poise = 0
	arena.actors.add_child(g)
	g._rest = 1.0e9
	g.set_physics_process(true)
	return g


func pacify(g: Grunt) -> void:
	g._rest = 1.0e9  # ne lance plus d'attaque (cible d'entraînement)


func press(h: Hero, field: String, n: int = 1) -> void:
	h.intent.set(field, true)
	await frames(n)


# --- Données ----------------------------------------------------------------

func test_loadout_rules() -> void:
	var lo := Loadout.new()
	for id: StringName in [&"echo_frappe", &"fer_leste", &"braise_captive", &"sang_froid", &"pas_de_vent"]:
		lo.add(id)
	t.check(lo.is_full() and not lo.add(&"lame_remanente") and not Loadout.new().add(&"inconnue"),
		"Reliques : 5 emplacements [T], aucun ajout au-dela, identifiant inconnu refuse")
	var old := lo.replace(1, &"lame_remanente")
	t.check(old == &"fer_leste" and not lo.has(&"fer_leste") and lo.has(&"lame_remanente") and lo.replace(0, &"lame_remanente") == &"",
		"Reliques : remplacement volontaire -> l'ancienne est detruite ; pas de doublon")


func test_loot_eligibility_and_determinism() -> void:
	var arena := await arena_at(&"refuge", MAGE)
	var h := arena.hero
	var seen_ids: Dictionary = {}
	var ok: bool = true
	for s: int in 60:
		arena.loot_rng.seed = s
		var o: Dictionary = arena.roll_offer(h)
		seen_ids[o["id"]] = true
		if o["kind"] != &"relic" or not RelicDefs.usable_by(o["id"], &"mage"):
			ok = false
	t.check(ok and not seen_ids.has(&"lame_remanente") and seen_ids.size() >= 5,
		"Butin : seules les reliques utilisables par ce heros sont tirees (jamais Lame remanente pour le Mage) ; aucune technique non debloquee")
	h.loadout.add(&"grimoire_reactions")
	var never_owned: bool = true
	for s: int in 60:
		arena.loot_rng.seed = s
		never_owned = never_owned and arena.roll_offer(h)["id"] != &"grimoire_reactions"
	arena.loot_rng.seed = 42
	var a: Dictionary = arena.roll_offer(h)
	arena.loot_rng.seed = 42
	var b: Dictionary = arena.roll_offer(h)
	t.check(never_owned and a == b, "Butin : jamais une relique deja portee ; tirage reproductible a graine egale (hote), sans correction de malchance")
	await free_arena(arena)


# --- Piédestal : prendre, remplacer avec confirmation -----------------------------

func test_pedestal_take_and_confirmed_replace() -> void:
	var arena := await arena_at(&"refuge")
	var h := arena.hero
	var p := RewardPedestal.new()
	p.setup(1, &"relic", &"echo_frappe")
	p.position = Vector2(400, 320)
	arena.actors.add_child(p)
	h.global_position = Vector2(400, 320)
	await frames(5)
	h.intent.interact_held = true
	await frames(int(RewardPedestal.TAKE_TIME * 60.0) + 4)
	h.intent.interact_held = false
	t.check(h.loadout.has(&"echo_frappe") and not is_instance_valid(p), "Piedestal : se tenir dessus + maintenir E -> relique prise (emplacement libre)")
	for id: StringName in [&"fer_leste", &"braise_captive", &"sang_froid", &"pas_de_vent"]:
		h.loadout.add(id)
	var q := RewardPedestal.new()
	q.setup(1, &"relic", &"lame_remanente")
	q.position = Vector2(400, 320)
	q.taken.connect(arena._on_reward_taken)
	arena.actors.add_child(q)
	await frames(3)
	h.intent.interact_held = true
	await frames(90)
	t.check(is_instance_valid(q) and not h.loadout.has(&"lame_remanente") and q.selecting,
		"Piedestal : emplacements pleins -> maintenir E sans avoir choisi ne remplace RIEN")
	h.intent.interact_held = false
	h.intent.aim = Vector2(0, 1)
	await frames(2)
	h.intent.aim = Vector2.ZERO
	await frames(2)
	h.intent.aim = Vector2(0, 1)  # deuxième relique (Fer lesté)
	await frames(2)
	h.intent.aim = Vector2.ZERO
	await frames(2)
	t.check(q.selection == 1, "Piedestal : haut/bas choisit explicitement la relique a detruire (selection %d)" % q.selection)
	h.intent.interact_held = true
	await frames(int(RewardPedestal.CONFIRM_TIME * 60.0) + 4)
	h.intent.interact_held = false
	t.check(h.loadout.has(&"lame_remanente") and not h.loadout.has(&"fer_leste") and h.loadout.relics.size() == 5 and arena.hud.banner.contains("détruite"),
		"Piedestal : confirmation maintenue -> nouvelle relique, l'ancienne detruite definitivement (%s)" % arena.hud.banner)
	await free_arena(arena)


func test_rewards_are_individual_in_coop() -> void:
	var arena := await arena_at(&"refuge", SABREUR, true)
	arena.load_sector(&"a1")
	await frames(3)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			(n as Enemy).health.hp = 1
			(n as Enemy).receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await frames(5)
	var peds: Array = arena.actors.get_children().filter(func(n: Node) -> bool: return n is RewardPedestal and (n as RewardPedestal).offer_kind != &"upgrade")
	var owners: Array = peds.map(func(p: RewardPedestal) -> int: return p.owner_slot)
	owners.sort()
	t.check(arena.hud.banner.contains("dégagé") and owners == [1, 2], "Butin : secteur de route nettoye -> UNE recompense par joueur (proprietaires %s)" % str(owners))
	# J2 ne peut pas prendre le piédestal de J1.
	var p1: RewardPedestal = peds.filter(func(p: RewardPedestal) -> bool: return p.owner_slot == 1)[0]
	var g := arena.hero_for_slot(2)
	g.global_position = p1.global_position
	arena.hero.global_position = p1.global_position + Vector2(200, 0)
	g.intent.interact_held = true
	await frames(40)
	t.check(is_instance_valid(p1) and g.loadout.relics.is_empty(), "Butin : un joueur ne peut pas prendre la recompense de l'autre")
	await free_arena(arena)


func test_progression_is_temporary() -> void:
	var arena := await arena_at(&"refuge")
	arena.hero.loadout.add(&"echo_frappe")
	arena.hero.loadout.technique = &"taillade_montante"
	arena.load_sector(&"a1")
	arena.load_sector(SectorDefs.START)  # retour au refuge : nouvelle expédition
	await frames(2)
	t.check(arena.hero.loadout.relics.is_empty() and arena.hero.loadout.technique == &"",
		"Progression : reliques et technique perdues au retour au refuge (aucune puissance conservee)")
	await free_arena(arena)


# --- Effets réels (coups des héros) -----------------------------------------------

func test_burn_relic_and_immunity() -> void:
	var arena := await arena_at(&"grunts")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	var h := arena.hero
	h.health.grant_invulnerability(100.0)
	h.loadout.add(&"braise_captive")
	h.global_position = Vector2(300, 320)
	h.facing = 1
	var g := grunt_at(arena, Vector2(325, 320))
	await frames(5)
	pacify(g)
	h.intent.attack_pressed = true
	await frames(6)
	var hp_after_hit: int = g.health.hp
	t.check(g.has_status(&"brulure"), "Braise captive : un vrai coup du Sabreur enflamme la cible")
	await frames(150)
	t.check(g.health.hp < hp_after_hit and not g.has_status(&"brulure"), "Braise captive : la brulure inflige des degats reguliers puis s'eteint (%d -> %d)" % [hp_after_hit, g.health.hp])
	await free_arena(arena)
	var ca := await arena_at(&"chef_cretes")
	ca.tier_boss._gap = 1.0e9
	t.check(not ca.tier_boss.apply_status(&"brulure", 2.0, 1), "Braise captive : sans effet sur le chef des Cretes (immunite au feu, propriete generique)")
	await free_arena(ca)


func test_echo_and_chain_guard() -> void:
	var arena := await arena_at(&"grunts")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	var h := arena.hero
	h.health.grant_invulnerability(100.0)
	h.loadout.add(&"echo_frappe")
	h.global_position = Vector2(300, 320)
	h.facing = 1
	var g := grunt_at(arena, Vector2(325, 320), 900)
	await frames(5)
	pacify(g)
	var dealt: Array[int] = [0]
	var echoes: Array[int] = [0]
	h.hurt.connect(func(_i: DamageInfo) -> void: pass)
	var hp0: int = g.health.hp
	for i: int in 4:
		h.intent.attack_pressed = true
		await frames(24)
	await frames(30)
	var direct: int = SabreurKit.combo_total()
	dealt[0] = hp0 - g.health.hp
	echoes[0] = h.echo_count
	t.check(echoes[0] == 7 and dealt[0] >= direct + RelicEffects.ECHO_DAMAGE,
		"Echo de frappe : 7 vrais contacts (seuil à 4) -> une onde differee en plus (%d degats pour %d directs)" % [dealt[0], direct])
	# Garde-fou : un coup secondaire (derived) ne redéclenche aucun effet.
	var before: int = h.echo_count
	var d := DamageInfo.from_player(1, 1, &"t")
	d.derived = true
	g.receive_hit(d, null)
	var accepted: int = 0
	for i: int in 20:
		if h.schedule_effect(5.0, &"echo", Vector2.ZERO):
			accepted += 1
	t.check(h.echo_count == before and accepted <= RelicEffects.MAX_DEFERRED_PER_SECOND,
		"Garde-fous : un coup secondaire ne redeclenche rien ; au plus %d effets differes par seconde (%d acceptes sur 20)" % [RelicEffects.MAX_DEFERRED_PER_SECOND, accepted])
	await free_arena(arena)


func test_blade_relic_on_finisher() -> void:
	var results: Array[int] = []
	for with_relic: bool in [false, true]:
		var arena := await arena_at(&"grunts")
		for n: Node in arena.actors.get_children():
			if n is Enemy:
				n.queue_free()
		await frames(2)
		var h := arena.hero
		h.health.grant_invulnerability(100.0)
		if with_relic:
			h.loadout.add(&"lame_remanente")
		h.global_position = Vector2(300, 320)
		h.facing = 1
		var g := grunt_at(arena, Vector2(325, 320), 900)
		await frames(5)
		pacify(g)
		var hp0: int = g.health.hp
		for i: int in 4:
			h.intent.attack_pressed = true
			await frames(24)
		await frames(40)
		results.append(hp0 - g.health.hp)
		await free_arena(arena)
	t.check(results[1] - results[0] == RelicEffects.BLADE_DAMAGE,
		"Lame remanente : le coup final du vrai combo laisse une coupe differee (+%d : %d contre %d)" % [RelicEffects.BLADE_DAMAGE, results[1], results[0]])


func test_grimoire_reaction() -> void:
	var arena := await arena_at(&"grunts", MAGE)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	var h := arena.hero
	h.health.grant_invulnerability(100.0)
	h.loadout.add(&"grimoire_reactions")
	h.global_position = Vector2(300, 320)
	h.facing = 1
	var g := grunt_at(arena, Vector2(380, 320), 900)
	await frames(5)
	pacify(g)
	g.apply_status(&"brulure", 5.0, 1)
	var hp0: int = g.health.hp
	h.intent.attack_pressed = true
	await frames(30)
	t.check(not g.has_status(&"brulure") and hp0 - g.health.hp >= MageKit.PROJ_DAMAGE + RelicEffects.REACTION_DAMAGE,
		"Grimoire des reactions : un vrai trait sur une cible en brulure declenche une reaction et consomme l'etat (%d degats)" % (hp0 - g.health.hp))
	await free_arena(arena)


func test_heavy_iron_breaks_more() -> void:
	var broke: Array[bool] = []
	for heavy: bool in [false, true]:
		var arena := await arena_at(&"training")
		var h := arena.hero
		if heavy:
			h.loadout.add(&"fer_leste")
		var blk := Breakable.new()
		blk.setup(Rect2(330, 290, 16, 30), 2)
		arena.actors.add_child(blk)
		h.global_position = Vector2(300, 320)
		await frames(5)
		h.intent.zone_pressed = true
		await frames(5)
		broke.append(not is_instance_valid(blk))
		await free_arena(arena)
	t.check(broke == [false, true], "Fer lesté : la vraie onde du Sabreur brise un bloc de resistance 2 seulement avec la relique (force 1 -> 2)")


func test_cold_blood_and_wind_step() -> void:
	var arena := await arena_at(&"training")
	var h := arena.hero
	h.loadout.add(&"sang_froid")
	h.health.hp = 20
	h.zone_cd.start(4.0)
	await frames(60)
	var fast: float = h.zone_cd.remaining
	t.check(fast < 4.0 - 1.4, "Sang-froid : sous 30 %% PV, la zone se recharge plus vite (reste %.2f s apres 1 s)" % fast)
	h.loadout.add(&"pas_de_vent")
	var p := EnemyProjectile.new()
	p.setup(&"volley", Vector2(-60, 0), Vector2(10, 10), DamageInfo.make(5, &"t"), 3.0, true)
	arena.add_child(p)
	p.global_position = h.global_position + Vector2(30, -12)
	await frames(2)
	h.intent.dodge_pressed = true
	await frames(2)
	t.check(not is_instance_valid(p), "Pas de vent : l'esquive dissipe un projectile ennemi tout proche")
	await free_arena(arena)


# --- Techniques -------------------------------------------------------------

func test_upcut_technique() -> void:
	var arena := await arena_at(&"grunts")
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	var h := arena.hero
	h.health.grant_invulnerability(100.0)
	h.global_position = Vector2(300, 320)
	var g := grunt_at(arena, Vector2(300, 264), 400)  # sur la plateforme au-dessus du héros
	await frames(10)
	pacify(g)
	var hp0: int = g.health.hp
	h.intent.zone_pressed = true
	await frames(4)
	var base_launch: bool = g.velocity.y < -100.0
	await frames(70)
	h.loadout.technique = &"taillade_montante"
	h.zone_cd.remaining = 0.0  # la zone vient d'être utilisée : recharge remise à zéro pour le test
	h.intent.zone_pressed = true
	await frames(4)
	t.check(not base_launch and g.health.hp < hp0 and g.velocity.y < -100.0,
		"Taillade montante : la zone verticale touche un ennemi au-dessus et le projette en l'air (l'onde normale ne le soulevait pas)")
	await free_arena(arena)


func test_frost_technique() -> void:
	var arena := await arena_at(&"grunts", MAGE)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	var h := arena.hero
	h.health.grant_invulnerability(100.0)
	h.loadout.technique = &"prison_givre"
	h.global_position = Vector2(300, 320)
	h.facing = 1
	var g := grunt_at(arena, Vector2(360, 320), 400)
	await frames(5)
	pacify(g)
	var hp0: int = g.health.hp
	h.intent.zone_pressed = true
	await frames(20)
	t.check(g.has_status(&"givre") and hp0 - g.health.hp == MageKit.FROST_DAMAGE, "Prison de givre : la zone gele (etat givre) au lieu d'exploser (8 degats au lieu de 20)")
	g._rest = 0.0
	g.start_attack(g.lunge)
	var t0: float = g.phase_time
	await frames(10)
	t.check(t0 - g.phase_time < 10.0 / 60.0 * 0.8, "Prison de givre : les attaques de l'ennemi gele se deroulent plus lentement")
	await free_arena(arena)


func test_technique_catalog_permanent() -> void:
	var w := WorldState.new()
	t.check(w.techniques_unlocked.is_empty(), "Techniques : catalogue vide au depart (kit de depart standard)")
	w.record_chief_defeat(WorldState.PUITS)
	var copy := WorldState.from_dict(w.to_dict())
	t.check(copy.techniques_unlocked == ([&"taillade_montante"] as Array[StringName]),
		"Techniques : vaincre le chef du Puits debloque Taillade montante DANS LE CATALOGUE permanent (sauvegardable)")
	var arena := await arena_at(&"refuge")
	arena.world = copy
	var got_tech: bool = false
	for s: int in 40:
		arena.loot_rng.seed = s
		if arena.roll_offer(arena.hero)["kind"] == &"technique":
			got_tech = true
	t.check(got_tech, "Techniques : une technique debloquee peut ensuite apparaitre dans les recompenses de run")
	await free_arena(arena)


func test_loadout_replication() -> void:
	var lo := Loadout.new()
	lo.add(&"grimoire_reactions")
	lo.add(&"pas_de_vent")
	lo.technique = &"prison_givre"
	var copy := Loadout.new()
	copy.from_net(lo.to_net())
	t.check(copy.relics == lo.relics and copy.technique == lo.technique, "Reseau : equipement transmis en indices compacts, restitue a l'identique")
