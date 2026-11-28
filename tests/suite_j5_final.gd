extends RefCounted
## Non-régression des trois défauts corrigés en fin de J5 (revue J5-b/c) :
## A. coups secondaires ↔ communautés (attribution, aucun dégât indirect gratuit, premier
##    engagement = acte direct) ; B. Prison de givre (marque, gel limité sur les chefs) ;
## C. changement de héros (refuge/test seulement, équipement filtré, ni PV ni recharge offerts).
## Toutes les mécaniques sont déclenchées par de VRAIS coups/capacités des héros.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const WATCH_POS := Vector2(60, 96)

var t: Node


func run(runner: Node) -> void:
	t = runner
	await test_indirect_never_engages_nor_hurts_neutral()
	await test_indirect_after_engagement_only_on_enemies()
	await test_burn_on_ally_after_friendly_fire()
	await test_simultaneous_direct_and_indirect()
	await test_attribution_author_and_origin()
	await test_frost_marks_and_partner_detonates()
	await test_frost_limited_on_both_chiefs(SABREUR)
	await test_frost_limited_on_both_chiefs(MAGE)
	await test_swap_rules_by_place()
	await test_swap_filters_loadout_no_gain()
	await test_burn_grimoire_rate()
	await test_single_death_on_nested_kill()
	await test_seal_never_steals_in_coop()
	await test_boosted_hits_keep_flags()
	await test_relic_and_technique_adjustments()


func frames(n: int) -> void:
	await t._frames(n)


func duo_at(sector: StringName) -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	arena.spawn_guest(&"mage")
	arena.load_sector(SectorDefs.START)
	await frames(2)
	if sector == SectorDefs.CONVERGENCE:
		arena.load_sector(&"a1")
		arena.load_sector(SectorDefs.CONVERGENCE, "from_a")
	elif sector != SectorDefs.START:
		arena.load_sector(sector)
	await frames(2)
	for hh: Hero in arena.present_heroes():
		hh.health.grant_invulnerability(1000.0)
	return arena


func grunt_at(arena: TestArena, pos: Vector2, hp: int = 600) -> Grunt:
	var g: Grunt = GRUNT_SCENE.instantiate()
	g.position = pos
	g.max_hp = hp
	g.poise = 0
	g.move_speed = 0.0
	arena.actors.add_child(g)
	return g


func place(h: Hero, x: float, face: int, y: float = 320.0) -> void:
	h.global_position = Vector2(x, y)
	h.velocity = Vector2.ZERO
	h.facing = face


## Rend la bataille du carrefour inerte SANS geler la physique : unités « passives » (immobiles,
## sans attaque) mais leurs états, PV et invulnérabilités vivent ; l'arbitrage du camp reste actif.
## Toutes les unités sont écartées au fond du carrefour (aucune sur une trajectoire de test).
func pacify_battle(arena: TestArena) -> void:
	var x: float = 900.0
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u):
			u.passive = true
			u.global_position = Vector2(x, 320)
			x += 20.0


func unit_of(arena: TestArena, f: StringName, role: int, skip: FactionUnit = null) -> FactionUnit:
	for u: FactionUnit in arena.conflict_director.units:
		if is_instance_valid(u) and u.faction == f and u.role == role and u != skip:
			return u
	return null


## Premier engagement par un VRAI coup du Sabreur sur un assaillant (camp défenseurs).
func engage_against_attackers(arena: TestArena, raider: FactionUnit) -> void:
	raider.global_position = Vector2(420, 320)
	place(arena.hero, 398, 1)
	await frames(3)
	arena.hero.intent.attack_pressed = true
	await frames(4)
	place(arena.hero, 300, 1)


# --- A. Coups secondaires et communautés -----------------------------------------

