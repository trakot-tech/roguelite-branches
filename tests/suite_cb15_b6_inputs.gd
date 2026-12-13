extends RefCounted
## Mesure avant B5 : aucune hypothèse sur le futur tampon, les combos ou la défense.
## godot --headless --path . --fixed-fps 60 res://tests/test_runner.tscn -- --only=res://tests/suite_cb15_b6_inputs.gd
## Ajouter --cb15-p04 pour les drapeaux P04 dans ce processus de test uniquement.

const DRIVER := preload("res://tests/p04_combat_driver.gd")
const HEROES: Array[HeroData] = [
	preload("res://data/heroes/sabreur.tres"),
	preload("res://data/heroes/mage.tres"),
	preload("res://data/heroes/faucheuse.tres"),
]
const ADVANCES: Array[int] = [1, 3, 6, 10]
const TOTAL: int = 100


func run(t: Node) -> void:
	var profile: String = "defaut"
	for arg: String in OS.get_cmdline_user_args():
		if arg == "--cb15-p04":
			profile = "p04"
	if profile == "p04":
		CombatPreview.set_enabled(true)
	print("B6MANIFEST ", JSON.stringify({
		"base_v2": "5ee1dc3", "godot": Engine.get_version_info()["string"],
		"physics_ticks_per_second": Engine.physics_ticks_per_second, "total_ticks_per_case": TOTAL,
		"observation": "premiere image NORMAL sans CD = borne externe, pas un contrat ; historiques avant/apres complets", "hero_ids": ["sabreur", "mage", "faucheuse"],
		"profile": profile, "combat_preview": {
			"sabreur_p04": SabreurKit.pilot_p04, "sabreur_b04": SabreurKit.pilot_b04,
			"sabreur_m02": SabreurKit.pilot_m02, "sabreur_m03": SabreurKit.pilot_m03,
			"mage_p04": MageKit.pilot_p04, "mage_b04": MageKit.pilot_b04,
			"faucheuse_p04": FaucheuseKit.pilot_p04, "faucheuse_b04": FaucheuseKit.pilot_b04,
			"faucheuse_m05": FaucheuseKit.pilot_m05, "pression": EnemyTactics.pressure_pilot,
		}, "advances": ADVANCES,
		"input": "fronts HeroIntent aux limites physics_frame, visée droite ; aucun clavier/manette physique",
		"actions": {"C": "attack", "D": "dodge", "G": "guard", "H": "heavy_45_ticks"},
		"attribution": "front C isole comparable au temoin sans sonde ; mash non causal ; garde = recharge qui demarre",
	}))
	for data: HeroData in HEROES:
		await _run_hero(t, data)


func _run_hero(t: Node, data: HeroData) -> void:
	for case_name: String in ["attaque", "esquive", "annulation_par_esquive"]:
		var seed: Dictionary = {0: "C"}
		var trigger: int = 0
		if case_name == "esquive":
			seed = {0: "D"}
		elif case_name == "annulation_par_esquive":
			seed[2] = "D"
			trigger = 2
		var dodge_case: bool = case_name != "attaque"
		var control: Dictionary = await DRIVER.play_timed(t, data, seed, TOTAL, dodge_case)
		var frames: Array = control["frames"]
		var trigger_state: Dictionary = frames[trigger]["after"]
		var actual_cancel: bool = frames[trigger]["before"]["state"] == "LOCKED" and trigger_state["state"] == "DODGE"
		var active: String = str(trigger_state["state"])
		var free_tick: int = _free_tick(frames, trigger)
		_emit(data, case_name + "_temoin", control, {
			"free_tick": free_tick, "trigger_tick": trigger, "annulation_observee": actual_cancel})
		var blocked_end: int = _blocked_end(frames, trigger)
		if blocked_end >= 0 and blocked_end - 1 > trigger and blocked_end - 1 < free_tick:
			await _isolated(t, data, case_name + "_derniere_phase_bloquee", seed, blocked_end - 1, free_tick, control, {
				"advance_measured": free_tick - (blocked_end - 1), "active_state": active,
				"seed_state_at_probe": frames[blocked_end - 1]["before"]["state"],
				"annulation_observee": actual_cancel}, dodge_case)
		for advance: int in ADVANCES:
			var probe_tick: int = free_tick - advance
			if free_tick < 0 or probe_tick <= trigger:
				print("B6SKIP ", JSON.stringify({"hero": str(data.hero_id), "case": case_name,
					"requested_advance": advance, "free_tick": free_tick, "reason": "fenetre plus courte"}))
				continue
			await _isolated(t, data, case_name, seed, probe_tick, free_tick, control, {
				"requested_advance": advance, "advance_measured": free_tick - probe_tick,
				"seed_state_at_probe": frames[probe_tick]["before"]["state"],
				"active_state": active, "annulation_observee": actual_cancel}, dodge_case)
		if free_tick >= 0:
			await _isolated(t, data, case_name + "_libre", seed, free_tick, free_tick, control,
				{"requested_advance": 0, "advance_measured": 0, "annulation_observee": actual_cancel}, dodge_case)
	var mash_schedule: Dictionary = {}
	for tick: int in range(0, 30, 2):
		mash_schedule[tick] = "C"
	var mash: Dictionary = await DRIVER.play_timed(t, data, mash_schedule, TOTAL)
	var starts: Array[int] = _starts(mash, "attack")
	_emit(data, "mashing_C_2_ticks", mash, {"attack_starts": starts,
		"press_count": mash_schedule.size(),
		"presses_without_one_to_one_start_min": maxi(0, mash_schedule.size() - starts.size()),
		"per_press_causality": "indeterminee (le tampon peut etre remplace par un front suivant)",
		"after_last_press_starts": starts.filter(func(tick: int) -> bool: return tick > 28)})
	var guard: Dictionary = await DRIVER.play_timed(t, data, {0: "G"}, TOTAL)
	_emit(data, "garde_libre_temoin", guard, {"guard_accepted": guard["guard_starts"].has(0)})
	var heavy: Dictionary = await DRIVER.play_timed(t, data, {0: "H"}, TOTAL)
	var heavy_free: int = _free_tick(heavy["frames"], 0)
	_emit(data, "lourde_maintenue_temoin", heavy, {"free_tick": heavy_free})
	for advance: int in [1, 6, 12, 24, 40]:
		var probe_tick: int = heavy_free - advance
		if probe_tick <= 0:
			print("B6SKIP ", JSON.stringify({"hero": str(data.hero_id), "case": "attaque_pendant_lourde",
				"requested_advance": advance, "free_tick": heavy_free, "reason": "fenetre plus courte"}))
			continue
		await _isolated(t, data, "attaque_pendant_lourde", {0: "H"}, probe_tick, heavy_free, heavy, {
			"requested_advance": advance, "advance_measured": heavy_free - probe_tick,
			"seed_state_at_probe": heavy["frames"][probe_tick]["before"]["state"]}, false)
	for tick: int in [2, 10, 20]:
		var expected_pre: Dictionary = heavy["frames"][tick]["before"]
		var trial: Dictionary = await DRIVER.play_timed(t, data, {0: "H", tick: "G"}, TOTAL)
		_emit(data, "garde_pendant_lourde", trial, {"probe_tick": tick,
			"heavy_phase": expected_pre["act"], "heavy_state": expected_pre["state"],
			"guard_accepted": trial["guard_starts"].has(tick),
			"guard_reference_accepted": guard["guard_starts"].has(0),
			"later_heavy_gestures": _starts(trial, "heavy"),
			"pose_before_probe": trial["frames"][tick]["before"], "pose_after_probe": trial["frames"][tick]["after"]})
	t.check(mash["frames"].size() == TOTAL and mash["presses"].size() == mash_schedule.size(),
		"B6 %s : toutes les images et entrées fixées sont enregistrées" % data.hero_id)
	t.check(not _starts(mash, "attack").is_empty(), "B6 %s : attaque réelle détectée" % data.hero_id)


