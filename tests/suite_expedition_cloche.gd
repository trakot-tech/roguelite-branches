extends RefCounted

const ARENA := preload("res://scenes/arena/test_arena.tscn")

func _room(t: Node, active: bool, path: String = "") -> TestArena:
	var arena: TestArena = ARENA.instantiate()
	arena.start_encounter = SectorDefs.START
	arena.biome_mode = true
	arena.refuge_bourg = true
	arena.biome_rooms_enabled = true
	arena.auto_respawn = false
	arena.cloisons_route = TestArena.ROUTE_CLOISONS
	arena.net_config = {"net_test": true, "test_cloche_path": path}
	arena.expedition_cloche_essai = active
	arena.get_node("Hero").use_device_input = false
	t.add_child(arena)
	return arena

func _tutorial_mobs(arena: TestArena) -> Array:
	return arena.actors.get_children().filter(func(node: Node) -> bool:
		return not node.is_queued_for_deletion() and node.has_meta(&"cloche_faune_essai"))


const RETOUR := "vernelle.essai_cloche.retour"

func _talk_vernelle(t: Node, arena: TestArena) -> String:
	var talk := arena.npc_talk
	talk.read_device = false
	var npc: NpcActor
	for actor in arena.actors.get_children():
		if actor is NpcActor and actor.npc_id == &"vernelle":
			npc = actor
			break
	if npc == null:
		return ""
	var hero := arena.local_hero()
	hero.global_position = npc.global_position + Vector2(-14, -2)
	hero.velocity = Vector2.ZERO
	await t._frames(8)
	talk.press(&"interact")
	await t._frames(1)
	talk.release(&"interact")
	await t._frames(2)
	return talk.line_id if talk.is_open() else ""


