extends SceneTree
## Reproductibilité J8 : pour chaque graine, génération complète puis reconstruction de la tentative retenue
## (comme un invité ou une reprise) ; imprime empreinte de grille + emplacements. Lancer DEUX fois dans deux
## processus et comparer les sorties (tools/j8_repro.sh). Code 1 si une reconstruction diffère.
## godot --headless --path . --script res://tests/j8_repro.gd -- --n=120 [--from=1000]
func _init() -> void:
	var n: int = 120
	var from: int = 1000
	for a: String in OS.get_cmdline_user_args():
		if a.begins_with("--n="):
			n = int(a.substr(4))
		elif a.begins_with("--from="):
			from = int(a.substr(7))
	var bad: int = 0
	for id: StringName in SectorPlans.PLANS:
		for s: int in range(from, from + n):
			var res := SectorGenerator.new(SectorPlans.PLANS[id]).generate(s)
			if not res["ok"]:
				print("REPRO %s %d ECHEC" % [id, s])
				bad += 1
				continue
			var again := SectorGenerator.new(SectorPlans.PLANS[id]).generate_attempt(s, res["attempt"])
			var v: SectorValidator = res["validator"]
			var sp: String = str(res["spawns"])
			if again["checksum"] != res["checksum"] or str(again["spawns"]) != sp:
				print("REPRO %s %d RECONSTRUCTION DIFFERENTE" % [id, s])
				bad += 1
			print("REPRO %s %d t%d %s %s chemin %s" % [id, s, res["attempt"], res["checksum"], sp.md5_text().left(10), str(v.main_path).md5_text().left(10)])
	print("REPRO : %d anomalie(s)" % bad)
	quit(1 if bad > 0 else 0)
