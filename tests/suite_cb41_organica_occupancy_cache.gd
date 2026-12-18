extends RefCounted


func run(t: Node) -> void:
	var arena := TestArena.new()
	var host := Hero.new()
	var guest := Hero.new()
	arena.heroes = {NetSync.HOST_SLOT: host, NetSync.GUEST_SLOT: guest}
	arena._block_slot_rooms = {NetSync.HOST_SLOT: 7, NetSync.GUEST_SLOT: 9}
	var first := arena._block_occupied_with()
	var same := true
	for sample: int in range(4096):
		var current := arena._block_occupied_with()
		same = same and is_same(first, current) and current == [7, 9]
	t.check(same, "CB41 occupation : 4096 images stables, même liste ordonnée sans reconstruction")
	var shifted := arena._block_occupied_with(9)
	t.check(shifted == [9] and first == [7, 9] and not is_same(first, shifted),
		"CB41 occupation : la transition dédouble les salles sans muter la vue que le soin compare")
	var relocated := arena._block_occupied_with(10, 10)
	t.check(relocated == [10] and shifted == [9],
		"CB41 occupation : repli de la place et focus projeté, aucun ancien point muté")
	guest.absent = true
	var reserved := arena._block_occupied_with()
	t.check(reserved == [7, 9], "CB41 occupation : la place absente reste réservée dans le calcul")
	arena.heroes.erase(NetSync.GUEST_SLOT)
	var alone := arena._block_occupied_with()
	t.check(alone == [7] and reserved == [7, 9], "CB41 occupation : seul un départ réel retire la place")
	arena.heroes.clear()
	host.free()
	guest.free()
	arena.free()
