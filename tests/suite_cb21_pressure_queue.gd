extends RefCounted

const SABREUR := preload("res://data/heroes/sabreur.tres")
const KINDS: Array[StringName] = [&"sanglier", &"loup", &"loup", &"rat_geant", &"loup"]
const XS: Array[float] = [460.0, 340.0, 480.0, 320.0, 500.0]


func run(t) -> void:
	var old := EnemyTactics.pressure_pilot
	var off := await _stress(t, false)
	var on := await _stress(t, true)
	EnemyTactics.pressure_pilot = old
	print("CB21QUEUE off ", JSON.stringify(off))
	print("CB21QUEUE on ", JSON.stringify(on))
	t.check(off["continuous"] == 0 and off["yields"] == 0 and off["attackers"] == KINDS.size(),
		"CB21 P2 OFF : aucune réservation ni retrait, toutes les bêtes attaquent normalement")
	t.check(on["continuous"] == EnemyTactics.PRESSURE_MAX_WAIT_FRAMES and on["ticket_jumps"] == 0,
		"CB21 P2 : file réelle monotone, 150 images consécutives maximum")
	t.check(on["yields"] > 0 and on["yields"] == on["repositioned"] and on["yield_starts"] == 0,
		"CB21 P2 : chaque saturation bloquée rend le ticket et bouge sans attaque pendant le retrait")
	t.check(on["attackers"] == KINDS.size() and on["yielded_attackers"] == on["yielded_beasts"] and on["retried"] > 0,
		"CB21 P2 : toutes les bêtes attaquent, même après retrait et nouvelle candidature")
	t.check(on["strike_to_other_windup"] >= EnemyTactics.PRESSURE_RIPOSTE_FRAMES,
		"CB21 P2 : aucune nouvelle annonce adverse avant la fin des 21 images de riposte")
	t.check(on["windups_during_other_withdrawal"] > 0,
		"CB23 B05 : un autre candidat annonce un vrai coup pendant le retrait d’une bête")


func _stress(t, pilot: bool) -> Dictionary:
	EnemyTactics.pressure_pilot = pilot
	var world: Node2D = t._make_world()
	var h: Hero = t._spawn_hero(world, SABREUR, 400.0)
	h.health.max_hp = 100000
	var beasts: Array[Beast] = []
	for i: int in KINDS.size():
		var b: Beast = Bestiary.create(KINDS[i])
		b.position = Vector2(XS[i], t.FLOOR_Y)
		world.add_child(b)
		beasts.append(b)
	await t._frames(2)
	var state: Array[Dictionary] = []
	for b: Beast in beasts:
		state.append({"ticket": -1, "q_frame": -1, "phase": b.phase, "yield": -1, "yield_x": 0.0, "yield_frame": -1, "retry": false})
	var attackers: Dictionary = {}
	var yielded: Dictionary = {}
	var yielded_attackers: Dictionary = {}
	var last_strike := -1
	var last_striker := -1
	var r := {"continuous": 0, "ticket_jumps": 0, "yields": 0, "repositioned": 0, "yield_starts": 0,
		"retried": 0, "strike_to_other_windup": 9999, "delay_to_next_viable_attack": 0, "windups": 0, "windups_during_other_withdrawal": 0}
	for frame: int in 1100:
		await t.get_tree().physics_frame
		h.health.reset()
		for i: int in beasts.size():
			var b := beasts[i]
			if b.phase == Enemy.Phase.ACTIVE and int(state[i]["phase"]) == Enemy.Phase.WINDUP:
				last_strike = frame
				last_striker = i
		for i: int in beasts.size():
			var b := beasts[i]
			var s := state[i]
			var ticket := b.pressure_queue_since
			if ticket >= 0:
				if int(s["ticket"]) < 0:
					s["q_frame"] = frame
					if bool(s["retry"]):
						r["retried"] += 1
						s["retry"] = false
				elif int(s["ticket"]) != ticket:
					r["ticket_jumps"] += 1
				r["continuous"] = maxi(r["continuous"], frame - int(s["q_frame"]) + 1)
			s["ticket"] = ticket
			# La révision précédente n'expose pas encore le retrait explicite.
			var yield_until: int = -1
			var value: Variant = b.get("pressure_yield_until")
			if value is int:
				yield_until = value
			if yield_until >= 0 and yield_until != int(s["yield"]):
				s["yield"] = yield_until
				s["yield_frame"] = frame
				s["yield_x"] = b.position.x
				s["moving"] = false
				if not s.has("delay_frame"):
					s["delay_frame"] = frame
				s["retry"] = true
				yielded[i] = true
				r["yields"] += 1
			if yield_until >= 0 and Engine.get_physics_frames() <= yield_until and int(s["yield_frame"]) >= 0:
				if not bool(s["moving"]) and absf(b.position.x - float(s["yield_x"])) > 1.0:
					s["moving"] = true
					r["repositioned"] += 1
				if b.phase != Enemy.Phase.IDLE or ticket >= 0:
					r["yield_starts"] += 1
			if b.phase == Enemy.Phase.WINDUP and int(s["phase"]) != Enemy.Phase.WINDUP:
				attackers[i] = true
				r["windups"] += 1
				for other: Beast in beasts:
					if other != b and other.target == b.target and other.pressure_queue_since < 0 \
							and other.pressure_yield_until >= Engine.get_physics_frames():
						r["windups_during_other_withdrawal"] += 1
						break
				if last_strike >= 0 and last_striker != i:
					r["strike_to_other_windup"] = mini(r["strike_to_other_windup"], frame - last_strike)
				if s.has("delay_frame"):
					yielded_attackers[i] = true
					r["delay_to_next_viable_attack"] = maxi(r["delay_to_next_viable_attack"], frame - int(s["delay_frame"]))
					s.erase("delay_frame")
			s["phase"] = b.phase
	r["unfinished_since_yield"] = 0
	r["unfinished_ticks"] = 0
	for s: Dictionary in state:
		if s.has("delay_frame"):
			r["unfinished_since_yield"] += 1
			r["unfinished_ticks"] = maxi(r["unfinished_ticks"], 1100 - int(s["delay_frame"]))
	r["attackers"] = attackers.size()
	r["yielded_beasts"] = yielded.size()
	r["yielded_attackers"] = yielded_attackers.size()
	await t._cleanup(world)
	return r
