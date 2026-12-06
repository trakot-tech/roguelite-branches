extends RefCounted

const ART: StringName = &"boss_esprit"


func run(t: Node) -> void:
	var host := BossEsprit.new()
	var net := NetSync.new()
	var replicas := Node2D.new()
	host.process_mode = Node.PROCESS_MODE_DISABLED
	t.add_child(host)
	t.add_child(replicas)
	var sounds: Dictionary = Sfx.played.duplicate()
	var texture: Texture2D = SpriteArt._texture(ART, "tex")
	var mask: Texture2D = SpriteArt._texture(ART, "mask")
	t.check(texture != null and mask != null, "Esprit : planche et masque importés")
	var pixels: Image = texture.get_image() if texture != null else null
	var mask_pixels: Image = mask.get_image() if mask != null else null
	if pixels != null and mask_pixels != null:
		t.check(pixels.get_size() == Vector2i(128, 720) and mask_pixels.get_size() == pixels.get_size(),
			"Esprit : dimensions de la planche et du masque")
	var zones: Array[Rect2] = [Rect2(-20, -24, 40, 24)]
	for sample: Array in [
		[null, Enemy.Phase.IDLE, 1, 0.0, &"idle"],
		[host.sweep, Enemy.Phase.WINDUP, 1, 0.0, &"sweep_windup"],
		[host.sweep, Enemy.Phase.ACTIVE, 1, 0.0, &"sweep_active"],
		[host.sweep, Enemy.Phase.RECOVERY, 1, 0.0, &"sweep_recovery"],
		[host.shoots, Enemy.Phase.WINDUP, 2, 0.0, &"shoots_windup"],
		[host.shoots, Enemy.Phase.ACTIVE, 2, 0.0, &"shoots_active"],
		[null, Enemy.Phase.IDLE, 2, BossEsprit.PHASE_PAUSE, &"phase_change"],
		[host.sweep, Enemy.Phase.RECOVERY, 2, 0.0, &"heart"],
		[null, Enemy.Phase.DEAD, 2, BossEsprit.PHASE_PAUSE, &"dead"],
	]:
		host.current = sample[0]
		host.phase = int(sample[1]) as Enemy.Phase
		host.boss_phase = int(sample[2])
		host._phase_pose_until = host._clock + float(sample[3])
		host.facing = -host.facing
		var expected: StringName = sample[4]
		host._zones.assign(zones)
		var snapshot: Dictionary = host.net_state()
		net.client_apply_entities([[1, host.net_type(), snapshot]], replicas)
		var guest: BossEsprit = replicas.get_child(0) as BossEsprit if replicas.get_child_count() > 0 else null
		t.check(is_instance_valid(guest) and host.art_id() == ART and guest.art_id() == ART
			and host.art_anim() == expected and guest.art_anim() == expected
			and guest.facing == host.facing and guest.telegraph_rects() == host.telegraph_rects(),
			"Esprit : pose, sens et zones identiques après réception (%s)" % expected)
		var has_pose: bool = SpriteArt.has_anim(ART, expected)
		t.check(has_pose, "Esprit : pose au catalogue (%s)" % expected)
		if has_pose and pixels != null and mask_pixels != null:
			var cell := Rect2i(SpriteArt.frame_source(ART, expected, 0.0))
			var body: Rect2i = pixels.get_region(cell).get_used_rect()
			t.check(body.has_area() and body.position.x > 0 and body.end.x < cell.size.x
				and body.position.y > 0 and body.end.y == cell.size.y
				and body == mask_pixels.get_region(cell).get_used_rect(),
				"Esprit : silhouette entière posée au pivot (%s)" % expected)

	host.phase = Enemy.Phase.IDLE
	var legacy: Dictionary = host.net_state()
	legacy.erase("ep")
	net.client_apply_entities([[1, host.net_type(), legacy]], replicas)
	if replicas.get_child_count() > 0:
		var guest := replicas.get_child(0) as BossEsprit
		t.check(is_instance_valid(guest) and guest.art_anim() == &"idle",
			"Esprit : un instantané sans pause retrouve le repos")

	SpriteArt._cache["boss_esprit:tex"] = null
	t.check(not host.draw_body_art(), "Esprit : repli en formes simples si la planche manque")
	SpriteArt._cache["boss_esprit:tex"] = texture
	Sfx.played = sounds
	net.free()
	replicas.free()
	host.free()
