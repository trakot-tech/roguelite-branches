extends RefCounted
## CB21-P1 : 2 annonces légales à cibles distinctes, puis un vrai chevauchement physique.
## La fixture pose les positions ; Enemy.step, windup et colliders réels font tout le reste.
const SABREUR: HeroData = preload("res://data/heroes/sabreur.tres")
const MAGE: HeroData = preload("res://data/heroes/mage.tres")
const DT := 1.0 / 60.0
const FRAMES := 70


func run(t: Node) -> void:
	var old := EnemyTactics.pressure_pilot
	EnemyTactics.pressure_pilot = false
	var off := await _run_pair(t, "OFF", 2, true)
	t.check(_labels(off["hits"][0]) == ["A", "B"] and _labels(off["hits"][1]) == ["B"]
		and off["hp_before"] == [100, 100] and off["hp_after"] == [92, 96] and off["stamp"].is_empty(), "P1 OFF : pas de registre, les deux dégâts normaux sont conservés")
	EnemyTactics.pressure_pilot = true
	var crossed := await _run_pair(t, "croisement", 2, true)
	t.check(crossed["legal"] and crossed["both_announced"] and crossed["overlap_both"] and crossed["second_recovered"],
		"P1 : annonces légales séparées, deux vraies zones convergent, deuxième animation conservée")
	t.check(_labels(crossed["hits"][0]) == ["A"] and _labels(crossed["hits"][1]) == ["B"]
		and crossed["hp_before"] == off["hp_before"] and crossed["hp_after"] == [96, 96]
		and crossed["skipped_a_hero"] and not crossed["skipped_b_hero"],
		"P1 : seul le deuxième contact sur J1 est refusé ; J2 reçoit normalement le même coup de B")
	t.check(crossed["hits"][0].front()["amount"] == off["hits"][0].front()["amount"]
		and crossed["hits"][1].front()["amount"] == off["hits"][1].front()["amount"],
		"P1 : dégâts intacts sur les contacts permis")
	var separate := await _run_pair(t, "cibles_distinctes", 2, false)
	t.check(separate["legal"] and _labels(separate["hits"][0]) == ["A"] and _labels(separate["hits"][1]) == ["B"],
		"P1 : les deux attaques sur deux places distinctes sont permises dans la même fenêtre")
	var blocked := await _run_pair(t, "premier_indemne", 2, true, true)
	t.check(_labels(blocked["hits"][0]) == ["B"] and not blocked["skipped_a_hero"],
		"P1 : A rejetée par les i-frames ne réserve pas de fenêtre et ne bloque pas B")
	var below := await _run_pair(t, "20", 20, true)
	t.check(below["attempt_gap"] == 20 and below["active_after_window"] and below["second_recovered"]
		and below["skipped_a_hero"] and _labels(below["hits"][0]) == ["A"],
		"P1 : chevauchement +20 refusé jusqu'au bout du coup, même encore actif après +21")
	var exact := await _run_pair(t, "21", 21, true)
	t.check(exact["attempt_gap"] == 21 and not exact["skipped_a_hero"] and _labels(exact["hits"][0]) == ["A", "B"]
		and exact["hits"][0][1]["tick"] - exact["hits"][0][0]["tick"] == 21,
		"P1 : deux dégâts réellement acceptés à exactement 21 images")
	var fresh := await _run_pair(t, "nouvelle_morsure", 2, true, false, 53)
	t.check(fresh["legal"] and _labels(fresh["hits"][0]) == ["A", "B"] and fresh["hits"][0][1]["tick"] > 53
		and not fresh["skipped_a_hero"], "P1 : seul ce coup est annulé ; la nouvelle morsure de la même bête porte")
	await _dodge_credit(t, true)
	await _dodge_credit(t, true, true)
	EnemyTactics.pressure_pilot = false
	await _dodge_credit(t, false)
	await _dodge_credit(t, false, true)
	EnemyTactics.pressure_pilot = old


func _labels(hits: Array) -> Array:
	return hits.map(func(row: Dictionary) -> String: return row["who"])


