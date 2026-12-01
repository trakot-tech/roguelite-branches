extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const GRUNT := preload("res://scenes/enemies/grunt.tscn")
const WEIGHTS := preload("res://data/loot/sector_weights.gd")
const SALT: StringName = &"sel_des_cretes"
const LENS: StringName = &"lentille_du_puits"


func run(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = &"refuge"
	arena.auto_respawn = false
	var h: Hero = arena.get_node("Hero")
	h.use_device_input = false
	t.add_child(arena)
	var guest := arena.spawn_guest(&"mage")
	arena.world.techniques_unlocked.clear()
	_check_tables(t, arena, h, guest)
	_check_legacy_save(t, arena, h)
	_check_coop(t, arena, guest)
	_check_effects(t, arena, h, guest)
	arena.queue_free()
	await t._frames(2)


func _check_tables(t: Node, arena: TestArena, h: Hero, guest: Hero) -> void:
	t.check(not WEIGHTS.ELITE_ENABLED and not WEIGHTS.ELITE_PROPOSAL.is_empty(),
		"Butin : proposition élite présente et désactivée")
	var counts: Array[Vector2i] = []
	var valid := true
	for sector: StringName in [&"a1", &"b1"]:
		arena.encounter = sector
		var featured := Vector2i.ZERO
		for seed_value: int in 256:
			arena.loot_rng.seed = seed_value
			var a := arena.roll_offer(h)
			var b := arena.roll_offer(guest)
			arena.loot_rng.seed = seed_value
			valid = valid and arena.roll_offer(h) == a and arena.roll_offer(guest) == b
			valid = valid and a.get("kind") == &"relic" and b.get("kind") == &"relic"
			valid = valid and a.get("id") != LENS and b.get("id") != SALT
			featured.x += 1 if a.get("id") == SALT else 0
			featured.y += 1 if b.get("id") == LENS else 0
		counts.append(featured)
	t.check(valid, "Butin : admissibilité et séquence reproductible par secteur et graine")
	t.check(counts[0].x > counts[1].x and counts[1].y > counts[0].y
		and counts[1].x > 0 and counts[0].y > 0, "Butin : les routes favorisent des reliques différentes sans exclusivité")
	t.check(WEIGHTS.weight(&"training", SALT) == 0 and WEIGHTS.weight(&"inconnu", &"echo_frappe") == 1,
		"Butin : repli neutre hors région")


func _check_legacy_save(t: Node, arena: TestArena, h: Hero) -> void:
	arena.apply_hero_snapshot(h, {"hero": "sabreur", "hp": 70, "relics": ["fer_leste", "inconnue"]})
	t.check(h.loadout.has(&"fer_leste") and h.loadout.relics.size() == 1 and h.health.hp == 70,
		"Butin : ancien instantané sans nouveaux champs et ID inconnu ignoré")
	h.loadout.add(SALT)
	var saved := arena.hero_snapshot(h)
	arena.apply_hero_snapshot(h, saved)
	t.check(h.loadout.has(SALT), "Butin : relique régionale restaurée à partir de son ID")
	h.loadout.clear()


func _check_coop(t: Node, arena: TestArena, guest: Hero) -> void:
	arena.encounter = &"b1"
	arena.net.mode = NetSync.Mode.HOST
	var legacy_ok := true
	for i: int in 64:
		arena.loot_rng.seed = i
		legacy_ok = legacy_ok and arena.roll_offer(guest).get("id") != LENS
	t.check(legacy_ok, "Butin : le pair ancien reçoit des reliques de son catalogue")
	var copy := Loadout.new()
	copy.from_net([[0, 4, 99], -1])
	t.check(copy.relics.size() == 2 and copy.has(&"echo_frappe") and copy.has(&"pas_de_vent"),
		"Butin : les indices historiques restent lisibles et les indices inconnus sont ignorés")
	guest.loadout.add(LENS)
	copy.from_net(guest.loadout.to_net())
	t.check(copy.has(LENS), "Butin : la lentille est répliquée par indice compact")
	t.check(not arena._can_grant_reward(guest, &"fer_leste", 0), "Butin : aucun remplacement ambigu après reprise avec un pair ancien")
	guest.loadout.clear()
	arena.net.guest_regional_loot = true
	arena._add_reward(2, {"kind": &"relic", "id": LENS}, Vector2.ZERO)
	var offer := arena.actors.get_child(arena.actors.get_child_count() - 1) as RewardPedestal
	var view := RewardPedestal.new()
	t.add_child(view)
	view.apply_net_state(offer.net_state())
	t.check(not view.active and view.owner_slot == 2 and view.offer_id == LENS,
		"Butin : l’invité lit le piédestal personnel arbitré par l’hôte")
	var pending_ok := true
	for i: int in 64:
		arena.loot_rng.seed = i
		pending_ok = pending_ok and arena.roll_offer(guest).get("id") != LENS
	t.check(pending_ok, "Butin : une offre régionale en attente n’est pas retirée une seconde fois")
	view.free()
	offer._grant(guest, -1)
	t.check(guest.loadout.has(LENS), "Butin : attribution régionale effectuée par l’hôte")
	arena.net.mode = NetSync.Mode.CLIENT
	t.check(arena.roll_offer(guest).is_empty(), "Butin : la vue invitée ne tire aucune offre")
	arena.net.mode = NetSync.Mode.SOLO


func _check_effects(t: Node, arena: TestArena, h: Hero, guest: Hero) -> void:
	var enemy: Enemy = GRUNT.instantiate()
	arena.actors.add_child(enemy)
	h.loadout.add(SALT)
	var hit := DamageInfo.from_player(1, 1, &"test_butin")
	enemy.receive_hit(hit, h)
	t.check(not enemy.has_status(&"givre"), "Butin : le Sel attend le coup final")
	hit.tag = &"finisher"
	enemy.receive_hit(hit, h)
	t.check(enemy.has_status(&"givre"), "Butin : le coup final validé applique le givre")
	var kit := guest.kit as MageKit
	guest.facing = 1
	guest.predicting = false
	kit.zone(guest)
	var zone: Dictionary = kit.net_state()["p"][0]
	var pos: Vector2 = zone["pos"]
	t.check(is_equal_approx(pos.x - guest.global_position.x, MageKit.ZONE_OFFSET + 16.0)
		and zone["damage"] == MageKit.ZONE_DAMAGE, "Butin : la Lentille déplace la zone standard et conserve ses dégâts")
