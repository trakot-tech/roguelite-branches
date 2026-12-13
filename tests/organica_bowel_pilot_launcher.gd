extends Node

func _ready() -> void:
	var runner := preload("res://tests/organica_bowel_pilot_runner.gd").new()
	get_tree().root.add_child.call_deferred(runner)
