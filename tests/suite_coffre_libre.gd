extends RefCounted
## [D] 10/12 (Conseil) : à deux, le coffre de la Réserve est « libre » : le premier joueur qui
## maintient « interagir » dessus le prend, pour lui seul. Avant, seul l'hôte pouvait l'ouvrir.

const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const FLOOR_Y: float = 320.0


func run(t: Node) -> void:
	await _test_guest_alone(t)
	await _test_first_wins(t)
	await _test_dead_cannot(t)


func _setup(t: Node) -> Array:
	var world: Node2D = t._make_world()
	var host: Hero = t._spawn_hero(world, SABREUR, 300.0)
	var guest: Hero = t._spawn_hero(world, MAGE, 600.0)
	host.player_slot = NetSync.HOST_SLOT
	guest.player_slot = NetSync.GUEST_SLOT
	var chest := RewardPedestal.new()
	chest.setup(RewardPedestal.FREE_SLOT, &"coffre", &"")
	chest.position = Vector2(300.0, FLOOR_Y)
	world.add_child(chest)
	var takers: Array = []
	chest.taken.connect(func(slot: int, _k: StringName, _i: StringName, _d: StringName) -> void: takers.append(slot))
	await t._frames(3)
	return [world, host, guest, chest, takers]


func _hold(t: Node, heroes: Array, frames: int) -> void:
	for frame: int in frames:
		for h: Hero in heroes:
			h.intent.interact_held = true
		await t.get_tree().physics_frame


func _test_guest_alone(t: Node) -> void:
	var s: Array = await _setup(t)
	var host: Hero = s[1]
	var guest: Hero = s[2]
	guest.global_position = Vector2(300.0, FLOOR_Y)
	host.global_position = Vector2(700.0, FLOOR_Y)
	await _hold(t, [guest], ceili(RewardPedestal.TAKE_TIME * 60.0) + 4)
	t.check(s[4] == [NetSync.GUEST_SLOT],
		"Coffre libre : l'invité seul peut l'ouvrir, l'or va à sa place (J2) %s" % [s[4]])
	await t._cleanup(s[0])


func _test_first_wins(t: Node) -> void:
	var s: Array = await _setup(t)
	var host: Hero = s[1]
	var guest: Hero = s[2]
	guest.global_position = Vector2(300.0, FLOOR_Y)
	await _hold(t, [guest], 6)
	host.global_position = Vector2(305.0, FLOOR_Y)
	await _hold(t, [host, guest], ceili(RewardPedestal.TAKE_TIME * 60.0) + 4)
	t.check(s[4] == [NetSync.GUEST_SLOT],
		"Coffre libre : à deux dessus, celui qui a commencé le premier le prend, une seule fois %s" % [s[4]])
	await t._cleanup(s[0])


func _test_dead_cannot(t: Node) -> void:
	var s: Array = await _setup(t)
	var guest: Hero = s[2]
	(s[1] as Hero).global_position = Vector2(700.0, FLOOR_Y)
	guest.global_position = Vector2(300.0, FLOOR_Y)
	guest.health.hp = 0
	guest.state = Hero.State.DEAD
	await _hold(t, [guest], ceili(RewardPedestal.TAKE_TIME * 60.0) + 4)
	t.check((s[4] as Array).is_empty() and is_instance_valid(s[3]) and not (s[3] as RewardPedestal).is_taken,
		"Coffre libre : un héros au sol ne peut pas le prendre")
	await t._cleanup(s[0])
