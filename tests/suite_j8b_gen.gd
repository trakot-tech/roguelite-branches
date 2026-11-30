extends RefCounted
## J8-b unité 6 : génération par tranches identique à la génération synchrone, suite d'essais
## déterministe et plafonnée, graines de repli prévalidées.

const FP := preload("res://tests/j8_fingerprint.gd")
## Quelques cartes de référence (route, graine) : a1 et b1, dont une qui demande plusieurs essais.
const CASES: Array = [[&"a1", 1000], [&"a1", 1002], [&"b1", 1000], [&"b1", 50003]]

var t: Node


func run(runner: Node) -> void:
	t = runner
	test_try_sequence()
	test_fallback_seeds_valid()
	test_sliced_equals_sync()
	test_human_plan_heap()


func test_try_sequence() -> void:
	for pid: StringName in [&"a1", &"b1"]:
		var gen := SectorGenerator.new(SectorPlans.PLANS[pid])
		var n: int = SectorGenerator.MAX_ATTEMPTS
		t.check(gen.try_count() == n + SectorFallbacks.seeds(pid).size(), "essais %s : plafond %d + repli prévalidé" % [pid, n])
		t.check(gen.try_at(1234, 0) == Vector2i(1234, 0) and gen.try_at(1234, n - 1) == Vector2i(1234, n - 1), "essais %s : les n premiers sont ceux de la graine" % pid)
		var again := SectorGenerator.new(SectorPlans.PLANS[pid])
		var same: bool = true
		for i: int in gen.try_count():
			same = same and gen.try_at(777, i) == again.try_at(777, i)
		t.check(same, "essais %s : suite identique pour deux instances (déterministe)" % pid)
		if not SectorFallbacks.seeds(pid).is_empty():
			var fb: Vector2i = gen.try_at(777, n)
			t.check(fb.y == 0 and SectorFallbacks.seeds(pid).has(fb.x), "essais %s : après le plafond, graine de repli à l'essai 0" % pid)
	t.check(SectorGenerator.MAX_ATTEMPTS <= 8, "plafond d'essais borné (attente maximale)")


func test_fallback_seeds_valid() -> void:
	for pid: StringName in [&"a1", &"b1"]:
		var plan: Dictionary = SectorPlans.PLANS[pid]
		var ok: int = 0
		var seeds: Array = SectorFallbacks.seeds(pid)
		for fs: int in seeds:
			var gen := SectorGenerator.new(plan)
			var res := gen.generate_attempt(fs, 0)
			var v := SectorValidator.new(res["grid"], res["spawns"])
			v.zones.assign(res.get("zones", []))
			v.min_loops = int(plan.get("min_loops", 0))
			if (v.run()["errors"] as Array).is_empty():
				ok += 1
		t.check(not seeds.is_empty() and ok == seeds.size(), "repli %s : %d/%d graines valides à l'essai 0" % [pid, ok, seeds.size()])


func test_sliced_equals_sync() -> void:
	for c: Array in CASES:
		var id: StringName = c[0]
		var s: int = c[1]
		var sync := SectorBuilder.build(id, s)
		var job := SectorBuilder.job(id, s)
		var steps: int = 1
		while not job.step(1000):  # 1 ms par tranche
			steps += 1
		var fp_sync: String = FP.def_fingerprint(sync)
		var fp_job: String = FP.def_fingerprint(job.result())
		t.check(fp_sync == fp_job and sync.has("gen"), "tranches = synchrone : %s/%d même carte (%s, %d tranches)" % [id, s, fp_job, steps])
		t.check(steps > 3, "tranches %s/%d : travail réparti (%d tranches de 1 ms)" % [id, s, steps])
		var rb := SectorBuilder.rebuild(id, job.result()["gen"])
		t.check(not rb.is_empty() and rb["gen"]["c"] == job.result()["gen"]["c"], "tranches %s/%d : l'invité reconstruit la même empreinte" % [id, s])


## Le tas binaire de human_plan rend exactement les mêmes chemins que la sélection linéaire d'origine
## (paires de bandes au hasard, avec et sans zone interdite).
func test_human_plan_heap() -> void:
	for c: Array in [[&"a1", 1000], [&"b1", 1000]]:
		var def := SectorBuilder.build(c[0], c[1])
		var sim: ReachSim = def["nav"]
		var firsts: Array[Vector2i] = []
		for cells: Array in sim.run_spots:
			firsts.append(cells[0])
		var rng := RandomNumberGenerator.new()
		rng.seed = 4242
		var same: int = 0
		var total: int = 0
		var found: int = 0
		for i: int in 60:
			var a: Vector2i = firsts[rng.randi() % firsts.size()]
			var b: Vector2i = firsts[rng.randi() % firsts.size()]
			var banned: Dictionary = {}
			if i % 2 == 1:
				for k: Vector2i in sim.spots:
					if rng.randf() < 0.08:
						banned[k] = true
				banned.erase(a)
				banned.erase(b)
			var p1: Variant = sim.human_plan(a, b, {}, banned)
			var p2: Variant = sim.human_plan_reference(a, b, {}, banned)
			total += 1
			same += 1 if var_to_str(p1) == var_to_str(p2) else 0
			found += 1 if p1 != null else 0
		t.check(same == total and found > 5, "human_plan (tas) = référence sur %s/%d : %d/%d chemins identiques (%d trouvés)" % [c[0], c[1], same, total, found])
