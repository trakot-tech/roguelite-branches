extends RefCounted
## Tests J5-a : chefs de faction, repaire, propriétés génériques du terrain, corrections du
## conflit (un coup ≠ victoire, héros perché menacé), prédiction réseau (rejeu dans la physique).
## Les vrais combats complets (bots, graines) sont dans tests/chief_report.gd.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const HERO_SCENE: PackedScene = preload("res://scenes/heroes/hero.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const WATCH_POS := Vector2(60, 96)

var t: Node


func run(runner: Node) -> void:
	t = runner
	await test_prediction_pipeline_exact(&"mage")
	await test_prediction_pipeline_exact(&"sabreur")
	await test_single_hit_does_not_decide_battle()
	await test_perched_hero_is_threatened()
	await test_boss_follows_alignment_not_territory()
	await test_defeat_is_a_retreat_and_chief_returns()
	await test_fragile_blocks_are_generic()
	await test_fire_ground_is_generic()
	test_telegraphs_and_gaps_have_floors()
	await test_leap_requires_a_safe_spot()
	await test_trail_never_traps_against_wall()
	await test_ram_pillar_and_wall()
	await test_stones_against_perched_hero()
	await test_heavy_chief_turns_slowly()
	await test_coop_scaling_is_moderate()
	await test_breakable_solid_on_guest()
	await test_deferred_reconcile_keeps_hard_reset()
	await test_leap_landing_guaranteed_and_death_midair()
	await test_cretes_reaches_hero_on_pillar()
	await test_coop_follows_team_changes()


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


func wait_until(cond: Callable, seconds: float) -> bool:
	for i: int in int(seconds * 60.0):
		if cond.call():
			return true
		await frames(1)
	return cond.call()


# --- Réseau -----------------------------------------------------------------

## Chaîne hôte/invité hors réseau avec 12 images de retard par sens : rejeu dans le pas de
## physique → la prédiction coïncide avec l'hôte (cause des corrections résiduelles de J4).
## Sabreur (V2.2) : avec ses nouvelles actions, toutes réellement exécutées chez l'hôte.
func test_prediction_pipeline_exact(hero_id: StringName) -> void:
	var arena := await arena_at(&"refuge")
	var g := arena.spawn_guest(hero_id)
	g.global_position = Vector2(300, 320)
	var sabreur: bool = hero_id == &"sabreur"
	if sabreur:
		g.ultimate_charge = Hero.ULTIMATE_CHARGE_MAX
	var acts: Dictionary = {}
	var net := arena.net
	net.mode = NetSync.Mode.HOST
	net._guest_peer = 0
	net._reset_input_tracking()
	var clone: Hero = HERO_SCENE.instantiate()
	clone.data = g.data
	clone.player_slot = 3
	arena.add_child(clone)
	clone.predicted = true
	await frames(30)
	clone.set_movement_state(g.movement_state())
	clone.refresh_floor()
	var counts := NetSync.zero_counts()
	var to_host: Array = []
	var to_guest: Array = []
	var corrections: int = 0
	var delay: int = 12
	for f: int in range(1, 480):
		var it := HeroIntent.new()
		it.move = 1.0 if (f / 70) % 2 == 0 else -1.0
		it.jump_held = f % 45 < 18
		it.jump_pressed = f % 45 == 0
		it.dodge_pressed = f % 97 == 50
		if sabreur:
			it.heavy_pressed = f % 110 == 20 or f % 45 == 10
			it.heavy_held = f % 110 >= 20 and f % 110 < 60
			it.guard_pressed = f % 130 == 75
			it.tech_pressed = f % 200 == 130
			it.ultimate_pressed = f == 300
		var pressed: Array[bool] = it.edges()
		for i: int in counts.size():
			counts[i] += 1 if pressed[i] else 0
		var holds := it.pack()
		var data := PackedFloat32Array([holds[0], holds[1], holds[2], float(int(holds[3]) & ~HeroIntent.EDGE_BITS)])
		for c: int in counts:
			data.append(float(c))
		data.append(float(f))
		var sim := HeroIntent.new()
		sim.merge_packed(PackedFloat32Array([data[0], data[1], data[2], data[3]]))
		sim.add_edges(pressed)
		var entry: Array = [f, sim, []]
		net._history.append(entry)
		clone.intent.copy_from(sim)
		clone.predict_step(1.0 / 60.0)
		clone.intent.clear_edges()
		entry[2] = clone.movement_state()
		to_host.append([f + delay, data])
		while not to_host.is_empty() and to_host[0][0] <= f:
			net._rpc_input(to_host.pop_front()[1])
		await frames(1)
		acts[g.act] = true
		to_guest.append([f + delay, g.movement_state(), net._last_applied_seq])
		while not to_guest.is_empty() and to_guest[0][0] <= f:
			var s: Array = to_guest.pop_front()
			var before: Vector2 = clone.global_position
			net.reconcile(clone, s[1], s[2], false)
			if before.distance_to(clone.global_position) > 0.5:
				corrections += 1
			clone.visual_offset = Vector2.ZERO
	if sabreur:
		t.check(acts.size() == Hero.Act.size(), "Prediction V2.2 : toutes les actions du Sabreur executees chez l'hote (%s)" % [acts.keys()])
	t.check(corrections <= 4, "Prediction J5 (" + hero_id + ") : 480 images a 12 images de retard par sens -> %d correction(s) > 0,5 px (rejeu dans la physique)" % corrections)
	net.mode = NetSync.Mode.SOLO
	await free_arena(arena)


