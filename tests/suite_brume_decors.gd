extends RefCounted


func run(t: Node) -> void:
	var marker := MistMarker.new()
	var anchor := Vector2(700, 320)
	marker.position = anchor
	marker.site = MistMystery.PEG_A
	t.add_child(marker)
	t.check(marker._atlas != null and marker.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"Décors brume : atlas importé, filtrage nearest")
	var neutral := marker.sprite_region()
	marker.examinable = true
	var ready := marker.sprite_region()
	marker.done = true
	var threaded := marker.sprite_region()
	t.check(neutral == Rect2(0, 0, 37, 30) and ready == Rect2(37, 0, 37, 30)
		and threaded == Rect2(74, 0, 37, 30), "Décors brume : trois cases de piquet distinctes")
	t.check(marker.state() == {"p": anchor, "site": MistMystery.PEG_A, "ready": true, "done": true}
		and marker.get_child_count() == 0, "Décors brume : ancre et méta conservées, sans collision ajoutée")
	marker.site = MistMystery.NET
	t.check(marker.sprite_region() == Rect2(111, 0, 44, 40), "Décors brume : case du filet avec bol")
	var marker_z := marker.z_index
	marker._atlas = null
	marker.queue_redraw()
	await t.get_tree().process_frame
	marker.free()

	var veil := MistVeil.new()
	t.add_child(veil)
	veil.set_process(false)
	t.check(veil._texture != null and veil.texture_filter == CanvasItem.TEXTURE_FILTER_NEAREST,
		"Décors brume : nappes importées, filtrage nearest")
	t.check(veil.z_index < 0 and veil.z_index < marker_z,
		"Décors brume : nappes derrière les acteurs et le piquet")
	veil._clock = 0.0
	t.check(veil.layer_offset(0, 100.0, true) != veil.layer_offset(1, 100.0, true)
		and veil.layer_offset(0, 100.0, true) != veil.layer_offset(0, 0.0, true),
		"Décors brume : parallaxe propre à chaque nappe")
	veil._clock = 10.0
	t.check(veil.layer_offset(0, 100.0, false) == 0.0 and veil.layer_offset(1, -100.0, false) == 0.0,
		"Décors brume : effets réduits, sans dérive ni parallaxe")
	veil._texture = null
	veil.queue_redraw()
	await t.get_tree().process_frame
	veil.free()
