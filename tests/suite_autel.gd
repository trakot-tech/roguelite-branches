extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")
const FAUCHEUSE := preload("res://data/heroes/faucheuse.tres")
const HERO := BranchAltar.HERO
const NECRO := &"necromancienne"
const REV := &"revenante"


func run(t: Node) -> void:
	t.check(BranchAltar.next_path(NECRO, [NECRO]) == &""
		and BranchAltar.next_path(&"", [REV]) == REV
		and BranchAltar.next_path(REV, [NECRO, REV]) == NECRO,
		"Autel : sélection cyclique des seules voies débloquées")
	var old := PlayerProfile.from_dict({"version": 1})
	var legacy := NetSync.sanitize_summaries({HERO: {"path": NECRO}})
	t.check(ProgressBook.hero(old.progress, HERO)["path"] == &"" and legacy[HERO]["paths"] == [NECRO],
		"Autel : anciens profils et anciens résumés acceptés")

	for route: StringName in [&"a1", &"b1"]:
		var def := MapPool.load_def(route, 0)
		t.check(not def.is_empty() and NpcPlacer.valid(BranchAltar.placement(def, [])),
			"Autel : emplacement sur le terrain creusé de %s" % route)

	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.auto_respawn = false
	arena.net_config = {"net_test": true}
	t.add_child(arena)
	t.check(arena.branch_altar == null, "Autel : absent du Refuge")
	arena.load_sector(&"a1")
	t.check(arena.branch_altar == null, "Autel : absent de la route pendant le combat")
	for node: Node in arena.actors.get_children():
		if node is Enemy:
			(node as Enemy)._die()
	t.check(arena.branch_altar != null, "Autel : le nettoyage ouvre une halte")
	if arena.branch_altar == null:
		await t._cleanup(arena)
		return

	var h := arena.local_hero()
	h.use_device_input = false
	h.global_position = arena.branch_altar.global_position
	await t._frames(3)
	arena.npc_talk.press(&"interact")
	arena.npc_talk.release(&"interact")
	await t._frames(1)
	t.check(arena.hud.banner.contains("seulement à la Faucheuse"), "Autel : appui court reconnu avec un autre héros")

	# La quête de déblocage de la Faucheuse est hors du périmètre de cette suite.
	h.swap_data(FAUCHEUSE)
	h.global_position = arena.branch_altar.global_position
	var record := ProgressBook.hero(arena.profile.progress, HERO)
	record["paths"] = [NECRO, REV]
	record["path"] = NECRO
	record["xp"] = ProgressBook.MAX_XP
	record["weapon"] = 2
	for talent: Dictionary in ProgressDefs.TREES[HERO]:
		if (talent.get("path") == NECRO and int(talent["rank"]) <= 7) or talent["id"] == &"corps_spectral":
			record["nodes"].append(talent["id"])
	arena.mark_progress_dirty()
	await t._frames(3)
	var kit := h.kit as FaucheuseKit
	for i: int in range(3):
		var servant := Servant.new()
		servant.owner_hero = h
		arena.actors.add_child(servant)
	t.check(kit.capacity(h) == 3 and kit.places_used(h) == 3, "Autel : Armée éternelle donne une troisième place")

	h.health.hp = 41
	h.loadout.technique = &"onde_conduite"
	kit.gauge.add(37.0)
	var cooldowns: Array[Cooldown] = [h.primary_cd, h.zone_cd, h.dodge_cd, h.guard_cd, h.tech_cd, h.ultimate_cd]
	for cd: Cooldown in cooldowns:
		cd.start(1.25)
	arena.profile_path = "user://suite_autel_%d.json" % Time.get_ticks_usec()
	var changed := arena.request_branch_altar(h)
	var saved := PlayerProfile.from_dict(SaveStore.read(arena.profile_path, PlayerProfile.KIND))
	t.check(changed and record["path"] == REV and ProgressBook.hero(saved.progress, HERO)["path"] == REV,
		"Autel : changement en expédition écrit dans le profil")
	t.check(kit.has_skill(h, &"corps_spectral") and not kit.has_skill(h, &"armee_eternelle")
		and kit.places_used(h) == 2, "Autel : talents réappliqués et surplus retiré immédiatement")
	t.check(h.health.hp == 41 and h.loadout.technique == &"onde_conduite" and kit.gauge.value == 37.0
		and h.weapon_stage() == 2 and cooldowns.all(func(cd: Cooldown) -> bool: return cd.remaining == 1.25),
		"Autel : PV, technique, Murmure, âmes et six recharges conservés")

	var guest := arena.spawn_guest(HERO)
	guest.global_position = arena.branch_altar.global_position
	await t._frames(3)
	var incoming := NetSync.sanitize_summaries({HERO: {"path": NECRO, "paths": [NECRO, REV]}})
	var summary: Dictionary = incoming[HERO]
	arena.net.mode = NetSync.Mode.HOST
	arena.net.guest_progress = incoming
	arena.arbitrate_branch_altar({"id": 1, "visit": arena.sector_version - 1, "path": REV}, summary)
	arena.arbitrate_branch_altar({"id": 2, "visit": arena.sector_version, "path": &"moissonneuse"}, summary)
	t.check(summary["path"] == NECRO, "Autel coop : ancienne visite et voie verrouillée refusées")
	guest.global_position.x += 100.0
	arena.arbitrate_branch_altar({"id": 3, "visit": arena.sector_version, "path": REV}, summary)
	t.check(summary["path"] == NECRO, "Autel coop : invité hors de portée refusé")
	guest.global_position = arena.branch_altar.global_position
	arena.arbitrate_branch_altar({"id": 4, "visit": arena.sector_version, "path": REV}, summary)
	t.check(guest.progress_summary["path"] == REV and arena.meta()["altar_reply"]["path"] == REV,
		"Autel coop : application par l'hôte et confirmation fiable")
	# Une confirmation d'une ancienne demande n'écrit pas dans le profil courant.
	record["path"] = NECRO
	arena._altar_request = 5
	arena._apply_altar_reply(arena.meta()["altar_reply"])
	t.check(record["path"] == NECRO, "Autel coop : ancienne réponse ignorée par l'invité")
	arena._altar_request = 4
	arena._apply_altar_reply(arena.meta()["altar_reply"])
	var confirmed := PlayerProfile.from_dict(SaveStore.read(arena.profile_path, PlayerProfile.KIND))
	t.check(ProgressBook.hero(confirmed.progress, HERO)["path"] == REV,
		"Autel coop : l'invité sauvegarde la réponse attendue")
	arena.net.mode = NetSync.Mode.SOLO
	SaveStore.clear(arena.profile_path)
	await t._cleanup(arena)
