extends RefCounted
## Vrais héros et collisions, dans un sol plat de test. Ne couvre ni la victoire complète, ni le rendu.

const PREDATOR := preload("res://scenes/enemies/cabane_predateur.tscn")
const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const BOSS_X := 209.0
const AT_DISTANCE := 76.0


func run(t: Node) -> void:
	for data: HeroData in HEROES:
		await _fight(t, data)
	await _static_witness(t, true)
	await _static_witness(t, false)


func _fight(t: Node, data: HeroData) -> void:
	var world := t._make_world() as Node2D
	var h := t._spawn_hero(world, data, BOSS_X + AT_DISTANCE) as Hero
	h.facing = -1
	var p := PREDATOR.instantiate() as CabanePredateur
	p.position = Vector2(BOSS_X, t.FLOOR_Y)
	world.add_child(p)
	var start_hp: int = h.health.hp
	var hero_name := String(data.hero_id)
	var ripostes: Array[StringName] = []
	p.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		if p.phase == Enemy.Phase.RECOVERY and info.source_slot == h.player_slot:
			ripostes.append(info.ability_id)
	)

	t.check(h.data == data and h.kit != null, "%s : véritable profil et kit armé" % hero_name)
	for frame: int in 120:
		await t._frames(1)
		if p.phase == Enemy.Phase.WINDUP:
			break
	var announced := p.telegraph_rects()
	var bond_ready := p.phase == Enemy.Phase.WINDUP and p.current == p.bond and announced.size() == 1
	t.check(bond_ready, "%s : bond annoncé naturellement à portée" % hero_name)
	if not bond_ready:
		await t._cleanup(world)
		return

	while p.phase == Enemy.Phase.WINDUP and p.phase_time > 0.06:
		await t._frames(1)
	h.intent.jump_pressed = true
	h.intent.jump_held = true
	var avoided := false
	var crossed_above := false
	for frame: int in 100:
		await t._frames(1)
		if p.phase == Enemy.Phase.ACTIVE:
			var zone := announced[0]
			var dynamic_left := maxf(zone.position.x, p.global_position.x - 13.0)
			var dynamic_right := minf(zone.end.x, p.global_position.x + 13.0)
			crossed_above = crossed_above or (dynamic_right > dynamic_left and h.global_position.x >= dynamic_left
				and h.global_position.x <= dynamic_right and h.global_position.y < zone.position.y and not h.is_on_floor())
		if p.phase == Enemy.Phase.RECOVERY:
			avoided = true
			break
	h.intent.jump_held = false
	t.check(avoided and crossed_above and h.health.hp == start_hp,
		"%s : saut réel au-dessus du couloir actif, aucun dégât" % hero_name)
	if not avoided:
		await t._cleanup(world)
		return

	for frame: int in 32:
		if h.is_on_floor():
			break
		await t._frames(1)
	h.facing = -1 if p.global_position.x < h.global_position.x else 1
	h.intent.aim = Vector2(float(h.facing), 0.0)
	h.intent.shoot = HeroIntent.encode_aim(h.intent.aim)
	h.intent.attack_pressed = true
	h.intent.attack_held = true
	for frame: int in 36:
		await t._frames(1)
		if frame == 0:
			h.intent.attack_held = false
		if not ripostes.is_empty() or p.phase != Enemy.Phase.RECOVERY:
			break
	t.check(not ripostes.is_empty() and p.health.hp < p.health.max_hp,
		"%s : vraie riposte dans la récupération (action=%s, PV=%d/%d)" % [
			hero_name, str(ripostes), p.health.hp, p.health.max_hp])
	await t._cleanup(world)

## Témoin négatif : le même vrai héros reste debout, sans i-frames ou dégâts artificiels.
func _static_witness(t: Node, long: bool) -> void:
	var world := t._make_world() as Node2D
	var delta_x := 132.0 if long else 35.0
	var h := t._spawn_hero(world, HEROES[0], BOSS_X + delta_x) as Hero
	var p := PREDATOR.instantiate() as CabanePredateur
	p.position = Vector2(BOSS_X, t.FLOOR_Y)
	world.add_child(p)
	var start_hp: int = h.health.hp
	var expected := p.bond if long else p.balayage
	var observed: Array[Dictionary] = []
	h.health.damaged.connect(func(info: DamageInfo, _hp: int) -> void:
		observed.append({"id": info.ability_id, "phase": p.phase})
	)
	var approached := false
	for frame: int in 150:
		await t._frames(1)
		if p.phase == Enemy.Phase.WINDUP:
			break
		approached = approached or (p.global_position.x > BOSS_X + 3.0
			and observed.is_empty() and p.telegraph_rects().is_empty())
	var announced := p.telegraph_rects()
	var start_range := absf(h.global_position.x - p.global_position.x)
	if long:
		t.check(approached and delta_x > p.PORT_BOND and start_range <= p.PORT_BOND,
			"Bond : avance hors portée, puis annonce seulement à portée")
	t.check(p.phase == Enemy.Phase.WINDUP and p.current == expected and announced.size() == 1
		and announced[0].has_point(h.global_position + Vector2.UP * 4.0) and observed.is_empty(),
		"%s : annonce naturelle couvre la cible immobile, sans dégâts anticipés" % String(expected.id))
	var recovered := false
	for frame: int in 120:
		await t._frames(1)
		if p.phase == Enemy.Phase.RECOVERY:
			recovered = true
			break
	if recovered:
		await t._frames(10)
	t.check(recovered and observed == [{"id": expected.id, "phase": Enemy.Phase.ACTIVE}]
		and h.health.hp == start_hp - expected.damage and p.telegraph_rects().is_empty(),
		"%s : 1 vrai contact en ACTIVE seulement, aucun pendant l’ouverture" % String(expected.id))
	await t._cleanup(world)
