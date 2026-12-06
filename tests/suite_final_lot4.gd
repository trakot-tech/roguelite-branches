extends RefCounted

const ART: StringName = &"boss_veilleur"


func run(t: Node) -> void:
	var sounds: Dictionary = Sfx.played.duplicate()
	var host := BossVeilleur.new()
	var net := NetSync.new()
	var replicas := Node2D.new()
	host.process_mode = Node.PROCESS_MODE_DISABLED
	t.add_child(host)
	t.add_child(replicas)
	var texture: Texture2D = SpriteArt._texture(ART, "tex")
	var mask: Texture2D = SpriteArt._texture(ART, "mask")
	var pixels: Image = texture.get_image() if texture != null else null
	var mask_pixels: Image = mask.get_image() if mask != null else null
	t.check(pixels != null and mask_pixels != null and pixels.get_size() == Vector2i(128, 800)
		and mask_pixels.get_size() == pixels.get_size(), "Final 4 : planche et masque importés")
	var room: Texture2D = load("res://art/enemies/boss_final/retenue.png") as Texture2D
	t.check(room != null and room.get_size() == Vector2(532, 496), "Final 4 : deux états du décor importés")

	for sample: Array in [
		[null, Enemy.Phase.IDLE, &"idle"],
		[host.valve, Enemy.Phase.WINDUP, &"valve_windup"],
		[host.valve, Enemy.Phase.ACTIVE, &"valve_active"],
		[host.sweep, Enemy.Phase.WINDUP, &"sweep_windup"],
		[host.sweep, Enemy.Phase.ACTIVE, &"sweep_active"],
		[host.drain_sweep, Enemy.Phase.WINDUP, &"sweep_windup"],
		[host.drain_sweep, Enemy.Phase.ACTIVE, &"sweep_active"],
		[host.roots, Enemy.Phase.WINDUP, &"roots_windup"],
		[host.roots, Enemy.Phase.ACTIVE, &"roots_active"],
		[null, Enemy.Phase.RECOVERY, &"phase_change"],
		[host.drain_sweep, Enemy.Phase.RECOVERY, &"open_crible"],
		[host.valve, Enemy.Phase.RECOVERY, &"open_crible"],
		[null, Enemy.Phase.DEAD, &"dead"],
	]:
		host.current = sample[0]
		host.phase = int(sample[1]) as Enemy.Phase
		host.boss_phase = 3
		host.facing *= -1
		var expected: StringName = sample[2]
		host._zones.assign([Rect2(320, 260, 20, 20)])
		net.client_apply_entities([[1, host.net_type(), host.net_state()]], replicas)
		var guest: BossVeilleur = replicas.get_child(0) as BossVeilleur if replicas.get_child_count() > 0 else null
		t.check(is_instance_valid(guest) and host.art_anim() == expected and guest.art_anim() == expected
			and guest.facing == host.facing and guest.telegraph_rects() == host.telegraph_rects(),
			"Final 4 : même pose, sens et annonce après instantané (%s)" % expected)
		var known: bool = SpriteArt.has_anim(ART, expected)
		t.check(known, "Final 4 : pose au catalogue (%s)" % expected)
		if known and pixels != null and mask_pixels != null:
			var cell := Rect2i(SpriteArt.frame_source(ART, expected, 0.0))
			var bounds: Rect2i = pixels.get_region(cell).get_used_rect()
			t.check(bounds.has_area() and bounds.position.x > 0 and bounds.end.x < cell.size.x
				and bounds.position.y > 0 and bounds.end.y == cell.size.y
				and bounds == mask_pixels.get_region(cell).get_used_rect(),
				"Final 4 : silhouette entière posée au pivot (%s)" % expected)

	SpriteArt._cache["boss_veilleur:tex"] = null
	t.check(not host.draw_body_art(), "Final 4 : repli en formes simples sans planche")
	SpriteArt._cache["boss_veilleur:tex"] = texture
	Sfx.played = sounds
	net.free()
	replicas.free()
	host.free()
