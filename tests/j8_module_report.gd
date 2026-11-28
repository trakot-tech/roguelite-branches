extends SceneTree
## Banc d'essai des modules J8 : chaque module (et son miroir) entre adaptateurs standard.
## godot --headless --path . --script res://tests/j8_module_report.gd [-- --dump=a_pied]

func _init() -> void:
	var total: int = 0
	var bad: int = 0
	var dump_id: String = ""
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--dump="):
			dump_id = a.substr(7)
	for set_id: StringName in ModuleLibrary.SOCKETS:
		var tester := ModuleTester.new(set_id)
		for m: Dictionary in ModuleLibrary.by_set(set_id):
			for mirror: bool in [false, true]:
				if mirror and (m["tags"] as Array).has(&"landmark"):
					continue
				total += 1
				tester.verbose = (String(m["id"]) == dump_id or dump_id == "all") and not mirror
				tester.dump.clear()
				var r := tester.test_module(m, mirror)
				if r["ok"]:
					print("ok     %s%s (%d combinaisons)" % [m["id"], " miroir" if mirror else "", r["combos"]])
				else:
					bad += 1
					var errs: Array = r["errors"]
					print("ECHEC  %s%s : %s%s" % [m["id"], " miroir" if mirror else "", " | ".join(errs.slice(0, 3)), " …" if errs.size() > 3 else ""])
				for line: String in tester.dump:
					print("   ", line)
	print("MODULES : %d/%d valides" % [total - bad, total])
	quit()
