extends RefCounted

const Backdrop := preload("res://scripts/visual/refuge_backdrop.gd")


func run(t: Node) -> void:
	var scene := Backdrop.new()
	scene.effects_enabled = false
	t.add_child(scene)
	var size := Vector2(2560, 360)
	t.check(scene.planes.size() == 12, "Refuge · douze plans")
	t.check(scene.physical != null and scene.physical.get_size() == size, "Refuge · rue")
	var offsets := {}
	for i in scene.planes.size():
		var tex := scene.planes[i]
		t.check(tex != null and tex.get_size() == size, "Refuge · plan %02d" % i)
		var offset := scene.projected_origin(i, 1920.0)
		offsets[offset] = true
		t.check(scene.projected_origin(i, -100.0) == 0, "Refuge · borne gauche %d" % i)
		t.check(scene.projected_origin(i, 9000.0) == offset, "Refuge · borne droite %d" % i)
	t.check(offsets.size() == 12, "Refuge · décalages distincts")
	t.check(scene.camera_origin_for(0) == 80 and scene.camera_origin_for(2560) == 1920,
			"Refuge · limites de la rue")
	t.check(scene.camera_origin_for(920) == 600, "Refuge · centrage à zoom 1")
	await t.get_tree().process_frame
	t.check(scene.elapsed == 0.0, "Refuge · effets coupés")
	scene.effects_enabled = true
	await t.get_tree().process_frame
	await t.get_tree().process_frame
	t.check(scene.elapsed > 0.0, "Refuge · reprise des effets")
	scene.free()
