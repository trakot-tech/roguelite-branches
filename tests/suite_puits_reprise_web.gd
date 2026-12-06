extends RefCounted


func run(t: Node) -> void:
	var dir := "user://test_puits_priorite_reprise_%d" % Time.get_ticks_usec()
	var path := SaveStore.recovery_path(dir)
	var reserve := {"sector": &"puits_reserve", "entry": "arrival"}
	var cachot := {"sector": &"puits_cachot", "entry": "from_reserve"}
	t.check(SaveStore.write(path, "reprise", reserve) and SaveStore.write(path, "reprise", cachot),
		"Puits : les deux seuils sont écrits")
	t.check(SaveStore.read(path + ".bak", "reprise") == reserve,
		"Puits : le secours contient le seuil précédent")
	t.check(SaveStore.read(path, "reprise") == cachot and SaveStore.last_error.is_empty(),
		"Puits : le principal valide a priorité sur le secours")
	DirAccess.remove_absolute(path)
	t.check(SaveStore.read(path, "reprise") == reserve and not SaveStore.last_error.is_empty(),
		"Puits : le secours est relu si le principal manque")
	SaveStore.clear(path)
	DirAccess.remove_absolute(dir)