# --- Conflit (points à corriger) -------------------------------------------------

func test_single_hit_does_not_decide_battle() -> void:
	var arena := await arena_at(SectorDefs.START)
	var st := await enter_conflict(arena)
	var raider: FactionUnit = units_of(arena, st.attacker, FactionUnit.Role.RAIDER)[0]
	raider.receive_hit(DamageInfo.from_player(1, 4, &"test"), null)
	await frames(2)
	arena.hero.global_position = WATCH_POS  # l'équipe se contente ensuite d'observer
	var done := await wait_until(func() -> bool: return st.resolved, 90.0)
	t.check(done and st.alignment == st.defender and st.winner == st.attacker,
		"Conflit : un seul coup sur un assaillant engage l'equipe (defenseurs) mais ne decide pas la bataille (assaillants vainqueurs)")
	await free_arena(arena)


func test_perched_hero_is_threatened() -> void:
	# Contre les assaillants (mobiles) : ils grimpent vers un héros perché qui les a frappés.
	var arena := await arena_at(SectorDefs.START)
	var st := await enter_conflict(arena)
	var raider: FactionUnit = units_of(arena, st.attacker, FactionUnit.Role.RAIDER)[0]
	arena.hero.global_position = Vector2(320, 264)  # plateforme basse centrale du carrefour
	raider.global_position = Vector2(300, 320)
	raider.receive_hit(DamageInfo.from_player(1, 4, &"test"), null)
	var hp0: int = arena.hero.health.hp
	var climbed := await wait_until(func() -> bool: return raider.global_position.y < 300.0 or arena.hero.health.hp < hp0, 8.0)
	t.check(climbed, "Conflit : un assaillant (mobile) saute vers un heros perche qui l'a frappe")
	await free_arena(arena)
	# Contre les défenseurs : pierre en cloche télégraphiée sur un héros perché.
	arena = await arena_at(SectorDefs.START)
	st = await enter_conflict(arena)
	var dfd: FactionUnit = units_of(arena, st.defender, FactionUnit.Role.DEFENDER)[0]
	arena.hero.global_position = Vector2(dfd.global_position.x + 60.0, 264.0)
	dfd.receive_hit(DamageInfo.from_player(1, 4, &"test"), null)
	var stoned := await wait_until(func() -> bool:
		for u: FactionUnit in units_of(arena, st.defender):
			if u.current == u.stone:
				return true
		return false, 8.0)
	t.check(stoned, "Conflit : un defenseur lance une pierre en cloche (marque au sol) sur un heros perche hostile")
	await free_arena(arena)


# --- Chefs : sélection, défaite, retour --------------------------------------------

