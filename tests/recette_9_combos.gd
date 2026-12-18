extends "res://tests/fusion_shots.gd"
## Recette des neuf combos (mandat « Branches-Integration-9-Combos », 18/12). Rendu réel, jamais headless :
##   godot --path . --display-driver x11 --rendering-driver opengl3 --audio-driver Dummy --fixed-fps 60 \
##     res://tests/recette_9_combos.tscn -- --out=<dossier>
## Pour chaque héros, dans le vrai Refuge bourg (de nuit), face au mannequin : CCCC, CTT, CCCT, puis les gestes isolés
## à protéger (Mage : T bref seul, T tenu seul ; Faucheuse : T seul). Écrit dans <out> :
##   recette.json : par combo, appuis (image), contacts (image, dégâts, action, contact Juice, étiquette), dégâts
##                  totaux, impacts Juice, éclats posés, sons joués (Sfx.played), échecs ;
##   sequences/<héros>_<combo>_NNN.png : une image sur deux à 640x360 du premier appui à la fin du combo ;
##   NN_combo_<héros>_<combo>.png : image du coup le plus lourd (x2), comme fusion_shots.
## Aucun réglage du jeu n'est modifié : mêmes kits, mêmes entrées (intent) que le joueur.

const SEQ_STEP: int = 2
const HOLD_FRAMES: int = 40  # T tenu : au-delà du seuil de charge du Mage
const RECETTE_TAIL: int = 100  # le salto du Sabreur retombe ~70 images après le dernier appui

var _results: Array = []
var _rec: Dictionary = {}
var _frame: int = 0
var _seq_name: String = ""
var _seq_index: int = 0


func _run() -> void:
	for id: StringName in [&"sabreur", &"mage", &"faucheuse"]:
		await _open_arena(id)
		for seq: String in ["CCCC", "CTT", "CCCT"]:
			await _step("combo_%s_%s" % [id, seq.to_lower()], _measure.bind(id, seq, false))
		if id == &"mage":
			await _step("mage_t_bref_seul", _measure.bind(id, "T", false))
			await _step("mage_t_tenu_seul", _measure.bind(id, "T", true))
		if id == &"faucheuse":
			await _step("faucheuse_t_seul", _measure.bind(id, "T", false))
		await _close_arena()
	_write_json()


func _write_json() -> void:
	var f := FileAccess.open(_out_dir.path_join("recette.json"), FileAccess.WRITE)
	if f != null:
		f.store_string(JSON.stringify({"combos": _results}, "\t"))
		f.close()