## Sabreur (vraie onde → entaille) puis Mage (vrai trait → éclats) sur un grunt voisin des deux
## camps, équipe indécise, ARBITRAGE ACTIF : aucun combattant blessé, aucun camp choisi.
func test_indirect_never_engages_nor_hurts_neutral() -> void:
	var arena := await duo_at(SectorDefs.CONVERGENCE)
	var st := arena.conflict
	pacify_battle(arena)
	var raider := unit_of(arena, st.attacker, FactionUnit.Role.RAIDER)
	var dfd := unit_of(arena, st.defender, FactionUnit.Role.DEFENDER)
	raider.global_position = Vector2(770, 320)  # derrière le grunt (hors de la trajectoire du trait)
	dfd.global_position = Vector2(800, 320)
	var g := grunt_at(arena, Vector2(740, 320))
	await frames(3)
	g._rest = 1.0e9
	var sab := arena.hero
	var mage := arena.hero_for_slot(2)
	place(sab, 694, 1)  # onde (rayon 52) qui atteint le grunt mais pas les combattants
	place(mage, 600, 1)
	await frames(2)
	var hp_r: int = raider.health.hp
	var hp_d: int = dfd.health.hp
	sab.intent.zone_pressed = true
	await frames(4)
	t.check(g.has_status(&"entaille") and raider.health.hp == hp_r and dfd.health.hp == hp_d,
		"A : (mise en place) la vraie onde du Sabreur entaille le grunt sans toucher les combattants voisins")
	place(sab, 520, 1)
	await frames(2)
	mage.intent.attack_pressed = true
	await frames(40)
	t.check(not g.has_status(&"entaille") and raider.health.hp == hp_r and dfd.health.hp == hp_d \
			and not st.is_engaged() and int(st.team_hits.get(st.attacker, 0)) == 0 and int(st.team_hits.get(st.defender, 0)) == 0,
		"A : equipe indecise (arbitrage actif) -> les eclats ne blessent aucun combattant, ne comptent pas et ne choisissent pas le camp")
	arena.queue_free()
	await frames(2)


## Après un VRAI premier coup sur un assaillant : un VRAI écho (Mage, 6 traits) atteint
## l'assaillant voisin mais jamais le défenseur allié.
func test_indirect_after_engagement_only_on_enemies() -> void:
	var arena := await duo_at(SectorDefs.CONVERGENCE)
	var st := arena.conflict
	pacify_battle(arena)
	var raider := unit_of(arena, st.attacker, FactionUnit.Role.RAIDER)
	await engage_against_attackers(arena, raider)
	t.check(st.alignment == st.defender and st.alignment_cause == "engagement", "A : vrai premier coup direct sur un assaillant -> camp defenseurs (regle inchangee)")
	var raider2 := unit_of(arena, st.attacker, FactionUnit.Role.RAIDER, raider)
	var dfd := unit_of(arena, st.defender, FactionUnit.Role.DEFENDER)
	var g := grunt_at(arena, Vector2(690, 320), 2000)
	raider2.global_position = Vector2(712, 320)  # derrière le grunt : seul l'écho peut l'atteindre
	dfd.global_position = Vector2(716, 320)
	var mage := arena.hero_for_slot(2)
	mage.loadout.add(&"echo_frappe")
	place(mage, 600, 1)
	await frames(3)
	g._rest = 1.0e9
	var hp_r: int = raider2.health.hp
	var hp_d: int = dfd.health.hp
	for i: int in 7:
		mage.intent.attack_pressed = true
		await frames(14)
	await frames(30)
	t.check(raider2.health.hp < hp_r and dfd.health.hp == hp_d,
		"A : apres engagement, un vrai echo atteint le camp adverse mais jamais le camp allie (adverse %d -> %d, allie %d -> %d)" % [hp_r, raider2.health.hp, hp_d, dfd.health.hp])
	arena.queue_free()
	await frames(2)


## Après engagement contre les assaillants : VRAI tir ami (Sabreur avec Braise captive) sur un
## défenseur allié, puis la brûlure : seule l'action directe l'a blessé, la brûlure ne fait rien.
## Témoin : la même brûlure sur un assaillant hostile, elle, fait bien des dégâts.
func test_burn_on_ally_after_friendly_fire() -> void:
	var arena := await duo_at(SectorDefs.CONVERGENCE)
	var st := arena.conflict
	pacify_battle(arena)
	var raider := unit_of(arena, st.attacker, FactionUnit.Role.RAIDER)
	await engage_against_attackers(arena, raider)
	var sab := arena.hero
	sab.loadout.add(&"braise_captive")
	var dfd := unit_of(arena, st.defender, FactionUnit.Role.DEFENDER)
	var witness := unit_of(arena, st.attacker, FactionUnit.Role.RAIDER, raider)
	dfd.global_position = Vector2(420, 320)
	witness.global_position = Vector2(220, 320)
	await frames(30)
	var hp_d0: int = dfd.health.hp
	place(sab, 398, 1)
	await frames(3)
	sab.intent.attack_pressed = true  # tir ami direct
	await frames(4)
	await frames(30)  # fin du verrou d'attaque avant le coup suivant
	var hp_after_hit: int = dfd.health.hp
	place(sab, 198, 1)
	await frames(3)
	sab.intent.attack_pressed = true  # coup direct sur le témoin hostile
	await frames(4)
	await frames(30)
	var hp_w: int = witness.health.hp
	place(sab, 600, 1)
	await frames(170)  # la brûlure dure 2,5 s
	t.check(hp_after_hit < hp_d0 and dfd.has_status(&"brulure") == false, "A : (mise en place) le tir ami direct a bien porte et sa brulure s'est eteinte (%d -> %d, brulure %s, eng %s)" % [hp_d0, hp_after_hit, dfd.has_status(&"brulure"), st.alignment])
	t.check(dfd.health.hp == hp_after_hit and witness.health.hp < hp_w and st.alignment == st.defender,
		"A : brulure sur l'allie touche par un tir ami : aucun degat indirect (temoin hostile : %d -> %d) ; camp inchange" % [hp_w, witness.health.hp])
	arena.queue_free()
	await frames(2)


