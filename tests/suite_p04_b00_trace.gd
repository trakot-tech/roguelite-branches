extends RefCounted
## P04 · B00 : trace de référence du combat AVANT tout changement (recette B00-01).
## Même terrain, même mannequin, mêmes appuis pour les trois héros, au rythme réel du moteur (60 images/s).
## Chaque séquence imprime une ligne « B00TRACE {json} » : image de chaque appui, image de chaque touche
## reçue par le mannequin (dégâts, attaque, étiquette) et changements d'état du héros.
## Ce test ne change rien au jeu : il sert de point de comparaison pour B01/B02.

const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
## C = appui court attaque, T = appui court lourde, H = lourde maintenue (charge), _ = pause longue.
const SEQUENCES: Array[String] = ["C", "CC", "CCC", "CCCC", "T", "H", "CTC", "CTT", "CCCT", "C_C"]
## Images entre deux appuis (0,15 s) : plus court que le verrou d'un coup, l'appui attend dans le tampon.
const GAP: int = 9
const HOLD: int = 45
const PAUSE: int = 60
const TAIL: int = 90
const DUMMY_OFFSET: float = 34.0


func run(t: Node) -> void:
	for data: HeroData in HEROES:
		for sequence: String in SEQUENCES:
			await _trace(t, data, sequence)


func _trace(t: Node, data: HeroData, sequence: String) -> void:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, data)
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
	var plan: Array = _plan(sequence)
	var total: int = int(plan.back()[0]) + TAIL
	for frame: int in total:
		await t.get_tree().physics_frame
		hero.intent.heavy_held = false
		hero.intent.attack_held = false
		for entry: Array in plan:
			var at: int = entry[0]
			var key: String = entry[1]
			if key == "C" and frame == at:
				hero.intent.attack_pressed = true
				hero.intent.attack_held = true
				presses.append([frame, "C"])
			elif key == "T" and frame == at:
				hero.intent.heavy_pressed = true
				hero.intent.heavy_held = true
				presses.append([frame, "T"])
			elif key == "H" and frame >= at and frame < at + HOLD:
				hero.intent.heavy_held = true
				if frame == at:
					hero.intent.heavy_pressed = true
					presses.append([frame, "H"])
		var now: String = "%d/%d/%d" % [hero.state, hero.act, hero.combo_step]
		if now != last:
			states.append([frame, now])
			last = now
	var damage: int = 0
	for hit: Array in hits:
		damage += int(hit[1])
	var record := {"hero": String(data.hero_id), "seq": sequence, "presses": presses, "hits": hits,
		"states": states, "damage": damage, "frames": total}
	print("B00TRACE ", JSON.stringify(record))
	t.check(not hits.is_empty(), "B00-01 · trace %s %s : au moins une touche enregistrée (%d touches, %d dégâts)"
		% [data.hero_id, sequence, hits.size(), damage])
	await t._cleanup(world)


## Images d'appui de chaque lettre, au même rythme pour tous les héros.
func _plan(sequence: String) -> Array:
	var plan: Array = []
	var at: int = 0
	for letter: String in sequence:
		if letter == "_":
			at += PAUSE
			continue
		plan.append([at, letter])
		at += HOLD + GAP if letter == "H" else GAP
	return plan
