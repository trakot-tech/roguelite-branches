extends SceneTree
func _init() -> void:
	var gen := SectorGenerator.new(SectorPlans.PLANS[&"a1"])
	var res := gen.generate(1005)
	for s in res["layout"]:
		print(s, " ", res["layout"][s])
	quit()