## Logique d'arbitrage, injection contrôlée dans la MÊME image (impossible à synchroniser à
## l'image près avec de vrais coups de deux joueurs) : coup direct de J1 sur un assaillant,
## effet indirect de J2 sur un défenseur -> le direct décide ; l'indirect ne blesse ni ne compte.
func test_simultaneous_direct_and_indirect() -> void:
	var arena := await duo_at(SectorDefs.CONVERGENCE)
	var st := arena.conflict
	pacify_battle(arena)
	await frames(2)
	var raider := unit_of(arena, st.attacker, FactionUnit.Role.RAIDER)
	var dfd := unit_of(arena, st.defender, FactionUnit.Role.DEFENDER)
	var hp_d: int = dfd.health.hp
	raider.receive_hit(DamageInfo.from_player(1, 2, &"sabreur_slash"), null)
	var shard := DamageInfo.from_player(2, 6, &"synergie_eclat")
	shard.derived = true
	shard.origin = &"mage_bolt"
	dfd.receive_hit(shard, null)
	await frames(2)
	t.check(st.alignment == st.defender and int(st.first_engagement["slot"]) == 1 and dfd.health.hp == hp_d and int(st.team_hits.get(st.defender, 0)) == 0,
		"A : (injection meme image) coup direct de J1 et effet indirect de J2 -> le direct decide, l'indirect ne blesse ni ne compte")
	arena.queue_free()
	await frames(2)


## Attribution LUE sur le coup réellement reçu : vrais traits du Mage avec Écho de frappe ;
## l'écho reçu par l'ennemi porte l'auteur (J2) ET l'action d'origine (trait du Mage).
func test_attribution_author_and_origin() -> void:
	var arena := await duo_at(&"grunts")
	for n: Node in arena.actors.get_children():
		if n is Grunt and not n.is_queued_for_deletion():
			n.queue_free()
	await frames(2)
	var mage := arena.hero_for_slot(2)
	mage.loadout.add(&"echo_frappe")
	var g := grunt_at(arena, Vector2(400, 320), 2000)
	place(mage, 300, 1)
	place(arena.hero, 600, -1)
	await frames(3)
	g._rest = 1.0e9
	var received: Array[DamageInfo] = []
	g.damaged.connect(func(info: DamageInfo) -> void: received.append(info))
	for i: int in 7:
		mage.intent.attack_pressed = true
		await frames(14)
	await frames(30)
	var echoes: Array = received.filter(func(i: DamageInfo) -> bool: return i.ability_id == &"relique_echo")
	var ok: bool = not echoes.is_empty()
	for i: DamageInfo in echoes:
		ok = ok and i.derived and i.source_slot == 2 and i.origin == &"mage_bolt"
	t.check(ok and g.last_hit_by.has(2) and not g.last_hit_by.has(1),
		"A : l'echo reellement recu est attribue a son auteur (J2) et a son action d'origine (trait du Mage) — %d echo(s)" % echoes.size())
	arena.queue_free()
	await frames(2)


# --- B. Prison de givre ------------------------------------------------------

