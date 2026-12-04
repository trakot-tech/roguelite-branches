extends RefCounted
## V2.4 (bestiaire) : dix espèces, variantes, afflictions du héros, composition des rencontres, état réseau.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const GRUNT: PackedScene = preload("res://scenes/enemies/grunt.tscn")

var t: Node
var world: Node2D
var h: Hero


func run(runner: Node) -> void:
	t = runner
	Bestiary.enabled = true
	_check_data()
	_check_compose()
	for kind: StringName in Bestiary.SPECIES:
		await _check_species(kind)
	await _check_net_view()
	await _check_variants()
	await _check_afflictions()
	await _check_scarabee()
	await _check_chevalier()
	await _check_sanglier_wall()
	await _check_spectre()
	await _check_parasite()
	await _check_rats_flee()
	Bestiary.enabled = false


func _setup(data: HeroData = SABREUR) -> void:
	world = t._make_world()
	h = t._spawn_hero(world, data, 100.0)
	h.facing = 1
	await t._frames(2)


func _beast(kind: StringName, x: float, variant: int = 0) -> Beast:
	var b := Bestiary.create(kind, variant)
	b.position = Vector2(x, t.FLOOR_Y)
	world.add_child(b)
	return b


func _check_data() -> void:
	t.check(Bestiary.SPECIES.size() == 10, "Bestiaire : dix espèces")
	var tiers: Dictionary = {}
	for k: StringName in Bestiary.SPECIES:
		tiers[int(Bestiary.SPECIES[k]["tier"])] = true
		t.check(NetSync.ENTITY_REGISTRY.has(k) and ResourceLoader.exists(Bestiary.script_path(k)), "Bestiaire : %s créable et répliqué" % k)
	t.check(tiers.size() == 4, "Bestiaire : quatre paliers (nature → indicible)")
	t.check(Bestiary.species_for_tier(0).size() == 4 and Bestiary.species_for_tier(3).size() == 10, "Bestiaire : chaque palier ajoute ses espèces")


func _check_compose() -> void:
	var spots: Array = [Vector2(400, 300), Vector2(800, 300), Vector2(1200, 300), Vector2(1600, 300)]
	var a: Dictionary = Bestiary.compose(spots, 2, 1234)
	var b: Dictionary = Bestiary.compose(spots, 2, 1234)
	t.check(str(a) == str(b), "Bestiaire : même graine, même rencontre")
	var worst: float = 0.0
	var any_beast: bool = false
	var grunt_always: bool = true
	for s: int in 60:
		var c: Dictionary = Bestiary.compose(spots, s % 4, s)
		var threat: float = (c["grunts"] as Array).size()
		for e: Dictionary in c["beasts"]:
			threat += float(Bestiary.SPECIES[e["kind"]]["threat"])
			any_beast = true
			if int(Bestiary.SPECIES[e["kind"]]["tier"]) > s % 4:
				t.check(false, "Bestiaire : espèce d'un palier trop haut (%s au palier %d)" % [e["kind"], s % 4])
		worst = maxf(worst, threat / spots.size())
		grunt_always = grunt_always and not (c["grunts"] as Array).is_empty()
	t.check(any_beast and worst <= 1.35, "Bestiaire : menace par poste bornée (max x%.2f d'un fantassin)" % worst)
	t.check(grunt_always, "Bestiaire : il reste toujours un fantassin V1")


## Chaque espèce : repère le héros, l'attaque après une préparation annoncée, le blesse ; meurt sous les coups.
func _check_species(kind: StringName) -> void:
	await _setup()
	var gap: Dictionary = {&"sanglier": 120.0, &"cerf_maudit": 120.0, &"spectre_abyssal": 120.0, &"araignee": 24.0, &"parasite": 100.0, &"chauve_souris": 60.0}
	var b := _beast(kind, 100.0 + float(gap.get(kind, 22.0)))
	h.health.max_hp = 999
	h.health.reset()
	var warned: bool = false
	var hurt: bool = false
	for i: int in 300:
		await t._frames(1)
		warned = warned or (b.phase == Enemy.Phase.WINDUP and not b.telegraph_rects().is_empty()) or (b.phase == Enemy.Phase.WINDUP and b.current != null and b.current.kind == &"volley")
		if h.health.hp < h.health.max_hp:
			hurt = true
			break
	t.check(warned, "Bestiaire %s : attaque annoncée" % kind)
	t.check(hurt, "Bestiaire %s : le coup blesse le héros (%d)" % [kind, h.health.max_hp - h.health.hp])
	var died: Array = []
	b.defeated.connect(func(_e: Enemy) -> void: died.append(true))
	b.intangible = false
	for i: int in 80:
		var info := DamageInfo.from_player(1, 12, &"test")
		info.tag = SabreurKit.GUARD_BREAK
		b.receive_hit(info, h)
		await t._frames(1)
		if not b.is_alive():
			break
	t.check(died.size() == 1, "Bestiaire %s : vaincu une seule fois" % kind)
	await t._cleanup(world)