func run(t: Node) -> void:
	var normal := _room(t, false)
	t.check(await _talk_vernelle(t, normal) == "vernelle.retenue.accueil", "Mode normal : dialogue habituel")
	normal.npc_talk.close()
	t.check(normal._enter_puits_by_fall() and _tutorial_mobs(normal).is_empty()
		and normal._enter_foret_by_rope() and _tutorial_mobs(normal).is_empty(),
		"Désactivé : routes habituelles disponibles, aucun poste de faune d’essai")
	t.check(normal.encounter == BiomeLayout.FORET_ENTRY and not normal.gates.is_empty() and not is_instance_valid(normal._cabane),
		"Désactivé : portes et Forêt de Claude inchangées")
	await t._cleanup(normal)
	var path := "user://test_expedition_cloche_%s.sav" % Time.get_ticks_usec()
	var arena := _room(t, true, path)
	t.check(ExpeditionCloche.read_day(path).is_empty(), "Aucun jour enregistré avant la sonnerie")
	t.check(not ExpeditionCloche.save_day("") and not ExpeditionCloche.valid_day({"version": 2, "bell": false}),
		"Pas d'écriture sans chemin ou de déblocage sans sonnerie")
	var h := arena.local_hero()
	t.check(h != null and arena.refuge_bourg_active and not arena._cloche_jour, "Départ : vrai héros au Refuge de nuit")
	t.check(await _talk_vernelle(t, arena) == "vernelle.essai_cloche.depart",
		"Avant sonnerie, Vernelle donne le but et explique le détour par le puits")
	var intro := " ".join(NpcLines.boxes("vernelle.essai_cloche.depart"))
	t.check(intro.contains("cloche") and intro.contains("racines") and intro.contains("puits"),
		"Objectif, obstacle et route annoncés dans le même dialogue")
	arena.npc_talk.close()
	h.global_position = Vector2(RefugeBourg.WELL_X, RefugeBourg.FALL_Y + 4)
	h.velocity = Vector2(0, 60)
	await t._frames(8)
	t.check(arena.encounter == PuitsCloisons.ID, "Le seuil physique du puits fait entrer dans Cloisons")
	if arena.encounter != PuitsCloisons.ID:
		await t._cleanup(arena)
		return
	h = arena.local_hero()
	var puits_mobs := _tutorial_mobs(arena)
	var rat := puits_mobs[0] as RatGeant if puits_mobs.size() == 1 else null
	t.check(is_instance_valid(rat) and rat.is_on_floor()
		and rat.global_position.distance_to(PuitsCloisons.ENTRY_EAU) > 250
		and rat.global_position.distance_to(PuitsCloisons.ROPE.get_center()) > 250,
		"Puits : un rat seul, posé loin de la chute et de la corde")
	var rat_warned := false
	if is_instance_valid(rat):
		h.global_position = TestArena.EXPEDITION_RAT_FEET + Vector2(40, 0)
		h.velocity = Vector2.ZERO
		for i: int in 70:
			await t._frames(1)
			if not rat.telegraph_rects().is_empty():
				rat_warned = true
				break
	t.check(rat_warned and h.is_on_floor(), "Puits : le rat annonce une vraie attaque sur le sol praticable")
	h.global_position = Vector2(PuitsCloisons.ROPE_X, 585)
	h.velocity = Vector2.ZERO
	h.intent.move = 0.0
	h.intent.aim = Vector2.UP
	var climbed := false
	for i: int in 220:
		await t._frames(1)
		climbed = climbed or (arena.encounter == PuitsCloisons.ID and h.on_rope and h.global_position.y < 240.0)
		if arena.encounter == BiomeLayout.FORET_ENTRY:
			break
	t.check(climbed and arena.encounter == BiomeLayout.FORET_ENTRY and h.on_rope
		and h.global_position.distance_to(Vector2(116, 318)) < 6.0 and h.velocity.y < 0.0,
		"Maintenir Haut transfère du Puits à la Forêt sans lâcher la corde (%s)" % h.global_position)
	var released := false
	var floor_right := false
	for i: int in 90:
		await t._frames(1)
		released = released or h._rope_exit_time > 0.0
		if released and h.is_on_floor() and h.global_position.x > 126.0:
			floor_right = true
			break
	h.intent.aim = Vector2.ZERO
	t.check(floor_right and not h.on_rope, "Haut donne l’impulsion native et un vrai atterrissage à droite (%s)" % h.global_position)
	h.intent.move = 0.0
	var c := arena._cabane
	t.check(arena.encounter == BiomeLayout.FORET_ENTRY and is_instance_valid(c) and h.global_position.x > 126.0 and h.global_position.x < 165.0,
		"Le héros grimpe, marche dans le défilé puis arrive à gauche de la cabane")
	if not is_instance_valid(c):
		await t._cleanup(arena)
		return
	await t._frames(4)
	var forest_mobs := _tutorial_mobs(arena)
	var wolf := forest_mobs[0] as Loup if forest_mobs.size() == 1 else null
	t.check(is_instance_valid(wolf) and wolf.is_on_floor() and wolf.global_position.x < ExpeditionCloche.CABANE_SHIFT + ExpeditionCloche.LEFT_IN_X
		and wolf.global_position.x > h.global_position.x,
		"Forêt : un loup entre le défilé et la cabane, aucun rat ou chef de région")
	var wolf_warned := false
	if is_instance_valid(wolf):
		for i: int in 50:
			await t._frames(1)
			if not wolf.telegraph_rects().is_empty():
				wolf_warned = true
				break
	t.check(wolf_warned, "Forêt : approche réelle depuis le défilé, le loup annonce son attaque")
	for i: int in 175:
		await t._frames(1)
		if c.interior:
			break
		var to_door := ExpeditionCloche.CABANE_SHIFT + ExpeditionCloche.DOOR_WEST_X - h.global_position.x
		var in_reach := c.door_available(h.global_position)
		h.intent.move = signf(to_door) if absf(to_door) > 8.0 else 0.0
		h.intent.interact_held = in_reach and i % 4 == 0
		if not in_reach and i % 45 == 1:
			h.intent.dodge_pressed = true
	h.intent.move = 0.0
	h.intent.interact_held = false
	t.check(c.interior and is_instance_valid(wolf) and not wolf.visible and not wolf.is_physics_processing(),
		"Le héros atteint la cabane sans tuer le loup ; il n'attaque pas à travers le seuil (x=%.1f, PV=%d)" % [h.global_position.x, h.health.hp])
	c.foe.queue_free()
	c.mount_predator(arena.actors)
	h.global_position = Vector2(ExpeditionCloche.FISSURE_X, ExpeditionCloche.FLOOR_Y)
	h.velocity = Vector2.ZERO
	await t._frames(2)
	var ambiances := 0
	for child in arena.level.get_children():
		if child.get_script() != null and child.get_script().resource_path.ends_with("biome_ambience.gd"):
			ambiances += 1
	t.check(ambiances <= 1, "Aucune deuxième couche de spores")
	t.check(not c.interior and not c._terrain_views.is_empty(), "Arrivée du défilé : forêt extérieure visible")
	var door := c.to_global(Vector2(ExpeditionCloche.DOOR_WEST_X, ExpeditionCloche.FLOOR_Y))
	h.global_position = c.to_global(Vector2(345, ExpeditionCloche.FLOOR_Y))
	h.velocity = Vector2.ZERO
	h.intent.move = 1.0
	for i: int in 115:
		await t._frames(1)
		if h.global_position.x > 690.0:
			break
	h.intent.move = 0.0
	t.check(h.global_position.x > 690.0 and h.is_on_floor() and not c.interior,
		"Le sentier se poursuit derrière la cabane ; marcher devant une porte ne fait pas entrer")
	c.advance(0.0, door, false)
	c.advance(0.0, door, true)
	t.check(c.interior and c._terrain_views.all(func(view: CanvasItem) -> bool: return not view.visible),
		"Cabane : fond et spores ne sont plus affichés")
	var foe_at_entry := c.foe
	var before_left := c.to_global(Vector2(ExpeditionCloche.LEFT_OUT_X + 8.0, ExpeditionCloche.FLOOR_Y))
	c.update_view(before_left)
	t.check(c.interior and c.prompt_for(before_left) == "Sortie de la cabane",
		"Le seuil gauche annonce la sortie sans demander de touche")
	c.advance(0.0, before_left, false)
	c.advance(0.0, before_left, true)
	t.check(c.interior and c.rang == 0, "L'interaction ne remplace ni la marche ni la cloche au seuil gauche")
	var after_left := c.to_global(Vector2(ExpeditionCloche.LEFT_OUT_X - 4.0, ExpeditionCloche.FLOOR_Y))
	c.advance(0.0, after_left, true)
	t.check(not c.interior and c.prompt_for(after_left).is_empty() and c.foe == foe_at_entry and c.rang == 0,
		"Traverser le seuil gauche ressort, sans invite persistante ni réinitialisation")
	c.advance(0.0, door, false)
	c.advance(0.0, door, true)
	c.update_view(c.to_global(Vector2(385, ExpeditionCloche.FLOOR_Y)))
	t.check(c.interior, "Seuil intérieur stable près de la porte")
	c.update_view(c.to_global(Vector2(414, ExpeditionCloche.FLOOR_Y)))
	t.check(not c.interior and c._terrain_views.all(func(view: CanvasItem) -> bool: return view.visible)
		and is_instance_valid(c.foe), "Sortie droite : décor revenu, la rencontre n’a pas été réinitialisée")
	c.advance(0.0, door, false)
	c.advance(0.0, door, true)
	t.check(c.interior and c.rang == 0, "Rentrer ne change pas l’état de la cloche")
	t.check(arena.gates.is_empty() and c.foe.get_meta(&"cloche_predateur_essai") and arena.biome_miniboss == null,
		"Prédateur distinct : aucune porte ou victoire régionale")
	var p := c.foe as CabanePredateur
	t.check(p != null and not p.alerted and c.corps is Sprite2D and c.corps.texture != null,
		"Démon dédié et corps indépendants ; hors seuil, le démon se nourrit")
	if p != null:
		h.global_position = c.to_global(Vector2(296.0, ExpeditionCloche.FLOOR_Y))
		h.velocity = Vector2.ZERO
		var pv := h.health.hp
		await t._frames(13)
		t.check(p.alerted and p.phase == Enemy.Phase.IDLE and h.health.hp == pv,
			"Découverte : le regard précède les dégâts")
		for i: int in 70:
			if p.phase == Enemy.Phase.WINDUP:
				break
			await t._frames(1)
		t.check(p.phase == Enemy.Phase.WINDUP and p.current == p.bond and h.health.hp == pv,
			"Le premier bond est annoncé sans dégâts")
		var boss_zone := p.telegraph_rects()
		t.check(boss_zone.size() == 1 and boss_zone[0].has_point(c.to_global(Vector2(289, 313))),
			"Le télégraphe du bond montre le couloir au ras du sol")
		h.global_position.x = c.to_global(Vector2(280, 0)).x
		await t._frames(2)
		t.check(p.telegraph_rects() == boss_zone, "Le bond ne suit pas le joueur après son annonce")
		for i: int in 75:
			if p.phase == Enemy.Phase.RECOVERY:
				break
			await t._frames(1)
		t.check(p.phase == Enemy.Phase.RECOVERY and h.health.hp == pv - p.bond.damage,
			"Le bond touche la cible présente une seule fois et laisse une ouverture")
		t.check(p.telegraph_rects().is_empty() and p.phase_time > 0.5,
			"Le bond s'arrête puis laisse une vraie fenêtre de riposte")
		h.global_position = Vector2(p.global_position.x + 31.0, ExpeditionCloche.FLOOR_Y)
		h.velocity = Vector2.ZERO
		h.health.invulnerable_time = 0.0
		p.target = h
		p.start_attack(p.balayage)
		var short := p.telegraph_rects()
		t.check(short.size() == 1 and boss_zone.size() == 1 and short[0].size.x < boss_zone[0].size.x,
			"Le balayage a un autre volume, plus court")
		await t._frames(8)
		t.check(h.health.hp == pv - p.bond.damage, "Le balayage n'inflige rien durant sa préparation")
		h.global_position = Vector2(p.global_position.x - 35.0, ExpeditionCloche.FLOOR_Y)
		h.velocity = Vector2.ZERO
		for i: int in 48:
			if p.phase == Enemy.Phase.RECOVERY:
				break
			await t._frames(1)
		t.check(p.phase == Enemy.Phase.RECOVERY and h.health.hp == pv - p.bond.damage,
			"Passer dans le dos évite un balayage qui ne se retourne pas")
	var near := c.to_global(Vector2(ExpeditionCloche.BELL_X, ExpeditionCloche.FLOOR_Y))
	t.check(not c.advance(0.1, near, true) and c.rang == 0 and not c.roots.disabled, "Cloche et retour bloqués avant le combat")
	var ray := PhysicsRayQueryParameters2D.create(Vector2(82, 289), Vector2(24, 289), Combat.WORLD_MASK)
	t.check(not arena.get_world_2d().direct_space_state.intersect_ray(ray).is_empty(), "Les racines font collision")
	t.check(not c.bell_halo_visible(), "Halo absent avant la victoire, même à portée")
	t.check(c.bell_objective_alpha() == 0.0, "Pas d’objectif avant la victoire")
	var souls := arena.profile.souls_count()
	var boss_state: Variant = arena.run.get("biome_boss_defeated", false)
	c.foe.receive_hit(DamageInfo.from_player(1, 200, &"sabreur_slash"), h)
	t.check(c.phase == ExpeditionCloche.Phase.CLOCHE and c.rang == 0 and not c.prompt_for(near).is_empty(),
		"Le signal de mort du vrai ennemi rend la cloche interactive")
	t.check(arena.profile.souls_count() == souls and arena.run.get("biome_boss_defeated", false) == boss_state,
		"Aucune âme ni victoire de boss régional attribuée")
	c.advance(0.1, near, true)
	t.check(c.rang == 0 and c.bell_halo_visible(), "Halo à portée ; un appui maintenu ne sonne pas")
	h.global_position = near + Vector2(26.0, 0)
	h.intent.interact_held = false
	arena._cloche_step(0.0)
	t.check(not c.bell_halo_visible() and c.prompt_for(h.global_position).is_empty(),
		"Halo et invite absents à 26 px, via la mise à jour de la véritable arène")
	t.check(arena.hud.get("bell_objective_alpha") == 1.0,
		"Victoire : objectif visible avant d’être à portée")
	h.global_position = near + Vector2(25.0, 0)
	arena._cloche_step(0.0)
	t.check(c.bell_halo_visible() and not c.prompt_for(h.global_position).is_empty(),
		"Halo et invite visibles à 25 px, via la mise à jour de la véritable arène")
	t.check(arena.hud.get("bell_objective_alpha") == 0.0,
		"À portée : seul le signal d’interaction prend le relais")
	c.advance(0.1, near, false)
	c.advance(0.1, near + Vector2(80, 0), true)
	t.check(c.rang == 0, "Pas de sonnerie à distance")
	c.advance(ExpeditionCloche.BELL_OBJECTIVE_SECONDS, near + Vector2(80, 0), false)
	t.check(c.phase == ExpeditionCloche.Phase.CLOCHE and c.bell_objective_alpha() == 0.0,
		"Le rappel disparaît seul sans fermer la quête")
	c.advance(0.1, near, false)
	c.advance(0.1, near, true)
	t.check(c.rang == 1 and c.phase == ExpeditionCloche.Phase.AUBE and not c.roots.disabled and not c.bell_halo_visible(),
		"Le joueur sonne une fois ; le chemin reste fermé pendant l’aube")
	await t._frames(2)
	var during_aube := ExpeditionCloche.read_day(path)
	t.check(c.phase == ExpeditionCloche.Phase.AUBE and during_aube.get("version") == 2 and not during_aube.has("clock"),
		"La sonnerie est déjà sauvegardée pendant l’aube, avant le retour")
	c.advance(ExpeditionCloche.SUNRISE_SECONDS, near, true)
	await t._frames(4)
	t.check(c.rang == 1 and c.phase == ExpeditionCloche.Phase.JOUR and c.roots.disabled and arena._cloche_jour,
		"Le jour retire les racines sans rejouer la sonnerie")
	t.check(arena.get_world_2d().direct_space_state.intersect_ray(ray).is_empty(), "Le même passage physique devient libre")
	h.global_position = Vector2(34, ExpeditionCloche.FLOOR_Y)
	h.velocity = Vector2.ZERO
	await t._frames(8)
	var backdrop := arena.level.get_node_or_null("ExpeditionRefugeCiel")
	t.check(arena.encounter == SectorDefs.START and backdrop != null and backdrop.get("expedition_day_art")
		and (backdrop.get("planes")[0] as Texture2D).resource_path.ends_with("/day/jour_00.png"),
		"Le passage gauche ramène au vrai Refuge avec ses plans de plein jour")
	arena._cloche_step(ExpeditionCloche.LEGACY_CYCLE_SECONDS + 2.0)
	t.check(backdrop != null and is_equal_approx(backdrop.get("expedition_lumiere"), 1.0),
		"La nuit ne revient pas après avoir attendu plus qu'un ancien cycle")
	t.check(not arena.hud._reward_text().contains("Le départ : sautez dans le puits"),
		"Le Refuge n'affiche pas l'ancien objectif de départ après le retour")
	t.check(not arena.hud.banner.contains("T’as bien fait de sonner"), "Retour : pas de bannière de dialogue")
	t.check(await _talk_vernelle(t, arena) == RETOUR, "Retour : appui court ouvre le vrai dialogue de Vernelle")
	t.check(NpcLines.boxes(RETOUR) == ["T’as bien fait de sonner.\nOn va trouver quelqu’un pour prendre sa place."],
		"Réplique canonique et découpe lisible")
	arena.npc_talk.close()
	await t._frames(5)
	await t._cleanup(arena)
	var saved := ExpeditionCloche.read_day(path)
	t.check(saved.get("bell") == true and not saved.has("clock"), "L'état de jour est conservé sans horloge")
	t.check(SaveStore.write(path, ExpeditionCloche.SAVE_KIND, {"version": 1, "bell": true, "clock": 90.0}),
		"Fixture de migration : l'ancienne partie était en pleine nuit")
	var fresh := _room(t, true, path)
	var fresh_sky := fresh.level.get_node_or_null("ExpeditionRefugeCiel")
	t.check(fresh.encounter == SectorDefs.START and fresh._cloche_jour and fresh._cloche_ever_rang
		and not is_instance_valid(fresh._cabane) and fresh_sky != null
		and is_equal_approx(fresh_sky.get("expedition_lumiere"), 1.0) and fresh_sky.get("expedition_day_art"),
		"Même une ancienne sauvegarde nocturne rouvre de plein jour et ne rejoue pas le combat")
	t.check(fresh.save_dir == "", "Le fichier d’essai est indépendant de la sauvegarde du jeu")
	await t._cleanup(fresh)
	var unsigned_file := FileAccess.open(path, FileAccess.WRITE)
	unsigned_file.store_string("données tronquées")
	unsigned_file.close()
	t.check(ExpeditionCloche.read_day(path).get("bell") == true,
		"Principal corrompu : le secours atomique préserve le retour du jour")
	DirAccess.remove_absolute(path + ".bak")
	t.check(ExpeditionCloche.read_day(path).is_empty(), "Sans secours valide, les données corrompues ne débloquent rien")
	DirAccess.remove_absolute(path)