func _lair_after(arena: TestArena, hit_attacker: bool) -> TierBoss:
	var st := await enter_conflict(arena)
	if hit_attacker:
		units_of(arena, st.attacker)[0].receive_hit(DamageInfo.from_player(1, 4, &"test"), null)
		await frames(2)
	arena.load_sector(SectorDefs.LAIR)  # l'équipe file au repaire (épisode résolu hors présence)
	await frames(3)
	return arena.tier_boss


func test_boss_follows_alignment_not_territory() -> void:
	var arena := await arena_at(SectorDefs.START)
	var b := await _lair_after(arena, false)
	var bosses: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is TierBoss).size()
	t.check(b is Geolier and bosses == 1 and arena.conflict.alignment_cause == "inaction",
		"Repaire : sans intervention (soutien de fait aux Cretes) -> UN seul chef, celui du Puits (camp oppose)")
	await free_arena(arena)
	arena = await arena_at(SectorDefs.START)
	b = await _lair_after(arena, true)
	t.check(b is BossCretes and arena.conflict.winner == arena.conflict.attacker,
		"Repaire : equipe alliee du Puits mais Cretes victorieuses du pillage -> chef des Cretes (camp oppose, pas le vainqueur du territoire)")
	t.check(arena.encounter == SectorDefs.LAIR and arena.hud.encounter_name.contains(WorldState.chief_label(WorldState.CRETES)),
		"Repaire : meme lieu, occupant annonce (%s)" % arena.hud.encounter_name)
	await free_arena(arena)


func test_defeat_is_a_retreat_and_chief_returns() -> void:
	var arena := await arena_at(SectorDefs.START)
	var b := await _lair_after(arena, false)
	b.phase = Enemy.Phase.RECOVERY
	b.health.hp = 1
	b.receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await frames(5)
	var w := arena.world
	t.check(arena.hud.banner.contains("Palier 1 franchi") and arena.hud.banner.contains("retraite") and not arena.hud.banner.contains("réussie"),
		"Defaite : le chef bat en retraite, palier 1 franchi (contenu provisoire), jamais victoire de run")
	t.check(int(w.chief_defeats[WorldState.PUITS]) == 1 and w.tier_boss_defeats == 1 and w.expeditions_completed == 0 and not w.prototype_content_end,
		"Defaite : defaite du chef memorisee (non canonique), palier franchi ; « fin du contenu » seulement au retour (J6, cahier 03 §A) ; aucune expedition completee")
	await frames(int(TierBoss.RETREAT_TIME * 60.0) + 10)
	arena.load_sector(SectorDefs.START)
	await frames(2)
	var b2 := await _lair_after(arena, false)
	t.check(b2 is Geolier and b2.is_alive() and b2.health.hp == b2.health.max_hp,
		"Recurrence : a l'expedition suivante, le meme chef peut revenir (pas de mort definitive, pas de successeur)")
	await free_arena(arena)


# --- Propriétés génériques du terrain ---------------------------------------------

func test_fragile_blocks_are_generic() -> void:
	var arena := await arena_at(&"chef_puits")
	var blocks: Array = arena.actors.get_children().filter(func(n: Node) -> bool: return n is Breakable)
	var pillar: Breakable = blocks.filter(func(b: Breakable) -> bool: return b.resistance == 3)[0]
	var crate: Breakable = blocks.filter(func(b: Breakable) -> bool: return b.resistance == 1)[0]
	t.check(Combat.impact(arena.hero, pillar.rect, 1) == 0 and is_instance_valid(pillar),
		"Bloc fragile : une force 1 ne brise pas un pilier de resistance 3")
	# Vraie zone du Sabreur (force 1) contre la caisse de résistance 1.
	arena.tier_boss._gap = 1.0e9
	arena.hero.global_position = crate.rect.get_center() + Vector2(-30, crate.rect.size.y / 2.0)
	await frames(10)
	arena.hero.intent.zone_pressed = true
	await frames(5)
	t.check(not is_instance_valid(crate), "Bloc fragile : l'onde du Sabreur (force 1) brise une caisse de resistance 1 (propriete generique)")
	t.check(Combat.impact(arena.hero, pillar.rect, 3) == 1, "Bloc fragile : une force 3 brise le pilier")
	arena.load_sector(&"chef_puits")
	await frames(2)
	var after: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is Breakable).size()
	t.check(after == 3, "Bloc fragile : remis en etat au rechargement du secteur (%d blocs)" % after)
	await free_arena(arena)


