extends RefCounted

const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const NAMES: Array[String] = ["Coupe de précision", "Rayon bref orienté", "Balayage de faux"]


func run(t: Node) -> void:
	var world: Node2D = t._make_world()
	for index: int in HEROES.size():
		var data := HEROES[index]
		var auth: Hero = t._spawn_hero(world, data)
		auth.player_slot = NetSync.GUEST_SLOT
		var copy: Hero = t._spawn_hero(world, data, 400.0)
		copy.predicted = true
		var lookup := func(_id: StringName) -> HeroData: return data
		var host_ready: Array[StringName] = []
		var guest_ready: Array[StringName] = []
		auth.gesture.connect(func(id: StringName) -> void: host_ready.append(id))
		copy.gesture.connect(func(id: StringName) -> void: guest_ready.append(id))

		var choices := auth.ultimate_choices()
		t.check(choices.size() == 2, "État : deux choix pour %s" % data.display_name)
		if choices.size() != 2:
			continue
		auth.ultimate_id = choices[1]
		# Charge fixée (indépendante du barème) : vérifie la copie et l'arrondi à l'affichage.
		auth.ultimate_charge = 37.5
		auth.ultimate_cd.start(4.0)
		var snap := auth.net_state()
		copy.apply_net_state(snap, lookup)
		copy.set_movement_state(snap["mv"])
		var line := Hud.ultimate_line(copy)
		t.check(copy.ultimate_id == choices[1] and line.contains(NAMES[index])
			and line.contains("37/100") and line.contains("4.0 s") and not line.contains("Prêt"),
			"État : nom, charge partielle et recharge restent exacts après le recalage")

		auth.credit_ultimate_charge(800, false)
		copy.apply_net_state(auth.net_state(), lookup)
		t.check(guest_ready.is_empty() and not Hud.ultimate_line(copy).contains("Prêt"),
			"État : la jauge pleine seule reste insuffisante")
		auth.ultimate_cd.remaining = 0.001
		auth.step(1.0 / 60.0)
		var ready := auth.net_state()
		copy.apply_net_state(ready, lookup)
		copy.apply_net_state(ready, lookup)
		t.check(host_ready.count(&"ultimate_ready") == 1 and guest_ready.count(&"ultimate_ready") == 1
			and Hud.ultimate_line(copy).count("Prêt") == 1, "État : un seul retour prêt, même si l’instantané est répété")

		snap.erase("ult")
		copy.apply_net_state(snap, lookup)
		t.check(copy.ultimate_id == choices[0] and copy.ultimate_charge == 0.0
			and copy.ultimate_cd.remaining == 4.0, "État : ancien instantané sans état détaillé lisible")
	await t._cleanup(world)
