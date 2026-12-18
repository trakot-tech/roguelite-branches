extends RefCounted


func run(t: Node) -> void:
	var boss := Geolier.new()
	var guest := Geolier.new()
	boss.process_mode = Node.PROCESS_MODE_DISABLED
	guest.process_mode = Node.PROCESS_MODE_DISABLED
	t.add_child(boss)
	t.add_child(guest)
	var sounds := Sfx.played.duplicate()
	var id: StringName = boss.art_id()
	t.check(boss.art_anim() == &"idle", "Geôlier : respiration au repos")
	boss.velocity.x = 10.0
	t.check(boss.art_anim() == &"walk", "Geôlier : marche en déplacement")
	var attacks: Array[AttackSpec] = [
		boss.lock_strike, boss.falling_grid, boss.delayed_grid, boss.double_grid, boss.counterweight_drag,
	]
	for spec: AttackSpec in attacks:
		boss.current = spec
		var move: String = String(spec.id).trim_prefix("geolier_")
		var windup := StringName(move + "_windup")
		boss.phase = Enemy.Phase.WINDUP
		boss.phase_time = spec.windup
		t.check(boss.art_anim() == windup and SpriteArt.frame_index(id, windup, boss.art_time(windup)) == 0,
			"Geôlier : début de l’annonce %s" % spec.id)
		boss.phase_time = spec.windup * 0.1
		var expected: int = 1 if spec == boss.counterweight_drag else 2
		guest.apply_net_state(boss.net_state())
		t.check(guest.art_anim() == windup
			and SpriteArt.frame_index(id, windup, boss.art_time(windup)) == expected
			and SpriteArt.frame_index(id, windup, guest.art_time(windup)) == expected,
			"Geôlier : dernière image d’annonce chez l’hôte et l’invité pour %s" % spec.id)
		boss.phase = Enemy.Phase.ACTIVE
		boss.phase_time = spec.active
		t.check(boss.art_anim() == StringName(move + "_active")
			and boss.art_time(boss.art_anim()) == 0.0, "Geôlier : frappe dès l’impact de %s" % spec.id)
		boss.phase = Enemy.Phase.RECOVERY
		t.check(boss.art_anim() == StringName(move + "_recovery"), "Geôlier : retour de %s" % spec.id)
	boss.phase = Enemy.Phase.IDLE
	boss._phase_pose_until = Geolier.PHASE_POSE_TIME * 0.25
	guest.apply_net_state(boss.net_state())
	t.check(guest.art_anim() == &"phase_change"
		and SpriteArt.frame_index(id, &"phase_change", guest.art_time(&"phase_change")) == 1,
		"Geôlier : décrochage du contrepoids répliqué")
	boss.phase = Enemy.Phase.DEAD
	boss.phase_time = TierBoss.RETREAT_TIME
	t.check(boss.art_anim() == &"dead", "Geôlier : genou à terre après la défaite")
	boss.phase_time -= 0.55
	t.check(boss.art_anim() == &"rise", "Geôlier : se relève")
	boss.phase_time -= 0.40
	guest.apply_net_state(boss.net_state())
	t.check(guest.art_anim() == &"retreat", "Geôlier : l’invité voit le retrait vivant")
	Sfx.played = sounds
	boss.free()
	guest.free()
	# Effets de planche (onde de phase) posés sous le lanceur de tests : rangés avec le chef.
	for node: Node in t.get_children():
		if node is VfxBurst:
			node.free()