func test_fire_ground_is_generic() -> void:
	var arena := await arena_at(&"chef_cretes")
	arena.tier_boss._gap = 1.0e9
	var hz := Hazard.new()
	hz.setup(Rect2(100, 308, 120, 12), true, Hazard.FIRE, 1.0)
	arena.actors.add_child(hz)
	var grunt: Grunt = GRUNT_SCENE.instantiate()
	grunt.position = Vector2(160, 320)
	arena.actors.add_child(grunt)
	arena.hero.global_position = Vector2(130, 320)
	arena.tier_boss.global_position = Vector2(190, 320)
	var boss_hp: int = arena.tier_boss.health.hp
	await frames(20)
	t.check(arena.hero.health.hp < arena.hero.health.max_hp and grunt.health.hp < grunt.health.max_hp and arena.tier_boss.health.hp == boss_hp,
		"Sol brulant : blesse heros et ennemis, pas le chef des Cretes (immunite d'element generique)")
	await frames(70)
	t.check(not is_instance_valid(hz), "Sol brulant : s'eteint seul a la fin de sa duree")
	await free_arena(arena)


func test_telegraphs_and_gaps_have_floors() -> void:
	var p := BossPuits.new()
	var c := BossCretes.new()
	var min_windup: float = 99.0
	for s: AttackSpec in [p.slam, p.stones, p.ram, c.leap, c.trail, c.lance]:
		min_windup = minf(min_windup, s.windup)
	p.boss_phase = 2
	p.coop = true
	c.boss_phase = 2
	c.coop = true
	var min_gap: float = 99.0
	for i: int in 200:
		min_gap = minf(min_gap, minf(p.next_gap(), c.next_gap()))
	t.check(min_windup >= 0.7 and min_gap >= TierBoss.GAP_FLOOR,
		"Chefs : aucun telegraphe sous 0,7 s (min %.2f) ; aucun delai entre attaques sous 0,5 s, phase 2 + coop (min %.2f)" % [min_windup, min_gap])
	p.free()
	c.free()


func test_leap_requires_a_safe_spot() -> void:
	var arena := await arena_at(&"chef_cretes")
	var b := arena.tier_boss as BossCretes
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(115, 262)  # plateforme latérale gauche (90 px)
	await frames(3)
	b.target = arena.hero
	t.check(b._leap_target() == arena.hero, "Bond : autorise quand la plateforme de la cible garde un endroit sur")
	var hz := Hazard.new()
	hz.setup(Rect2(70, 250, 90, 12), true, Hazard.FIRE, 5.0)
	arena.actors.add_child(hz)
	await frames(2)
	t.check(b._leap_target() == null, "Bond : refuse si la seule surface de la cible est en feu (aucun coup inevitable)")
	await free_arena(arena)


func test_trail_never_traps_against_wall() -> void:
	var arena := await arena_at(&"chef_cretes")
	var b := arena.tier_boss as BossCretes
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(10, 320)  # acculé contre le mur gauche
	b.global_position = Vector2(150, 320)
	await frames(5)
	b.target = arena.hero
	b.facing = -1
	b._trail_from = 150.0
	b.global_position = Vector2(20, 320)  # la course s'est arrêtée au mur
	b._lay_trail()
	await frames(1)
	var fire: Hazard = null
	for n: Node in arena.actors.get_children():
		if n is Hazard:
			fire = n
	t.check(fire != null and fire.rect.position.x >= 64.0 and not fire.contains_feet(arena.hero.global_position),
		"Trainee : une course arretee au mur laisse >= 64 px sans feu dans le coin (heros accule jamais piege)")
	await free_arena(arena)