func test_frost_marks_and_partner_detonates() -> void:
	var arena := await duo_at(&"grunts")
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			n.queue_free()
	await frames(2)
	var sab := arena.hero
	var mage := arena.hero_for_slot(2)
	mage.loadout.technique = &"prison_givre"
	var g := grunt_at(arena, Vector2(420, 320))
	place(mage, 360, 1)
	place(sab, 600, -1)
	await frames(3)
	g._rest = 1.0e9
	mage.intent.zone_pressed = true
	await frames(20)
	t.check(g.has_status(&"givre") and g.has_status(&"marque"), "B : la vraie Prison de givre gele ET pose la marque (synergie Mage -> Sabreur preservee)")
	place(sab, 398, 1)
	await frames(2)
	var hp0: int = g.health.hp
	sab.intent.attack_pressed = true
	await frames(4)
	t.check(not g.has_status(&"marque") and hp0 - g.health.hp >= Synergies.DETONATION_DAMAGE,
		"B : le Sabreur fait detoner la marque posee par la Prison de givre")
	arena.queue_free()
	await frames(2)


## Contre chacun des deux chefs : gel court (40 %) et attaques toujours possibles, en solo
## (Mage seul) et en coop (Mage invité avec un partenaire `partner`).
func test_frost_limited_on_both_chiefs(partner: HeroData) -> void:
	for chief: StringName in [&"chef_puits", &"chef_cretes"]:
		var arena: TestArena = ARENA_SCENE.instantiate()
		arena.start_encounter = chief
		arena.auto_respawn = false
		var h: Hero = arena.get_node("Hero")
		h.data = MAGE if partner == MAGE else partner
		h.use_device_input = false
		t.add_child(arena)
		await frames(2)
		var mage: Hero = h
		var coop: bool = partner == SABREUR
		if coop:
			arena.spawn_guest(&"mage")
			arena.load_sector(chief)
			await frames(2)
			mage = arena.hero_for_slot(2)
		for hh: Hero in arena.present_heroes():
			hh.health.grant_invulnerability(1000.0)
		var b := arena.tier_boss
		b._gap = 1.0e9
		mage.loadout.technique = &"prison_givre"
		place(mage, b.global_position.x - MageKit.ZONE_OFFSET, 1)
		await frames(3)
		mage.intent.zone_pressed = true
		await frames(15)
		var frozen: bool = b.has_status(&"givre")
		var dur: float = float(b.statuses[&"givre"]["t"]) if frozen else 0.0
		t.check(frozen and dur <= MageKit.FROST_TIME * TierBoss.BOSS_FROST_DURATION + 0.01,
			"B : %s %s -> gel limite a %.1f s (au lieu de %.0f s)" % [chief, "coop" if coop else "solo", dur, MageKit.FROST_TIME])
		# Un chef gelé peut toujours attaquer : son télégraphe se déroule (plus lentement) jusqu'au coup.
		b.target = b._find_target()
		var spec: AttackSpec = b.slam if b is BossPuits else (b as BossCretes).lance
		b.start_attack(spec)
		var limit: int = int(spec.windup / TierBoss.BOSS_FROST_TIME * 60.0) + 6
		var reached: bool = false
		for i: int in limit:
			await frames(1)
			if b.phase != Enemy.Phase.WINDUP:
				reached = true
				break
		t.check(reached, "B : %s gele %s : il peut encore attaquer (telegraphe ralenti, pas neutralise)" % [chief, "en coop" if coop else "en solo"])
		arena.queue_free()
		await frames(2)


# --- C. Changement de héros --------------------------------------------------

func test_swap_rules_by_place() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	await frames(2)
	var ok_refuge: bool = arena.swap_hero()
	arena._last_swap_ms.clear()
	arena.load_sector(&"a1")
	await frames(2)
	var refused_route: bool = not arena.swap_hero()
	arena.load_sector(SectorDefs.LAIR)
	await frames(2)
	arena._last_swap_ms.clear()
	var refused_lair: bool = not arena.swap_hero()
	arena.load_sector(&"training")
	await frames(2)
	arena._last_swap_ms.clear()
	var ok_test: bool = arena.swap_hero()
	t.check(ok_refuge and refused_route and refused_lair and ok_test,
		"C : heros choisi au refuge et garde en expedition (refuse sur la route et au repaire) ; libre dans l'arene de test")
	arena.queue_free()
	await frames(2)


