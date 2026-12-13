extends SceneTree
## Optional actual-frame proof; requires graphical Godot, not --headless.
## godot --rendering-method gl_compatibility --resolution 640x360 --script tests/cb41_organica_scar_pixels.gd -- --capture=/tmp/cb41-hearts.png


func _initialize() -> void:
	if DisplayServer.get_name() == "headless":
		print("CB41 capture needs a real renderer")
		quit(2)
		return
	_capture.call_deferred()


func _capture() -> void:
	root.size = Vector2i(640, 360)
	var panel := ColorRect.new()
	panel.size = Vector2(640, 360)
	panel.color = Color("#192721")
	root.add_child(panel)
	for i: int in 4:
		var heart := OrganicaHeart.new()
		heart.position = Vector2(80 + i * 160, 200)
		heart.block_visible_scars = true
		root.add_child(heart)
		heart.set_physics_process(false)
		heart.health.hp = [600, 450, 300, 150][i]
		heart.queue_redraw()
	for i: int in 3:
		await process_frame
	await RenderingServer.frame_post_draw
	var rendered := root.get_texture().get_image()
	if rendered == null or rendered.get_size() != Vector2i(640, 360):
		print("CB41 no actual 640x360 pixel frame")
		quit(1)
		return
	var pixel_counts: Array[int] = []
	for i: int in 4:
		var count := 0
		for x: int in range(52 + i * 160, 108 + i * 160):
			for y: int in range(145, 202):
				var pixel := rendered.get_pixel(x, y)
				var lip := OrganicaHeart.BLOCK_SCAR_LIP
				if absf(pixel.r - lip.r) + absf(pixel.g - lip.g) + absf(pixel.b - lip.b) < 0.06:
					count += 1
		pixel_counts.append(count)
	var passed := pixel_counts[0] == 0 and pixel_counts[1] >= 12 \
		and pixel_counts[2] >= pixel_counts[1] + 12 and pixel_counts[3] >= pixel_counts[2] + 12
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("--capture=/tmp/cb41-"):
			passed = rendered.save_png(arg.get_slice("=", 1)) == OK and passed
	print("CB41 PIXELS ", pixel_counts)
	quit(0 if passed else 1)
