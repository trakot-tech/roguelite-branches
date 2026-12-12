extends RefCounted
## P04 · G03 (audit, aucun changement du jeu) : soin des vasques, prix du soin chez Cabre,
## or d'expédition solo et à deux, coffre de la Réserve, pas de re-crédit à la revisite.
## Les sources et le marchand sont pilotés pas à pas (appel direct de leur traitement) pour des
## durées exactes ; l'or passe par les vrais points d'entrée de TestArena.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const HOST := NetSync.HOST_SLOT
const GUEST := NetSync.GUEST_SLOT

var t: Node


func run(runner: Node) -> void:
	t = runner
	_test_heal_formula()
	await _test_heal_source()
	await _test_merchant_solo()
	await _test_merchant_duo()
	await _test_gold()


# --- Soin : formule ---------------------------------------------------------------

func _test_heal_formula() -> void:
	t.check(HealSource.HEAL_RATIO == 0.25 and HealSource.USE_TIME == 0.5,
		"G03 · soin : 25 % des PV max, maintien de 0,5 s")
	t.check(HealSource.heal_amount(100) == 25 and HealSource.heal_amount(101) == 26
		and HealSource.heal_amount(5) == 2 and HealSource.heal_amount(1) == 1,
		"G03 · soin : le montant est arrondi au supérieur (100 -> 25, 101 -> 26, 5 -> 2, 1 -> 1)")


# --- Soin : vasque ----------------------------------------------------------------

func _hold(src: HealSource, h: Hero, seconds: float) -> void:
	h.intent.interact_held = true
	src._physics_process(seconds)


func _release(src: HealSource, h: Hero) -> void:
	h.intent.interact_held = false
	src._physics_process(0.0)


func _test_heal_source() -> void:
	var world: Node2D = t._make_world()
	var a: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var b: Hero = t._spawn_hero(world, MAGE, 100.0)
	b.player_slot = GUEST
	await t._frames(2)
	b.global_position = a.global_position
	var src := HealSource.new()
	world.add_child(src)
	src.global_position = a.global_position
	var healed: Array = []
	src.used.connect(func(slot: int, amount: int) -> void: healed.append([slot, amount]))
	var full: int = a.health.max_hp

	# PV pleins : rien n'est soigné ni consommé.
	a.health.hp = full
	_hold(src, a, HealSource.USE_TIME * 2.0)
	t.check(a.health.hp == full and not src.used_by.has(HOST) and healed.is_empty()
		and src.full_hp_notice.has(HOST),
		"G03 · vasque : PV pleins = aucun effet, la vasque reste disponible", {"hp": a.health.hp})
	_release(src, a)

	# Maintien interrompu : rien. Il faut 0,5 s d'affilée.
	a.health.hp = 1
	_hold(src, a, 0.3)
	_release(src, a)
	_hold(src, a, 0.3)
	t.check(a.health.hp == 1 and not src.used_by.has(HOST),
		"G03 · vasque : un maintien relâché avant 0,5 s ne soigne pas")
	_release(src, a)
	_hold(src, a, 0.2)
	t.check(a.health.hp == 1, "G03 · vasque : 0,2 s de maintien ne suffit pas")
	_hold(src, a, 0.35)
	var expected: int = mini(1 + HealSource.heal_amount(full), full)
	t.check(a.health.hp == expected and src.used_by.has(HOST) and healed == [[HOST, expected - 1]],
		"G03 · vasque : après 0,5 s de maintien, +25 % des PV max", {"hp": a.health.hp, "attendu": expected})
	_release(src, a)

	# Une seule utilisation par joueur.
	a.health.hp = 1
	_hold(src, a, HealSource.USE_TIME * 2.0)
	t.check(a.health.hp == 1 and healed.size() == 1,
		"G03 · vasque : le même joueur ne peut pas l'utiliser deux fois")
	_release(src, a)

	# L'autre joueur garde son utilisation ; arrondi au supérieur vérifié sur 101 PV max.
	b.health.max_hp = 101
	b.health.hp = 1
	_hold(src, b, HealSource.USE_TIME)
	t.check(b.health.hp == 27 and src.used_by.has(GUEST) and healed.size() == 2,
		"G03 · vasque : le 2e joueur a sa propre utilisation (101 PV max -> +26)", {"hp": b.health.hp})
	_release(src, b)

	# Héros mort ou au sol : aucun soin, la vasque n'est pas consommée.
	var src2 := HealSource.new()
	world.add_child(src2)
	src2.global_position = a.global_position
	a.health.hp = 0
	a.state = Hero.State.DEAD
	_hold(src2, a, HealSource.USE_TIME * 2.0)
	t.check(a.health.hp == 0 and a.is_dead() and not src2.used_by.has(HOST),
		"G03 · vasque : un héros à terre n'est ni soigné ni relevé, la vasque reste disponible")
	_release(src2, a)

	# Plafond : jamais au-dessus du maximum.
	b.health.hp = b.health.max_hp - 3
	_hold(src2, b, HealSource.USE_TIME)
	t.check(b.health.hp == b.health.max_hp,
		"G03 · vasque : le soin ne dépasse jamais les PV max")
	await t._cleanup(world)