func _blocked_end(frames: Array, trigger: int) -> int:
	for i: int in range(trigger + 1, frames.size()):
		var state: Dictionary = frames[i]["before"]
		if state["state"] == "NORMAL" and state["act"] == "NONE":
			return i
	return -1


func _free_tick(frames: Array, trigger: int) -> int:
	# Borne externe : première image dont l'état AVANT injection est libre et le CD expiré.
	# Le jeu décrémente ses minuteurs dans la même image : un départ peut précéder cette borne.
	for i: int in range(trigger + 1, frames.size()):
		var state: Dictionary = frames[i]["before"]
		if state["state"] == "NORMAL" and state["act"] == "NONE" and state["primary_cd_s"] <= 0.00001:
			return i
	return -1


func _starts(trace: Dictionary, id: String) -> Array[int]:
	var result: Array[int] = []
	for event: Dictionary in trace["gestures"]:
		if event["id"] == id:
			result.append(int(event["tick"]))
	return result


func _isolated(t: Node, data: HeroData, case_name: String, seed: Dictionary, probe: int, free_tick: int,
		control: Dictionary, details: Dictionary, dodge_case: bool) -> void:
	var schedule: Dictionary = seed.duplicate()
	schedule[probe] = "C"
	var trace: Dictionary = await DRIVER.play_timed(t, data, schedule, TOTAL, dodge_case)
	var starts: Array[int] = _starts(trace, "attack").filter(func(tick: int) -> bool: return tick >= probe)
	var baseline: Array[int] = _starts(control, "attack").filter(func(tick: int) -> bool: return tick >= probe)
	var attributed: int = int(starts.front()) if starts.size() > baseline.size() else -1
	details.merge({"probe_tick": probe, "free_tick": free_tick, "attack_start_tick": attributed,
		"delay_ticks": attributed - probe if attributed >= 0 else null,
		"outcome": ("immediat" if attributed == probe else "differe") if attributed >= 0 else
			("non_consomme_dans_observation" if starts.is_empty() else "ambigu_vs_temoin"),
		"baseline_attack_starts": baseline, "attack_starts_from_probe": starts,
		"pose_before_probe": trace["frames"][probe]["before"], "pose_after_probe": trace["frames"][probe]["after"]})
	_emit(data, case_name, trace, details)


func _emit(data: HeroData, case_name: String, trace: Dictionary, details: Dictionary) -> void:
	var summary := {"hero": str(data.hero_id), "case": case_name, "details": details,
		"presses": trace["presses"], "gestures": trace["gestures"], "hits": trace["hits"],
		"guard_starts": trace["guard_starts"], "engine_frame_zero": trace["engine_frame_zero"]}
	print("B6TRACE ", JSON.stringify(summary))
	# JSONL exploitable ; une ligne par scénario, historique intégral à 60 images/s.
	print("B6FRAMES ", JSON.stringify({"hero": str(data.hero_id), "case": case_name,
		"probe_tick": details.get("probe_tick"), "frames": trace["frames"]}))
