extends RefCounted

func run(t: Node) -> void:
	var wrapper := Node2D.new()
	t.add_child(wrapper)
	var cam := Camera2D.new()
	wrapper.add_child(cam)
	cam.make_current()
	var ambient := OrganicaAmbience.mount_art(wrapper, cam)
	if not ResourceLoader.exists("res://art/environment/organica/far.png"):
		t.check(ambient == null, "CB43 : repli historique sans textures")
		wrapper.queue_free()
		return
	t.check(ambient != null and ambient.z_index < -5
		and ambient.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"CB43 ambiance : derrière les appuis, nearest natif")
	if ambient == null:
		wrapper.queue_free()
		return
	var stages: Array[int] = []
	for state: int in 4:
		ambient.show_rank(state)
		stages.append(ambient.rank())
	ambient.show_rank(-1)
	ambient.show_rank("invalid")
	ambient.show_rank(4)
	t.check(stages == [0, 1, 2, 3] and ambient.rank() == 3,
		"CB43 ambiance : quatre états distincts et valeurs réseau inattendues ignorées")
	var motion_ok := true
	for step: int in 4:
		var still := OrganicaAmbience.pulse_width(step, 0.0, 0.0)
		motion_ok = motion_ok and still == OrganicaAmbience.pulse_width(step, 1.0, 0.0)
		motion_ok = motion_ok and OrganicaAmbience.pulse_width(step, 1.0, 1.0) > still
		if step > 0:
			motion_ok = motion_ok and still > OrganicaAmbience.pulse_width(step - 1, 0.0, 0.0)
	t.check(motion_ok, "CB43 ambiance : niveau lisible par l’épaisseur, même sans palpitation")
	cam.position = Vector2(-681, 208)
	cam.zoom = Vector2(1.7, 1.7)
	cam.force_update_scroll()
	ambient._process(0.1)
	t.check(ambient.global_position == cam.get_screen_center_position().round()
			and ambient.scale.is_equal_approx(Vector2.ONE / cam.zoom)
			and ambient._art_shift.x < 0.0,
		"CB43 ambiance : caméra locale, zoom et coordonnées négatives")
	wrapper.queue_free()
