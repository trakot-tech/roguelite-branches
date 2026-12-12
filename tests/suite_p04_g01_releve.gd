extends RefCounted
## P04 · G01 (essai, interrupteur TestArena.p04_fresh_rotation) : après un retour vivant, chaque
## clan présent confie l'expédition suivante à un nouveau membre, sans tombe ni disparu.
## Recette G01 : départ frais, reprise (graines int64), chute puis départ (pas de double relève), Faucheuse.

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const BIG_SEED: int = 0x7ffffffffffffff0

var t: Node


func run(runner: Node) -> void:
	t = runner
	await _test_fresh_rotation()
	_test_int64_seeds()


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


func _test_fresh_rotation() -> void:
	var arena := _arena()
	var host := arena.hero_for_slot(NetSync.HOST_SLOT)
	var guest := arena.spawn_guest(&"sabreur")
	var guest_client: TestArena = ARENA.instantiate()
	guest_client.profile = PlayerProfile.from_dict({"members": {&"sabreur": 302, &"mage": 901}})
	arena.accept_guest_roster(guest_client.profile.members)
	var host_before := host.member.duplicate()
	var guest_before := guest.member.duplicate()
	# Interrupteur coupé : le retour garde les membres (jeu actuel).
	arena._arrival_reason = "retour"
	arena.load_sector(SectorDefs.START)
	t.check(host.member == host_before and guest.member == guest_before,
		"G01 · interrupteur coupé : un retour vivant garde les mêmes membres")
	arena.p04_fresh_rotation = true
	arena._arrival_reason = "retour"
	arena.load_sector(SectorDefs.START)
	t.check(host.member != host_before and guest.member != guest_before
		and host.member["clan"] == host_before["clan"] and arena.world.fallen_members.is_empty(),
		"G01 · départ frais : nouveau membre pour chaque clan présent, sans tombe ni disparu")
	t.check(arena.profile.member_for(host.member["clan"]) == host.member
		and host.health.max_hp == host.data.max_hp,
		"G01 · départ frais : le profil retient le nouveau membre ; la classe et ses PV ne changent pas")
	guest_client._apply_guest_successions(arena.meta().get("clan_successions"))
	t.check(guest_client.profile.member_for(&"sabreur") == guest.member
		and guest_client.profile.member_for(&"mage")["seed"] == 901,
		"G01 · à deux : l'invité reçoit son nouveau membre, son autre clan ne bouge pas")
	# Chute puis départ : la relève normale seule, pas de deuxième rotation.
	var before_fall := host.member.duplicate()
	arena.load_sector(SectorDefs.CONVERGENCE)
	var blow := DamageInfo.make(10000, &"suite_p04_g01")
	host.receive_hit(blow, null)
	guest.receive_hit(blow, null)
	arena._physics_process(TestArena.RESPAWN_DELAY + 0.1)
	t.check(host.member == arena.world.living_member(ClanMember.successor(before_fall))
		and arena.world.fallen_members.size() == 2,
		"G01 · chute : une seule relève (le successeur), pas de double rotation")
	guest_client.free()
	arena.queue_free()
	await t.get_tree().process_frame


func _test_int64_seeds() -> void:
	var profile := PlayerProfile.from_dict({"members": {&"sabreur": BIG_SEED, &"mage": BIG_SEED - 7}})
	var restored := PlayerProfile.from_dict(profile.to_dict())
	t.check(restored.member_for(&"sabreur") == profile.member_for(&"sabreur")
		and restored.member_for(&"mage") == profile.member_for(&"mage"),
		"G01 · reprise : deux graines int64 donnent exactement les mêmes identités")
	t.check(not ClanMember.CLANS.has(&"faucheuse"),
		"G01 · Faucheuse : pas un clan, ce lot ne change ni son nom ni son déblocage")
