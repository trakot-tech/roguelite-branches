extends RefCounted
## Game Feel V2 · M02 (essai SabreurKit.pilot_m02, coupé par défaut) : pendant un coup léger du Sabreur,
## une lourde appuyée 10 images avant la fin est gardée (12 images au lieu de 7) ; si C puis T sont appuyés
## pendant le coup, C part en premier. Interrupteur coupé : jeu actuel (lourde perdue, T avant C).

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const DUMMY_OFFSET: float = 34.0

var t: Node


func run(runner: Node) -> void:
	t = runner
	var p04: bool = SabreurKit.pilot_p04
	var m02: bool = SabreurKit.pilot_m02
	SabreurKit.pilot_p04 = true
	SabreurKit.pilot_m02 = false
	var early_off: Array = await _play([[0, "C"], [2, "T"]])
	var order_off: Array = await _play([[0, "C"], [6, "C"], [8, "T"]])
	SabreurKit.pilot_m02 = true
	var early_on: Array = await _play([[0, "C"], [2, "T"]])
	var order_on: Array = await _play([[0, "C"], [6, "C"], [8, "T"]])
	var heavy_first: Array = await _play([[0, "C"], [6, "T"], [8, "C"]])
	t.check(early_off == ["sabreur_slash"],
		"M02 · coupé : une lourde appuyée 10 images avant la fin du coup est perdue, comme aujourd'hui %s" % [early_off])
	t.check(early_on == ["sabreur_slash", "sabreur_heavy"],
		"M02 · une lourde appuyée 10 images avant la fin du coup est gardée et part %s" % [early_on])
	t.check(order_off.size() >= 2 and order_off[1] == "sabreur_heavy",
		"M02 · coupé : C puis T pendant le coup donnent T d'abord, comme aujourd'hui %s" % [order_off])
	# T a été appuyé 16 images avant la fin du 2e coup : il a expiré, il ne part jamais en retard.
	t.check(order_on == ["sabreur_slash", "sabreur_slash"],
		"M02 · C puis T pendant le coup : C part en premier ; T, trop vieux à la fin du 2e coup, ne part pas %s" % [order_on])
	t.check(heavy_first.size() >= 2 and heavy_first[1] == "sabreur_heavy",
		"M02 · T puis C pendant le coup : T part en premier %s" % [heavy_first])
	SabreurKit.pilot_p04 = p04
	SabreurKit.pilot_m02 = m02


## Appuis [image, lettre] (C = léger, T = lourde courte), comptés depuis le 1er appui. Renvoie les attaques
## qui ont touché le mannequin, dans l'ordre.
func _play(presses: Array) -> Array:
	var world: Node2D = t._make_world()
	var hero: Hero = t._spawn_hero(world, SABREUR, 400.0)
	var dummy: TrainingDummy = t._spawn_dummy(world, 400.0 + DUMMY_OFFSET)
	await t._frames(5)
	hero.facing = 1
	var hits: Array = []
	dummy.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void: hits.append(String(info.ability_id)))
	for frame: int in 90:
		hero.intent.attack_pressed = false
		hero.intent.attack_held = false
		hero.intent.heavy_pressed = false
		hero.intent.heavy_held = false
		for p: Array in presses:
			if int(p[0]) == frame:
				if p[1] == "C":
					hero.intent.attack_pressed = true
					hero.intent.attack_held = true
				else:
					hero.intent.heavy_pressed = true
					hero.intent.heavy_held = true
		await t.get_tree().physics_frame
	await t._cleanup(world)
	return hits