func _check_net_view() -> void:
	await _setup()
	var src := _beast(&"loup", 300.0, Beast.Variant.GIVRE)
	await t._frames(2)
	var view: Beast = Bestiary.create(&"loup")
	view.process_mode = Node.PROCESS_MODE_DISABLED
	world.add_child(view)
	view.apply_net_state(src.net_state())
	t.check(view.variant == Beast.Variant.GIVRE and view.global_position == src.global_position and view.health.max_hp == src.health.max_hp,
		"Bestiaire : l'invité voit la même créature (variante, position, PV)")
	await t._cleanup(world)


func _check_variants() -> void:
	await _setup()
	var normal := _beast(&"loup", 600.0) as Loup
	var elite := _beast(&"loup", 800.0, Beast.Variant.ELITE)
	var foudre := _beast(&"loup", 1000.0, Beast.Variant.FOUDRE) as Loup
	await t._frames(1)
	t.check(elite.health.max_hp == normal.health.max_hp * 2 and elite.damage_mult > 1.2 and elite.body_size.x > normal.body_size.x, "Bestiaire : élite plus robuste, plus forte, plus grande")
	t.check(foudre.bite.windup < normal.bite.windup and foudre.move_speed > normal.move_speed, "Bestiaire : foudre plus vive")
	t.check(normal.attack_element() == &"" and _beast(&"araignee", 1400.0).attack_element() == &"poison", "Bestiaire : l'araignée empoisonne, le loup normal non")
	await t._cleanup(world)


func _check_afflictions() -> void:
	await _setup()
	h.health.max_hp = 200
	h.health.reset()
	h.receive_hit(DamageInfo.make(5, &"t", Vector2.ZERO, &"feu"), null)
	var after_hit: int = h.health.hp
	await t._frames(80)
	t.check(h.health.hp < after_hit and h.afflictions.is_empty(), "Bestiaire : brûlure, le héros perd des PV peu à peu (%d) puis elle cesse" % (after_hit - h.health.hp))
	h.receive_hit(DamageInfo.make(5, &"t", Vector2.ZERO, &"glace"), null)
	t.check(h.slow_time > 1.0 and h.movement_state().size() == 29, "Bestiaire : givre, le héros est ralenti (prédit aussi chez l'invité)")
	await t._frames(40)
	var x0: float = h.position.x
	h.intent.move = 1.0
	await t._frames(30)
	var slow_run: float = h.position.x - x0
	await t._frames(60)
	x0 = h.position.x
	await t._frames(30)
	h.intent.move = 0.0
	t.check(slow_run < (h.position.x - x0) * 0.8, "Bestiaire : ralenti, il court moins loin (%.0f contre %.0f px)" % [slow_run, h.position.x - x0])
	h.health.hp = 2
	h.health.grant_invulnerability(0.0)
	h.receive_hit(DamageInfo.make(1, &"t", Vector2.ZERO, &"poison"), null)
	await t._frames(60)
	t.check(h.is_dead() and h.afflictions.is_empty(), "Bestiaire : le poison peut achever un héros affaibli")
	await t._cleanup(world)


func _check_scarabee() -> void:
	await _setup()
	var s := _beast(&"scarabee", 400.0)
	s.facing = -1
	await t._frames(1)
	var hp0: int = s.health.hp
	s.receive_hit(DamageInfo.from_player(1, 20, &"t"), h)
	var front: int = hp0 - s.health.hp
	hp0 = s.health.hp
	var behind := Node2D.new()
	world.add_child(behind)
	behind.global_position = s.global_position + Vector2(40, 0)
	s.receive_hit(DamageInfo.from_player(1, 20, &"t"), behind)
	var back: int = hp0 - s.health.hp
	t.check(front <= 4 and back >= 30, "Bestiaire scarabée : carapace de face (%d), abdomen de dos (%d)" % [front, back])
	await t._cleanup(world)


