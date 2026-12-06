extends RefCounted

const ART: StringName = &"souverain"
const POSES: Array[StringName] = [
	&"leap_windup", &"leap_active", &"leap_land", &"leap_recovery",
	&"lance_windup", &"lance_active", &"lance_recovery",
	&"trail_windup", &"trail_active", &"trail_recovery", &"phase_change",
	&"dead", &"rise", &"retreat",
]


func run(t: Node) -> void:
	_catalogue(t)
	var host := BossCretes.new()
	var net := NetSync.new()
	var replicas := Node2D.new()
	host.process_mode = Node.PROCESS_MODE_DISABLED
	t.add_child(host)
	t.add_child(replicas)
	t.check(host.art_id() == &"boss_cretes", "Chef historique : planche d’origine")
	host.enable_souverain()
	var sounds: Dictionary = Sfx.played.duplicate()
	for sample: Array in [
		[host.leap, Enemy.Phase.WINDUP, 0.9, &"leap_windup"],
		[host.leap, Enemy.Phase.ACTIVE, 0.3, &"leap_active"],
		[host.leap, Enemy.Phase.RECOVERY, 1.4, &"leap_land"],
		[host.leap, Enemy.Phase.RECOVERY, 1.2, &"leap_recovery"],
		[host.lance, Enemy.Phase.WINDUP, 0.4, &"lance_windup"],
		[host.lance, Enemy.Phase.ACTIVE, 0.15, &"lance_active"],
		[host.lance, Enemy.Phase.RECOVERY, 0.5, &"lance_recovery"],
		[host.trail, Enemy.Phase.WINDUP, 0.4, &"trail_windup"],
		[host.trail, Enemy.Phase.ACTIVE, host.trail.active, &"trail_active"],
		[host.trail, Enemy.Phase.ACTIVE, host.trail.active - 0.15, &"trail_active"],
		[host.trail, Enemy.Phase.RECOVERY, 0.8, &"trail_recovery"],
		[null, Enemy.Phase.IDLE, 0.0, &"phase_change"],
		[null, Enemy.Phase.DEAD, 1.6, &"dead"],
		[null, Enemy.Phase.DEAD, 1.0, &"rise"],
		[null, Enemy.Phase.DEAD, 0.6, &"retreat"],
	]:
		host.current = sample[0]
		host.phase = int(sample[1]) as Enemy.Phase
		host.phase_time = sample[2]
		host._land_pose_cutoff = 1.26
		host._phase_pose_until = BossCretes.PHASE_POSE_TIME
		host.facing = -host.facing
		var expected: StringName = sample[3]
		var snapshot: Dictionary = host.net_state()
		net.client_apply_entities([[1, host.net_type(), snapshot]], replicas)
		var guest := replicas.get_child(0) as BossCretes
		t.check(is_instance_valid(guest) and host.art_id() == ART and guest.art_id() == ART
			and host.art_anim() == expected and guest.art_anim() == expected
			and guest.facing == host.facing
			and SpriteArt.frame_source(ART, expected, guest.art_time(expected))
				== SpriteArt.frame_source(ART, expected, host.art_time(expected)),
			"Souverain : même pose et même image dans l’instantané (%s)" % expected)

	host.current = host.leap
	host.phase = Enemy.Phase.RECOVERY
	var previous: Dictionary = host.net_state()
	previous.erase("sl")
	net.client_apply_entities([[1, host.net_type(), previous]], replicas)
	var guest := replicas.get_child(0) as BossCretes
	t.check(is_instance_valid(guest) and guest.art_anim() == &"leap_recovery",
		"Souverain : un ancien instantané garde la pose de reprise")

	var texture: Texture2D = SpriteArt._texture(ART, "tex")
	SpriteArt._cache["souverain:tex"] = null
	host.phase = Enemy.Phase.WINDUP
	t.check(host.art_id() == &"boss_cretes" and host.art_anim() == &"windup",
		"Souverain : planche absente, repli sur la préparation historique")
	SpriteArt._cache["souverain:tex"] = texture
	var enabled: bool = SpriteArt.enabled
	SpriteArt.enabled = false
	t.check(not host.draw_body_art(), "Souverain : formes d’origine si les planches sont désactivées")
	SpriteArt.enabled = enabled
	Sfx.played = sounds
	net.free()
	replicas.free()
	host.free()


func _catalogue(t: Node) -> void:
	var texture: Texture2D = SpriteArt._texture(ART, "tex")
	var mask: Texture2D = SpriteArt._texture(ART, "mask")
	t.check(texture != null and mask != null, "Souverain : planche et masque importés")
	if texture == null or mask == null:
		return
	var sheet: Dictionary = SpriteCatalog.SHEETS[ART]
	t.check(sheet["frame"] == Vector2i(80, 80) and sheet["pivot"] == Vector2i(40, 80)
		and texture.get_size() == Vector2(160, 1120) and mask.get_size() == texture.get_size(),
		"Souverain : cases et pivot du catalogue")
	var pixels: Image = texture.get_image()
	var mask_pixels: Image = mask.get_image()
	for pose: StringName in POSES:
		t.check(SpriteArt.has_anim(ART, pose), "Souverain : pose au catalogue (%s)" % pose)
		var info: Dictionary = SpriteArt.anim_info(ART, pose)
		var count: int = 2 if pose in [&"trail_active", &"retreat"] else 1
		t.check(int(info["frames"]) == count, "Souverain : nombre d’images (%s)" % pose)
		for frame: int in count:
			var cell := Rect2i(SpriteArt.frame_source(ART, pose, float(frame) / float(info["fps"])))
			var body: Rect2i = pixels.get_region(cell).get_used_rect()
			t.check(body.has_area() and body.position.x > 0 and body.end.x < cell.size.x
				and body.position.y > 0 and body.end.y == cell.size.y
				and body == mask_pixels.get_region(cell).get_used_rect(),
				"Souverain : silhouette entière posée au pivot (%s, image %d)" % [pose, frame])
