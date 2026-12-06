extends "res://tests/suite_gen_visible_lot3.gd"


class RouteSmoke extends FumeeExport:
	var result: String = "trajet inachevé"

	func _finish(issue: String, _saved: Dictionary = {}) -> void:
		result = issue
		_done = true


func _check_cretes(dir: String) -> void:
	t.check(SaveStore.write(SaveStore.world_path(dir), "monde", {"world": {"world_seed": 2}}),
		"Robots Crêtes : graine enregistrée")
	await _check_route(dir, false)
	await _check_route(dir, true)


func _check_route(dir: String, detour: bool) -> void:
	var arena := _open(dir)
	var smoke := RouteSmoke.new()
	smoke.arena = arena
	smoke.puits = {"cretes": true, "detour": detour}
	smoke._begin_route(arena.local_hero())
	var expected: Array[StringName] = [BiomeLayout.CRETES_ENTRY, BiomeLayout.CRETES_RAMPARTS]
	if detour:
		expected.append_array([BiomeLayout.CRETES_CAVE, BiomeLayout.CRETES_RAMPARTS])
	expected.append_array([BiomeLayout.CRETES_PASSAGE, BiomeLayout.CRETES_BOSS,
		BiomeLayout.CRETES_EXIT, SectorDefs.START])
	for destination: StringName in expected:
		if smoke._done:
			break
		if arena.encounter == BiomeLayout.CRETES_CAVE:
			_stay_at_gate(arena, BiomeLayout.CRETES_RAMPARTS)
			var guardian := _guardian(arena)
			t.check(is_instance_valid(guardian), "Robots Crêtes : gardien de la cave présent")
			if not is_instance_valid(guardian):
				break
			guardian._die()
			smoke._physics_process(0.0)
		elif arena.encounter == BiomeLayout.CRETES_RAMPARTS and detour and destination == BiomeLayout.CRETES_PASSAGE:
			_stay_at_gate(arena, BiomeLayout.CRETES_CAVE)
		elif arena.encounter == BiomeLayout.CRETES_BOSS:
			_stay_at_gate(arena, BiomeLayout.CRETES_PASSAGE)
			var exit_gate := arena.gate_by_id(BiomeLayout.CRETES_EXIT)
			t.check(is_instance_valid(exit_gate) and not exit_gate.is_open,
				"Robots Crêtes : la porte visée reste verrouillée avant le Souverain")
			if not _defeat_boss(arena):
				break
		var id := smoke._bot.nav_gate
		if not _cross(arena, id, destination):
			break
	t.check(smoke.result.is_empty() and arena.encounter == SectorDefs.START,
		"Robots Crêtes : retour au Refuge après la sortie (%s), %s" %
		["cave" if detour else "direct", smoke.result])
	smoke._bot.free()
	smoke.free()
	await t._cleanup(arena)


func _stay_at_gate(arena: TestArena, id: StringName) -> void:
	var gate := arena.gate_by_id(id)
	t.check(is_instance_valid(gate) and gate.is_open, "Robots Crêtes : seuil ouvert %s" % id)
	if not is_instance_valid(gate) or not gate.is_open:
		return
	var before := arena.sector_version
	arena.hero.global_position = RunGraph.gate_foot(gate.data)
	arena._process_gates(SectorGate.HOLD_TIME)
	t.check(arena.sector_version == before and is_instance_valid(gate) and gate.hold == 0.0,
		"Robots Crêtes : le robot ne déclenche pas le seuil hors trajet %s" % id)
