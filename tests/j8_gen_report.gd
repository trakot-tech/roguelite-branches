extends SceneTree
## Rapport J8-a : génère N graines par plan, valide, mesure (godot --headless --script).
## Arguments après -- : --n=20 --plan=a1|b1|all

func _init() -> void:
	var from: int = 1000
	var n: int = 10
	var _failed: int = 0
	var which: String = "all"
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--masses="):
			SectorGenerator.SOLID_MASSES = a.substr(9) == "1"
		elif a.begins_with("--mask="):
			SectorGenerator.MassRules.mask = int(a.substr(7))
		elif a.begins_with("--trim="):
			TerrainSculptor.ledge_trim = int(a.substr(7))
		elif a.begins_with("--gap="):
			TerrainSculptor.ledge_gap = float(a.substr(6))
		elif a.begins_with("--ledge="):
			TerrainSculptor.tip_thick = int(a.substr(8))
		elif a.begins_with("--n="):
			n = int(a.substr(4))
		elif a.begins_with("--from="):
			from = int(a.substr(7))
		elif a.begins_with("--plan="):
			which = a.substr(7)
	var lint := ModuleLibrary.lint()
	print("LINT modules : ", "ok" if lint.is_empty() else "\n  ".join(lint))
	for id: StringName in SectorPlans.PLANS:
		if which != "all" and String(id) != which:
			continue
		var plan: Dictionary = SectorPlans.PLANS[id].duplicate()
		if OS.get_cmdline_user_args().has("--no-erode"):
			plan["erode"] = false
		var gen := SectorGenerator.new(plan)
		var ok: int = 0
		var total_ms: float = 0.0
		var attempts: int = 0
		var fails: Dictionary = {}
		for s: int in n:
			var t0: int = Time.get_ticks_msec()
			var res := gen.generate(from + s)
			var ms: float = Time.get_ticks_msec() - t0
			total_ms += ms
			attempts += int(res.get("attempts", 0))
			var rep: Dictionary = res.get("report", {})
			if res["ok"]:
				ok += 1
				print("  %s graine %d : OK en %d tentative(s), %.0f ms ; appuis %d, chemin %d (sauts %d), hauteur min %d px, alternative %s (%d zones contournables sur %d, arène %d, détours ok %d)" % [
					id, from + s, res["attempts"], ms, rep.get("spots", 0), rep.get("path_len", 0), rep.get("path_jumps", 0), rep.get("min_headroom_px", 0), rep.get("alternative", false), rep.get("bypassable", 0), rep.get("zones", 0), rep.get("arena", 0), rep.get("secondary", 0)])
			else:
				print("  %s graine %d : ÉCHEC après %d tentatives : %s" % [id, from + s, res.get("attempts", 0), rep.get("errors", [])])
			for e: String in rep.get("errors", []):
				var key: String = e.get_slice("(", 0).get_slice(" ex.", 0)
				fails[key] = int(fails.get(key, 0)) + 1
		_failed = 1 if ok < n else _failed
		print("%s : %d/%d graines valides ; %.1f tentatives en moyenne ; %.0f ms en moyenne" % [id, ok, n, float(attempts) / n, total_ms / n])
	quit(_failed)