func test_swap_filters_loadout_no_gain() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"training"
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	h.loadout.add(&"lame_remanente")
	h.loadout.add(&"echo_frappe")
	h.loadout.technique = &"taillade_montante"
	h.health.hp = 37
	h.zone_cd.start(h.data.zone_cooldown)
	h.zone_cd.remaining = h.data.zone_cooldown * 0.5
	h.dodge_cd.remaining = 0.0
	await frames(1)
	var zone_frac: float = h.zone_cd.remaining / h.data.zone_cooldown
	var hp_ratio: float = float(h.health.hp) / float(h.health.max_hp)
	arena._last_swap_ms.clear()
	t.check(arena.swap_hero(), "C : changement de heros accepte dans l'arene de test")
	t.check(h.data == MAGE and h.loadout.relics == ([&"echo_frappe"] as Array[StringName]) and h.loadout.technique == &"",
		"C : relique reservee au Sabreur et technique du Sabreur retirees, universelle gardee (aucun transfert ni doublon)")
	t.check(float(h.health.hp) / float(h.health.max_hp) <= hp_ratio + 0.0001 and absf(h.zone_cd.remaining / h.data.zone_cooldown - zone_frac) < 0.02,
		"C : ni PV gagnes (%d PV) ni recharge remise a zero (zone a %.0f %%)" % [h.health.hp, 100.0 * h.zone_cd.remaining / h.data.zone_cooldown])
	# Piédestal tiré pour l'autre héros : jamais accordé.
	var p := RewardPedestal.new()
	p.setup(1, &"relic", &"lame_remanente")
	p.position = h.global_position
	arena.actors.add_child(p)
	h.intent.interact_held = true
	await frames(40)
	h.intent.interact_held = false
	t.check(p.is_on_it(h) and p.refused and not p.is_taken and not h.loadout.has(&"lame_remanente") and is_instance_valid(p),
		"C : sur le piedestal, maintenir E pour une relique tiree pour l'autre heros -> refus signale, rien accorde")
	arena.queue_free()
	await frames(2)


## Braise captive + Grimoire (Mage) : de vrais traits en rafale -> au plus une réaction par
## cible toutes les 1,5 s (plus de réaction à chaque trait).
func test_burn_grimoire_rate() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"grunts"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = MAGE
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			n.queue_free()
	await frames(2)
	h.health.grant_invulnerability(1000.0)
	h.loadout.add(&"braise_captive")
	h.loadout.add(&"grimoire_reactions")
	var g := grunt_at(arena, Vector2(380, 320), 2000)
	place(h, 300, 1)
	await frames(3)
	g._rest = 1.0e9
	var reactions: Array[int] = [0]
	g.damaged.connect(func(info: DamageInfo) -> void: if info.ability_id == &"relique_reaction": reactions[0] += 1)
	var hp_before: Array[int] = [g.health.hp]
	# Compter les réactions : chaque consommation de l'état pose un délai de réaction.
	var last_until: Array[float] = [-1.0]
	for f: int in 180:  # 3 s de tir continu (environ 15 traits)
		h.intent.attack_held = true
		h.intent.attack_pressed = f % 12 == 0
		await frames(1)
	h.intent.attack_held = false
	t.check(reactions[0] >= 1 and reactions[0] <= 3,
		"Braise + Grimoire : %d reaction(s) en 3 s de tir (au plus une par cible toutes les %.1f s, plus une a chaque trait)" % [reactions[0], RelicEffects.REACTION_COOLDOWN])
	arena.queue_free()
	await frames(2)


# --- Correctifs issus des deux revues finales ----------------------------------------

## Revue architecture (bloquant) : une détonation imbriquée qui achève la cible ne la fait
## pas mourir deux fois (« defeated » émis une seule fois -> pas de victoire prématurée).
func test_single_death_on_nested_kill() -> void:
	var arena := await duo_at(&"grunts")
	var g := grunt_at(arena, Vector2(420, 320), 10)
	var other := grunt_at(arena, Vector2(1100, 320), 600)
	await frames(3)
	g._rest = 1.0e9
	other._rest = 1.0e9
	var deaths: Array[int] = [0]
	g.defeated.connect(func(_e: Enemy) -> void: deaths[0] += 1)
	g.apply_status(&"marque", 5.0, 2)  # marque d'un partenaire (J2)
	var sab := arena.hero
	place(sab, 398, 1)
	await frames(2)
	sab.intent.attack_pressed = true  # 8 dégâts : survit ; la détonation imbriquée (14) l'achève
	await frames(6)
	t.check(deaths[0] == 1 and not arena._resolved, "Mort unique : une detonation imbriquee qui acheve la cible n'emet « defeated » qu'une fois (secteur pas gagne a tort)")
	arena.queue_free()
	await frames(2)


