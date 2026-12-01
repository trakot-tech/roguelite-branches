extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const HERO := preload("res://scenes/heroes/hero.tscn")

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_old_saves_and_seed()
	test_tokens()
	await test_expedition_and_coop()


func test_old_saves_and_seed() -> void:
	var profile := PlayerProfile.from_dict({"version": 1, "expeditions_played": 4})
	t.check(profile.members.is_empty() and profile.expeditions_played == 4, "Clans : ancien profil lisible")
	profile.ensure_members()
	t.check(profile.members.size() == 2 and PlayerProfile.from_dict(profile.to_dict()).members == profile.members,
		"Clans : premier tirage et aller-retour du profil")
	var first := ClanMember.generate(&"sabreur", 123)
	var next := ClanMember.successor(first)
	t.check(first == ClanMember.generate(&"sabreur", 123) and next["name"] != first["name"]
		and ClanMember.generate(&"mage", 123)["name"] != first["name"], "Clans : tirage déterministe et prénom de relève distinct")
	var world := WorldState.from_dict({"expeditions_started": 2})
	t.check(world.fallen_members.is_empty(), "Clans : ancien monde lisible")
	t.check(world.remember_fallen(first) and not world.remember_fallen(first), "Clans : chute unique par identité")
	world = WorldState.from_dict(world.to_dict())
	profile.members[&"sabreur"] = first["seed"]
	t.check(profile.reconcile_members(world) and profile.member_for(&"sabreur") == next,
		"Clans : réparation d'un profil en retard depuis la mémoire du monde")


func test_tokens() -> void:
	var text := NpcLines.substitute("{heros} du {clan} : {inconnu}", {"heros": "[b]{clan}", "clan": "clan des Mages"})
	t.check(text == "[b]{clan} du clan des Mages : {inconnu}", "Clans : substitution littérale en une passe")
	var line := NpcLines.boxes("vernelle.clan.releve", {"heros": "Élune", "clan": "clan des Mages"})
	t.check(not line.is_empty() and "Élune" in line[0] and "clan des Mages" in line[0],
		"Clans : jetons des répliques substitués")


func test_expedition_and_coop() -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.generated_routes = false
	arena.dug_sites_enabled = false
	arena.net_config = {"net_test": true}
	var player: Hero = arena.get_node("Hero")
	player.use_device_input = false
	t.add_child(arena)
	var host := arena.hero_for_slot(NetSync.HOST_SLOT)
	var guest := arena.spawn_guest(&"sabreur")
	var guest_client: TestArena = ARENA.instantiate()
	guest_client.profile = PlayerProfile.from_dict({"members": {&"sabreur": 302, &"mage": 901}})
	arena.accept_guest_roster(guest_client.profile.members)
	var old_guest := guest.member.duplicate()
	var old_host := host.member.duplicate()
	t.check(old_guest == guest_client.profile.member_for(&"sabreur") and old_guest != old_host,
		"Clans : l'hôte affiche le membre du profil de l'invité")
	var replica: Hero = HERO.instantiate()
	replica.use_device_input = false
	t.add_child(replica)
	replica.apply_net_state(guest.net_state(), TestArena.hero_data_by_id)
	t.check(replica.member == guest.member and replica.member_label() == guest.member_label(),
		"Clans : affichage depuis l'instantané coop hors ligne")
	var hitbox: Vector2 = guest._body_rect().size
	var data: HeroData = guest.data
	var max_hp: int = guest.health.max_hp
	var guest_kit: Script = guest.kit.get_script()

	arena.load_sector(SectorDefs.CONVERGENCE)
	var blow := DamageInfo.make(10000, &"suite_clans")
	host.receive_hit(blow, null)
	t.check(arena.world.fallen_members.is_empty() and host.member == old_host,
		"Clans : une mise à terre réanimable conserve le membre")
	guest.receive_hit(blow, null)
	arena._physics_process(TestArena.RESPAWN_DELAY + 0.1)
	t.check(arena.encounter == SectorDefs.START and host.member != old_host and guest.member != old_guest,
		"Clans : échec d'équipe, relève effective au refuge pour les deux joueurs")
	var fallen := arena.world.fallen_members.duplicate(true)
	t.check(fallen.size() == 2 and fallen[0]["sector"] == "carrefour" and fallen[0]["cause"] == "suite_clans"
		and fallen[0].has("expedition") and fallen[0].has("name") and fallen[0].has("trait"),
		"Clans : identités, expédition, lieu et cause dans la mémoire du monde")
	guest_client._apply_guest_successions(arena.meta().get("clan_successions"))
	t.check(guest_client.profile.member_for(&"sabreur") == guest.member
		and guest_client.profile.member_for(&"mage")["seed"] == 901, "Clans : l'invité renouvelle seulement le clan qui est tombé")
	t.check(guest._body_rect().size == hitbox and guest.health.max_hp == max_hp and guest.data == data
		and guest.kit.get_script() == guest_kit, "Clans : ressource de stats, kit, PV et hitbox identiques après la relève")
	var new_host := host.member.duplicate()
	var new_guest := guest.member.duplicate()
	arena._arrival_reason = "fin_contenu"
	arena.load_sector(SectorDefs.START)
	arena._arrival_reason = "retour"
	arena.load_sector(SectorDefs.START)
	t.check(host.member == new_host and guest.member == new_guest, "Clans : victoire et retour conservent les membres")
	var restored := WorldState.from_dict(arena.world.to_dict())
	t.check(restored.fallen_members == fallen and restored.living_member(old_guest) == new_guest,
		"Clans : la mémoire survit à la victoire, au retour et au rechargement")
	guest_client.free()
	replica.queue_free()
	arena.queue_free()
	await t.get_tree().process_frame
