extends RefCounted

const Trames := preload("res://tests/recette_trames.gd")


func run(t: Node) -> void:
	var probe := Trames.new()
	t.check(not probe.result()["ok"], "Recette : absence de mesures refusée")
	for i: int in 120:
		probe.add_frame(16.7, i < 30)
	t.check(probe.result()["ok"], "Recette : trames nominales et effets dans le budget")
	for i: int in 3:
		probe.add_frame(88.0, true)
	t.check(not probe.result()["ok"] and probe.result()["effect_p99_ms"] == 88.0,
		"Recette : pointes pendant les effets détectées")

	var rng := RandomNumberGenerator.new()
	var samples := PackedFloat64Array()
	for pass_index: int in 2:
		rng.seed = 2718
		var seeded := Trames.new()
		for i: int in 120:
			seeded.add_frame(rng.randf_range(12.0, 20.0), i % 3 == 0)
		if pass_index == 0:
			samples = seeded.frames
		else:
			t.check(samples == seeded.frames and seeded.result()["ok"],
				"Recette : échantillon de contrôle reproductible à graine 2718")
