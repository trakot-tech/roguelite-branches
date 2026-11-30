extends Node
## Lance seulement la suite J8-b unité 6 (sans la suite complète).
var _passed: int = 0
var _failed: int = 0
func check(c: bool, label: String) -> void:
	if c:
		_passed += 1
		print("  ok    ", label)
	else:
		_failed += 1
		printerr("  ECHEC ", label)
func _ready() -> void:
	await (load("res://tests/suite_j8b_gen.gd") as GDScript).new().run(self)
	print("RESULTAT : %d ok, %d echec(s)" % [_passed, _failed])
	get_tree().quit(1 if _failed > 0 else 0)