func test_ram_pillar_and_wall() -> void:
	var arena := await arena_at(&"chef_puits")
	var b := arena.tier_boss as BossPuits
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(560, 214)
	b.global_position = Vector2(290, 320)  # entre la caisse (312-328) et le pilier gauche (214-228)
	b.facing = -1
	await frames(5)
	b.target = arena.hero
	b.start_attack(b.ram)
	var pillar_hit := await wait_until(func() -> bool: return b.phase == Enemy.Phase.STAGGER, 3.0)
	var pillars: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is Breakable and (n as Breakable).resistance == 3).size()
	t.check(pillar_hit and not b._wall_stun and pillars == 1 and b.global_position.x > 214.0,
		"Charge : brise le premier pilier fragile et s'y arrete (sonnee brievement)")
	await frames(60)
	b.global_position = Vector2(150, 320)
	b.facing = -1
	b.start_attack(b.ram)
	var wall_hit := await wait_until(func() -> bool: return b.phase == Enemy.Phase.STAGGER and b._wall_stun, 3.0)
	var hp0: int = b.health.hp
	b.receive_hit(DamageInfo.from_player(1, 10, &"t"), null)
	t.check(wall_hit and hp0 - b.health.hp == 15, "Charge : contre un mur plein, longuement sonnee et vulnerable (10 -> %d degats)" % (hp0 - b.health.hp))
	await free_arena(arena)


func test_stones_against_perched_hero() -> void:
	var arena := await arena_at(&"chef_puits", MAGE)
	var b := arena.tier_boss as BossPuits
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(320, 214)
	await frames(5)
	b.target = arena.hero
	b._plan_stones()
	var xs: Array[float] = []
	for l: Vector2 in b._landings:
		xs.append(l.x)
	xs.sort()
	var widest: float = 0.0
	for i: int in range(1, xs.size()):
		widest = maxf(widest, xs[i] - xs[i - 1])
	t.check(xs.size() == 3 and widest - BossPuits.STONE_MARK.x >= 30.0,
		"Pierres : contre un heros perche, salve de 3 etalee avec un trou degage >= 30 px (%.0f px)" % (widest - BossPuits.STONE_MARK.x))
	b.boss_phase = 2
	b._plan_stones()
	t.check(b._landings.size() == 5, "Pierres : 5 en phase 2 (le Mage ne peut pas camper en hauteur sans risque)")
	var on_target: bool = b._landings.any(func(l: Vector2) -> bool: return absf(l.x - arena.hero.global_position.x) < 1.0)
	t.check(on_target, "Pierres : une pierre tombe exactement sur un heros perche immobile (rester immobile n'est jamais sur)")
	await free_arena(arena)


func test_heavy_chief_turns_slowly() -> void:
	var arena := await arena_at(&"chef_puits")
	var b := arena.tier_boss as BossPuits
	b._gap = 1.0e9
	b.facing = -1
	arena.hero.global_position = b.global_position + Vector2(40, 0)  # dans son dos
	await frames(12)
	var still_back: bool = b.facing == -1
	await frames(30)
	t.check(still_back and b.facing == 1, "Chef du Puits : se retourne lentement (dos ouvert ~0,45 s), pas de volte-face instantanee")
	await free_arena(arena)


func test_coop_scaling_is_moderate() -> void:
	var solo := await arena_at(&"chef_cretes")
	var hp_solo: int = solo.tier_boss.health.max_hp
	await free_arena(solo)
	var duo := await arena_at(&"chef_cretes", SABREUR, true)
	var hp_duo: int = duo.tier_boss.health.max_hp
	t.check(hp_duo == int(round(hp_solo * TierBoss.COOP_HP_MULT)) and duo.tier_boss.coop,
		"Coop : PV x1,4 seulement (%d -> %d), attention partagee, cadence legerement accrue (pas de sac a PV x2)" % [hp_solo, hp_duo])
	await free_arena(duo)


## Revue J5-a : chez l'invité, les entités répliquées sont désactivées ; un bloc fragile doit
## pourtant rester solide (sinon le héros prédit le traverse et la prédiction diverge).
func test_breakable_solid_on_guest() -> void:
	var arena := await arena_at(&"refuge")
	var blk: Breakable = arena.net._create_entity(&"breakable")
	blk.process_mode = Node.PROCESS_MODE_DISABLED  # exactement comme client_apply_entities
	blk.apply_net_state({"r": Rect2(400, 260, 14, 60), "res": 3})
	arena.actors.add_child(blk)
	await frames(3)
	var q := PhysicsRayQueryParameters2D.create(Vector2(380, 300), Vector2(430, 300), Combat.WORLD_MASK)
	var hit := arena.get_world_2d().direct_space_state.intersect_ray(q)
	t.check(not hit.is_empty() and hit["collider"] == blk, "Reseau : un bloc fragile replique (desactive) reste solide chez l'invite")
	await free_arena(arena)


