extends SceneTree
## Assemble les planches des PNJ du Refuge (forgeronne, résidente) depuis leurs poses 52 × 48 (handoff 2026-12-17).
## Lancer : godot --headless --path . --script res://tools/gen_npc_refuge.gd
## Cases de 96 × 64, pivot (48, 56) ; pivots de poses : forgeronne (35, 46), résidente (33, 44) (pnj_poses.json).

const CELL := Vector2i(96, 64)
const PIVOT := Vector2i(48, 56)


func _init() -> void:
	# [id, pivot de pose, rangées (indices de poses par case)]
	_sheet("forgeronne", Vector2i(35, 46), [[0, 0, 0, 0, 0, 0], [0, 1, 0, 0], [0, 1, 2, 3, 1, 0]])
	_sheet("residente", Vector2i(33, 44), [[0, 0, 0, 0, 0, 0], [0, 0, 0, 0], [0, 1, 2, 3, 2, 1]])
	_portrait("forgeronne", Rect2i(16, 6, 24, 24))
	quit()


func _pose(id: String, i: int) -> Image:
	var img := Image.load_from_file("res://art/npcs/%s/%s_pose_%d.png" % [id, id, i])
	img.convert(Image.FORMAT_RGBA8)
	return img


func _sheet(id: String, pose_pivot: Vector2i, rows: Array) -> void:
	var sheet := Image.create_empty(CELL.x * 6, CELL.y * rows.size(), false, Image.FORMAT_RGBA8)
	for r: int in rows.size():
		var poses: Array = rows[r]
		for c: int in poses.size():
			var p: Image = _pose(id, int(poses[c]))
			sheet.blit_rect(p, Rect2i(Vector2i.ZERO, p.get_size()),
				Vector2i(c * CELL.x, r * CELL.y) + PIVOT - pose_pivot)
	sheet.save_png("res://art/npcs/%s/%s_sheet.png" % [id, id])


func _portrait(id: String, crop: Rect2i) -> void:
	var src: Image = _pose(id, 0).get_region(crop)
	src.resize(48, 48, Image.INTERPOLATE_NEAREST)
	src.save_png("res://art/npcs/%s/%s_portrait.png" % [id, id])
