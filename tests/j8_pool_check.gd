extends Node
## J8-b u6b : contrôle d'empreinte du réservoir : chaque carte DÉSÉRIALISÉE doit être identique à la carte GÉNÉRÉE
## (même graine d'origine, générateur actuel) : empreinte d'enregistrement du manifeste, empreinte de la définition
## dérivée (grille, origine, repères, phénomène, rectangles de collision, portes), graphe de navigation relu du fichier.
## godot --headless --path . res://tests/j8_pool_check.tscn -- [--routes=a1,b1] [--range=0-47] [--no-generate]
## --no-generate : sans régénération (contrôles de fichier seulement, rapide).
func _ready() -> void:
	var routes: Array = ["a1", "b1"]
	var lo: int = 0
	var hi: int = 999
	var generate: bool = true
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--routes="):
			routes = a.substr(9).split(",")
		elif a.begins_with("--range="):
			var r := a.substr(8).split("-")
			lo = int(r[0])
			hi = int(r[1])
		elif a == "--no-generate":
			generate = false
	var bad: int = 0
	var total: int = 0
	var m := MapPool.manifest()
	print("RÉSERVOIR version %d, schéma %d, générateur v%d" % [m.pool_version, m.schema_version, m.generator_version])
	for id: String in routes:
		var entries: Array = m.routes[id]
		for e: Dictionary in entries:
			var idx: int = e["index"]
			if idx < lo or idx > hi:
				continue
			total += 1
			var t0: int = Time.get_ticks_msec()
			var def := MapPool.load_def(StringName(id), idx)
			var problems: Array[String] = []
			if def.is_empty():
				problems.append("illisible ou empreinte d'enregistrement différente")
			else:
				var ident: Dictionary = MapPool.identity(def)
				if ident.get("fp", "") != e["fp"] or int(ident.get("index", -1)) != idx:
					problems.append("identité incohérente")
				var again := MapPool.load_identity(ident)
				if again.is_empty() or MapPool.def_fingerprint(again) != MapPool.def_fingerprint(def):
					problems.append("rechargement par identité différent")
				if generate:
					var gen := SectorBuilder.build(StringName(id), int(e["seed"]))
					if not gen.has("terrain") or not gen.has("nav"):
						problems.append("génération actuelle impossible")
					else:
						if MapPool.def_fingerprint(gen) != MapPool.def_fingerprint(def):
							problems.append("définition désérialisée != générée")
						if MapPool.fingerprint(MapPool.record_from_def(gen)) != String(e["fp"]):
							problems.append("empreinte d'enregistrement générée != manifeste")
						var nav := MapPool.load_nav(def)
						var sim: ReachSim = gen["nav"]
						if nav.is_empty():
							problems.append("navigation absente")
						else:
							var s2: ReachSim = nav["sim"]
							if var_to_str(s2.spots) != var_to_str(sim.spots) or var_to_str(s2.edges) != var_to_str(sim.edges) \
									or var_to_str(s2.runs) != var_to_str(sim.runs) or var_to_str(s2.links) != var_to_str(sim.links) \
									or var_to_str(s2.hazard_spots) != var_to_str(sim.hazard_spots):
								problems.append("navigation désérialisée != générée")
			if problems.is_empty():
				print("ok    %s %02d graine %d : %s (%d ms)" % [id, idx, e["seed"], "désérialisée = générée" if generate else "fichier conforme", Time.get_ticks_msec() - t0])
			else:
				bad += 1
				print("ECHEC %s %02d graine %d : %s" % [id, idx, e["seed"], ", ".join(problems)])
	print("EMPREINTES : %d cartes contrôlées, %d échec(s)" % [total, bad])
	get_tree().quit(0 if bad == 0 else 1)
