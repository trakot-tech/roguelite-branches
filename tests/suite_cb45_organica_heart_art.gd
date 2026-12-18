extends RefCounted

func run(t: Node) -> void:
	var previous := SpriteArt.enabled
	SpriteArt.enabled = true
	var bodies: Array[OrganicaHeart] = []
	var healthy := true
	var different := {}
	for kind: StringName in OrganicaHeart.FACTS:
		var heart := OrganicaHeart.new()
		var traits: Array[StringName] = []
		if kind == &"mutant":
			traits.assign([&"nerveux",&"musculaire"])
		healthy = healthy and heart.configure(kind, OrganicaHostility.DORMANCE, traits)
		t.add_child(heart)
		heart.set_physics_process(false)
		heart.block_visible_scars = true
		var art := heart._block_beat_texture()
		healthy = healthy and art != null and art.get_size() == Vector2(256,64) \
			and heart.health.hp == 600 and heart.health.max_hp == 600
		if art != null:
			different[art.resource_path] = true
		bodies.append(heart)
	t.check(healthy and different.size() == 7, "CB45 coeurs : 7 vrais types, 7 textures, mêmes PV hors colère")
	var frames_good := true
	for item: OrganicaHeart in bodies:
		var atlas := item._block_beat_texture()
		if atlas == null:
			frames_good = false
			continue
		var image := atlas.get_image()
		for col: int in 4:
			var frame := image.get_region(Rect2i(col*64,0,64,64))
			var bounds := frame.get_used_rect()
			frames_good = frames_good and bounds.size.y >= 45 and bounds.size.x >= 40
			# Les tracés de trois tiers et de la forme historique restent dans la chair.
			var all_strokes: Array = OrganicaHeart.SCARS.duplicate()
			for group: Array in OrganicaHeart.BLOCK_SCAR_SHAPES:
				all_strokes.append_array(group)
			for stroke: Array in all_strokes:
				for i: int in range(stroke.size()-1):
					for k: int in 9:
						var a: Vector2 = stroke[i]
						var b: Vector2 = stroke[i+1]
						var sample := a.lerp(b, float(k) / 8.0)
						var xy := Vector2i((Vector2.ONE*32 + item._painted_scar_point(sample)*28.16).round())
						frames_good = frames_good and frame.get_pixelv(xy).a > 0.1
	t.check(frames_good,"CB45 coeurs : les chemins des fissures recouvrent la chair sur les 28 images")
	SpriteArt.enabled = false
	t.check(bodies.all(func(h: OrganicaHeart) -> bool: return h._block_beat_texture() == null),
		"CB45 coeurs : réglage visuel OFF rétablit les formes historiques")
	SpriteArt.enabled = true
	t.check(OrganicaHeart._get_beat_variant(&"non-existent") == null and OrganicaHeart._get_beat_variant(&"primordial") == null,
		"CB45 coeurs : ni atlas inconnu ni rethème du primordial")
	var hx := Hazard.new()
	var r := Rect2(7,8,56,8)
	hx.setup(r,true,&"acide",4.0,0.6)
	var state := hx.net_state()
	var replica := Hazard.new()
	replica.apply_net_state(state)
	t.check(not hx.is_armed() and hx.rect == r and replica.rect == r and replica.element == &"acide"
		and not replica.active and replica.arm_delay == hx.arm_delay,
		"CB45 effets : la vraie flaque garde rectangle, armement et repli réseau")
	hx.free()
	replica.free()
	for heart: OrganicaHeart in bodies:
		heart.queue_free()
	SpriteArt.enabled = previous
