extends RefCounted
## P04 : joue une suite d'appuis sur un mannequin, image par image (60 images/s), comme un joueur rapide.
## Chaque appui part à la première image où le héros est libre (ni verrou, ni action en cours).
## Lettres : C = attaque, T = lourde (appui court), H = lourde maintenue HOLD images, _ = attendre PAUSE images.
## Renvoie {"hits": [[image, dégâts, attaque, étiquette]...], "presses": [[image, lettre]...], "states": [[image, "état/action/pas"]...]}.

const HOLD: int = 45
const PAUSE: int = 60
const TAIL: int = 90
const LIMIT: int = 600
const DUMMY_OFFSET: float = 34.0


static func play(t: Node, data: HeroData, sequence: String, setup: Callable = Callable()) -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	if setup.is_valid():
		setup.call(hero)
	var dummy: TrainingDummy = t._spawn_dummy(world, hero.position.x + DUMMY_OFFSET)
	await t._frames(5)
	hero.facing = 1
	var start: int = Engine.get_physics_frames()
	var hits: Array = []
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		hits.append([Engine.get_physics_frames() - start, info.amount, String(info.ability_id), String(info.tag)]))
	var presses: Array = []
	var states: Array = []
	var last: String = ""
	var index: int = 0
	var hold_until: int = -1
	var wait_until: int = 0
	var done_at: int = -1
	for frame: int in LIMIT:
		await t.get_tree().physics_frame
		hero.intent.attack_held = false
		hero.intent.heavy_held = frame < hold_until
		var free: bool = hero.state == Hero.State.NORMAL and hero.act == Hero.Act.NONE
		if index < sequence.length() and frame >= wait_until and (free or frame == 0):
			var letter: String = sequence[index]
			index += 1
			if letter == "_":
				wait_until = frame + PAUSE
			elif letter == "C":
				hero.intent.attack_pressed = true
				hero.intent.attack_held = true
			else:
				hero.intent.heavy_pressed = true
				hero.intent.heavy_held = true
				hold_until = frame + (HOLD if letter == "H" else 1)
			if letter != "_":
				presses.append([frame, letter])
				wait_until = frame + 1
		var now: String = "%d/%d/%d" % [hero.state, hero.act, hero.combo_step]
		if now != last:
			states.append([frame, now])
			last = now
		if index >= sequence.length() and done_at < 0:
			done_at = frame
		if done_at >= 0 and frame >= done_at + TAIL:
			break
	await t._cleanup(world)
	return {"hits": hits, "presses": presses, "states": states}


## B6 : fronts sur une horloge fixe, y compris si Hero est verrouillé.
## "tick" est l'image de simulation injectée; le digest après cette image est
## observé au signal physics_frame suivant, avant l'image suivante.
static func play_timed(t: Node, data: HeroData, schedule: Dictionary, total: int, dodge_fixture: bool = false) -> Dictionary:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
	var dummies: Array[TrainingDummy] = [t._spawn_dummy(world, hero.position.x + DUMMY_OFFSET)]
	if dodge_fixture:
		var reach: float = data.dodge_speed * data.dodge_duration
		dummies.append(t._spawn_dummy(world, hero.position.x + reach + DUMMY_OFFSET))
	await t._frames(5)
	hero.facing = 1
	var tick_ref: Array[int] = [-1]
	var hits: Array = []
	var gestures: Array = []
	var presses: Array = []
	var frames: Array = []
	var guards: Array[int] = []
	var heavy_release: int = -1
	var last_guard: float = hero.guard_cd.remaining
	for dummy: TrainingDummy in dummies:
		var target_x: float = dummy.position.x
		dummy.health.damaged.connect(func(info: DamageInfo, hp: int) -> void:
			hits.append({"tick": tick_ref[0], "engine_frame": Engine.get_physics_frames(),
				"amount": info.amount, "ability": String(info.ability_id), "tag": String(info.tag),
				"target_x": target_x, "hp": hp}))
	hero.gesture.connect(func(id: StringName) -> void:
		gestures.append({"tick": tick_ref[0], "engine_frame": Engine.get_physics_frames(),
			"id": String(id), "facing": hero.facing, "state": Hero.State.keys()[hero.state],
			"act": Hero.Act.keys()[hero.act]}))
	await t.get_tree().physics_frame
	var engine_zero: int = Engine.get_physics_frames()
	for tick: int in total:
		tick_ref[0] = tick
		var letter: String = schedule.get(tick, "")
		var before: Dictionary = _b6_state(hero)
		# Même intention que les actions du jeu, sans dépendre d'un périphérique.
		hero.intent.attack_pressed = letter == "C"
		hero.intent.attack_held = letter == "C"
		hero.intent.heavy_pressed = letter == "H" or letter == "T"
		hero.intent.dodge_pressed = letter == "D"
		hero.intent.guard_pressed = letter == "G"
		hero.intent.shoot = HeroIntent.encode_aim(Vector2.RIGHT)
		if hero.intent.heavy_pressed:
			heavy_release = tick + (HOLD if letter == "H" else 1)
		hero.intent.heavy_held = tick < heavy_release
		if not letter.is_empty():
			presses.append({"tick": tick, "engine_frame": Engine.get_physics_frames(), "face": letter,
				"aim": "right", "facing": hero.facing,
				"heavy_held": hero.intent.heavy_held, "before": before})
		await t.get_tree().physics_frame
		var after: Dictionary = _b6_state(hero)
		if hero.guard_cd.remaining > last_guard:
			guards.append(tick)
		last_guard = hero.guard_cd.remaining
		frames.append({"tick": tick, "sim_us": roundi(float(tick) * 1000000.0 / Engine.physics_ticks_per_second),
			"before": before, "after": after, "engine_frame_after": Engine.get_physics_frames()})
	await t._cleanup(world)
	return {"presses": presses, "frames": frames, "hits": hits, "gestures": gestures,
		"guard_starts": guards, "engine_frame_zero": engine_zero}


static func _b6_state(hero: Hero) -> Dictionary:
	return {
		"state": Hero.State.keys()[hero.state], "act": Hero.Act.keys()[hero.act],
		"combo_step": hero.combo_step, "x": hero.position.x, "y": hero.position.y,
		"facing": hero.facing, "floor": hero.is_on_floor(),
		"lock_s": hero._lock_time, "dodge_s": hero._dodge_time, "act_s": hero.act_time,
		"primary_cd_s": hero.primary_cd.remaining, "guard_cd_s": hero.guard_cd.remaining,
		"attack_buffer_s": hero._attack_buffer, "heavy_buffer_s": hero._heavy_buffer,
	}
