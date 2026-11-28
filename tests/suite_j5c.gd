extends RefCounted
## Tests J5-c : synergies Sabreur ↔ Mage dans les deux sens, par de VRAIS coups des deux héros ;
## autonomie solo (rien ne change seul, aucun malus) ; Sceau de coopération ; chefs ; garde-fous.

const ARENA_SCENE: PackedScene = preload("res://scenes/arena/test_arena.tscn")
const GRUNT_SCENE: PackedScene = preload("res://scenes/enemies/grunt.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")

var t: Node


func run(runner: Node) -> void:
	t = runner
	await test_mage_marks_sabreur_detonates()
	await test_sabreur_cuts_mage_shatters()
	await test_solo_autonomy_no_self_synergy()
	await test_seal_amplifies_and_enables_solo_version()
	await test_chief_takes_detonation_without_stagger()


func frames(n: int) -> void:
	await t._frames(n)


## Arène d'entraînement nettoyée, J1 = Sabreur (hôte), J2 = Mage (invité local), invulnérables.
func duo() -> TestArena:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"grunts"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = SABREUR
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	arena.spawn_guest(&"mage")
	arena.load_sector(&"grunts")
	await frames(2)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	for hh: Hero in arena.present_heroes():
		hh.health.grant_invulnerability(100.0)
	return arena


func grunt_at(arena: TestArena, pos: Vector2, hp: int = 600) -> Grunt:
	var g: Grunt = GRUNT_SCENE.instantiate()
	g.position = pos
	g.max_hp = hp
	g.poise = 0
	g.move_speed = 0.0  # cible immobile : la mesure ne dépend pas de sa patrouille
	arena.actors.add_child(g)
	return g


func place(h: Hero, x: float, face: int) -> void:
	h.global_position = Vector2(x, 320)
	h.velocity = Vector2.ZERO
	h.facing = face


func test_mage_marks_sabreur_detonates() -> void:
	var arena := await duo()
	var sab := arena.hero
	var mage := arena.hero_for_slot(2)
	var g := grunt_at(arena, Vector2(420, 320))
	place(mage, 360, 1)  # la zone du Mage tombe 60 px devant lui, sur le grunt
	place(sab, 600, -1)
	await frames(5)
	g._rest = 1.0e9
	mage.intent.zone_pressed = true
	await frames(20)
	t.check(g.has_status(&"marque") and int(g.statuses[&"marque"]["src"]) == 2, "Synergie Mage -> Sabreur : la vraie zone du Mage pose une marque")
	place(sab, 398, 1)
	await frames(3)
	var hp0: int = g.health.hp
	sab.intent.attack_pressed = true
	await frames(4)
	t.check(not g.has_status(&"marque") and hp0 - g.health.hp == SabreurKit.COMBO[0]["damage"] + Synergies.DETONATION_DAMAGE and g.phase == Enemy.Phase.STAGGER,
		"Synergie Mage -> Sabreur : un coup du Sabreur fait detoner la marque (+%d degats, etourdissement) (%d)" % [Synergies.DETONATION_DAMAGE, hp0 - g.health.hp])
	var flashes: int = arena.actors.get_children().filter(func(n: Node) -> bool: return n is FxFlash).size()
	t.check(flashes >= 1, "Synergie : signe visuel de detonation (replique a l'invite)")
	arena.queue_free()
	await frames(2)


func test_sabreur_cuts_mage_shatters() -> void:
	var arena := await duo()
	var sab := arena.hero
	var mage := arena.hero_for_slot(2)
	var g1 := grunt_at(arena, Vector2(420, 320))
	var g2 := grunt_at(arena, Vector2(480, 320))
	place(sab, 400, 1)
	place(mage, 200, 1)
	await frames(5)
	g1._rest = 1.0e9
	g2._rest = 1.0e9
	sab.intent.zone_pressed = true
	await frames(4)
	t.check(g1.has_status(&"entaille") and int(g1.statuses[&"entaille"]["src"]) == 1, "Synergie Sabreur -> Mage : la vraie onde du Sabreur laisse une entaille")
	g2.consume_status(&"entaille")
	place(sab, 600, -1)
	var hp2: int = g2.health.hp
	mage.intent.attack_pressed = true
	await frames(60)
	t.check(not g1.has_status(&"entaille") and hp2 - g2.health.hp >= Synergies.SHARD_DAMAGE,
		"Synergie Sabreur -> Mage : un trait du Mage eclate l'entaille ; les eclats touchent un autre ennemi proche (%d)" % (hp2 - g2.health.hp))
	arena.queue_free()
	await frames(2)