func _check_chevalier() -> void:
	await _setup()
	var k := _beast(&"chevalier_dechu", 160.0) as ChevalierDechu
	for i: int in 20:
		await t._frames(1)
		if k.is_guarding():
			break
	k.phase = Enemy.Phase.IDLE
	var hp0: int = k.health.hp
	k.receive_hit(DamageInfo.from_player(1, 20, &"t"), h)
	t.check(hp0 - k.health.hp <= 3 and k.current == k.riposte, "Bestiaire chevalier : garde de face puis riposte")
	k.phase = Enemy.Phase.IDLE
	k.current = null
	hp0 = k.health.hp
	var brk := DamageInfo.from_player(1, 20, &"t")
	brk.tag = SabreurKit.GUARD_BREAK
	k.receive_hit(brk, h)
	t.check(hp0 - k.health.hp == 20, "Bestiaire chevalier : le coup lourd passe la garde")
	await t._cleanup(world)


func _check_sanglier_wall() -> void:
	await _setup()
	h.position.x = 600.0
	var wall := StaticBody2D.new()
	var col := CollisionShape2D.new()
	var shape := RectangleShape2D.new()
	shape.size = Vector2(10, 80)
	col.shape = shape
	wall.add_child(col)
	wall.collision_layer = Combat.WORLD_MASK
	wall.position = Vector2(560, t.FLOOR_Y - 40)
	world.add_child(wall)
	var s := _beast(&"sanglier", 420.0)
	var stunned: bool = false
	for i: int in 240:
		await t._frames(1)
		if s.phase == Enemy.Phase.STAGGER and s.phase_time > 0.8:
			stunned = true
			break
	t.check(stunned and h.health.hp == h.health.max_hp, "Bestiaire sanglier : la charge s'écrase contre le mur, il reste étourdi")
	await t._cleanup(world)


func _check_spectre() -> void:
	await _setup()
	var s := _beast(&"spectre_abyssal", 220.0) as SpectreAbyssal
	var seen: bool = false
	var arrived: bool = false
	for i: int in 240:
		await t._frames(1)
		if s.phase == Enemy.Phase.WINDUP and s.current == s.blink:
			seen = true
			var hp0: int = s.health.hp
			s.receive_hit(DamageInfo.from_player(1, 10, &"t"), h)
			t.check(s.health.hp == hp0, "Bestiaire spectre : intangible pendant la traversée")
			while s.phase == Enemy.Phase.WINDUP:
				await t._frames(1)
			arrived = absf(s.global_position.x - s.aim_point.x) < 1.0 and not s.intangible
			break
	t.check(seen and arrived, "Bestiaire spectre : réapparaît sur la marque annoncée, de nouveau vulnérable")
	await t._cleanup(world)


func _check_parasite() -> void:
	await _setup()
	h.position.x = -400.0
	var host: Enemy = GRUNT.instantiate()
	host.position = Vector2(500, t.FLOOR_Y)
	world.add_child(host)
	var p := _beast(&"parasite", 560.0) as Parasite
	await t._frames(10)
	t.check(p.host == host and is_equal_approx(host.damage_mult, Parasite.BOOST), "Bestiaire parasite : s'attache à une créature voisine et la renforce")
	for i: int in 10:
		p.receive_hit(DamageInfo.from_player(1, 10, &"t"), h)
	await t._frames(2)
	t.check(not p.is_alive() and is_equal_approx(host.damage_mult, 1.0), "Bestiaire parasite : le tuer coupe le renfort")
	await t._cleanup(world)


func _check_rats_flee() -> void:
	await _setup()
	var r := _beast(&"rat_geant", 180.0)
	await t._frames(3)
	r.receive_hit(DamageInfo.from_player(1, 3, &"t"), h)
	await t._frames(20)
	t.check(r.position.x > 185.0 and r.facing == 1, "Bestiaire rat : seul et blessé, il fuit")
	await t._cleanup(world)
