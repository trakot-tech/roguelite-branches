extends RefCounted


func run(runner: Node) -> void:
	# La recette Linux active ce contrôle. Les autres lanceurs n'ont pas besoin de Bash.
	if OS.get_environment("CHECK_NET_GROUPS") != "1":
		return
	var launcher := ProjectSettings.globalize_path("res://tools/run_net_tests.sh")
	var output: Array = []
	var status := OS.execute("bash", PackedStringArray([launcher, "--check-groups"]), output, true)
	runner.check(status == 0, "Couverture des deux groupes réseau (code %d) : %s" % [status, output])
