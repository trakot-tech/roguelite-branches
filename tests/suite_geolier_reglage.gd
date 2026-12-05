extends RefCounted


func run(t: Node) -> void:
	var sounds := Sfx.played.duplicate()
	var boss := Geolier.new()
	boss.set_physics_process(false)
	t.add_child(boss)
	t.check(boss.health.hp == 1120 and boss.health.max_hp == 1120,
		"Geôlier : 1 120 PV de départ en solo")
	boss.setup_team(2)
	t.check(boss.health.hp == 1568 and boss.health.max_hp == 1568,
		"Geôlier : 1 568 PV de départ en duo")
	boss.phase = Enemy.Phase.WINDUP
	_check_hit(t, boss, &"mage_bolt", 6, 4)
	_check_hit(t, boss, &"mage_shard", 10, 6)
	_check_hit(t, boss, &"mage_frost", 10, 4)
	_check_hit(t, boss, &"sabreur_slash", 1, 1)
	boss.phase = Enemy.Phase.RECOVERY
	_check_hit(t, boss, &"mage_bolt", 6, 6)
	_check_hit(t, boss, &"mage_shard", 10, 10)
	boss.free()
	Sfx.played = sounds


func _check_hit(t: Node, boss: Geolier, ability: StringName, amount: int, expected: int) -> void:
	var hit := DamageInfo.from_player(1, amount, ability)
	var hp: int = boss.health.hp
	var applied: bool = boss.receive_hit(hit, null)
	t.check(applied and hp - boss.health.hp == expected and hit.amount == amount,
		"Geôlier : %s inflige %d sur %d dans la phase %d, sans modifier la touche" % [
			ability, expected, amount, boss.phase])