## Revue J5-a : la réconciliation différée garde le recalage franc si plusieurs instantanés
## arrivent dans la même image (rechargement de secteur au milieu).
func test_deferred_reconcile_keeps_hard_reset() -> void:
	var arena := await arena_at(&"refuge")
	var h := arena.hero
	h.predicted = true
	var net := arena.net
	net.mode = NetSync.Mode.CLIENT
	var far: Array = h.movement_state()
	far[0] = h.global_position + Vector2(10, 0)
	net.queue_reconcile(h, far, 0, true)   # instantané avec rechargement
	var near: Array = h.movement_state()
	near[0] = h.global_position + Vector2(12, 0)
	net.queue_reconcile(h, near, 0, false)  # instantané suivant, même image
	var pending_hard: bool = bool(net._pending_reconcile[3])
	net._apply_pending_reconcile()
	t.check(pending_hard and h.visual_offset == Vector2.ZERO and net._pending_reconcile.is_empty(),
		"Reseau : reconciliation differee -> le dernier etat est applique, le recalage franc d'un rechargement n'est pas perdu")
	net.mode = NetSync.Mode.SOLO
	h.predicted = false
	await free_arena(arena)


func test_leap_landing_guaranteed_and_death_midair() -> void:
	var arena := await arena_at(&"chef_cretes")
	var b := arena.tier_boss as BossCretes
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(150, 320)
	await frames(3)
	b.target = arena.hero
	b.start_attack(b.leap)
	await wait_until(func() -> bool: return b.phase == Enemy.Phase.ACTIVE, 2.0)
	b._leap_clock = -10.0  # simule un vol « en retard » sur la fin de la phase active
	await wait_until(func() -> bool: return b.phase == Enemy.Phase.RECOVERY, 2.0)
	await frames(2)
	t.check(b.collision_mask != 0 and b.global_position.distance_to(b._leap_to) < 2.0,
		"Bond : atterrissage garanti sur la marque meme si le vol se termine en retard (jamais sous le sol)")
	await frames(60)
	b.start_attack(b.leap)
	await wait_until(func() -> bool: return b.phase == Enemy.Phase.ACTIVE, 2.0)
	await frames(10)
	b.health.hp = 1
	b.receive_hit(DamageInfo.from_player(1, 5, &"t"), null)
	await frames(40)
	t.check(b.collision_mask != 0 and b.global_position.y <= 330.0, "Bond : vaincu en plein vol, le chef ne traverse pas le sol pendant sa retraite")
	await free_arena(arena)


func test_cretes_reaches_hero_on_pillar() -> void:
	var arena := await arena_at(&"chef_cretes")
	var b := arena.tier_boss as BossCretes
	b._gap = 1.0e9
	arena.hero.global_position = Vector2(221, 272)  # sommet du pilier fragile (14 px)
	await frames(5)
	b.target = arena.hero
	t.check(b._leap_target() == arena.hero, "Chef des Cretes : un heros sur un pilier etroit reste atteignable par le bond (il peut en sauter)")
	await free_arena(arena)


func test_coop_follows_team_changes() -> void:
	var arena := await arena_at(&"chef_cretes", SABREUR, true)
	var b := arena.tier_boss
	b._gap = 1.0e9
	await wait_until(func() -> bool: return b.phase == Enemy.Phase.IDLE, 3.0)
	var hp_coop: int = b.health.max_hp
	arena.set_guest_absent(true)
	await frames(10)
	var hp_solo: int = b.health.max_hp
	arena.set_guest_absent(false)
	await frames(10)
	t.check(b.coop and b.health.max_hp == hp_coop and hp_solo == b.max_hp,
		"Coop : l'invite part en plein combat -> chef ramene a ses PV solo (%d -> %d) ; il revient -> coop retablie" % [hp_coop, hp_solo])
	await free_arena(arena)