# --- Marchand : solo (bourse commune biome_gold) ----------------------------------

func _buy(m: BiomeMerchant, h: Hero, run: Dictionary, seconds: float, individual: bool = false) -> void:
	h.intent.interact_held = true
	m.update_offer(h, run, seconds, individual, false, true)
	h.intent.interact_held = false
	m.update_offer(h, run, 0.0, individual, false, true)


func _sold(run: Dictionary, slot: int, individual: bool) -> bool:
	return BiomeRoomState.shop(run, slot, individual).get(BiomeRoomState.HEAL_SOLD, false)


func _test_merchant_solo() -> void:
	t.check(BiomeMerchant.PRICE == 15, "G03 · marchand : le soin coûte 15 or")
	var world: Node2D = t._make_world()
	var a: Hero = t._spawn_hero(world, SABREUR, 100.0)
	await t._frames(2)
	var m := BiomeMerchant.new()
	world.add_child(m)
	m.global_position = a.global_position
	var full: int = a.health.max_hp
	var run: Dictionary = {"biome_gold": 14}

	a.health.hp = 1
	_buy(m, a, run, HealSource.USE_TIME * 2.0)
	t.check(a.health.hp == 1 and run["biome_gold"] == 14 and not _sold(run, HOST, false),
		"G03 · marchand : 14 or = refus, aucun débit, aucun soin, offre gardée", {"or": run["biome_gold"]})

	run["biome_gold"] = 15
	a.health.hp = full
	_buy(m, a, run, HealSource.USE_TIME * 2.0)
	t.check(a.health.hp == full and run["biome_gold"] == 15 and not _sold(run, HOST, false),
		"G03 · marchand : PV pleins = refus, aucun débit")

	a.health.hp = 1
	_buy(m, a, run, 0.3)
	t.check(a.health.hp == 1 and run["biome_gold"] == 15 and not _sold(run, HOST, false),
		"G03 · marchand : maintien trop court = aucun débit")

	var dead_run: Dictionary = {"biome_gold": 15}
	a.health.hp = 0
	a.state = Hero.State.DEAD
	_buy(m, a, dead_run, HealSource.USE_TIME * 2.0)
	t.check(dead_run["biome_gold"] == 15 and not _sold(dead_run, HOST, false),
		"G03 · marchand : héros à terre = aucun achat, aucun débit")
	a.state = Hero.State.NORMAL

	a.health.hp = 1
	_buy(m, a, run, HealSource.USE_TIME)
	var expected: int = mini(1 + HealSource.heal_amount(full), full)
	t.check(a.health.hp == expected and run["biome_gold"] == 0 and _sold(run, HOST, false),
		"G03 · marchand : achat = 15 or débités et soin appliqué ensemble", {"hp": a.health.hp, "or": run["biome_gold"]})

	run["biome_gold"] = 30
	a.health.hp = 1
	_buy(m, a, run, HealSource.USE_TIME * 2.0)
	t.check(a.health.hp == 1 and run["biome_gold"] == 30,
		"G03 · marchand : soin épuisé = aucun second débit")
	await t._cleanup(world)


# --- Marchand : à deux (bourse par place) -----------------------------------------

func _test_merchant_duo() -> void:
	var world: Node2D = t._make_world()
	var a: Hero = t._spawn_hero(world, SABREUR, 100.0)
	var b: Hero = t._spawn_hero(world, MAGE, 100.0)
	b.player_slot = GUEST
	await t._frames(2)
	b.global_position = a.global_position
	var m := BiomeMerchant.new()
	world.add_child(m)
	m.global_position = a.global_position
	var run: Dictionary = {}
	BiomeRoomState.add_coop_gold(run, HOST, 20)
	BiomeRoomState.add_coop_gold(run, GUEST, 10)

	b.health.hp = 1
	_buy(m, b, run, HealSource.USE_TIME * 2.0, true)
	t.check(b.health.hp == 1 and BiomeRoomState.coop_gold(run, GUEST) == 10
		and BiomeRoomState.coop_gold(run, HOST) == 20 and not _sold(run, GUEST, true),
		"G03 · marchand à deux : l'invité sans assez d'or est refusé, aucune bourse débitée")

	a.health.hp = 1
	_buy(m, a, run, HealSource.USE_TIME, true)
	t.check(BiomeRoomState.coop_gold(run, HOST) == 5 and BiomeRoomState.coop_gold(run, GUEST) == 10
		and _sold(run, HOST, true) and not _sold(run, GUEST, true),
		"G03 · marchand à deux : l'achat de l'hôte ne débite que sa bourse et n'épuise que son stock")
	await t._cleanup(world)


