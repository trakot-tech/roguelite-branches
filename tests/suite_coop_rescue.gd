extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")


func run(t: Node) -> void:
	var arena: TestArena = ARENA.instantiate()
	arena.save_dir = ""
	arena.net_config = {"guide": false, "no_journal": true}
	t.add_child(arena)
	var guest := arena.spawn_guest(&"mage")
	var host := arena.local_hero()
	host.state = Hero.State.DEAD  # unité : tester l’admissibilité, sans ouvrir de port ENet
	arena.encounter = BiomeLayout.ENTRY
	arena.biome_run = true
	arena.coop_biomes_active = true
	t.check(not arena._try_coop_rescue(guest), "Secours : le mode solo/hors réseau ne peut pas prendre la pause")
	arena.net.mode = NetSync.Mode.HOST
	t.check(not arena._try_coop_rescue(guest), "Secours : l’option est coupée par défaut")
	arena.net_config["coop_rescue_trial"] = true
	t.check(not arena._try_coop_rescue(guest), "Secours : la recette exige aussi le déroulé expérimental")
	arena.net_config["coop_biomes_trial"] = true
	arena._organica_split_awaiting_guest = true
	t.check(not arena._try_coop_rescue(guest), "Secours : la protection Organica reste indépendante (unité)")
	arena._organica_split_awaiting_guest = false
	arena._resolved = true
	arena._room_won = true
	t.check(not arena._try_coop_rescue(guest), "Secours : salle déjà gagnée exclue")
	arena._room_won = false
	t.check(not arena._try_coop_rescue(guest), "Secours : salle déjà perdue exclue")
	arena._resolved = false
	arena.encounter = BiomeLayout.FINAL_ROOM
	var id := arena._final_encounter_id(arena.run)
	arena.run["final_flow"] = RunFlow.from_dict({"version": RunFlow.VERSION, "state": "VICTOIRE_FINALE",
		"boss_id": String(WorldGraph.FINAL_ID), "encounter_id": String(id),
		"credited_encounters": [String(id)]}).to_dict()
	t.check(arena._final_confirmed(arena.run) and not arena._try_coop_rescue(guest), "Secours : finale confirmée exclue (unité)")
	arena.encounter = BiomeLayout.ENTRY
	guest.state = Hero.State.DEAD
	t.check(not arena._try_coop_rescue(guest), "Secours : invité déjà à terre exclu")
	guest.state = Hero.State.NORMAL
	var net_mode := arena.net.process_mode
	var hud_mode := arena.hud.process_mode
	t.check(arena._try_coop_rescue(guest) and t.get_tree().paused and arena.net.can_process()
		and not arena.actors.can_process(), "Secours : horloge et transport distincts de la simulation")
	var frame := arena.hud._rescue_panel.get_theme_stylebox("panel") as StyleBoxFlat
	var background := frame.bg_color
	var letters := arena.hud._rescue_message.get_theme_color("font_color")
	var icons: Array[Node] = arena.hud._rescue_panel.find_children("*", "Label", true, false)
	t.check(background.r == background.g and background.r == background.b and background.r < 0.1
		and letters == Color.WHITE and icons.any(func(n: Node) -> bool: return (n as Label).text == "!")
		and arena.hud._rescue_message.text == "Partenaire déconnecté – attente 1:00",
		"Secours : vrai bandeau texte et pictogramme, fort contraste sans dépendance à la couleur")
	arena._end_coop_rescue()
	t.check(not t.get_tree().paused and arena.net.process_mode == net_mode and arena.hud.process_mode == hud_mode
		and not arena._try_coop_rescue(guest), "Secours : dégel propre, budget consommé dans cette visite")
	arena.sector_version += 1
	t.check(arena._try_coop_rescue(guest), "Secours : une nouvelle visite a sa propre fenêtre")
	arena._end_coop_rescue()
	arena.net.mode = NetSync.Mode.SOLO
	arena.queue_free()
	await t.get_tree().process_frame