func _run_pair(t: Node, name: String, delay: int, converge: bool,
		protect_a: bool = false, extra_b: int = -1) -> Dictionary:
	var world: Node2D = t._make_world()
	var h1: Hero = t._spawn_hero(world, SABREUR, 120.0)
	var h2: Hero = t._spawn_hero(world, MAGE, 286.0)
	h2.player_slot = 2
	var a: RatGeant = Bestiary.create(&"rat_geant") as RatGeant
	var b: RatGeant = Bestiary.create(&"rat_geant") as RatGeant
	a.position = Vector2(106.0, 320.0)
	b.position = Vector2(300.0, 320.0)
	world.add_child(a)
	world.add_child(b)
	for node: Node in [a, b, h1, h2]:
		node.set_physics_process(false)
	var tick_src: Array[int] = [-1]
	var who: Array[String] = [""]
	var hits: Array = [[], []]
	for h: Hero in [h1, h2]:
		var place: int = h.player_slot - 1
		h.health.damaged.connect(func(info: DamageInfo, _remaining: int) -> void:
			hits[place].append({"who": who[0], "tick": tick_src[0], "engine_frame": Engine.get_physics_frames(),
				"amount": info.amount, "id": str(info.ability_id)}))
	await t._frames(5)
	var hp_before := [h1.health.hp, h2.health.hp]
	var legal := true
	var both_announced := false
	var overlap_both := false
	var second_recovered := false
	var attempted := -1
	var active_after_window := false
	for tick: int in range(FRAMES if extra_b < 0 else extra_b + 25):
		tick_src[0] = tick
		if tick == 0:
			a.target = h1
			legal = legal and EnemyTactics.may_start_beast(a, a.bite)
			a.start_attack(a.bite)
		if tick == delay:
			b.target = h2
			legal = legal and EnemyTactics.may_start_beast(b, b.bite)
			b.start_attack(b.bite)
		if tick == extra_b:
			b.target = h1
			legal = legal and b.phase == Enemy.Phase.IDLE and EnemyTactics.may_start_beast(b, b.bite)
			b.start_attack(b.bite)
		if tick == delay + 5 and converge:
			both_announced = a.phase == Enemy.Phase.WINDUP and b.phase == Enemy.Phase.WINDUP \
				and a.target == h1 and b.target == h2
			a.position.x = 194.0
			b.position.x = 218.0
			h1.position.x = 206.0
			h2.position.x = 220.0  # à portée de B, hors rectangle et capsule de A
		# La fixture retire les i-frames entre deux essais pour ne pas tester par erreur
		# la protection de base du héros. Le cas dédié vérifie au contraire le vrai refus.
		h1.health.invulnerable_time = 1.0 if protect_a else 0.0
		h2.health.invulnerable_time = 0.0
		who[0] = "A"
		if a.phase != Enemy.Phase.IDLE:
			a.step(DT)
		h1.health.invulnerable_time = 0.0
		h2.health.invulnerable_time = 0.0
		who[0] = "B"
		if b.phase == Enemy.Phase.ACTIVE:
			var body := h1._body_rect()
			if converge and b.telegraph_rects()[0].intersects(body):
				if attempted < 0:
					attempted = tick
					overlap_both = a.telegraph_rects().size() == 1 and a.telegraph_rects()[0].intersects(body)
				if hits[0].size() > 0 and tick - int(hits[0][0]["tick"]) >= EnemyTactics.PRESSURE_RIPOSTE_FRAMES:
					active_after_window = true
		if b.phase != Enemy.Phase.IDLE:
			b.step(DT)
		second_recovered = second_recovered or b.phase == Enemy.Phase.RECOVERY
		await t.get_tree().physics_frame
	var stamp: Array = h1.get_meta(Beast.PRESSURE_CONTACT_META, [])
	var result := {"scenario": name, "hits": hits, "legal": legal, "both_announced": both_announced,
		"overlap_both": overlap_both, "second_recovered": second_recovered,
		"attempt_gap": attempted - int(hits[0][0]["tick"]) if not hits[0].is_empty() else -1,
		"active_after_window": active_after_window, "stamp": stamp,
		"hp_before": hp_before, "hp_after": [h1.health.hp, h2.health.hp],
		"skipped_a_hero": b._pressure_contact_skipped.has(h1.get_instance_id()),
		"skipped_b_hero": b._pressure_contact_skipped.has(h2.get_instance_id())}
	print("CB21CONTACT ", JSON.stringify(result))
	await t._cleanup(world)
	return result