## Revue gameplay : en coop, le Sceau ne permet PAS de consommer ses propres états (il volerait
## la synergie du partenaire) ; seul, il le permet.
func test_seal_never_steals_in_coop() -> void:
	var arena := await duo_at(&"grunts")
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			n.queue_free()
	await frames(2)
	var mage := arena.hero_for_slot(2)
	mage.loadout.add(&"sceau_cooperation")
	var g := grunt_at(arena, Vector2(360, 320), 2000)
	place(mage, 300, 1)
	place(arena.hero, 700, -1)
	await frames(3)
	g._rest = 1.0e9
	mage.intent.zone_pressed = true
	await frames(20)
	mage.intent.attack_pressed = true
	await frames(20)
	t.check(g.has_status(&"marque"), "Sceau en coop : le Mage ne consomme pas sa propre marque (reservee a la detonation du Sabreur)")
	arena.queue_free()
	await frames(2)


## Revue gameplay : chef du Puits sonné contre un mur (×1,5) : les coups gardent leurs drapeaux
## (Lame rémanente se déclenche encore sur le coup final ; un écho reste secondaire).
func test_boosted_hits_keep_flags() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"chef_puits"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	h.health.grant_invulnerability(1000.0)
	h.loadout.add(&"lame_remanente")
	var b := arena.tier_boss as BossPuits
	b._gap = 1.0e9
	b._end_charge(5.0, true)  # sonné contre un mur plein (état réel produit par la charge)
	var received: Array[DamageInfo] = []
	b.damaged.connect(func(info: DamageInfo) -> void: received.append(info))
	place(h, b.global_position.x - 30.0, 1)
	await frames(2)
	for i: int in 3:
		h.intent.attack_pressed = true
		await frames(24)
	await frames(40)
	var blades: Array = received.filter(func(i: DamageInfo) -> bool: return i.ability_id == &"relique_lame")
	var finisher: Array = received.filter(func(i: DamageInfo) -> bool: return i.tag == &"finisher")
	t.check(not finisher.is_empty() and not blades.is_empty() and blades.all(func(i: DamageInfo) -> bool: return i.derived and i.origin == &"sabreur_slash"),
		"Chef sonne (x1,5) : le coup final garde son etiquette, Lame remanente se declenche et reste un coup secondaire attribue")
	arena.queue_free()
	await frames(2)


## Revue gameplay : Fer lesté a un effet réel (étourdissement bref des ennemis ordinaires) ;
## Prison de givre inflige 8 dégâts ; Pas de vent laisse l'onde au sol à sauter.
func test_relic_and_technique_adjustments() -> void:
	var arena := await duo_at(&"grunts")
	for n: Node in arena.actors.get_children():
		if n is Grunt:
			n.queue_free()
	await frames(2)
	var sab := arena.hero
	sab.loadout.add(&"fer_leste")
	var g := grunt_at(arena, Vector2(330, 320), 2000)
	place(sab, 300, 1)
	place(arena.hero_for_slot(2), 800, -1)
	await frames(3)
	g._rest = 1.0e9
	sab.intent.zone_pressed = true
	await frames(3)
	t.check(g.phase == Enemy.Phase.STAGGER, "Fer leste : la vraie onde etourdit brievement un ennemi ordinaire")
	var mage := arena.hero_for_slot(2)
	mage.loadout.technique = &"prison_givre"
	var g2 := grunt_at(arena, Vector2(560, 320), 2000)
	place(mage, 500, 1)
	await frames(3)
	g2._rest = 1.0e9
	var hp0: int = g2.health.hp
	mage.intent.zone_pressed = true
	await frames(20)
	t.check(hp0 - g2.health.hp == MageKit.FROST_DAMAGE and g2.has_status(&"givre"), "Prison de givre : 8 degats (au lieu de 0) en plus du gel et de la marque")
	mage.loadout.add(&"pas_de_vent")
	var wave := EnemyProjectile.new()
	wave.setup(&"wave", Vector2(-60, 0), Vector2(12, 14), DamageInfo.make(5, &"t"), 3.0, true)  # derrière le Mage, s'éloigne
	arena.add_child(wave)
	wave.global_position = mage.global_position + Vector2(-30, -9)  # au ras du sol, sans le toucher
	await frames(2)
	var alive_before: bool = is_instance_valid(wave)  # témoin : l'onde existe avant l'esquive
	mage.intent.dodge_pressed = true
	await frames(2)
	t.check(alive_before and is_instance_valid(wave), "Pas de vent : l'onde au sol n'est pas dissipee (elle reste a sauter : contre-jeu du chef du Puits)")
	arena.queue_free()
	await frames(2)
