extends SceneTree
const Contract = preload("res://combat_contract.gd")
var errors: int = 0
var checks: int = 0
func check(ok: bool, detail: String) -> void:
	checks += 1
	if not ok:
		errors += 1
		printerr(detail)
func _initialize() -> void:
	var f := FileAccess.open("res://golden.json", FileAccess.READ)
	if f == null:
		quit(2)
		return
	var data: Variant = JSON.parse_string(f.get_as_text())
	if not data is Dictionary:
		quit(2)
		return
	for row: Dictionary in data["grammar"]:
		var result := Contract.resolve(row["prefix"], row["button"], row["specialized"])
		check(result == {"role": row["role"], "next_prefix": row["next_prefix"], "official": row["official"]}, str(row))
	for row: Dictionary in data["timings"]:
		var t := Contract.scaled(row["timing"], row["speed"])
		var expected := Vector3i(int(row["scaled"][0]), int(row["scaled"][1]), int(row["scaled"][2]))
		check(t == expected, str(row["attack"]))
		for p: Dictionary in row["phases"]:
			var elapsed := int(p["tick"])
			check(Contract.phase_at(elapsed, t) == p["phase"], "phase: " + str(row["attack"]))
			check(Contract.voluntary_defense_allowed(elapsed, t, row["timing"]["startup_defense"]) == p["defense"], "cancel: " + str(row["attack"]))
			check(Contract.impact_due(elapsed, t) == p["impact"], "impact: " + str(row["attack"]))
	for row: Dictionary in data["pressure"]:
		check(Contract.pressure_admit(row["candidate"], row["committed"]) == row["expected"], "pressure: " + str(row))
	print(checks, " checks; errors=", errors)
	quit(1 if errors else 0)
