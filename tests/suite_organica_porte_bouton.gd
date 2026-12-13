extends RefCounted

const STEP := 1.0 / 60.0


# La transaction s'arrête au point d'envoi de l'aperçu. Tous les contrôles
# de l'hôte jusqu'à cet envoi (y compris _take_gate) restent actifs.
class ArenaFixture extends TestArena:
	var passages := 0
	var last_holder := 0

	func organica_rooms_on() -> bool:
		return in_organica_rooms()

	func _prepare_organica_gate(gate: SectorGate, _destination: StringName, _entry: String,
			holder_slot: int = 0) -> void:
		passages += 1
		last_holder = holder_slot
		_coop_travel_pending = {"organica_gate": gate.id()}

	func _take_gate(gate: SectorGate, solo_exit: bool = false, holder_slot: int = 0) -> void:
		if in_organica_rooms():
			super._take_gate(gate, solo_exit, holder_slot)
		elif _coop_gate_team_at_threshold(gate, holder_slot):
			passages += 1
			# Comme le départ classique en jeu, consommer la jauge avant l'image suivante.
			gate.hold = 0.0

	func _altar_can_use(h: Hero) -> bool:
		return branch_altar.in_reach(h)


func _step(arena: TestArena, frames: int) -> void:
	for frame: int in frames:
		arena._process_gates(STEP)


func run(t: Node) -> void:
	var fixtures := Node2D.new()
	t.add_child(fixtures)
	var arena := ArenaFixture.new()
	arena.net = NetSync.new()
	arena.net.mode = NetSync.Mode.HOST
	arena.net._guest_peer = 2
	arena.net._guest_organica_capable = true
	arena.coop_biomes_active = true
	arena.encounter = &"organica_1"
	arena._room_entry = "arrival"
	arena.actors = fixtures
	arena.hud = Hud.new()

	var gate := SectorGate.new()
	gate.setup({"id": &"passage", "rect": Rect2(80, 40, 40, 60), "requires_clear": false,
		"to": &"organica_2", "entry": "arrival", "label": "Passage"})
	fixtures.add_child(gate)
	arena.gates.append(gate)
	var host: Hero = TestArena.HERO_SCENE.instantiate()
	var guest: Hero = TestArena.HERO_SCENE.instantiate()
	host.player_slot = NetSync.HOST_SLOT
	guest.player_slot = NetSync.GUEST_SLOT
	for h: Hero in [host, guest]:
		fixtures.add_child(h)
		h.set_physics_process(false)
		h.global_position = Vector2(100, 100)
		arena.heroes[h.player_slot] = h

	_step(arena, 120)
	t.check(arena.passages == 0 and gate.hold == 0.0, "Organica · deux secondes sans action ne lancent aucun passage")
	t.check(arena._organica_gate_invite(host) == InputHints.hold(&"interact", "passer"),
		"Organica · l'invite utilise la commande active")
	host.intent.interact_held = true
	_step(arena, 20)
	host.intent.interact_held = false
	guest.intent.interact_held = true
	_step(arena, 20)
	t.check(arena.passages == 0, "Organica · deux maintiens partiels ne s'additionnent pas")
	guest.intent.interact_held = false
	host.intent.interact_held = true
	_step(arena, 35)
	t.check(arena.passages == 0, "Organica · aucun passage avant 0,6 s")
	_step(arena, 1)
	t.check(arena.passages == 1, "Organica · passage à 0,6 s")

	arena._clear_coop_travel()
	guest.intent.interact_held = true
	_step(arena, 72)
	t.check(arena.passages == 2, "Organica · un seul passage quand les deux maintiennent")

	arena._clear_coop_travel()
	host.intent.interact_held = false
	host.global_position.x = 200
	_step(arena, 36)
	t.check(arena.passages == 3 and arena.last_holder == NetSync.GUEST_SLOT
		and arena._coop_gate_team_at_threshold(gate, arena.last_holder),
		"Organica · l'invité engage le passage commun même si l'hôte reste hors du seuil")

	arena._clear_coop_travel()
	guest.intent.interact_held = false
	_step(arena, 1)
	var altar := BranchAltar.new()
	fixtures.add_child(altar)
	altar.global_position = guest.global_position
	arena.branch_altar = altar
	guest.intent.interact_held = true
	t.check(arena.request_branch_altar(guest) and not arena.hud.banner.is_empty(),
		"Organica · l'autel à portée traite l'action")
	_step(arena, 36)
	arena.branch_altar = null
	altar.free()
	_step(arena, 36)
	t.check(arena.passages == 3 and gate.hold == 0.0,
		"Organica · l'appui de l'autel ne peut pas aussi ouvrir la porte")

	guest.intent.interact_held = false
	_step(arena, 1)
	guest.intent.interact_held = true
	_step(arena, 20)
	t.check(gate.hold > 0.0, "Organica · maintien de l'invité entamé avant la coupure")
	arena.net._guest_peer = 0
	guest.absent = true
	_step(arena, 60)
	t.check(arena.passages == 3 and gate.hold == 0.0, "Organica · une coupure efface le maintien")
	arena.net._guest_peer = 2
	guest.absent = false
	_step(arena, 35)
	t.check(arena.passages == 3, "Organica · le maintien repart de zéro après la coupure")
	_step(arena, 1)
	t.check(arena.passages == 4, "Organica · le passage reste disponible après reconnexion")

	arena._clear_coop_travel()
	arena.encounter = BiomeLayout.ENTRY
	host.global_position = guest.global_position
	guest.intent.interact_held = false
	_step(arena, 35)
	t.check(arena.passages == 4, "Puits · aucun passage classique avant 0,6 s")
	_step(arena, 2)
	t.check(arena.passages == 5, "Puits · la porte classique fonctionne encore sans action")
	_check_wire(t)

	arena.hud.free()
	arena.net.free()
	arena.free()
	fixtures.free()


func _check_wire(t: Node) -> void:
	var intent := HeroIntent.new()
	var released := intent.pack()
	intent.interact_held = true
	var held := intent.pack()
	var decoded := HeroIntent.new()
	decoded.merge_packed(held)
	t.check(held.size() == 4 and released.size() == held.size() and NetSync.INPUT_SIZE == 15
		and var_to_bytes(released).size() == var_to_bytes(held).size() and decoded.interact_held,
		"Organica · le maintien utilise le drapeau existant du paquet d'intention")
