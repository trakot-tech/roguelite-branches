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