## Deux vraies zones de mêlée et premier dégât réel. La fixture retire uniquement
## l'invulnérabilité du dégât précédent pour isoler l'arbitrage dans ses 21 images.
func _dodge_credit(t: Node, pilot: bool, overlap_first: bool = false) -> void:
	var world: Node2D = t._make_world()
	var mage: Hero = t._spawn_hero(world, MAGE, 120.0)
	var a: RatGeant = Bestiary.create(&"rat_geant") as RatGeant
	var b: RatGeant = Bestiary.create(&"rat_geant") as RatGeant
	a.position = Vector2(108.0, 320.0)
	b.position = Vector2(108.0, 320.0)
	world.add_child(a)
	world.add_child(b)
	for node: Node in [a, b, mage]:
		node.set_physics_process(false)
	await t._frames(3)
	for rat: RatGeant in [a, b]:
		rat.facing = 1
		rat.target = mage
		rat.start_attack(rat.bite)
	var start_hp := mage.health.hp
	var hit := a.hit_heroes_in(a.telegraph_rects()[0])
	var stamp: Array = mage.get_meta(Beast.PRESSURE_CONTACT_META, []).duplicate()
	var stamp_ok: bool = stamp.is_empty() if not pilot else (
		stamp.size() == 3 and stamp[0] == world.get_world_2d().get_instance_id()
		and stamp[1] == a.get_instance_id() and stamp[2] == Engine.get_physics_frames())
	var zone: Rect2 = b.telegraph_rects()[0]
	var origin_hit := mage._body_rect().intersects(zone)
	var tick_hit := Engine.get_physics_frames()
	if overlap_first:
		b._enter_active()
		# Avec B05 coupé, les i-frames isolent le crédit sans ajouter de dégât.
		mage.health.invulnerable_time = 1.0
		b._active_process(DT)
		t.check(origin_hit and mage.health.hp == start_hp - 4
			and b._pressure_contact_skipped.has(mage.get_instance_id()) == pilot,
			"CB23 B05 %s : première image active en chevauchement" % pilot)
	mage.health.invulnerable_time = 0.0
	mage.intent.move = 1.0
	var dodged := mage.try_dodge()
	if overlap_first:
		# Poser la sortie pour comparer exactement deux images actives successives.
		mage.position.x += zone.size.x * 2.0
		await t.get_tree().physics_frame
	else:
		for i: int in 6:
			if not mage._body_rect().intersects(zone):
				break
			mage._physics_process(DT)
			await t.get_tree().physics_frame
	var no_overlap := not mage._body_rect().intersects(zone)
	var still_dodging := mage.state == Hero.State.DODGE
	var gap := Engine.get_physics_frames() - tick_hit
	var kit := mage.kit as MageKit
	var no_bonus_before := mage.perfect_dodges == 0 and kit._perfect_dodge_window == 0.0
	var hit_b := 0
	if overlap_first:
		t.check(gap == 1 and b.phase == Enemy.Phase.ACTIVE,
			"CB23 B05 %s : même morsure à l'image suivante" % pilot)
		b._active_process(DT)
	else:
		hit_b = b.hit_heroes_in(zone)
	var bonus := kit._perfect_dodge_window
	var count := mage.perfect_dodges
	b.hit_heroes_in(zone)
	t.check(hit == 1 and mage.health.hp == start_hp - 4 and stamp_ok,
		"CB23 B05 %s : vrai premier contact distinct, pas de dégâts ajoutés" % pilot)
	t.check(dodged and no_bonus_before and origin_hit and no_overlap and still_dodging
		and gap > 0 and gap < EnemyTactics.PRESSURE_RIPOSTE_FRAMES and hit_b == 0,
		"CB23 B05 %s : départ dans la zone, sortie en esquive avant 21 images" % pilot)
	var expected_count := 0 if pilot and overlap_first else 1
	t.check(count == expected_count and (bonus > 0.0) == (expected_count == 1)
		and mage.perfect_dodges == expected_count
		and kit._perfect_dodge_window == bonus and mage.get_meta(Beast.PRESSURE_CONTACT_META, []) == stamp,
		"CB23 B05 %s, chevauchement préalable %s : %d crédit et lien Mage correspondant, registre inchangé"
		% [pilot, overlap_first, expected_count])
	print("CB23EVADE ", JSON.stringify({"pilot": pilot, "gap": gap, "credit": count,
		"kit": bonus, "hp": mage.health.hp, "origin": origin_hit, "clear": no_overlap}))
	await t._cleanup(world)
