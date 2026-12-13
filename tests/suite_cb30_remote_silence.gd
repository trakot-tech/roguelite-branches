extends RefCounted

const HERO := preload("res://scenes/heroes/hero.tscn")
const GRUNT := preload("res://scenes/enemies/grunt.tscn")
const DATA: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const DT := 1.0 / 60.0
const START := Vector2(260, 100)
const AIR_VELOCITY := Vector2(110, 97)

var t: Node


func run(runner: Node) -> void:
	t = runner
	for data: HeroData in DATA:
		await _guard(data)
	await _afflictions()
	await _fatal()


func _hero(data: HeroData) -> Hero:
	var h: Hero = HERO.instantiate()
	h.data = data
	h.position = START
	h.input_driven = true
	t.add_child(h)
	h.velocity = AIR_VELOCITY
	return h


func _tick(h: Hero, frames: int) -> void:
	for i: int in frames:
		await t.get_tree().physics_frame
		h.tick_remote_input_silence(DT)


func _guard(data: HeroData) -> void:
	var enemy: Enemy = GRUNT.instantiate()
	t.add_child(enemy)
	enemy.set_physics_process(false)
	enemy.position = START + Vector2(35.0, 0.0)
	var h := _hero(data)
	h.facing = 1
	var guard_len: float = MageKit.SHIELD_TIME if h.kit is MageKit else Hero.PARRY_TIME
	var perfect_len := Hero.PARRY_PERFECT + h.kit.perfect_guard_bonus(h)
	var perfect_after := floori(perfect_len / DT) + 2
	var end_after := floori(guard_len / DT) + 2
	var name := String(data.hero_id)
	var hit := DamageInfo.make(5, &"test_contact")
	t.check(h.try_guard(), "CB30 %s : vrai geste de garde lancé" % name)
	await _tick(h, 2)
	var elapsed := h.act_time
	# Pas rattrapés dans la même image : pas de deuxième avance de garde.
	h.step(DT)
	h.step(DT)
	t.check(is_equal_approx(h.act_time, elapsed), "CB30 %s : pas rattrapés, pas de double tick de garde" % name)
	h.global_position = START
	h.velocity = AIR_VELOCITY
	var normal_ticks := perfect_after - 2
	await _tick(h, normal_ticks)
	var hp := h.health.hp
	t.check(h.act == Hero.Act.GUARD and h.global_position == START and h.velocity == AIR_VELOCITY
		and h.receive_hit(hit, enemy) and h.parries == 1 and h.perfect_parries == 0 and h.health.hp == hp,
		"CB30 %s : garde tardive normale, pas de parade parfaite prolongée, aucun déplacement" % name)
	h.queue_free()
	await t.get_tree().physics_frame
	var other := _hero(data)
	other.facing = 1
	other.try_guard()
	await _tick(other, end_after)
	var before := other.health.hp
	t.check(other.act == Hero.Act.NONE and other.global_position == START and other.velocity == AIR_VELOCITY
		and other.receive_hit(hit, enemy) and other.health.hp == before - 5 and other.parries == 0,
		"CB30 %s : garde expirée au temps du kit, le coup suivant blesse" % name)
	other.queue_free()
	enemy.queue_free()
	await t.get_tree().process_frame


func _afflictions() -> void:
	var h := _hero(DATA[0])
	# Entrée normale du premier statut puis second statut contrôlé sans un coup supplémentaire.
	h.receive_hit(DamageInfo.make(1, &"test_contact", AIR_VELOCITY, &"poison"), null)
	h._afflict(&"feu")
	h.health.grant_invulnerability(10.0)
	var before := h.health.hp
	await _tick(h, 15)
	var time := h._affliction_clock
	h.step(DT)
	h.step(DT)
	t.check(is_equal_approx(h._affliction_clock, time) and h.health.hp == before,
		"CB30 : silence puis plusieurs pas de rattrapage dans cette image ne doublent pas les afflictions")
	h.global_position = START
	h.velocity = AIR_VELOCITY
	await _tick(h, 16)
	t.check(h.health.hp == before - 5 and is_equal_approx(h.health.invulnerable_time, 10.0 - 31 * DT)
		and h.global_position == START and h.velocity == AIR_VELOCITY,
		"CB30 : un poison (2) + un feu (3) malgré les i-frames, une seule horloge et pas de gravité")
	await _tick(h, 30)
	t.check(h.health.hp == before - 10 and h.global_position == START,
		"CB30 : le second intervalle de 0,5 s produit une seule fois les deux dégâts")
	h.queue_free()
	await t.get_tree().process_frame


func _fatal() -> void:
	var h := _hero(DATA[1])
	var deaths := [0]
	h.died.connect(func() -> void: deaths[0] += 1)
	h.health.hp = 3
	h._afflict(&"feu")
	h.try_guard()
	await _tick(h, 31)
	t.check(h.state == Hero.State.DEAD and h.health.hp == 0 and h.act == Hero.Act.NONE
		and h.fall_cause == &"feu" and h.global_position == START and deaths[0] == 1,
		"CB30 : feu létal pendant la garde en l'air, mort et événement réels, position fixe")
	await _tick(h, 31)
	t.check(h.is_dead() and h.global_position == START and deaths[0] == 1,
		"CB30 : le silence ne ressuscite pas et ne redéclenche pas la mort")
	h.queue_free()
	await t.get_tree().process_frame