func _measure(id: StringName, sequence: String, hold: bool) -> void:
	var sujet: String = "%s_%s%s" % [id, sequence.to_lower(), "_tenu" if hold else ""]
	var dummy: TrainingDummy = _dummy()
	if dummy == null:
		_fail(sujet, "mannequin du Refuge introuvable")
		return
	await _look(Vector2(dummy.global_position.x - 34.0, dummy.global_position.y - 1.0), 1, 4)
	await _frames(HIT_HOLD_PAUSE)
	var hero: Hero = _h()
	if hero == null or String(hero.data.hero_id) != String(id):
		_fail(sujet, "mauvais héros sélectionné")
		return
	var sfx_before: Dictionary = Sfx.played.duplicate()
	var vfx_before: int = VfxBurst.played
	var juice_before: int = hero.juice_count
	var hp_before: int = dummy.health.hp
	_rec = {"id": sujet, "hero": String(hero.data.hero_id), "sequence": sequence, "hold": hold,
		"inputs": [], "contacts": [], "sparks": 0, "trace": [],
		"facing": hero.facing, "x_start": hero.global_position.x}
	_hit_images.clear()
	var on_hit := func(info: DamageInfo, _hp: int) -> void:
		_want_snap = true
		_snap_amount = maxi(_snap_amount, info.amount)
		(_rec["contacts"] as Array).append({"frame": _frame, "amount": info.amount, "action": String(info.ability_id),
			"juice": String(info.juice), "tag": String(info.tag), "derived": info.derived})
	var on_node := func(n: Node) -> void:
		if n is ImpactSparks:
			_rec["sparks"] = int(_rec["sparks"]) + 1
	dummy.health.damaged.connect(on_hit)
	get_tree().node_added.connect(on_node)
	RenderingServer.frame_post_draw.connect(_on_post_draw)
	_seq_name = sujet
	_seq_index = 0
	var index: int = 0
	var wait_until: int = 0
	var done_at: int = -1
	var held_left: int = 0
	for frame: int in HIT_LIMIT:
		_frame = frame
		await _frames(1)
		if _aborted:
			break
		if frame % SEQ_STEP == 0 and (index > 0 or frame == 0):
			_seq_frame()
		if index > 0 and frame % 3 == 0:
			# Trace du corps (diagnostic des sauts : hauteur, appui, ce que le héros touche).
			var hit := hero.get_last_slide_collision()
			var col: Object = hit.get_collider() if hit != null else null
			(_rec["trace"] as Array).append([frame, roundi(hero.global_position.x), roundi(hero.global_position.y),
				hero.is_on_floor(), hero.collision_mask, String(col.get_class()) + ":" + String((col as Node).name) + ":" \
				+ str(col.get("collision_layer")) if col is Node else ""])
		hero.intent.attack_held = false
		hero.intent.heavy_held = held_left > 0
		if held_left > 0:
			held_left -= 1
		# Cadence d'un joueur : appui dès que le héros est libre et, pour le Mage, sa recharge de tir finie
		# (deux appuis dans la même recharge de 0,2 s ne font qu'un tir, voir la recette).
		var free: bool = hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE \
			and (id != &"mage" or hero.primary_cd.is_ready())
		if index < sequence.length() and frame >= wait_until and held_left == 0 and (free or frame == 0):
			var letter: String = sequence[index]
			index += 1
			(_rec["inputs"] as Array).append({"frame": frame, "key": letter})
			if letter == "C":
				hero.intent.attack_pressed = true
				hero.intent.attack_held = true
			else:
				hero.intent.heavy_pressed = true
				hero.intent.heavy_held = true
				if hold and index == sequence.length():
					held_left = HOLD_FRAMES
			wait_until = frame + 1
		if index >= sequence.length() and done_at < 0 and held_left == 0:
			done_at = frame
		if done_at >= 0 and frame >= done_at + RECETTE_TAIL:
			break
	if dummy.health.damaged.is_connected(on_hit):
		dummy.health.damaged.disconnect(on_hit)
	if get_tree().node_added.is_connected(on_node):
		get_tree().node_added.disconnect(on_node)
	if RenderingServer.frame_post_draw.is_connected(_on_post_draw):
		RenderingServer.frame_post_draw.disconnect(_on_post_draw)
	_want_snap = false
	var sounds: Dictionary = {}
	for key: Variant in Sfx.played:
		var n: int = int(Sfx.played[key]) - int(sfx_before.get(key, 0))
		if n > 0:
			sounds[String(key)] = n
	var total: int = 0
	for c: Dictionary in _rec["contacts"]:
		total += int(c["amount"])
	_rec["contact_count"] = (_rec["contacts"] as Array).size()
	_rec["damage_total"] = total
	_rec["dummy_hp_drop"] = hp_before - dummy.health.hp
	_rec["juice_impacts"] = hero.juice_count - juice_before
	_rec["sounds"] = sounds
	_rec["vfx_sheets"] = VfxBurst.played - vfx_before
	_rec["frames_saved"] = _seq_index
	_rec["x_end"] = hero.global_position.x
	_results.append(_rec)
	_write_json()
	print("RECETTE_COMBO ", JSON.stringify(_rec))
	if _hit_images.is_empty():
		await _shot("combo_" + sujet)
		return
	var best: int = 0
	for i: int in _hit_images.size():
		if int(_hit_images[i][1]) >= int(_hit_images[best][1]):
			best = i
	_save(_hit_images[best][0], "combo_" + sujet)
	_hit_images.clear()


func _seq_frame() -> void:
	var dir: String = _out_dir.path_join("sequences")
	DirAccess.make_dir_recursive_absolute(dir)
	var image := get_viewport().get_texture().get_image()
	image.save_png(dir.path_join("%s_%03d.png" % [_seq_name, _seq_index]))
	_seq_index += 1