# --- Or d'expédition, coffre, revisite ---------------------------------------------

func _arena() -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = false
	arena.dug_sites_enabled = false
	arena.net_config = {"net_test": true}
	var player: Hero = arena.get_node("Hero")
	player.use_device_input = false
	t.add_child(arena)
	return arena


func _clear(arena: TestArena, room: StringName, target: bool) -> Vector2i:
	arena.encounter = room
	arena._route_corruption_target = target
	return arena._credit_route_corruption()


func _wallet(arena: TestArena) -> Vector2i:
	return Vector2i(BiomeRoomState.coop_gold(arena.run, HOST), BiomeRoomState.coop_gold(arena.run, GUEST))


func _test_gold() -> void:
	var arena := _arena()
	arena.save_dir = ""  # aucune écriture de reprise : seuls les soldes en mémoire sont contrôlés
	arena.run["biome"] = String(BiomeLayout.PUITS)
	arena.run["biome_gold"] = 0

	# Solo : 5 or au nettoyage d'une salle avec cible (décision validée du 05/12 : +5 or de corruption).
	var r := _clear(arena, BiomeLayout.CACHOT, true)
	t.check(r.y == 5 and arena.run["biome_gold"] == 5,
		"G03 · or solo : une salle nettoyée verse 5 or", {"retour": r, "or": arena.run["biome_gold"]})
	r = _clear(arena, BiomeLayout.CACHOT, true)
	t.check(r == Vector2i.ZERO and arena.run["biome_gold"] == 5,
		"G03 · or solo : revenir dans une salle déjà nettoyée ne crédite rien")
	r = _clear(arena, BiomeLayout.DESCENTE, false)
	t.check(r.y == 0 and arena.run["biome_gold"] == 5,
		"G03 · or solo : une salle sans cible de corruption ne verse pas d'or (règle actuelle du code)")

	# Coffre solo : 15 or, une seule fois.
	arena.encounter = BiomeLayout.CACHOT
	arena._on_room_chest_taken(HOST, &"coffre", &"", &"")
	arena._on_room_chest_taken(HOST, &"coffre", &"", &"")
	t.check(arena.run["biome_gold"] == 20,
		"G03 · coffre solo : +15 or, une seule fois", {"or": arena.run["biome_gold"]})

	# À deux : bourses par place, alternance 3/2 puis 2/3.
	arena.coop_biomes_active = true
	var key_a := arena._biome_route_key(BiomeLayout.MERCHANT)
	var key_b := arena._biome_route_key(BiomeLayout.ALTAR)
	_clear(arena, BiomeLayout.MERCHANT, true)
	t.check(_wallet(arena) == Vector2i(3, 2) and BiomeRoomState.coop_receipt(arena.run, key_a) == Vector2i(3, 2),
		"G03 · or à deux : 1re salle nettoyée = 3 pour l'hôte, 2 pour l'invité", {"bourses": _wallet(arena)})
	_clear(arena, BiomeLayout.ALTAR, true)
	t.check(_wallet(arena) == Vector2i(5, 5) and BiomeRoomState.coop_receipt(arena.run, key_b) == Vector2i(2, 3),
		"G03 · or à deux : 2e salle = 2 / 3 (alternance), total 5 / 5", {"bourses": _wallet(arena)})
	r = _clear(arena, BiomeLayout.MERCHANT, true)
	t.check(r == Vector2i.ZERO and _wallet(arena) == Vector2i(5, 5),
		"G03 · or à deux : revisite d'une salle nettoyée = aucun re-crédit, alternance intacte")
	t.check(arena.run["biome_gold"] == 20,
		"G03 · or à deux : la bourse solo n'est pas touchée")

	# Coffre à deux : 15 or pour la place qui le prend, rien pour l'autre.
	arena.encounter = BiomeLayout.ALTAR
	arena._on_room_chest_taken(GUEST, &"coffre", &"", &"")
	arena._on_room_chest_taken(HOST, &"coffre", &"", &"")
	t.check(_wallet(arena) == Vector2i(5, 20),
		"G03 · coffre à deux : +15 or pour celui qui le prend seulement, une seule fois", {"bourses": _wallet(arena)})
	arena.coop_biomes_active = false
	await t._cleanup(arena)