func test_solo_autonomy_no_self_synergy() -> void:
	# Mage seul : sa zone pose une marque que son propre trait ne consomme PAS (aucun effet seul).
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"grunts"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.data = MAGE
	h.use_device_input = false
	t.add_child(arena)
	await frames(2)
	for n: Node in arena.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	h.health.grant_invulnerability(100.0)
	var g := grunt_at(arena, Vector2(360, 320))
	place(h, 300, 1)
	await frames(5)
	g._rest = 1.0e9
	h.intent.zone_pressed = true
	await frames(20)
	var hp0: int = g.health.hp
	h.intent.attack_pressed = true
	await frames(20)
	t.check(g.has_status(&"marque") and hp0 - g.health.hp == MageKit.PROJ_DAMAGE,
		"Solo : un heros ne declenche pas ses propres etats -> kit solo inchange, aucun malus (trait %d degats)" % (hp0 - g.health.hp))
	arena.queue_free()
	await frames(2)


func test_seal_amplifies_and_enables_solo_version() -> void:
	var arena := await duo()
	var sab := arena.hero
	var mage := arena.hero_for_slot(2)
	sab.loadout.add(&"sceau_cooperation")
	var g := grunt_at(arena, Vector2(420, 320))
	place(mage, 360, 1)
	place(sab, 600, -1)
	await frames(5)
	g._rest = 1.0e9
	mage.intent.zone_pressed = true
	await frames(20)
	place(sab, 398, 1)
	await frames(3)
	var hp0: int = g.health.hp
	sab.intent.attack_pressed = true
	await frames(4)
	var with_seal: int = hp0 - g.health.hp - int(SabreurKit.COMBO[0]["damage"])
	t.check(with_seal == int(round(Synergies.DETONATION_DAMAGE * Synergies.SEAL_MULT)), "Sceau de cooperation : synergie renforcee x1,5 (detonation %d)" % with_seal)
	arena.queue_free()
	await frames(2)
	# Seul avec le Sceau : version atténuée (×0,5) de ses propres états.
	var solo: TestArena = ARENA_SCENE.instantiate()
	solo.start_encounter = &"grunts"
	solo.auto_respawn = false
	var m: Hero = solo.get_node("Hero")
	m.data = MAGE
	m.use_device_input = false
	t.add_child(solo)
	await frames(2)
	for n: Node in solo.actors.get_children():
		if n is Enemy:
			n.queue_free()
	await frames(2)
	m.health.grant_invulnerability(100.0)
	m.loadout.add(&"sceau_cooperation")
	var g2 := grunt_at(solo, Vector2(360, 320))
	place(m, 300, 1)
	await frames(5)
	g2._rest = 1.0e9
	m.intent.zone_pressed = true  # VRAIE zone du Mage seul : pose sa propre marque
	await frames(20)
	var hp1: int = g2.health.hp  # mesuré après la pose de la marque
	m.intent.attack_pressed = true
	await frames(20)
	t.check(not g2.has_status(&"marque") and hp1 - g2.health.hp == MageKit.PROJ_DAMAGE + int(round(Synergies.SHARD_FALLBACK_DAMAGE * Synergies.SELF_MULT)),
		"Sceau de cooperation, seul : version attenuee de la synergie avec ses propres etats (solution solo independante)")
	solo.queue_free()
	await frames(2)


func test_chief_takes_detonation_without_stagger() -> void:
	var arena: TestArena = ARENA_SCENE.instantiate()
	arena.start_encounter = &"chef_puits"
	arena.auto_respawn = false
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	await frames(2)
	arena.spawn_guest(&"mage")
	arena.load_sector(&"chef_puits")
	await frames(3)
	var b := arena.tier_boss
	b._gap = 1.0e9
	var sab := arena.hero
	sab.health.grant_invulnerability(100.0)
	b.apply_status(&"marque", 5.0, 2)
	place(sab, b.global_position.x - 30.0, 1)
	await frames(3)
	var hp0: int = b.health.hp
	sab.intent.attack_pressed = true
	await frames(4)
	t.check(hp0 - b.health.hp >= Synergies.DETONATION_DAMAGE and b.phase != Enemy.Phase.STAGGER,
		"Synergie contre un chef : la detonation blesse mais n'etourdit pas (pas de verrouillage du boss)")
	arena.queue_free()
	await frames(2)
